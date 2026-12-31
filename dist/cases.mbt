// dist/cases.mbt — 内置算例：小型三相不平衡辐射网。
//
// 全部为标幺值：基准容量 100 kVA、基准相电压 230 V（即 S_base = 1.0 时
// 1.0 p.u. 电压对应 230 V 相电压）。负荷按"取用为正"填写，缺相填 0。

///|
/// 四节点不平衡算例：1 为根，2/3/4 挂不同相位的单相与两相负荷。
///
/// 拓扑：1 → 2 → {3, 4}，三条支路阻抗相同（0.01 + j0.02 p.u.），
/// 但负荷严重不平衡，用来暴露"三相平衡假设"会算错的场景。
pub fn case_four_node() -> DistNet {
  let z = @model.cx(0.01, 0.02)
  let z12 = z3_diag(z, z, z)
  let z23 = z3_diag(z, z, z)
  let z24 = z3_diag(z, z, z)
  let nodes = [
    DistNode::make(1, Phasor::zero()),
    DistNode::make(
      2,
      phasor(
        @model.cx(0.10, 0.03),
        @model.cx(0.05, 0.02),
        @model.cx(0.03, 0.01),
      ),
    ),
    DistNode::make(
      3,
      phasor(@model.cx(0.06, 0.02), @model.cx(0.0, 0.0), @model.cx(0.02, 0.005)),
    ),
    DistNode::make(
      4,
      phasor(@model.cx(0.0, 0.0), @model.cx(0.0, 0.0), @model.cx(0.04, 0.015)),
    ),
  ]
  let edges = [
    DistEdge::make(1, 2, z12),
    DistEdge::make(2, 3, z23),
    DistEdge::make(2, 4, z24),
  ]
  DistNet::make(nodes, edges, 1, Phasor::balanced(1.0, 0.0))
}

///|
/// 平衡算例：同样拓扑与阻抗，但三相负荷完全相同、根电压平衡。
/// 三相电压应退化为同一个数（用于对称性回归）。
pub fn case_balanced() -> DistNet {
  let z = @model.cx(0.01, 0.02)
  let s = @model.cx(0.10, 0.03)
  let nodes = [
    DistNode::make(1, Phasor::zero()),
    DistNode::make(2, Phasor::uniform(s)),
    DistNode::make(3, Phasor::uniform(s)),
    DistNode::make(4, Phasor::uniform(s)),
  ]
  let edges = [
    DistEdge::make(1, 2, z3_diag(z, z, z)),
    DistEdge::make(2, 3, z3_diag(z, z, z)),
    DistEdge::make(2, 4, z3_diag(z, z, z)),
  ]
  DistNet::make(nodes, edges, 1, Phasor::balanced(1.0, 0.0))
}

///|
/// IEEE PES / EPRI 4-bus Y-Y balanced transformer feeder, reduced to the
/// series elements supported by this kernel. The two line matrices come from
/// OpenDSS's 4-wire geometry after neutral reduction and are converted to a
/// 6 MVA per-unit base. The transformer is 6% X, 1% total winding R with a
/// zero-degree Y-Y group. OpenDSS shunt capacitance, source
/// impedance and magnetising branch are intentionally omitted; the comparison
/// Harness records the resulting bounded difference.
pub fn case_ieee4_yy_bal() -> DistNet {
  make_ieee4_yy(1.0)
}

///|
/// IEEE 4-bus Y-Y feeder with the low-voltage winding fixed at OpenDSS tap 1.05.
/// This companion case isolates the non-unit transformer ratio path for the
/// OpenDSS comparison Harness; all lines and loads match `case_ieee4_yy_bal`.
/// OpenDSS's winding tap and this library's voltage gain both raise the
/// secondary no-load voltage, hence k = 1.05. Because `TxSpec.z` is referred
/// to the downstream side, OpenDSS's percent impedance is converted to that
/// changed voltage base with z_secondary = z_nameplate * k².
pub fn case_ieee4_yy_tap_105() -> DistNet {
  make_ieee4_yy(1.05)
}

