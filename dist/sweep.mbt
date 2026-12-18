// dist/sweep.mbt — 三相不平衡辐射网的前推回代（Backward/Forward Sweep）。
//
// 适用前提（调用方先 build_topology 校验）：网络是一棵树，根为变电站出口，
// 全部数值为标幺值。
//
// 每轮迭代：
//   1. 回代（叶子 → 根）：节点负荷电流 I_load = conj(S_load / V)，与所有子支路
//      电流相加，得到该节点上游支路的电流；
//   2. 前推（根 → 叶子）：V_to = V_from − Z_branch · I_branch，Z 为 3x3 复阻抗矩阵，
//      保留相间互阻抗，因此三相电压降会互相耦合；
//   3. 收敛判据：全部非根节点本轮与上轮复电压的最大模差小于 tol。
//
// 恒定功率负荷 + 三相耦合阻抗下，前推回代是配电系统常用解法；它不要求
// 雅可比矩阵，也不假设三相平衡。

///|
/// 求解成功：迭代次数、各母线三相电压、各支路三相电流、最后偏差，以及
/// 每轮的收敛偏差轨迹。
pub struct SweepOk {
  iter : Int32
  voltages : Array[Phasor]
  branch_currents : Array[Phasor]
  max_dv : Double
  trace : Array[Double]
  supplied : Array[Switch]
}

///|
pub fn SweepOk::iter(self : SweepOk) -> Int32 {
  self.iter
}

///|
pub fn SweepOk::voltages(self : SweepOk) -> Array[Phasor] {
  self.voltages
}

///|
pub fn SweepOk::branch_currents(self : SweepOk) -> Array[Phasor] {
  self.branch_currents
}

///|
pub fn SweepOk::max_dv(self : SweepOk) -> Double {
  self.max_dv
}

///|
/// 每轮的收敛偏差（长度等于迭代次数，最后一个元素等于 `max_dv`）。
///
/// 不收敛时要判断「是振荡还是单调逼近」：只看最后一次偏差没法区分，
/// 轨迹能看出形状。前推回代在病态网络里通常是前后两轮来回摆。
pub fn SweepOk::trace(self : SweepOk) -> Array[Double] {
  self.trace
}

///|
/// 从根沿馈线逐相追踪的开关连通状态。下标与 voltages() 相同，越界返回 None。
/// 连通性由支路开关决定，空载相即使电流为零也可以连通。
pub fn SweepOk::supplied_phases(self : SweepOk, node_index : Int32) -> Switch? {
  self.supplied.get(node_index)
}

///|
/// 求解失败：拓扑非法、拓扑与网络不匹配、出现非有限值，或达到迭代上限仍未收敛。
pub enum SweepErr {
  Topology(TopoErr)
  /// 传入的 `Topology` 不是由同一个 `DistNet` 生成的（节点数/支路下标对不上）。
  /// 这类错以前会直接在 `i_branch[parent_edge[u]]` 处以数组越界 panic 掉。
  TopologyMismatch
  /// 迭代过程中出现 NaN（负荷/阻抗里有非有限值，或电压被除到 0）。
  ///
  /// 必须单独报错：NaN 参与比较恒为 false，收敛判据 `dv > max_dv` 会一路
  /// 保持 `max_dv = 0`，第一轮就被判成「已收敛」，然后带着 NaN 电压返回 Ok。
  NonFinite(Int32)
  /// 迭代上限 <= 0：没有可执行的迭代，参数本身是错的。
  /// 以前返回 `NotConverged(0, 1.0)`，那个 1.0 是初始化占位值，不是真实偏差。
  InvalidConfig
  NotConverged(Int32, Double)
}

