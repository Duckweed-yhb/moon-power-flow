// dist/fourwire_test.mbt — 四线制内核（M1 第 1 段）的两条验收 + 序分量闭式。
//
// 验收 1：两母线单相负荷四线制网络的**解析解**（闭式二次方程），逐节点电压与
//         中性线电流都要对上（含「根中性点经阻抗接地」的变体）。
// 验收 2：中性线阻抗趋于 0 时退化回现有三相解，误差 1e-10 量级。
// 附：对称分量逆变换、零序阻抗闭式 Z0 = Zs + 2Zm + 3(Znn + Zg)。
//
// 说明：本轮只做内核，外部对照（OpenDSS 四线制算例 / 官方 IEEE 123 的零序与 VUF）
// 属第 2 段，不在这里；所以这些测试是 E3 精确断言，不是 E1。

///|
fn cx_near(
  tag : String,
  want : @model.Cx,
  got : @model.Cx,
  tol : Double,
) -> Unit raise {
  let d = @model.cx_abs(@model.cx_sub(want, got))
  if d > tol {
    fail(tag + ": |want - got| = " + d.to_string())
  }
}

///|
/// 单相负荷在 a 相、2 母线四线制：闭环解析解。
/// 根：V_a = 1∠0，V_n = 0。支路 Z4 只有自阻抗（z_aa、z_nn），负荷 S 接在 a—n 之间。
/// 记回路阻抗 Z = z_aa + z_nn（经阻抗接地时再 + z_g），W = V_an2。注意
/// I = conj(S/W) = conj(S)/conj(W)，所以 |W|² = V0·conj(W) − Z·conj(S)；
/// 取共轭得 X = |W|² = conj(V0)·W − conj(Z)·S；V0 = 1 时 W = X + conj(Z)·S，
/// 代回 X = |W|² 得到关于 X 的实系数二次方程：
///   X = (1 − 2a) ± sqrt(1 − 4a − 4b²)，其中 a + jb = conj(Z)·S。
/// 取靠近 V0 的根；于是 V_a2 = V0 − z_aa·I，V_n2 = (z_nn + z_g)·I，支路中性电流 = −I。
/// 实现（sweep4，迭代）与这条闭式路径完全不同，所以是独立校验。
fn analytic_single_phase(z_g : @model.Cx) -> (@model.Cx, @model.Cx, @model.Cx) {
  let z_aa = @model.cx(0.05, 0.1)
  let z_nn = @model.cx(0.02, 0.04)
  let s = @model.cx(0.3, 0.1)
  let v0 = @model.cx(1.0, 0.0)
  let z_loop = @model.cx_add(@model.cx_add(z_aa, z_nn), z_g)
  let zc = @model.cx_mul(@model.cx_conj(z_loop), s)
  let a = zc.re()
  let b = zc.im()
  let disc = 1.0 - 4.0 * a - 4.0 * b * b
  let x = (1.0 - 2.0 * a + disc.sqrt()) * 0.5
  let w = @model.cx_add(@model.cx(x, 0.0), zc)
  let i = @model.cx_div(@model.cx_conj(s), @model.cx_conj(w))
  let va2 = @model.cx_sub(v0, @model.cx_mul(z_aa, i))
  let vn2 = @model.cx_mul(@model.cx_add(z_nn, z_g), i)
  (va2, vn2, i)
}

///|
/// 两母线单相负荷四线制网络：根 1（V_a=1 p.u. 平衡），负荷在母线 2 的 a 相。
fn single_phase_four_wire(grounding : @dist.Grounding) -> @dist.FwNet raise {
  let z = @model.cx(0.05, 0.1)
  let z3 = @dist.z3_diag(z, z, z)
  let zero = @model.cx(0.0, 0.0)
  let nodes = [
    @dist.DistNode::make(1, @dist.Phasor::zero()),
    @dist.DistNode::make(2, @dist.phasor(@model.cx(0.3, 0.1), zero, zero)),
  ]
  let edges = [@dist.DistEdge::make(1, 2, z3)]
  let net = @dist.DistNet::make(
    nodes,
    edges,
    1,
    @dist.Phasor::balanced(1.0, 0.0),
  )
  let z4 = @dist.z4_from_z3(z3, @model.cx(0.02, 0.04))
  match @dist.FwNet::from_dist(net, [z4], grounding) {
    Ok(fw) => fw
    Err(m) => fail("four-wire construction failed: " + m)
  }
}