///|
fn make_ieee4_yy(ratio : Double) -> DistNet {
  let z1 = z3_symmetric(
    @model.cx(0.00660251, 0.01579150),
    @model.cx(0.00673408, 0.01534944),
    @model.cx(0.00665937, 0.01559944),
    @model.cx(0.00226675, 0.00736483),
    @model.cx(0.00223099, 0.00566013),
    @model.cx(0.00229653, 0.00622323),
  )
  let z2 = z3_symmetric(
    @model.cx(0.07415931, 0.17736977),
    @model.cx(0.07563699, 0.17240462),
    @model.cx(0.07479788, 0.17521252),
    @model.cx(0.02546004, 0.08272165),
    @model.cx(0.02505845, 0.06357443),
    @model.cx(0.02579463, 0.06989922),
  )
  // OpenDSS specifies transformer leakage in percent on the active winding
  // base. TxSpec stores it on the downstream nominal base, so a non-unit tap
  // requires the standard impedance-base conversion Zpu,new = Zpu,old * k².
  let tx = TxSpec::new(
    ratio,
    z3_diag(
      @model.cx(0.01 * ratio * ratio, 0.06 * ratio * ratio),
      @model.cx(0.01 * ratio * ratio, 0.06 * ratio * ratio),
      @model.cx(0.01 * ratio * ratio, 0.06 * ratio * ratio),
    ),
  ).unwrap()
  // Per-phase base is 2 MVA (6 MVA three-phase), hence each 1.8 MW phase is
  // 0.9 pu rather than one third of that value.
  let load = Phasor::uniform(@model.cx(0.9, 0.4358898943540673))
  DistNet::make(
    [
      DistNode::make(1, Phasor::zero()),
      DistNode::make(2, Phasor::zero()),
      DistNode::make(3, Phasor::zero()),
      DistNode::make(4, load),
    ],
    [
      DistEdge::make(1, 2, z1),
      DistEdge::make_tx(2, 3, tx),
      DistEdge::make(3, 4, z2),
    ],
    1,
    Phasor::balanced(1.0, 0.0),
  )
}

///|
/// IEEE 13-node feeder series-model profile used for an OpenDSS cross-check.
///
/// This is deliberately not advertised as the complete IEEE feeder: the source
/// is placed at RG60 (regulators bypassed), bus 634 and its 4.16/0.48 kV
/// transformer are outside the profile, and the original delta loads at
/// 671/646/692 are represented by equal-total-power grounded-wye loads. The two
/// shunt capacitors (cap1 600 kvar @675, cap2 100 kvar @611.3) are included as
/// per-phase susceptance on a 5 MVA base. The remaining 13-node radial graph
/// preserves the official line matrices, lengths, phase availability and wye
/// loads on a 5 MVA base. `cases/ieee13/README.md` records the exact mapping
/// and source revision.
pub fn case_ieee13_series_profile() -> DistNet {
  make_ieee13_series(false)
}

///|
/// IEEE 13 剖面的三角（delta）接法负荷变体：拓扑、线路、电容与
/// `case_ieee13_series_profile()` 完全一致，仅把官方三角负荷 671（三相）、
/// 646（b-c 两相支路）、692（c-a 两相支路）从星形等效改为 `s_delta` 支路
/// 功率接入，星形 `s` 在这三个母线置零，避免重复计列。支路功率按 5 MVA
/// 三相基准、每相 1666.7 kVA 换算：671 每支路 (1155+j660)/3 kVA，
/// 646 支路 b-c 230+j132 kVA，692 支路 c-a 170+j151 kVA。调压器控制器与
/// 633→634 跨基准变压器仍旁路，模型边界与星形基准剖面相同。
pub fn case_ieee13_delta_profile() -> DistNet {
  make_ieee13_series(true)
}

///|
/// IEEE 13「官方 ZIP」剖面：在三角变体拓扑上，把官方台账
/// `cases/ieee13/IEEE13-official.dss` 中明确标为 model=2 / model=5 的四个
/// 负荷按节点级 `LoadZip` 静特性接入，其余负荷保持恒功率（model=1）。
/// - 646（delta b-c，230/132 kVA）：官方 model=2 → (a0,a1,a2)=(0,0,1)，
///   电压基准为线电压 4.16 kV，MoonBit p.u. 相电压基准 4.16/√3 kV → v0=√3；
/// - 692（delta c-a，170/151 kVA）：官方 model=5 → (0,1,0)，v0=√3；
/// - 611（wye c 相，170/80 kVA）：官方 model=5 → (0,1,0)，v0=2.4/(4.16/√3)；
/// - 652（wye a 相，128/86 kVA）：官方 model=2 → (0,0,1)，v0=2.4/(4.16/√3)。
///
/// 拓扑、线路与电容与 `case_ieee13_delta_profile()` 完全一致；既有三角剖面
/// 与星形剖面本身不改（两侧仍按恒功率展平）。
pub fn case_ieee13_zip_profile() -> DistNet {
  let (nodes, edges) = ieee13_downstream(true)
  // 线电压 / 相电压基准之比：4.16 / (4.16/√3)。
  let delta_v0 = 1.7320508075688772
  // 单相星形额定相电压 2.4 kV /（4.16/√3 kV）。
  let wye_v0 = 0.9992600812897368
  let zip_nodes : Array[DistNode] = []
  for node in nodes {
    let updated = match node.id() {
      8 => node.with_load_zip(LoadZip::new(0.0, 0.0, 1.0, delta_v0).unwrap()) // 646 model=2
      9 => node.with_load_zip(LoadZip::new(0.0, 1.0, 0.0, delta_v0).unwrap()) // 692 model=5
      12 => node.with_load_zip(LoadZip::new(0.0, 1.0, 0.0, wye_v0).unwrap()) // 611 model=5
      13 => node.with_load_zip(LoadZip::new(0.0, 0.0, 1.0, wye_v0).unwrap()) // 652 model=2
      _ => node
    }
    zip_nodes.push(updated)
  }
  DistNet::make(zip_nodes, edges, 1, Phasor::balanced(1.0, 0.0))
}

