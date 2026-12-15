// dist/neutral.mbt — 中性点位移（四线制近似）。
//
// 三分支模型算出来的是「相对根中性点」的相电压。真实四线制里中性导体也有
// 阻抗，中性点会随不平衡电流漂移，负荷端的**相电压相对中性点**因此变化：
// 重载相下沉最明显，另外两相也会跟着偏移，这正是单相接地/单相负荷场景里
// 最常被忽略的一段。README 的已知限制里写着「没有中性线，不覆盖中性点位移」，这里补上
// 一个明确口径的近似：
//
//   1. 中性导体与相导体同拓扑（每条支路一根中性线）；
//   2. 支路中性电流取该支路三相电流之和的相反数：I_n = −(I_a + I_b + I_c)；
//   3. 中性导体阻抗逐支路相同，由调用方给定（真机上是分段参数，这里不假装
//      知道长度）；
//   4. 根中性点为参考零电位。
//
// 只做线性后处理，不改求解器：相电流仍按原前推回代结果取。严格地说中性点
// 位移会轻微改变负荷功率分配（恒功率负荷），但配电网里中性阻抗远小于相阻抗，
// 一阶近似足够回答「会不会漂、漂多少」。

///|
/// 逐节点中性点电压（相对根中性点，标幺）。顺序与 `DistNet::node_at` 一致。
///
/// `z_neutral` 是每条支路的中性导体阻抗（三相共用一个值）。
/// 返回空数组表示输入对不上（拓扑/电流不是这一网的结果）。返回零数组不行：
/// 「没有漂移」和「数据无效」是两件事，混在一起会被下游当成正常结果。
pub fn neutral_voltages(
  net : DistNet,
  topo : Topology,
  r : SweepOk,
  z_neutral : @model.Cx,
) -> Array[@model.Cx] {
  let uniform : Array[@model.Cx] = []
  for _ in 0..<net.edge_count() {
    uniform.push(z_neutral)
  }
  neutral_voltages_per_edge(net, topo, r, uniform)
}

///|
/// 逐支路给定中性导体阻抗的版本（真机上各段导线截面不同）。
///
/// `z_edges` 长度必须等于 `net.edge_count()`，否则返回空数组——同样是
/// 「数据无效」而不是「不漂」。其余语义与 `neutral_voltages` 完全一致。
pub fn neutral_voltages_per_edge(
  net : DistNet,
  topo : Topology,
  r : SweepOk,
  z_edges : Array[@model.Cx],
) -> Array[@model.Cx] {
  let n = net.node_count()
  let zero = @model.cx(0.0, 0.0)
  let out : Array[@model.Cx] = []
  // 拓扑、电流、阻抗三者必须来自同一张网：对不上就返回空，不越界 panic，
  // 也不假装「中性点不漂」。
  let root = match net.find_index(net.root_id()) {
    Some(k) => k
    None => return out
  }
  if r.branch_currents().length() != net.edge_count() ||
    z_edges.length() != net.edge_count() ||
    !topo.matches_network(net, root) {
    return out
  }
  for _ in 0..<n {
    out.push(zero)
  }
  let order = topo.order()
  let parent = topo.parent()
  let parent_edge = topo.parent_edge()
  let currents = r.branch_currents()
  for u in order {
    if u != root {
      let pu = parent[u]
      let pe = parent_edge[u]
      let i = currents[pe]
      // 中性电流 = 该支路三相电流之和取反。
      let i_n = @model.cx_neg(@model.cx_add(@model.cx_add(i.a(), i.b()), i.c()))
      let drop = @model.cx_mul(z_edges[pe], i_n)
      out[u] = @model.cx_sub(out[pu], drop)
    }
  }
  out
}

///|
/// 相电压（相对根中性点）减去中性点电压，得到负荷端**相对中性点**的相电压。
///
/// 两者长度取较小值比较，避免错配输入越界；正常调用来自同一次求解。
pub fn phase_to_neutral(
  r : SweepOk,
  neutral : Array[@model.Cx],
) -> Array[Phasor] {
  let v = r.voltages()
  let pairs = if v.length() < neutral.length() {
    v.length()
  } else {
    neutral.length()
  }
  let out : Array[Phasor] = []
  let mut i = 0
  while i < pairs {
    let vn = neutral[i]
    out.push(
      phasor(
        @model.cx_sub(v[i].a(), vn),
        @model.cx_sub(v[i].b(), vn),
        @model.cx_sub(v[i].c(), vn),
      ),
    )
    i += 1
  }
  out
}

