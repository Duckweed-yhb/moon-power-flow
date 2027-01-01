// dist/timed_load_profile.mbt — M2 定时控制仿真的显式时变负荷剖面。
//
// 口径：
// - 时间单位为秒（与 `run_regcontrol_timed` 的 `dt_sec` / `horizon_sec` 一致），
//   采样拍时间为 `tick · dt_sec`；
// - 点表按时间严格递增，每点给出无量纲负荷倍率（0 表示该时刻负荷为零）；
// - `PiecewiseConstant`：取时间不大于当前时刻的最后一个点的倍率（段起点生效，
//   左闭右开；首点之前取首点，末点之后保持末点）；
// - `Linear`：相邻两点之间线性插值（斜坡），点外同样首尾钳制；
// - 倍率必须为非负有限数，点时间必须为非负有限数且严格递增，空表拒绝；
// - 倍率作用于所有母线的星形负荷 `s` 与三角支路负荷 `s_delta`（含其上的
//   `LoadZip` 电压静特性，`load_zip` 系数不变），不作用于并联导纳 / 电容、
//   线路、变压器、开关、源阻抗与根电压。OpenDSS 侧对应 LoadShape 只缩放负荷
//   kW/kvar，不缩放 capacitor/shunt。
//
// 未传剖面的旧入口 `run_regcontrol_timed` 保持恒定负荷快照（倍率 1.0）与
// 旧语义不变；本类型只被新入口 `run_regcontrol_timed_with_profile` 使用。

///|
/// 负荷倍率在点间的取值方式。
pub(all) enum TimedLoadInterp {
  PiecewiseConstant
  Linear
}

///|
pub fn TimedLoadInterp::describe(self : TimedLoadInterp) -> String {
  match self {
    PiecewiseConstant => "piecewise constant"
    Linear => "linear"
  }
}

///|
/// 时变负荷剖面的一个点：`time_sec` 秒处负荷倍率为 `multiplier`。
pub struct TimedLoadPoint {
  time_sec : Double
  multiplier : Double
}

///|
fn timed_profile_finite(x : Double) -> Bool {
  x == x && x.abs() <= 1.0e308
}

///|
/// 构造剖面的一个点并校验：时间非负有限、倍率非负有限。
pub fn TimedLoadPoint::new(
  time_sec : Double,
  multiplier : Double,
) -> Result[TimedLoadPoint, String] {
  if !timed_profile_finite(time_sec) || time_sec < 0.0 {
    return Err("load profile: time_sec must be a non-negative finite number")
  }
  if !timed_profile_finite(multiplier) || multiplier < 0.0 {
    return Err("load profile: multiplier must be a non-negative finite number")
  }
  Ok({ time_sec, multiplier, })
}

///|
pub fn TimedLoadPoint::time_sec(self : TimedLoadPoint) -> Double {
  self.time_sec
}

///|
pub fn TimedLoadPoint::multiplier(self : TimedLoadPoint) -> Double {
  self.multiplier
}

///|
/// 显式时变负荷剖面（秒级时间点 + 倍率 + 分段常数 / 线性插值规则）。
pub struct TimedLoadProfile {
  interp : TimedLoadInterp
  points : Array[TimedLoadPoint]
}

///|
/// 构造并校验负荷剖面：至少一个点、点时间严格递增、每个点倍率与时间合法。
pub fn TimedLoadProfile::new(
  interp : TimedLoadInterp,
  points : Array[TimedLoadPoint],
) -> Result[TimedLoadProfile, String] {
  if points.length() == 0 {
    return Err("load profile: at least one point is required")
  }
  if points.length() > 100000 {
    return Err("load profile: at most 100000 points are supported")
  }
  let mut i = 0
  while i < points.length() {
    let p = points[i]
    if !timed_profile_finite(p.time_sec) || p.time_sec < 0.0 {
      return Err(
        "load profile: point " +
        i.to_string() +
        " time_sec must be a non-negative finite number",
      )
    }
    if !timed_profile_finite(p.multiplier) || p.multiplier < 0.0 {
      return Err(
        "load profile: point " +
        i.to_string() +
        " multiplier must be a non-negative finite number",
      )
    }
    if i > 0 && !(p.time_sec > points[i - 1].time_sec) {
      return Err("load profile: point times must be strictly increasing")
    }
    i += 1
  }
  Ok({ interp, points, })
}

///|
pub fn TimedLoadProfile::interpolation(
  self : TimedLoadProfile,
) -> TimedLoadInterp {
  self.interp
}

///|
/// 剖面点表副本（按时间递增）。
pub fn TimedLoadProfile::points(
  self : TimedLoadProfile,
) -> Array[TimedLoadPoint] {
  let out : Array[TimedLoadPoint] = []
  for p in self.points {
    out.push(p)
  }
  out
}

///|
/// 求 `time_sec` 秒处的负荷倍率。首点之前取首点倍率，末点之后保持末点倍率；
/// 分段常数在段起点（点时刻）切到新值，线性在相邻点间插值。
pub fn TimedLoadProfile::multiplier_at(
  self : TimedLoadProfile,
  time_sec : Double,
) -> Double {
  let pts = self.points
  let n = pts.length()
  let first = pts[0]
  let last = pts[n - 1]
  if !(time_sec > first.time_sec) {
    return first.multiplier
  }
  if time_sec >= last.time_sec {
    return last.multiplier
  }
  let mut i = 0
  while i + 1 < n && pts[i + 1].time_sec <= time_sec {
    i += 1
  }
  let p0 = pts[i]
  match self.interp {
    PiecewiseConstant => p0.multiplier
    Linear => {
      let p1 = pts[i + 1]
      let span = p1.time_sec - p0.time_sec
      if span <= 0.0 {
        p0.multiplier
      } else {
        let w = (time_sec - p0.time_sec) / span
        p0.multiplier + (p1.multiplier - p0.multiplier) * w
      }
    }
  }
}

///|
/// 复制馈线并按统一倍率缩放负荷：缩放每条母线的星形负荷 `s` 与三角支路负荷
/// `s_delta`（`LoadZip` 系数不变），保留并联导纳 / 3x3 并联矩阵、线路、变压器、
/// 开关、根电压与源串联阻抗。
fn timed_scale_loads(net : DistNet, factor : Double) -> DistNet {
  let nodes : Array[DistNode] = []
  let mut i = 0
  while i < net.node_count() {
    let node = net.node_at(i)
    nodes.push({
      id: node.id,
      s: node.s.scale(factor),
      y_shunt: node.y_shunt,
      y_shunt_matrix: node.y_shunt_matrix,
      s_delta: node.s_delta.scale(factor),
      load_zip: node.load_zip,
    })
    i += 1
  }
  let edges : Array[DistEdge] = []
  let mut k = 0
  while k < net.edge_count() {
    edges.push(net.edge_at(k))
    k += 1
  }
  DistNet::make(nodes, edges, net.root_id(), net.v_root()).with_source_impedance(
    net.source_z,
  )
}