///|
pub fn SweepErr::describe(self : SweepErr) -> String {
  match self {
    Topology(e) => "topology: " + e.describe()
    TopologyMismatch =>
      "topology does not match this network (build_topology on the same net)"
    NonFinite(iter) =>
      "non-finite value at sweep " +
      iter.to_string() +
      " (NaN in load, impedance or voltage)"
    InvalidConfig =>
      "invalid config: max_iter must be > 0 and tol must be a positive finite number"
    NotConverged(iter, dv) =>
      "did not converge after " +
      iter.to_string() +
      " sweeps, last max |dV| = " +
      dv.to_string()
  }
}

///|
/// 前推回代求解（恒功率负荷）。`topo` 必须由同一 `net` 通过 `build_topology` 得到。
pub fn sweep(
  net : DistNet,
  topo : Topology,
  tol : Double,
  max_iter : Int32,
) -> Result[SweepOk, SweepErr] {
  sweep_with_zip(net, topo, None, tol, max_iter)
}

///|
/// 前推回代求解（ZIP 负荷静特性）。`zip` 按母线电压模长缩放负荷功率，
/// 其余与 `sweep` 完全一致；`Zip::constant_power()` 时与 `sweep` 同解。
pub fn sweep_zip(
  net : DistNet,
  topo : Topology,
  zip : @model.Zip,
  tol : Double,
  max_iter : Int32,
) -> Result[SweepOk, SweepErr] {
  sweep_with_zip(net, topo, Some(zip), tol, max_iter)
}