///|

///|
/// IEEE 13 馈线的下游网络（不含源侧调压器）：13 个母线、13 条支路。
///
/// 抽出这一层是为了同时服务两种包装：无调压器旁路剖面（源放在 RG60）与
/// 固定档位调压器剖面（源放在 650，经一条三相等变比调节器支路到 RG60）。
fn ieee13_downstream(use_delta : Bool) -> (Array[DistNode], Array[DistEdge]) {
  let z601_2000 = z3_symmetric(
    @model.cx(0.0379212509, 0.1113998306),
    @model.cx(0.0369362834, 0.1146721117),
    @model.cx(0.0373631026, 0.1132493808),
    @model.cx(0.0170727710, 0.0549064692),
    @model.cx(0.0172916527, 0.0463591397),
    @model.cx(0.0167991689, 0.0421237792),
  )
  let z601_667 = z3_symmetric(
    @model.cx(0.0126467372, 0.0371518435),
    @model.cx(0.0123182505, 0.0382431493),
    @model.cx(0.0124605947, 0.0377686685),
    @model.cx(0.0056937691, 0.0183113075),
    @model.cx(0.0057667662, 0.0154607731),
    @model.cx(0.0056025228, 0.0140482804),
  )
  let z601_1333 = z3_symmetric(
    @model.cx(0.0252745137, 0.0742479871),
    @model.cx(0.0246180329, 0.0764289625),
    @model.cx(0.0249025079, 0.0754807123),
    @model.cx(0.0113790019, 0.0365951617),
    @model.cx(0.0115248865, 0.0308983666),
    @model.cx(0.0111966461, 0.0280754988),
  )
  let z601_1000 = z3_symmetric(
    @model.cx(0.0189606255, 0.0556999153),
    @model.cx(0.0184681417, 0.0573360559),
    @model.cx(0.0186815513, 0.0566246904),
    @model.cx(0.0085363855, 0.0274532346),
    @model.cx(0.0086458263, 0.0231795698),
    @model.cx(0.0083995844, 0.0210618896),
  )
  let z602_500 = z3_symmetric(
    @model.cx(0.0205912940, 0.0323233520),
    @model.cx(0.0204517569, 0.0327857395),
    @model.cx(0.0203450521, 0.0331386862),
    @model.cx(0.0043229132, 0.0115897849),
    @model.cx(0.0042681927, 0.0137266173),
    @model.cx(0.0041997922, 0.0105309448),
  )
  // mtx603 is ordered c,b in the official file; embed it in the global abc matrix.
  let z603_500 = z3_symmetric(
    @model.cx(0.0, 0.0),
    @model.cx(0.0363726630, 0.0368569388),
    @model.cx(0.0362194459, 0.0371250688),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0056526194, 0.0125610724),
  )
  let z603_300 = z3_symmetric(
    @model.cx(0.0, 0.0),
    @model.cx(0.0218235978, 0.0221141633),
    @model.cx(0.0217316675, 0.0222750413),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0033915716, 0.0075366434),
  )
  // mtx604 is ordered a,c.
  let z604_300 = z3_symmetric(
    @model.cx(0.0217316675, 0.0222750413),
    @model.cx(0.0, 0.0),
    @model.cx(0.0218235978, 0.0221141633),
    @model.cx(0.0, 0.0),
    @model.cx(0.0033915716, 0.0075366434),
    @model.cx(0.0, 0.0),
  )
  let z606_500 = z3_symmetric(
    @model.cx(0.0216616527, 0.0119934027),
    @model.cx(0.0213860807, 0.0108537132),
    @model.cx(0.0216616527, 0.0119934027),
    @model.cx(0.0087135702, 0.0007574346),
    @model.cx(0.0077552515, -0.0005039860),
    @model.cx(0.0087135702, 0.0007574346),
  )
  let z605_300 = z3_diag(
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0218203146, 0.0221207297),
  )
  let z607_800 = z3_diag(
    @model.cx(0.0587697309, 0.0224309945),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
  )
  let tiny = z3_diag(
    @model.cx(0.0000288925, 0.0),
    @model.cx(0.0000288925, 0.0),
    @model.cx(0.0000288925, 0.0),
  )
  let open_a = Switch::closed().open_phase(0)
  let open_b = Switch::closed().open_phase(1)
  let only_a = Switch::closed().open_phase(1).open_phase(2)
  let only_c = Switch::closed().open_phase(0).open_phase(1)
  let nodes = [
    DistNode::make(1, Phasor::zero()), // RG60
    DistNode::make(2, Phasor::zero()), // 632
    DistNode::make(
      3,
      phasor(
        @model.cx(0.0102, 0.0060),
        @model.cx(0.0396, 0.0228),
        @model.cx(0.0702, 0.0408),
      ),
    ), // 670
    // 671：官方三相三角负荷 1155 kW / 660 kvar @4.16 kV。星形等效按等总
    // 功率均分到三相；三角变体把总功率均分到三条支路（每支路
    // 385+j220 kVA → 0.2310+j0.1320 p.u.），星形 s 置零。
    if use_delta {
      DistNode::make_with_delta(
        4,
        Phasor::zero(),
        Phasor::uniform(@model.cx(0.2310, 0.1320)),
      )
    } else {
      DistNode::make(4, Phasor::uniform(@model.cx(0.2310, 0.1320)))
    }, // 671
    DistNode::make(5, Phasor::zero()), // 680
    DistNode::make(6, Phasor::zero()), // 633
    DistNode::make(
      7,
      phasor(
        @model.cx(0.0, 0.0),
        @model.cx(0.1020, 0.0750),
        @model.cx(0.0, 0.0),
      ),
    ), // 645
    // 646：官方 b-c 两相三角支路 230 kW / 132 kvar @4.16 kV；星形基准剖面
    // 不挂该负荷。三角变体 S_bc = 230+j132 kVA → 0.1380+j0.0792 p.u.。
    if use_delta {
      DistNode::make_with_delta(
        8,
        Phasor::zero(),
        phasor(
          @model.cx(0.0, 0.0),
          @model.cx(0.1380, 0.0792),
          @model.cx(0.0, 0.0),
        ),
      )
    } else {
      DistNode::make(8, Phasor::zero())
    }, // 646
    // 692：官方 c-a 两相三角支路 170 kW / 151 kvar @4.16 kV。星形等效按
    // 等总功率均分到三相；三角变体 S_ca = 170+j151 kVA → 0.1020+j0.0906 p.u.。
    if use_delta {
      DistNode::make_with_delta(
        9,
        Phasor::zero(),
        phasor(
          @model.cx(0.0, 0.0),
          @model.cx(0.0, 0.0),
          @model.cx(0.1020, 0.0906),
        ),
      )
    } else {
      DistNode::make(9, Phasor::uniform(@model.cx(0.0340, 0.0302)))
    }, // 692
    DistNode::make_with_shunt(
      10,
      phasor(
        @model.cx(0.2910, 0.1140),
        @model.cx(0.0408, 0.0360),
        @model.cx(0.1740, 0.1272),
      ),
      // cap1：675 三相电容 600 kvar @4.16 kV，每相 200 kvar。5 MVA 三相基准、
      // 每相基准 1666.7 kVA，额定电压等于基准电压 → B_pu = 200 / 1666.7 = 0.120。
      Phasor::uniform(@model.cx(0.0, 0.120)),
    ), // 675
    DistNode::make(11, Phasor::zero()), // 684
    DistNode::make_with_shunt(
      12,
      phasor(
        @model.cx(0.0, 0.0),
        @model.cx(0.0, 0.0),
        @model.cx(0.1020, 0.0480),
      ),
      // cap2：611.3 单相 c 相电容 100 kvar @2.4 kV；B_pu = 100 / 1666.7 = 0.060。
      phasor(@model.cx(0.0, 0.0), @model.cx(0.0, 0.0), @model.cx(0.0, 0.060)),
    ), // 611
    DistNode::make(
      13,
      phasor(
        @model.cx(0.0768, 0.0516),
        @model.cx(0.0, 0.0),
        @model.cx(0.0, 0.0),
      ),
    ), // 652
  ]
  let edges = [
    DistEdge::make(1, 2, z601_2000),
    DistEdge::make(2, 3, z601_667),
    DistEdge::make(3, 4, z601_1333),
    DistEdge::make(4, 5, z601_1000),
    DistEdge::make(2, 6, z602_500),
    DistEdge::make(2, 7, z603_500).with_switch(open_a),
    DistEdge::make(7, 8, z603_300).with_switch(open_a),
    DistEdge::make(4, 9, tiny),
    DistEdge::make(9, 10, z606_500),
    DistEdge::make(4, 11, z604_300).with_switch(open_b),
    DistEdge::make(11, 12, z605_300).with_switch(only_c),
    DistEdge::make(11, 13, z607_800).with_switch(only_a),
  ]
  (nodes, edges)
}