///|
/// 验收 1：直接接地下，四线制解与闭式解析解一致（电压、中性点电压、中性线电流）。
test "four-wire kernel matches the closed-form solution (solid ground)" {
  let fw = single_phase_four_wire(@dist.Grounding::Solid)
  let r = match @dist.sweep4(fw, 1.0e-14, 200) {
    Ok(x) => x
    Err(e) => fail("sweep4 failed: " + e.describe())
  }
  let (va2, vn2, i) = analytic_single_phase(@model.cx(0.0, 0.0))
  cx_near("V_a at load bus", va2, r.voltages()[1].a(), 1.0e-12)
  cx_near("V_n at load bus", vn2, r.voltages()[1].n(), 1.0e-12)
  cx_near(
    "neutral branch current",
    @model.cx_neg(i),
    r.branch_currents()[0].n(),
    1.0e-12,
  )
  // b 相没有负荷：它与根同电压（Z_an = 0 时中性点不参与 b 相回路）
  cx_near(
    "V_b at load bus",
    @model.cx_polar(1.0, -2.0 * 3.141592653589793 / 3.0),
    r.voltages()[1].b(),
    1.0e-12,
  )
  // 相—中性点电压才是负荷看到的
  let v_an = r.phase_to_neutral()[1].a()
  assert_true(@model.cx_abs(v_an) < 1.0)
  assert_true(@model.cx_abs(vn2) > 0.0)
}

///|
/// 验收 1（续）：根中性点经阻抗接地时，多出的接地阻抗进入回路，闭式解同样对上。
test "four-wire kernel with impedance grounding matches the closed form" {
  let zg = @model.cx(0.01, 0.02)
  let fw = single_phase_four_wire(@dist.Grounding::Impedance(zg))
  let r = match @dist.sweep4(fw, 1.0e-14, 200) {
    Ok(x) => x
    Err(e) => fail("sweep4 failed: " + e.describe())
  }
  let (va2, vn2, i) = analytic_single_phase(zg)
  cx_near("V_a at load bus (Zg)", va2, r.voltages()[1].a(), 1.0e-12)
  cx_near("V_n at load bus (Zg)", vn2, r.voltages()[1].n(), 1.0e-12)
  cx_near(
    "neutral branch current (Zg)",
    @model.cx_neg(i),
    r.branch_currents()[0].n(),
    1.0e-12,
  )
  // 根中性点电压 = −Zg·I_n_root，而 I_n_root = −I（支路中性电流），故 = +Zg·I
  cx_near(
    "root neutral voltage",
    @model.cx_mul(zg, i),
    r.voltages()[0].n(),
    1.0e-12,
  )
}

///|
/// 验收 2：中性线阻抗趋于 0（1e-12 p.u.）时退化回现有三相解，逐母线逐相 1e-10 量级。
test "four-wire kernel degenerates to the three-phase solution as Z_nn -> 0" {
  let z_nn = @model.cx(1.0e-12, 0.0)
  let nets = [@dist.case_four_node(), @dist.case_coupled()]
  for net in nets {
    let topo = match @dist.build_topology(net) {
      Ok(t) => t
      Err(e) => fail("topology: " + e.describe())
    }
    let r3 = match @dist.sweep(net, topo, 1.0e-12, 200) {
      Ok(x) => x
      Err(e) => fail("3-phase sweep failed: " + e.describe())
    }
    let z4s : Array[@dist.Z4] = []
    for k in 0..<net.edge_count() {
      z4s.push(@dist.z4_from_z3(net.edge_at(k).z(), z_nn))
    }
    let fw = match @dist.FwNet::from_dist(net, z4s, @dist.Grounding::Solid) {
      Ok(x) => x
      Err(m) => fail("four-wire construction failed: " + m)
    }
    let r4 = match @dist.sweep4(fw, 1.0e-15, 500) {
      Ok(x) => x
      Err(e) => fail("sweep4 failed: " + e.describe())
    }
    let v4 = r4.phase_to_ground()
    let v3 = r3.voltages()
    let mut worst = 0.0
    for i in 0..<net.node_count() {
      let da = @model.cx_abs(@model.cx_sub(v4[i].a(), v3[i].a()))
      let db = @model.cx_abs(@model.cx_sub(v4[i].b(), v3[i].b()))
      let dc = @model.cx_abs(@model.cx_sub(v4[i].c(), v3[i].c()))
      if da > worst {
        worst = da
      }
      if db > worst {
        worst = db
      }
      if dc > worst {
        worst = dc
      }
    }
    println(
      "four-wire vs three-phase max |dV| = \{worst} p.u. (nodes=\{net.node_count()})",
    )
    if !(worst < 1.0e-10) {
      fail(
        "four-wire did not degenerate to the three-phase solution: \{worst} p.u.",
      )
    }
    // 中性点电压本身应当是 O(Z_nn) 的小量
    let mut worst_n = 0.0
    for vn in r4.neutral_voltages() {
      let a = @model.cx_abs(vn)
      if a > worst_n {
        worst_n = a
      }
    }
    assert_true(worst_n < 1.0e-9)
  }
}