///|
/// 求解主体：`zip` 为 None 表示恒功率负荷（旧行为）。
fn sweep_with_zip(
  net : DistNet,
  topo : Topology,
  zip : @model.Zip?,
  tol : Double,
  max_iter : Int32,
) -> Result[SweepOk, SweepErr] {
  let n = net.node_count()
  let m = net.edge_count()
  if max_iter <= 0 {
    return Err(SweepErr::InvalidConfig)
  }
  // tol 必须是正的有限数：tol=0 时判据 `max_dv < 0` 永远不成立（必报
  // NotConverged 而实际偏差已是 0），tol=+inf 则第一轮就判收敛、返回一个
  // 明显没收敛的解。两种都是配置错误，不是计算结果。
  if !(tol > 0.0) || tol > 1.0e308 {
    return Err(SweepErr::InvalidConfig)
  }
  let slack = net.v_root().max_abs()
  if slack.is_nan() || slack.is_inf() {
    return Err(SweepErr::NonFinite(0))
  }
  let root = match net.find_index(net.root_id()) {
    Some(k) => k
    None => return Err(SweepErr::Topology(RootNotFound))
  }
  if !topo.matches_network(net, root) {
    return Err(SweepErr::TopologyMismatch)
  }
  // 平坦启动：全部母线取根电压。
  let v_root = net.v_root()
  let v : Array[Phasor] = []
  for _ in 0..<n {
    v.push(v_root)
  }
  let i_branch : Array[Phasor] = []
  for _ in 0..<m {
    i_branch.push(Phasor::zero())
  }
  let order = topo.order()
  let rev = topo.reverse_order()
  let parent_edge = topo.parent_edge()
  let parent = topo.parent()
  let children = topo.children()
  // A closed downstream switch cannot restore a phase opened upstream.
  let supplied : Array[Switch] = []
  for _ in 0..<n {
    supplied.push(Switch::closed())
  }
  for u in order {
    if u != root {
      let upstream = supplied[parent[u]]
      let edge_switch = net.edge_at(parent_edge[u]).sw()
      supplied[u] = {
        a: upstream.a() && edge_switch.a(),
        b: upstream.b() && edge_switch.b(),
        c: upstream.c() && edge_switch.c(),
      }
    }
    v[u] = v[u].apply_switch(supplied[u])
  }
  let mut iter = 0
  let mut last_dv = 1.0
  let trace : Array[Double] = []
  while iter < max_iter {
    iter += 1
    // 1. 回代：叶子到根
    for u in rev {
      if u != root {
        let node = net.node_at(u)
        let i_load = load_current(
          node.s().apply_switch(supplied[u]),
          v[u],
          zip,
          node.load_zip(),
        )
        // 并联导纳电流 I_shunt = Y_shunt · V（电容 B>0 时电流超前电压 90°，
        // 向网络发出无功）。与负荷电流一样按取用方向汇总到上游支路；断开相置零。
        let y_shunt = node.shunt_admittance().apply_switch(supplied[u])
        let i_shunt = phasor_mul(y_shunt, v[u])
        // 3x3 并联充电导纳（含相间互导纳）：I = Y3 · V，与逐相对角项同向累加。
        let y_shunt_matrix = node
          .shunt_admittance_matrix()
          .apply_switch(supplied[u])
        let i_shunt_matrix = y_shunt_matrix.mul(v[u])
        // 三角支路负荷：线电压驱动支路电流，再差流换算成三相线注入；与星形
        // 负荷、并联导纳同一取用方向汇总，断开相置零。
        let i_delta = delta_line_current_model(
          node.delta_branch_power(),
          v[u],
          supplied[u],
          node.load_zip(),
        )
        let mut total = i_load.add(i_shunt).add(i_shunt_matrix).add(i_delta)
        for ch in children[u] {
          // 变压器支路存的是副边侧电流 I_sec，父节点在**原边**，累加时要按
          // I_pri = k·T(-θ)·I_sec 折算回原边（θ 为组别相移，无相移时 T 是恒等算子）。
          // 漏掉这一步时上游支路电流少一个 k 倍，电压照样收敛，
          // 但根注入与「负荷 + 损耗」对不上。
          let ce = net.edge_at(parent_edge[ch])
          let i_ch = i_branch[parent_edge[ch]]
          total = total.add(
            if ce.tx().enabled() {
              tx_primary_current(ce.tx(), i_ch)
            } else {
              i_ch
            },
          )
        }
        // 断开相不参与回路：该相支路电流置零。
        let pe = parent_edge[u]
        total = total.apply_switch(supplied[u])
        i_branch[pe] = total
      }
    }
    // 2. 前推：根到叶子，同时统计收敛偏差
    let mut max_dv = 0.0
    // 源串联阻抗：V_root = E_source - Z_source · I_source（I_source 为根节点出口电流之和）。
    // 默认 Z_source 全零时根电压保持 v_root 不变（旧行为）。
    let source_z = net.source_impedance()
    if !source_z.is_zero() {
      let mut i_source = Phasor::zero()
      for ch in children[root] {
        let ce = net.edge_at(parent_edge[ch])
        let i_ch = i_branch[parent_edge[ch]]
        i_source = i_source.add(
          if ce.tx().enabled() {
            tx_primary_current(ce.tx(), i_ch)
          } else {
            i_ch
          },
        )
      }
      let v_new = v_root.sub(source_z.mul(i_source))
      let dv = v_new.sub(v[root]).max_abs()
      if dv.is_nan() || dv.is_inf() {
        return Err(SweepErr::NonFinite(iter))
      }
      if dv > max_dv {
        max_dv = dv
      }
      v[root] = v_new
    }
    for u in order {
      if u != root {
        let pe = parent_edge[u]
        let e = net.edge_at(pe)
        // 变压器支路：副边电压基准 = 组别相移后的原边电压 × 变比 k，
        // 漏阻抗归算到副边；普通线路：基准就是父节点电压，压降用线路 3x3 阻抗。
        let tx = e.tx()
        let (z, base) = if tx.enabled() {
          (tx.z(), tx_secondary_voltage(tx, v[parent[u]]))
        } else {
          (e.z(), v[parent[u]])
        }
        let drop = z.mul(i_branch[pe])
        let v_new = base.sub(drop).apply_switch(supplied[u])
        let dv = v_new.sub(v[u]).max_abs()
        // NaN 必须先抓：`NaN > max_dv` 恒为 false，否则这一轮的 max_dv 会停在 0，
        // 下一行就把「全是 NaN」判成收敛。
        if dv.is_nan() || dv.is_inf() {
          return Err(SweepErr::NonFinite(iter))
        }
        if dv > max_dv {
          max_dv = dv
        }
        v[u] = v_new
      }
    }
    last_dv = max_dv
    trace.push(max_dv)
    if max_dv < tol {
      return Ok({
        iter,
        voltages: v,
        branch_currents: i_branch,
        max_dv,
        trace,
        supplied,
      })
    }
  }
  Err(SweepErr::NotConverged(max_iter, last_dv))
}