///|
/// 无调压器旁路的星形基线剖面（历史口径，结果与既有 OpenDSS 对照一致）。
fn make_ieee13_series(use_delta : Bool) -> DistNet {
  let (nodes, edges) = ieee13_downstream(use_delta)
  DistNet::make(nodes, edges, 1, Phasor::balanced(1.0, 0.0))
}

///|
/// 调压器固定档位的漏阻抗（p.u.，归算到副边）。
///
/// 官方 reg1/2/3 为 2.4 kV、1666 kVA 单相调节器，%LoadLoss=0.01、XHL=0.01
/// （OpenDSS 阻抗按百分比录入，pu = 百分比/100）。本网每相基准 1666.7 kVA、
/// 电压基准 2.4 kV LN，与铭牌基准一致，铭牌 p.u. 直接沿用，不再二次归算。
fn regulator_leakage() -> Z3 {
  let z = @model.cx(0.01 / 100.0, 0.01 / 100.0)
  z3_diag(z, z, z)
}

///|
/// 固定档位调压器剖面：源母线 650 经一条三相等变比调节器支路到 RG60（节点 1），
/// 下游拓扑、线路、电容、负荷与 `make_ieee13_series` 完全一致。
///
/// 台账位置：官方 reg1=650.1→rg60.1（a 相）、reg2=650.2→rg60.2（b 相）、
/// reg3=650.3→rg60.3（c 相），三台同档位。前推回代要求网络是一棵树（每个
/// 非根母线只有一条父边），固定档位下三台单相调节器电气上等价为一条三相同
/// 变比支路，故在此合并建模；分相独立档位与 LDC 控制律仍是后续缺口。
/// `reg_tap` 即求解器口径的固定变比 k（副/原电压增益），不作为闭环控制量。
fn make_ieee13_regulated(use_delta : Bool, reg_tap : Double) -> DistNet {
  let (down_nodes, downstream) = ieee13_downstream(use_delta)
  let reg_tx = match TxSpec::new(reg_tap, regulator_leakage()) {
    Ok(t) => t
    Err(_) => TxSpec::disabled()
  }
  let nodes : Array[DistNode] = [DistNode::make(14, Phasor::zero())] // 650
  for n in down_nodes {
    nodes.push(n)
  }
  let edges : Array[DistEdge] = [DistEdge::make_tx(14, 1, reg_tx)]
  for e in downstream {
    edges.push(e)
  }
  DistNet::make(nodes, edges, 14, Phasor::balanced(1.0, 0.0))
}

