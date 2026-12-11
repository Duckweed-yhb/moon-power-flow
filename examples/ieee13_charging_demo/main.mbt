///|
/// 13 节点星形剖面：线路对地电容开启前 / 开启后逐母线逐相电压。
///
/// 输出两个前缀相同的块，便于对照脚本直接求差：
///   `off <bus> <|Va|> <|Vb|> <|Vc|>`
///   `on  <bus> <|Va|> <|Vb|> <|Vc|>`
/// 两侧（MoonBit / OpenDSS）用同一份 CMatrix 参数，脚本比较的是「开启减关闭」
/// 的逐相电压增量，而不是两套绝对值——增量的量级只有 1e-5 p.u.，直接比绝对值
/// 会被 4e-5 p.u. 的基线差异盖住，比增量才有分辨力。
fn main {
  let names = [
    "rg60", "632", "670", "671", "680", "633", "645", "646", "692", "675", "684",
    "611", "652",
  ]
  let pairs = [
    ("off", @dist.case_ieee13_series_profile()),
    ("on", @dist.case_ieee13_series_profile_charged()),
  ]
  for pair in pairs {
    let tag = pair.0
    let net = pair.1
    let topo = @dist.build_topology(net).unwrap()
    let result = @dist.sweep(net, topo, 1.0e-12, 300).unwrap()
    for i, voltage in result.voltages() {
      println(
        tag +
        " " +
        names[i] +
        " " +
        @model.cx_abs(voltage.a()).to_string() +
        " " +
        @model.cx_abs(voltage.b()).to_string() +
        " " +
        @model.cx_abs(voltage.c()).to_string(),
      )
    }
  }
}