///|
/// 四线制求解结果：(3+1) 导线前推回代，中性点电压是独立未知量。
pub struct Sweep4Ok {
  iter : Int32
  voltages : Array[Quad]
  branch_currents : Array[Quad]
  max_dv : Double
  trace : Array[Double]
}

///|
pub fn Sweep4Ok::iter(self : Sweep4Ok) -> Int32 {
  self.iter
}

///|
/// 逐母线四导体电压（a/b/c 相对地，n 为中性点相对地）。
pub fn Sweep4Ok::voltages(self : Sweep4Ok) -> Array[Quad] {
  self.voltages
}

///|
/// 逐支路四导体电流（方向为父→子）。
pub fn Sweep4Ok::branch_currents(self : Sweep4Ok) -> Array[Quad] {
  self.branch_currents
}

///|
pub fn Sweep4Ok::max_dv(self : Sweep4Ok) -> Double {
  self.max_dv
}

///|
pub fn Sweep4Ok::trace(self : Sweep4Ok) -> Array[Double] {
  self.trace
}

///|
/// 逐母线中性点电压（相对地）。
pub fn Sweep4Ok::neutral_voltages(self : Sweep4Ok) -> Array[@model.Cx] {
  let out : Array[@model.Cx] = []
  for q in self.voltages {
    out.push(q.n())
  }
  out
}

///|
/// 相对地的相电压（a/b/c）。
pub fn Sweep4Ok::phase_to_ground(self : Sweep4Ok) -> Array[Phasor] {
  let out : Array[Phasor] = []
  for q in self.voltages {
    out.push(phasor(q.a(), q.b(), q.c()))
  }
  out
}

///|
/// 相对中性点的相电压（a/b/c），即负荷真正看到的电压。
pub fn Sweep4Ok::phase_to_neutral(self : Sweep4Ok) -> Array[Phasor] {
  let out : Array[Phasor] = []
  for q in self.voltages {
    let vn = q.n()
    out.push(
      phasor(
        @model.cx_sub(q.a(), vn),
        @model.cx_sub(q.b(), vn),
        @model.cx_sub(q.c(), vn),
      ),
    )
  }
  out
}