///|
/// 星形负荷 + 固定档位调压器剖面。`reg_tap` 为固定变比 k（1.0 即额定档）。
pub fn case_ieee13_reg_profile(reg_tap : Double) -> DistNet {
  make_ieee13_regulated(false, reg_tap)
}

///|
/// 三角负荷 + 固定档位调压器剖面。拓扑、线路、电容与 `case_ieee13_reg_profile()`
/// 一致，仅 671/646/692 按官方 `conn=delta` 经 `s_delta` 接入。
pub fn case_ieee13_delta_reg_profile(reg_tap : Double) -> DistNet {
  make_ieee13_regulated(true, reg_tap)
}

///|
/// IEEE 13 剖面的 xfm1 跨基准变体：在星形基线剖面上接入 633→634 的
/// 4.16/0.48 kV、500 kVA 三相星-星变压器与 634 的三相星形负荷。
///
/// 两个电压区各自声明基准：原边 4.16 kV / 5000 kVA，副边 0.48 kV / 5000 kVA
/// （容量基准全网一致，电压基准按额定比下降）。k 与漏阻抗由
/// `TxSpec::from_nameplate` 从铭牌推导，不再手算：
/// - k = (4.16/0.48)·(0.48/4.16)/1 = 1；
/// - 铭牌 %Rs=[0.55,0.55] → 总 %R=1.1，XHL=2.0 → z_nom = 0.011+j0.020
///   （500 kVA 自身基准），归算到 5000 kVA 网络基准乘 10 → 0.11+j0.20 p.u.。
///
/// 634 负荷按官方 160/110、120/90、120/90 kW/kvar @0.277 kV LN 换算：恒功率
/// 负荷的 S_pu 只与容量基准有关，每相 1666.7 kVA → a 相 0.096+j0.066、
/// b/c 相 0.072+j0.054。低压侧电流由 I=conj(S/V) 自动落在副边电流基准上。
///
/// 调压器控制器（LDC）与线路对地电容仍旁路，模型边界与星形基线剖面相同。
pub fn case_ieee13_xfm1_profile() -> DistNet {
  make_ieee13_xfm1(false)
}

