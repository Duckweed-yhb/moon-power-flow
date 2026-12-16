// dist/ieee123_imbalance_multi.mbt — IEEE 123 官方多负荷不平衡子集（三线）。
//
// **由 scripts/gen_ieee123_imbalance_multi.py 生成，不要手改。**
// 数据源：docs/evidence/2026-12-16-ieee123-imbalance-multi/opendss.json
// （OpenDSS 在官方 cases/ieee123/IEEE123Master.dss 上只保留该子集元素后 dump）。
// 子集：150, 150r, 149, 1, 7, 8, 13, 18, 135, 35, 40, 42, 44, 47, 49, 50, 51, 152, 52, 53, 54, 57, 60, 62, 63
// 负荷（9 个官方单相 Wye Model=1 spot load，全部 phase 1）：s1a, s7a, s42a, s49a, s51a, s52a, s53a, s60a, s63a
// 口径：官方三线模型的两侧节点子集对照；不是全模型，也不是四线制算例。

///|
pub fn case_ieee123_imbalance_multi() -> DistNet {
  let zero = @model.cx(0.0, 0.0)
  // sw1: 150r -> 149, length=0.001, 3x3 RMatrix/XMatrix x length -> pu
  let z_sw1 = z3_symmetric(
    @model.cx(2.88924e-7, 0.0),
    @model.cx(2.88924e-7, 0.0),
    @model.cx(2.88924e-7, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
  )
  // l115: 149 -> 1, length=0.4, 3x3 RMatrix/XMatrix x length -> pu
  let z_l115 = z3_symmetric(
    @model.cx(0.01001602568, 0.023595445058),
    @model.cx(0.010213019138, 0.022943177584),
    @model.cx(0.010101389492, 0.023313087671),
    @model.cx(0.003414554248, 0.010981293801),
    @model.cx(0.003359833811, 0.008424755802),
    @model.cx(0.003458330483, 0.009271827963),
  )
  // l3: 1 -> 7, length=0.3, 3x3 RMatrix/XMatrix x length -> pu
  let z_l3 = z3_symmetric(
    @model.cx(0.00751201926, 0.017696583794),
    @model.cx(0.007659764354, 0.017207383188),
    @model.cx(0.007576042119, 0.017484815753),
    @model.cx(0.002560915686, 0.008235970351),
    @model.cx(0.002519875358, 0.006318566851),
    @model.cx(0.002593747862, 0.006953870972),
  )
  // l7: 7 -> 8, length=0.2, 3x3 RMatrix/XMatrix x length -> pu
  let z_l7 = z3_symmetric(
    @model.cx(0.00500801284, 0.011797722529),
    @model.cx(0.005106509569, 0.011471588792),
    @model.cx(0.005050694746, 0.011656543836),
    @model.cx(0.001707277124, 0.0054906469),
    @model.cx(0.001679916906, 0.004212377901),
    @model.cx(0.001729165241, 0.004635913982),
  )
  // l10: 8 -> 13, length=0.3, 3x3 RMatrix/XMatrix x length -> pu
  let z_l10 = z3_symmetric(
    @model.cx(0.00751201926, 0.017696583794),
    @model.cx(0.007659764354, 0.017207383188),
    @model.cx(0.007576042119, 0.017484815753),
    @model.cx(0.002560915686, 0.008235970351),
    @model.cx(0.002519875358, 0.006318566851),
    @model.cx(0.002593747862, 0.006953870972),
  )
  // l13: 13 -> 18, length=0.825, 3x3 RMatrix/XMatrix x length -> pu
  let z_l13 = z3_symmetric(
    @model.cx(0.021064351973, 0.047320303767),
    @model.cx(0.020834115828, 0.048083243322),
    @model.cx(0.020658052964, 0.048665605433),
    @model.cx(0.007132806144, 0.019123145174),
    @model.cx(0.007042518137, 0.022648918464),
    @model.cx(0.006929657235, 0.017376058841),
  )
  // sw3: 18 -> 135, length=0.001, 3x3 RMatrix/XMatrix x length -> pu
  let z_sw3 = z3_symmetric(
    @model.cx(2.88924e-7, 0.0),
    @model.cx(2.88924e-7, 0.0),
    @model.cx(2.88924e-7, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
  )
  // l114: 135 -> 35, length=0.375, 3x3 RMatrix/XMatrix x length -> pu
  let z_l114 = z3_symmetric(
    @model.cx(0.009470052649, 0.021856019692),
    @model.cx(0.009574705442, 0.021509228985),
    @model.cx(0.009390024075, 0.022120729742),
    @model.cx(0.003242184827, 0.008692338716),
    @model.cx(0.003149844198, 0.007898208564),
    @model.cx(0.003201144608, 0.010294962938),
  )
  // l36: 35 -> 40, length=0.25, 3x3 RMatrix/XMatrix x length -> pu
  let z_l36 = z3_symmetric(
    @model.cx(0.00626001605, 0.014747153161),
    @model.cx(0.006383136961, 0.01433948599),
    @model.cx(0.006313368433, 0.014570679794),
    @model.cx(0.002134096405, 0.006863308626),
    @model.cx(0.002099896132, 0.005265472376),
    @model.cx(0.002161456552, 0.005794892477),
  )
  // l41: 40 -> 42, length=0.25, 3x3 RMatrix/XMatrix x length -> pu
  let z_l41 = z3_symmetric(
    @model.cx(0.00626001605, 0.014747153161),
    @model.cx(0.006383136961, 0.01433948599),
    @model.cx(0.006313368433, 0.014570679794),
    @model.cx(0.002134096405, 0.006863308626),
    @model.cx(0.002099896132, 0.005265472376),
    @model.cx(0.002161456552, 0.005794892477),
  )
  // l43: 42 -> 44, length=0.2, 3x3 RMatrix/XMatrix x length -> pu
  let z_l43 = z3_symmetric(
    @model.cx(0.00500801284, 0.011797722529),
    @model.cx(0.005106509569, 0.011471588792),
    @model.cx(0.005050694746, 0.011656543836),
    @model.cx(0.001707277124, 0.0054906469),
    @model.cx(0.001679916906, 0.004212377901),
    @model.cx(0.001729165241, 0.004635913982),
  )
  // l45: 44 -> 47, length=0.25, 3x3 RMatrix/XMatrix x length -> pu
  let z_l45 = z3_symmetric(
    @model.cx(0.00626001605, 0.014747153161),
    @model.cx(0.006383136961, 0.01433948599),
    @model.cx(0.006313368433, 0.014570679794),
    @model.cx(0.002134096405, 0.006863308626),
    @model.cx(0.002099896132, 0.005265472376),
    @model.cx(0.002161456552, 0.005794892477),
  )
  // l48: 47 -> 49, length=0.25, 3x3 RMatrix/XMatrix x length -> pu
  let z_l48 = z3_symmetric(
    @model.cx(0.006313368433, 0.014570679794),
    @model.cx(0.006383136961, 0.01433948599),
    @model.cx(0.00626001605, 0.014747153161),
    @model.cx(0.002161456552, 0.005794892477),
    @model.cx(0.002099896132, 0.005265472376),
    @model.cx(0.002134096405, 0.006863308626),
  )
  // l49: 49 -> 50, length=0.25, 3x3 RMatrix/XMatrix x length -> pu
  let z_l49 = z3_symmetric(
    @model.cx(0.006313368433, 0.014570679794),
    @model.cx(0.006383136961, 0.01433948599),
    @model.cx(0.00626001605, 0.014747153161),
    @model.cx(0.002161456552, 0.005794892477),
    @model.cx(0.002099896132, 0.005265472376),
    @model.cx(0.002134096405, 0.006863308626),
  )
  // l50: 50 -> 51, length=0.25, 3x3 RMatrix/XMatrix x length -> pu
  let z_l50 = z3_symmetric(
    @model.cx(0.006313368433, 0.014570679794),
    @model.cx(0.006383136961, 0.01433948599),
    @model.cx(0.00626001605, 0.014747153161),
    @model.cx(0.002161456552, 0.005794892477),
    @model.cx(0.002099896132, 0.005265472376),
    @model.cx(0.002134096405, 0.006863308626),
  )
  // sw2: 13 -> 152, length=0.001, 3x3 RMatrix/XMatrix x length -> pu
  let z_sw2 = z3_symmetric(
    @model.cx(2.88924e-7, 0.0),
    @model.cx(2.88924e-7, 0.0),
    @model.cx(2.88924e-7, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
    @model.cx(0.0, 0.0),
  )
  // l116: 152 -> 52, length=0.4, 3x3 RMatrix/XMatrix x length -> pu
  let z_l116 = z3_symmetric(
    @model.cx(0.01001602568, 0.023595445058),
    @model.cx(0.010213019138, 0.022943177584),
    @model.cx(0.010101389492, 0.023313087671),
    @model.cx(0.003414554248, 0.010981293801),
    @model.cx(0.003359833811, 0.008424755802),
    @model.cx(0.003458330483, 0.009271827963),
  )
  // l52: 52 -> 53, length=0.2, 3x3 RMatrix/XMatrix x length -> pu
  let z_l52 = z3_symmetric(
    @model.cx(0.00500801284, 0.011797722529),
    @model.cx(0.005106509569, 0.011471588792),
    @model.cx(0.005050694746, 0.011656543836),
    @model.cx(0.001707277124, 0.0054906469),
    @model.cx(0.001679916906, 0.004212377901),
    @model.cx(0.001729165241, 0.004635913982),
  )
  // l53: 53 -> 54, length=0.125, 3x3 RMatrix/XMatrix x length -> pu
  let z_l53 = z3_symmetric(
    @model.cx(0.003130008025, 0.007373576581),
    @model.cx(0.003191568481, 0.007169742995),
    @model.cx(0.003156684216, 0.007285339897),
    @model.cx(0.001067048203, 0.003431654313),
    @model.cx(0.001049948066, 0.002632736188),
    @model.cx(0.001080728276, 0.002897446239),
  )
  // l55: 54 -> 57, length=0.35, 3x3 RMatrix/XMatrix x length -> pu
  let z_l55 = z3_symmetric(
    @model.cx(0.008838715806, 0.020398951712),
    @model.cx(0.00876402247, 0.020646014426),
    @model.cx(0.008936391746, 0.020075280386),
    @model.cx(0.002939854585, 0.007371661326),
    @model.cx(0.003026039172, 0.008112849468),
    @model.cx(0.002987734967, 0.009608632076),
  )
  // l58: 57 -> 60, length=0.75, 3x3 RMatrix/XMatrix x length -> pu
  let z_l58 = z3_symmetric(
    @model.cx(0.018940105298, 0.043712039383),
    @model.cx(0.018780048149, 0.044241459484),
    @model.cx(0.019149410884, 0.04301845797),
    @model.cx(0.006299688396, 0.015796417128),
    @model.cx(0.006484369655, 0.017384677431),
    @model.cx(0.006402289216, 0.020589925877),
  )
  // l61: 60 -> 62, length=0.25, 3x3 RMatrix/XMatrix x length -> pu
  let z_l61 = z3_symmetric(
    @model.cx(0.02080607159, 0.010288806947),
    @model.cx(0.020970232901, 0.009797691138),
    @model.cx(0.02080607159, 0.010288806947),
    @model.cx(0.007110918575, 0.003796229111),
    @model.cx(0.006736083695, 0.002950798658),
    @model.cx(0.007110918575, 0.003796229111),
  )
  // l62: 62 -> 63, length=0.175, 3x3 RMatrix/XMatrix x length -> pu
  let z_l62 = z3_symmetric(
    @model.cx(0.014564250113, 0.007202164863),
    @model.cx(0.014679163031, 0.006858383796),
    @model.cx(0.014564250113, 0.007202164863),
    @model.cx(0.004977643003, 0.002657360378),
    @model.cx(0.004715258587, 0.00206555906),
    @model.cx(0.004977643003, 0.002657360378),
  )
  // reg1a: 3-phase wye-wye 5000 kVA 4.16/4.16 kV, XHL 0.001%, %LoadLoss 0.00001%
  let zone = match ZoneBase::new(4.16, 5000.0) {
    Ok(z) => z
    Err(_) => { v_kv: 4.16, s_kva: 5000.0, }
  }
  let np = match
    TxNameplate::from_windings(4.16, 4.16, 5000.0, 1.0e-5, 0.0, 0.001, 1.0) {
    Ok(x) => x
    Err(_) =>
      {
        v1_nom_kv: 4.16,
        v2_nom_kv: 4.16,
        s_tx_kva: 5000.0,
        r_pct: 1.0e-5,
        x_pct: 0.001,
        tap: 1.0,
      }
  }
  let tx = match TxSpec::from_nameplate(np, zone, zone) {
    Ok(t) => t
    Err(_) => TxSpec::disabled()
  }
  let nodes = [
    DistNode::make(0, Phasor::zero()), // 150
    DistNode::make(1, Phasor::zero()), // 150r
    DistNode::make(2, Phasor::zero()), // 149
    DistNode::make(3, phasor(@model.cx(0.024, 0.012), zero, zero)), // 1, load s1a
    DistNode::make(4, phasor(@model.cx(0.012, 0.006), zero, zero)), // 7, load s7a
    DistNode::make(5, Phasor::zero()), // 8
    DistNode::make(6, Phasor::zero()), // 13
    DistNode::make(7, Phasor::zero()), // 18
    DistNode::make(8, Phasor::zero()), // 135
    DistNode::make(9, Phasor::zero()), // 35
    DistNode::make(10, Phasor::zero()), // 40
    DistNode::make(11, phasor(@model.cx(0.012, 0.006), zero, zero)), // 42, load s42a
    DistNode::make(12, Phasor::zero()), // 44
    DistNode::make(13, Phasor::zero()), // 47
    DistNode::make(14, phasor(@model.cx(0.021, 0.015), zero, zero)), // 49, load s49a
    DistNode::make(15, Phasor::zero()), // 50
    DistNode::make(16, phasor(@model.cx(0.012, 0.006), zero, zero)), // 51, load s51a
    DistNode::make(17, Phasor::zero()), // 152
    DistNode::make(18, phasor(@model.cx(0.024, 0.012), zero, zero)), // 52, load s52a
    DistNode::make(19, phasor(@model.cx(0.024, 0.012), zero, zero)), // 53, load s53a
    DistNode::make(20, Phasor::zero()), // 54
    DistNode::make(21, Phasor::zero()), // 57
    DistNode::make(22, phasor(@model.cx(0.012, 0.006), zero, zero)), // 60, load s60a
    DistNode::make(23, Phasor::zero()), // 62
    DistNode::make(24, phasor(@model.cx(0.024, 0.012), zero, zero)), // 63, load s63a
  ]
  let edges = [
    DistEdge::make_tx(0, 1, tx), // reg1a: 150 -> 150r
    DistEdge::make(1, 2, z_sw1), // sw1: 150r -> 149
    DistEdge::make(2, 3, z_l115), // l115: 149 -> 1
    DistEdge::make(3, 4, z_l3), // l3: 1 -> 7
    DistEdge::make(4, 5, z_l7), // l7: 7 -> 8
    DistEdge::make(5, 6, z_l10), // l10: 8 -> 13
    DistEdge::make(6, 7, z_l13), // l13: 13 -> 18
    DistEdge::make(7, 8, z_sw3), // sw3: 18 -> 135
    DistEdge::make(8, 9, z_l114), // l114: 135 -> 35
    DistEdge::make(9, 10, z_l36), // l36: 35 -> 40
    DistEdge::make(10, 11, z_l41), // l41: 40 -> 42
    DistEdge::make(11, 12, z_l43), // l43: 42 -> 44
    DistEdge::make(12, 13, z_l45), // l45: 44 -> 47
    DistEdge::make(13, 14, z_l48), // l48: 47 -> 49
    DistEdge::make(14, 15, z_l49), // l49: 49 -> 50
    DistEdge::make(15, 16, z_l50), // l50: 50 -> 51
    DistEdge::make(6, 17, z_sw2), // sw2: 13 -> 152
    DistEdge::make(17, 18, z_l116), // l116: 152 -> 52
    DistEdge::make(18, 19, z_l52), // l52: 52 -> 53
    DistEdge::make(19, 20, z_l53), // l53: 53 -> 54
    DistEdge::make(20, 21, z_l55), // l55: 54 -> 57
    DistEdge::make(21, 22, z_l58), // l58: 57 -> 60
    DistEdge::make(22, 23, z_l61), // l61: 60 -> 62
    DistEdge::make(23, 24, z_l62), // l62: 62 -> 63
  ]
  DistNet::make(nodes, edges, 0, Phasor::balanced(1.0, 0.0))
}