///|
/// 序分量：正变换—逆变换往返；零序电流对平衡三相为零；零序阻抗闭式。
test "sequence helpers: round trip, zero-sequence current, Z0 from Z4" {
  let v = @dist.phasor(
    @model.cx_polar(1.02, 0.05),
    @model.cx_polar(0.97, -2.05),
    @model.cx_polar(1.01, 2.12),
  )
  let back = @dist.inverse_symmetrical_components(
    @dist.symmetrical_components(v),
  )
  cx_near("fortescue round trip a", v.a(), back.a(), 1.0e-15)
  cx_near("fortescue round trip b", v.b(), back.b(), 1.0e-15)
  cx_near("fortescue round trip c", v.c(), back.c(), 1.0e-15)
  // 平衡三相的零序电流为 0
  assert_true(
    @model.cx_abs(@dist.zero_seq_current(@dist.Phasor::balanced(1.0, 0.0))) <
    1.0e-15,
  )
  // 零序阻抗：Zs + 2Zm + 3(Znn + Zg)
  let zs = @model.cx(0.05, 0.10)
  let zm = @model.cx(0.01, 0.02)
  let znn = @model.cx(0.02, 0.04)
  let zero = @model.cx(0.0, 0.0)
  let z4 = @dist.z4_full(zs, zs, zs, znn, zm, zm, zm, zero, zero, zero)
  let zg = @model.cx(0.03, 0.01)
  let want_solid = @model.cx_add(
    @model.cx_add(zs, @model.cx_scale(zm, 2.0)),
    @model.cx_scale(znn, 3.0),
  )
  match @dist.zero_seq_impedance(z4, @dist.Grounding::Solid) {
    Some(z) => cx_near("Z0 solid", want_solid, z, 1.0e-15)
    None => fail("Z0 should exist for solid ground")
  }
  let want_g = @model.cx_add(want_solid, @model.cx_scale(zg, 3.0))
  match @dist.zero_seq_impedance(z4, @dist.Grounding::Impedance(zg)) {
    Some(z) => cx_near("Z0 with Zg", want_g, z, 1.0e-15)
    None => fail("Z0 should exist for impedance ground")
  }
  match @dist.zero_seq_impedance(z4, @dist.Grounding::Isolated) {
    Some(_) => fail("isolated neutral has no zero-sequence path")
    None => ()
  }
}

///|
/// 四线制网络构造的拒绝路径：支路数不匹配、Isolated 都返回 Err；正常构造可读回 Z4。
test "four-wire construction rejects unsupported inputs" {
  let net = @dist.case_four_node()
  let z = @model.cx(0.05, 0.1)
  let z4 = @dist.z4_from_z3(@dist.z3_diag(z, z, z), @model.cx(0.02, 0.04))
  match @dist.FwNet::from_dist(net, [], @dist.Grounding::Solid) {
    Ok(_) => fail("empty Z4 list must be rejected")
    Err(_) => ()
  }
  let all = [z4, z4, z4]
  match @dist.FwNet::from_dist(net, all, @dist.Grounding::Isolated) {
    Ok(_) => fail("isolated neutral must be rejected in this phase")
    Err(_) => ()
  }
  match @dist.FwNet::from_dist(net, all, @dist.Grounding::Solid) {
    Ok(fw) =>
      assert_true(@model.cx_abs(@model.cx_sub(fw.z4_at(0).aa, z)) < 1.0e-15)
    Err(m) => fail("unexpected: " + m)
  }
}