///|
/// xfm1 跨基准 + 三角负荷变体：671/646/692 按官方 `conn=delta` 经 `s_delta`
/// 接入，其余与 `case_ieee13_xfm1_profile()` 一致。
pub fn case_ieee13_xfm1_delta_profile() -> DistNet {
  make_ieee13_xfm1(true)
}

///|
/// 原边电压区基准：4.16 kV 线电压、5000 kVA 三相（每相 1666.7 kVA）。
pub fn ieee13_primary_zone() -> ZoneBase {
  match ZoneBase::new(4.16, 5000.0) {
    Ok(z) => z
    Err(_) => { v_kv: 4.16, s_kva: 5000.0, }
  }
}

///|
/// 副边电压区基准：0.48 kV 线电压（相电压 0.2771 kV）、容量基准与原边一致。
pub fn ieee13_secondary_zone() -> ZoneBase {
  match ZoneBase::new(0.48, 5000.0) {
    Ok(z) => z
    Err(_) => { v_kv: 0.48, s_kva: 5000.0, }
  }
}

///|
/// xfm1 官方铭牌：`kVs=[4.16,0.48] kVAs=[500,500] XHL=2.0 %Rs=[0.55,0.55]
/// taps=[1,1]`，逐绕组 %R 由 `from_windings` 求和。
fn xfm1_nameplate() -> TxNameplate {
  match TxNameplate::from_windings(4.16, 0.48, 500.0, 0.55, 0.55, 2.0, 1.0) {
    Ok(np) => np
    // 常量铭牌不可能非法；与本文件其他构造同样给等价字面量兜底，
    // 不用 panic 让算例构造函数带上不可达分支的运行时风险。
    Err(_) =>
      {
        v1_nom_kv: 4.16,
        v2_nom_kv: 0.48,
        s_tx_kva: 500.0,
        r_pct: 1.1,
        x_pct: 2.0,
        tap: 1.0,
      }
  }
}

///|
/// 在下游网络上追加 634 母线（节点 15）与 633→634 的 xfm1 支路。
fn make_ieee13_xfm1(use_delta : Bool) -> DistNet {
  make_ieee13_xfm1_with(xfm1_nameplate(), use_delta)
}

///|
/// 同拓扑但用给定铭牌构造：用于「逐绕组 %R 不相等」的对照变体。
fn make_ieee13_xfm1_with(np : TxNameplate, use_delta : Bool) -> DistNet {
  let (down_nodes, downstream) = ieee13_downstream(use_delta)
  let tx = match
    TxSpec::from_nameplate(np, ieee13_primary_zone(), ieee13_secondary_zone()) {
    Ok(t) => t
    Err(_) => TxSpec::disabled()
  }
  let nodes : Array[DistNode] = []
  for n in down_nodes {
    nodes.push(n)
  }
  nodes.push(
    DistNode::make(
      15,
      phasor(
        @model.cx(0.0960, 0.0660),
        @model.cx(0.0720, 0.0540),
        @model.cx(0.0720, 0.0540),
      ),
    ),
  ) // 634
  let edges : Array[DistEdge] = []
  for e in downstream {
    edges.push(e)
  }
  edges.push(DistEdge::make_tx(6, 15, tx))
  DistNet::make(nodes, edges, 1, Phasor::balanced(1.0, 0.0))
}

///|
/// 带相间互阻抗的算例：三相自阻抗不同、且存在 ab/ac/bc 互阻抗。
/// 用来确认 3x3 矩阵不是只用了对角。
pub fn case_coupled() -> DistNet {
  let zaa = @model.cx(0.02, 0.04)
  let zbb = @model.cx(0.02, 0.04)
  let zcc = @model.cx(0.02, 0.04)
  let m = @model.cx(0.005, 0.01)
  let z = z3_symmetric(zaa, zbb, zcc, m, m, m)
  let nodes = [
    DistNode::make(1, Phasor::zero()),
    DistNode::make(
      2,
      phasor(@model.cx(0.08, 0.02), @model.cx(0.0, 0.0), @model.cx(0.0, 0.0)),
    ),
  ]
  let edges = [DistEdge::make(1, 2, z)]
  DistNet::make(nodes, edges, 1, Phasor::balanced(1.0, 0.0))
}