// ---------------------------------------------------------------------------
// 四线制内核（M1 第 1 段）。
//
// 上面三个函数是三线制结果的一阶后处理：中性电流取「支路三相电流之和取反」，
// 乘中性阻抗后从根往下累加，**不改求解器**。它回答「会不会漂、漂多少」，但
// 恒功率负荷下中性点位移会反过来改变相电流，所以那只是一阶近似。
//
// 下面的四线制内核把中性线当作第 4 根导体、中性点电压当独立未知量，与三相一起
// 参加前推回代（`sweep4`，见 `dist/sweep.mbt`）：
//   - 每条支路一个对称的 4x4 复阻抗矩阵 `Z4`（导体顺序 a, b, c, n）；
//   - 母线负荷按「相对中性点」的相电压取电流：I_p = conj(S_p / (V_p − V_n))；
//   - 中性线电流在母线处由 KCL 定：I_n = −(I_a + I_b + I_c)（三角负荷三相和为 0，
//     不贡献中性电流，与 Δ 接法一致）；
//   - 根中性点按 `Grounding` 处理：直接接地 V_n = 0；经阻抗接地 V_n = −Zg·I_n。
//
// 三个旧函数保留原样，旧调用方不受影响。

///|
/// 四导体（a, b, c, n）的电压或电流。
pub struct Quad {
  a : @model.Cx
  b : @model.Cx
  c : @model.Cx
  n : @model.Cx
}

///|
pub fn Quad::zero() -> Quad {
  let z = @model.cx(0.0, 0.0)
  { a: z, b: z, c: z, n: z, }
}

///|
pub fn Quad::a(self : Quad) -> @model.Cx {
  self.a
}

///|
pub fn Quad::b(self : Quad) -> @model.Cx {
  self.b
}

///|
pub fn Quad::c(self : Quad) -> @model.Cx {
  self.c
}

///|
pub fn Quad::n(self : Quad) -> @model.Cx {
  self.n
}

///|
pub fn Quad::add(self : Quad, o : Quad) -> Quad {
  {
    a: @model.cx_add(self.a, o.a),
    b: @model.cx_add(self.b, o.b),
    c: @model.cx_add(self.c, o.c),
    n: @model.cx_add(self.n, o.n),
  }
}

///|
pub fn Quad::sub(self : Quad, o : Quad) -> Quad {
  {
    a: @model.cx_sub(self.a, o.a),
    b: @model.cx_sub(self.b, o.b),
    c: @model.cx_sub(self.c, o.c),
    n: @model.cx_sub(self.n, o.n),
  }
}

///|
/// 四个导体分量的最大模长（收敛判据用）。
pub fn Quad::max_abs(self : Quad) -> Double {
  let mut m = @model.cx_abs(self.a)
  let b = @model.cx_abs(self.b)
  let c = @model.cx_abs(self.c)
  let n = @model.cx_abs(self.n)
  if b > m {
    m = b
  }
  if c > m {
    m = c
  }
  if n > m {
    m = n
  }
  m
}

///|
/// 对称 4x4 复阻抗矩阵（导体顺序 a, b, c, n）：10 个上三角元素。
/// `ab/ac/bc` 是相间互阻抗，`an/bn/cn` 是相—中性互阻抗，`nn` 是中性线自阻抗。
pub struct Z4 {
  aa : @model.Cx
  bb : @model.Cx
  cc : @model.Cx
  nn : @model.Cx
  ab : @model.Cx
  ac : @model.Cx
  bc : @model.Cx
  an : @model.Cx
  bn : @model.Cx
  cn : @model.Cx
}

///|
/// 完整构造：给定三相自阻抗、中性线自阻抗、三个相间互阻抗与三个相—中性互阻抗。
pub fn z4_full(
  aa : @model.Cx,
  bb : @model.Cx,
  cc : @model.Cx,
  nn : @model.Cx,
  ab : @model.Cx,
  ac : @model.Cx,
  bc : @model.Cx,
  an : @model.Cx,
  bn : @model.Cx,
  cn : @model.Cx,
) -> Z4 {
  { aa, bb, cc, nn, ab, ac, bc, an, bn, cn, }
}