///|
/// 四线制前推回代（恒功率负荷，(3+1) 导线）。
///
/// 与三相 `sweep` 的差别只有三处：
/// 1. 母线负荷电流按**相对中性点**的相电压取：`I_p = conj(S_p / (V_p − V_n))`；
/// 2. 中性线电流在母线处由 KCL 定：`I_n = −(I_a + I_b + I_c)`，并沿中性导体回代；
/// 3. 前推用 4x4 矩阵：`ΔV = Z4 · J`，四个导体一起更新。
///
/// 边界：根中性点按 `Grounding` 取 `Solid`（V_n = 0）或 `Impedance`（V_n = −Zg·I_n）；
/// 变压器支路、开断支路、`Isolated` 在 `FwNet::from_dist` 就被拒绝，不会走到这里。
/// 串联导纳按「相—中性」接入（`Y·(V_p − V_n)`），三角负荷只看线电压、与三相版一致。
pub fn sweep4(
  fw : FwNet,
  tol : Double,
  max_iter : Int32,
) -> Result[Sweep4Ok, SweepErr] {
  if max_iter <= 0 {
    return Err(SweepErr::InvalidConfig)
  }
  if !(tol > 0.0) || tol > 1.0e308 {
    return Err(SweepErr::InvalidConfig)
  }
  let net = fw.base()
  let slack = net.v_root().max_abs()
  if slack.is_nan() || slack.is_inf() {
    return Err(SweepErr::NonFinite(0))
  }
  let root = match net.find_index(net.root_id()) {
    Some(k) => k
    None => return Err(SweepErr::Topology(RootNotFound))
  }
  let topo = match build_topology(net) {
    Ok(t) => t
    Err(e) => return Err(SweepErr::Topology(e))
  }
  let zg = match fw.grounding().impedance() {
    Some(z) => z
    None => return Err(SweepErr::InvalidConfig)
  }
  let n = net.node_count()
  let m = net.edge_count()
  let v_root = net.v_root()
  let zero = @model.cx(0.0, 0.0)
  // 平坦启动：三相取根电压，中性点取 0。
  let v : Array[Quad] = []
  for _ in 0..<n {
    v.push({ a: v_root.a(), b: v_root.b(), c: v_root.c(), n: zero, })
  }
  let i_branch : Array[Quad] = []
  for _ in 0..<m {
    i_branch.push(Quad::zero())
  }
  let order = topo.order()
  let rev = topo.reverse_order()
  let parent = topo.parent()
  let parent_edge = topo.parent_edge()
  let children = topo.children()
  let mut iter = 0
  let mut last_dv = 1.0
  let trace : Array[Double] = []
  while iter < max_iter {
    iter += 1
    // 1. 回代：叶子到根
    for u in rev {
      if u != root {
        let vq = v[u]
        let vn = vq.n()
        let v_pn = phasor(
          @model.cx_sub(vq.a(), vn),
          @model.cx_sub(vq.b(), vn),
          @model.cx_sub(vq.c(), vn),
        )
        let node = net.node_at(u)
        let i_load = load_current(node.s(), v_pn, None, node.load_zip())
        let i_shunt = phasor_mul(node.shunt_admittance(), v_pn).add(
          node.shunt_admittance_matrix().mul(v_pn),
        )
        // 三角负荷只看线电压（与中性点无关），复用三相版的差流换算。
        let i_delta = delta_line_current_model(
          node.delta_branch_power(),
          phasor(vq.a(), vq.b(), vq.c()),
          Switch::closed(),
          node.load_zip(),
        )
        let tot = i_load.add(i_shunt).add(i_delta)
        let i_n = @model.cx_neg(
          @model.cx_add(@model.cx_add(tot.a(), tot.b()), tot.c()),
        )
        let mut q : Quad = { a: tot.a(), b: tot.b(), c: tot.c(), n: i_n, }
        for ch in children[u] {
          q = q.add(i_branch[parent_edge[ch]])
        }
        i_branch[parent_edge[u]] = q
      }
    }
    // 根中性点边界：V_n0 = −Zg · I_n（I_n 为从网络返回根的电流之和）
    let mut i_n_root = zero
    for ch in children[root] {
      i_n_root = @model.cx_add(i_n_root, i_branch[parent_edge[ch]].n())
    }
    let v_n0 = @model.cx_neg(@model.cx_mul(zg, i_n_root))
    v[root] = { a: v_root.a(), b: v_root.b(), c: v_root.c(), n: v_n0, }
    // 2. 前推：根到叶子，同时统计收敛偏差（四个导体取最大）
    let mut max_dv = 0.0
    for u in order {
      if u != root {
        let pe = parent_edge[u]
        let drop = fw.z4_at(pe).mul(i_branch[pe])
        let v_new = v[parent[u]].sub(drop)
        let dv = v_new.sub(v[u]).max_abs()
        if dv.is_nan() || dv.is_inf() {
          return Err(SweepErr::NonFinite(iter))
        }
        if dv > max_dv {
          max_dv = dv
        }
        v[u] = v_new
      }
    }
    last_dv = max_dv
    trace.push(max_dv)
    if max_dv < tol {
      return Ok({ iter, voltages: v, branch_currents: i_branch, max_dv, trace, })
    }
  }
  Err(SweepErr::NotConverged(max_iter, last_dv))
}