///|
/// 带变压器的两节点算例：1 → 2 为一台变比 1.0、漏阻抗 0.02+j0.04 p.u. 的
/// 变压器，节点 2 挂平衡三相负荷。用来和「同拓扑同负荷的普通线路」对照变比
/// 与漏阻抗压降的差别。
pub fn case_with_transformer() -> DistNet {
  let zt = @model.cx(0.02, 0.04)
  let z3 = z3_diag(zt, zt, zt)
  let tx = match TxSpec::new(1.0, z3) {
    Ok(t) => t
    Err(_) => TxSpec::disabled()
  }
  let s = @model.cx(0.10, 0.03)
  let nodes = [
    DistNode::make(1, Phasor::zero()),
    DistNode::make(2, Phasor::uniform(s)),
  ]
  let edges = [DistEdge::make_tx(1, 2, tx)]
  DistNet::make(nodes, edges, 1, Phasor::balanced(1.0, 0.0))
}

///|
/// 带缺相支路的算例：1 → 2 为普通线路，但 b 相断开；节点 2 三相都挂负荷。
/// 断开相支路电流置零、下游该相电压为零，a/c 两相仍正常供负荷。
pub fn case_with_open_phase() -> DistNet {
  let z = @model.cx(0.01, 0.02)
  let z3 = z3_diag(z, z, z)
  let s = phasor(
    @model.cx(0.08, 0.02),
    @model.cx(0.06, 0.02),
    @model.cx(0.08, 0.02),
  )
  let nodes = [DistNode::make(1, Phasor::zero()), DistNode::make(2, s)]
  let closed = Switch::closed().open_phase(1)
  let edges = [DistEdge::make(1, 2, z3).with_switch(closed)]
  DistNet::make(nodes, edges, 1, Phasor::balanced(1.0, 0.0))
}

///|
/// 变压器支路缺相算例：1 → 2 为变比 1.0、漏阻抗 0.02+j0.04 p.u. 的变压器，
/// 支路 b 相断开；节点 2 三相都挂负荷。变压器按串联支路建模，两侧是同一条
/// 支路，这里不区分高压 / 低压侧各自断开。
///
/// 与 `case_with_open_phase` 的区别在于断点落在变压器支路上：这里要同时验证
/// 「断开相在副边也没有电压」「原边折算过去的该相电流为零」「其余两相仍能
/// 经变压器供负荷」。线路上的单相断开覆盖不到这条折算路径。
pub fn case_tx_open_phase() -> DistNet {
  let zt = @model.cx(0.02, 0.04)
  let tx = match TxSpec::new(1.0, z3_diag(zt, zt, zt)) {
    Ok(t) => t
    Err(_) => TxSpec::disabled()
  }
  let s = phasor(
    @model.cx(0.08, 0.02),
    @model.cx(0.06, 0.02),
    @model.cx(0.08, 0.02),
  )
  let nodes = [DistNode::make(1, Phasor::zero()), DistNode::make(2, s)]
  let edges = [
    DistEdge::make_tx(1, 2, tx).with_switch(Switch::closed().open_phase(1)),
  ]
  DistNet::make(nodes, edges, 1, Phasor::balanced(1.0, 0.0))
}

///|
/// 编号乱序的算例：根是 10，中间节点 7，末端 3，节点表顺序也不是拓扑序。
/// 用来验证拓扑与求解按 BFS 走，而不是依赖编号或数组顺序。
pub fn case_scrambled_ids() -> DistNet {
  let z = @model.cx(0.01, 0.02)
  let nodes = [
    DistNode::make(10, Phasor::zero()),
    DistNode::make(3, Phasor::uniform(@model.cx(0.05, 0.01))),
    DistNode::make(7, Phasor::uniform(@model.cx(0.03, 0.01))),
  ]
  let edges = [
    DistEdge::make(10, 7, z3_diag(z, z, z)),
    DistEdge::make(7, 3, z3_diag(z, z, z)),
  ]
  DistNet::make(nodes, edges, 10, Phasor::balanced(1.0, 0.0))
}

///|
/// 变压器 + OLTC + 缺相同网的算例：1 →(线路) 2 →(变压器) 3 →(缺相线路) 4。
///
/// 三件事同时出现在一张网里：支路 1→2 是普通线路，2→3 是带漏阻抗的变压器
/// （变比由 OLTC 调档改写），3→4 的 b 相断开。节点 3 是 OLTC 的受控母线，
/// 节点 3 / 4 挂不平衡负荷。
/// 用途：让「变压器在网中间、档位被调、下游还有缺相支路」这条组合路径也有算例，
/// 而不是三项能力各自只在一张两节点小网里出现过。
pub fn case_tx_oltc_open() -> DistNet {
  let line_z = @model.cx(0.01, 0.02)
  let zt = @model.cx(0.02, 0.04)
  let tx = match TxSpec::new(1.0, z3_diag(zt, zt, zt)) {
    Ok(t) => t
    Err(_) => TxSpec::disabled()
  }
  let nodes = [
    DistNode::make(1, Phasor::zero()),
    DistNode::make(2, Phasor::zero()),
    DistNode::make(
      3,
      phasor(
        @model.cx(0.06, 0.02),
        @model.cx(0.04, 0.015),
        @model.cx(0.05, 0.015),
      ),
    ),
    DistNode::make(
      4,
      phasor(
        @model.cx(0.05, 0.015),
        @model.cx(0.03, 0.01),
        @model.cx(0.04, 0.012),
      ),
    ),
  ]
  let edges = [
    DistEdge::make(1, 2, z3_diag(line_z, line_z, line_z)),
    DistEdge::make_tx(2, 3, tx),
    DistEdge::make(3, 4, z3_diag(line_z, line_z, line_z)).with_switch(
      Switch::closed().open_phase(1),
    ),
  ]
  DistNet::make(nodes, edges, 1, Phasor::balanced(1.0, 0.0))
}