///|
/// 由三相 3x3 矩阵 + 中性线自阻抗构造 4x4：相与中性之间没有互阻抗。
/// 「三线制线路补一根中性线」用这个；要有相—中性互阻抗就用 `z4_full`。
pub fn z4_from_z3(z3 : Z3, z_nn : @model.Cx) -> Z4 {
  let zero = @model.cx(0.0, 0.0)
  {
    aa: z3.aa,
    bb: z3.bb,
    cc: z3.cc,
    nn: z_nn,
    ab: z3.ab,
    ac: z3.ac,
    bc: z3.bc,
    an: zero,
    bn: zero,
    cn: zero,
  }
}

///|
/// 4x4 复阻抗矩阵乘四导体电流：返回四个导体的电压降。
pub fn Z4::mul(self : Z4, i : Quad) -> Quad {
  let va = @model.cx_add(
    @model.cx_add(
      @model.cx_add(@model.cx_mul(self.aa, i.a), @model.cx_mul(self.ab, i.b)),
      @model.cx_mul(self.ac, i.c),
    ),
    @model.cx_mul(self.an, i.n),
  )
  let vb = @model.cx_add(
    @model.cx_add(
      @model.cx_add(@model.cx_mul(self.ab, i.a), @model.cx_mul(self.bb, i.b)),
      @model.cx_mul(self.bc, i.c),
    ),
    @model.cx_mul(self.bn, i.n),
  )
  let vc = @model.cx_add(
    @model.cx_add(
      @model.cx_add(@model.cx_mul(self.ac, i.a), @model.cx_mul(self.bc, i.b)),
      @model.cx_mul(self.cc, i.c),
    ),
    @model.cx_mul(self.cn, i.n),
  )
  let vn = @model.cx_add(
    @model.cx_add(
      @model.cx_add(@model.cx_mul(self.an, i.a), @model.cx_mul(self.bn, i.b)),
      @model.cx_mul(self.cn, i.c),
    ),
    @model.cx_mul(self.nn, i.n),
  )
  { a: va, b: vb, c: vc, n: vn, }
}

///|
/// 四线制网络：三相部分（母线负荷 / 并联导纳 / 三角负荷 / 根电压）+ 逐支路 4x4 +
/// 根中性点接地方式。中性线电压是独立未知量，由 `sweep4` 求解。
pub struct FwNet {
  base : DistNet
  z4 : Array[Z4]
  grounding : Grounding
}

///|
/// 构造并校验四线制网络。本轮只接受「纯线路」网络：变压器支路、开断支路与
/// 不接地（Isolated）根中性点都会返回 `Err`，而不是给一个看着像解的数。
pub fn FwNet::from_dist(
  net : DistNet,
  z4 : Array[Z4],
  grounding : Grounding,
) -> Result[FwNet, String] {
  if z4.length() != net.edge_count() {
    return Err(
      "four-wire: expected one Z4 per branch (" +
      net.edge_count().to_string() +
      "), got " +
      z4.length().to_string(),
    )
  }
  match grounding {
    Isolated =>
      return Err(
        "four-wire: isolated neutral is not supported in this phase (use Solid or Impedance)",
      )
    _ => ()
  }
  for k in 0..<net.edge_count() {
    let e = net.edge_at(k)
    if e.tx().enabled() {
      return Err(
        "four-wire: transformer branch at edge " +
        k.to_string() +
        " is not supported in this phase",
      )
    }
    if !(e.sw().a() && e.sw().b() && e.sw().c()) {
      return Err(
        "four-wire: open-phase branch at edge " +
        k.to_string() +
        " is not supported in this phase",
      )
    }
  }
  Ok({ base: net, z4, grounding, })
}

///|
pub fn FwNet::base(self : FwNet) -> DistNet {
  self.base
}

///|
pub fn FwNet::z4_at(self : FwNet, k : Int32) -> Z4 {
  self.z4[k]
}

///|
pub fn FwNet::grounding(self : FwNet) -> Grounding {
  self.grounding
}