///|
/// 星形基线剖面 + 线路对地电容（官方台账里唯一带 CMatrix 的两条线路码）。
///
/// 参数逐字取自同目录 `IEEE13-official.dss`：
/// - mtx606 `cmatrix=(383.948 | 0 383.948 | 0 0 383.948)`（每相对地，nF/mi），
///   用于 692→675，500 ft；
/// - mtx607 `c1=236 c0=236`（单相 a，nF/mi），用于 684→652，800 ft。
///
/// 601/602/603/604/605 在该台账里没有 CMatrix 字段，按 0 处理——这是台账本身的
/// 取值，不是本实现省略。5 MVA / 4.16 kV 基准（Y_base = 0.288932 S）下全长电纳
/// 分别为 4.7435e-5 与 4.6656e-5 p.u.，按 pi 模型折半挂到两端母线。
///
/// 与 `case_ieee13_series_profile()` 的唯一区别就是这两条线路的半充电导纳：
/// 拓扑、阻抗、负荷与两组并联电容完全一致，因此两侧求差即可隔离对地电容的作用。
pub fn case_ieee13_series_profile_charged() -> DistNet {
  let base = ZoneBase::new(4.16, 5000.0).unwrap()
  let b606 = charging_susceptance_pu(383.948, feet_to_mile(500.0), 60.0, base).unwrap()
  let b607 = charging_susceptance_pu(236.0, feet_to_mile(800.0), 60.0, base).unwrap()
  let net = case_ieee13_series_profile()
  let per : Array[Phasor] = []
  for k in 0..<net.edge_count() {
    let edge = net.edge_at(k)
    if edge.from_id() == 9 && edge.to_id() == 10 {
      // 692 → 675，三相对地电容相同。
      per.push(uniform_susceptance(b606))
    } else if edge.from_id() == 11 && edge.to_id() == 13 {
      // 684 → 652，单相 a 线路，只有 a 相有对地电容。
      per.push(
        phasor(@model.cx(0.0, b607), @model.cx(0.0, 0.0), @model.cx(0.0, 0.0)),
      )
    } else {
      per.push(Phasor::zero())
    }
  }
  with_line_charging(net, per).unwrap()
}

///|
/// xfm1 逐绕组 %R 不等的变体：`%Rs=[0.55, 0.85]`（串联总 %R=1.4，XHL=2.0），
/// 拓扑、两侧电压区基准与负荷与 `case_ieee13_xfm1_profile()` 完全一致。
///
/// 存在的理由：官方台账的 xfm1 两个绕组恰好都是 0.55%，只比对等值铭牌无法区分
/// 「逐绕组求和」与「只取一个绕组」两种实现。本变体让两个绕组不同，配合
/// `cases/ieee13/IEEE13-series-xfm1-asym.dss` 同口径对照，把「求和」这条口径
/// 变成可证伪的断言：z 若仍按 0.55% 或 0.85% 单绕组折算，634 电压会偏。
///
/// 边界（OpenDSS 实测，`docs/VERIFICATION.md` §3.1.3）：2 绕组变压器的结果只
/// 取决于串联总量，`%Rs=[0.55,0.55]`、`[1.1,0.0]`、`[0.0,1.1]` 三种写法在
/// OpenDSS 侧逐位相同；逐绕组 kVA 基准不同（`kVAs=[500,250]`）也不改变结果。
/// 因此本变体验证的是「总量」，不是「拆分位置」。
pub fn case_ieee13_xfm1_asym_profile() -> DistNet {
  let np = match
    TxNameplate::from_windings(4.16, 0.48, 500.0, 0.55, 0.85, 2.0, 1.0) {
    Ok(np) => np
    Err(_) =>
      {
        v1_nom_kv: 4.16,
        v2_nom_kv: 0.48,
        s_tx_kva: 500.0,
        r_pct: 1.4,
        x_pct: 2.0,
        tap: 1.0,
      }
  }
  make_ieee13_xfm1_with(np, false)
}
