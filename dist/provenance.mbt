// dist/provenance.mbt — 计算口径的来源记录（provenance）。
//
// 起因：p.u. 口径的结果本身不含「用的是哪套基准」。同一张 5 MVA / 4.16 kV 的网，
// 铭牌按逐绕组 %R 读还是按总量读、电压区基准取 4.16/0.48 还是别的数，都会改变
// 结果，而结果 JSON 里看不出来。本模块把「数据来源 + 电压区基准 + 变压器铭牌」
// 绑在结果上一起输出，并且**缺来源时直接报错**，而不是输出一份追不回去的结果。
//
// 口径：`source` 是数据文件或台账的标识（例如官方 DSS 的命令行），`zones` 是每个
// 电压区的线电压 / 三相容量基准，`nameplates` 是每台变压器的铭牌与它的出处。

///|
/// 一个电压区基准的来源记录：`label` 是区名（例如 "4.16 kV 原边"），`base` 是
/// 该区声明的线电压与三相容量基准。
#derive(Debug)
pub struct ZoneProv {
  label : String
  base : ZoneBase
}

///|
/// 一台变压器铭牌及其出处。铭牌字段与 `TxNameplate` 一一对应，另外记住
/// 这份铭牌是从哪份台账的哪一行读来的（`source`）。
#derive(Debug)
pub struct TxProv {
  label : String
  v1_nom_kv : Double
  v2_nom_kv : Double
  s_tx_kva : Double
  r_pct : Double
  x_pct : Double
  tap : Double
  source : String
}

///|
/// 一次计算所用的基准数据来源。
pub struct Provenance {
  source : String
  zones : Array[ZoneProv]
  nameplates : Array[TxProv]
}

///|
/// 构造来源记录。`source` 是必填且非空：没有来源的结果不做可追溯声明。
pub fn Provenance::new(source : String) -> Result[Provenance, String] {
  let s = source.trim().to_owned()
  if s.is_empty() {
    return Err(
      "provenance.source must not be blank (record the ledger / data file the bases come from)",
    )
  }
  Ok({ source: s, zones: [], nameplates: [], })
}

///|
/// 追加一个电压区基准。区名不能为空，基准本身由 `ZoneBase::new` 负责校验。
pub fn Provenance::with_zone(
  self : Provenance,
  label : String,
  base : ZoneBase,
) -> Provenance {
  let zones = self.zones.copy()
  zones.push({ label: label.trim().to_owned(), base, })
  { source: self.source, zones, nameplates: self.nameplates, }
}

///|
/// 追加一台变压器的铭牌与出处。铭牌字段原样记录，不做二次折算——记录的是
/// 「输入」，与结果里的 p.u. 值互为对照。
pub fn Provenance::with_nameplate(
  self : Provenance,
  label : String,
  np : TxNameplate,
  source : String,
) -> Provenance {
  let nameplates = self.nameplates.copy()
  nameplates.push({
    label: label.trim().to_owned(),
    v1_nom_kv: np.v1_nom_kv,
    v2_nom_kv: np.v2_nom_kv,
    s_tx_kva: np.s_tx_kva,
    r_pct: np.r_pct,
    x_pct: np.x_pct,
    tap: np.tap,
    source: source.trim().to_owned(),
  })
  { source: self.source, zones: self.zones, nameplates, }
}

///|
pub fn Provenance::source(self : Provenance) -> String {
  self.source
}

///|
pub fn Provenance::zone_count(self : Provenance) -> Int32 {
  self.zones.length()
}

///|
pub fn Provenance::nameplate_count(self : Provenance) -> Int32 {
  self.nameplates.length()
}

///|
/// 导出为 JSON。`zones` 里的基准以线电压（kV）与三相容量（kVA）写出，并附带
/// 由此派生的相电压基准与阻抗基准，读者不必自己再算一遍。
pub fn Provenance::to_json(self : Provenance) -> @json.Json {
  let zones : Array[@json.Json] = []
  for z in self.zones {
    let o : Map[String, @json.Json] = Map([])
    o["label"] = @json.Json::string(z.label)
    o["voltage_kv"] = @json.Json::number(z.base.voltage_kv())
    o["capacity_kva"] = @json.Json::number(z.base.capacity_kva())
    o["phase_voltage_kv"] = @json.Json::number(z.base.phase_voltage_kv())
    o["impedance_base_ohm"] = @json.Json::number(z.base.impedance_base_ohm())
    o["current_base_a"] = @json.Json::number(z.base.current_base_a())
    zones.push(@json.Json::object(o))
  }
  let txs : Array[@json.Json] = []
  for t in self.nameplates {
    let o : Map[String, @json.Json] = Map([])
    o["label"] = @json.Json::string(t.label)
    o["v1_nom_kv"] = @json.Json::number(t.v1_nom_kv)
    o["v2_nom_kv"] = @json.Json::number(t.v2_nom_kv)
    o["s_tx_kva"] = @json.Json::number(t.s_tx_kva)
    // r_pct 是两绕组 %R 之和（OpenDSS 的 %Rs 逐绕组，求和后才是串联总电阻）。
    o["r_pct_total"] = @json.Json::number(t.r_pct)
    o["x_pct_total"] = @json.Json::number(t.x_pct)
    o["tap"] = @json.Json::number(t.tap)
    o["source"] = @json.Json::string(t.source)
    txs.push(@json.Json::object(o))
  }
  let root : Map[String, @json.Json] = Map([])
  root["schema"] = @json.Json::string("moon-power-flow/provenance/1")
  root["source"] = @json.Json::string(self.source)
  root["zones"] = @json.Json::array(zones)
  root["nameplates"] = @json.Json::array(txs)
  @json.Json::object(root)
}

///|
/// 校验：来源非空，且至少声明一个电压区基准。空 provenance 不能声称可追溯。
fn Provenance::check(self : Provenance) -> Result[Unit, String] {
  if self.source.is_blank() {
    return Err("provenance.source must not be blank")
  }
  if self.zones.length() == 0 {
    return Err(
      "provenance must declare at least one voltage-zone base (ZoneBase::new(v_kv, s_kva))",
    )
  }
  Ok(())
}

///|
/// 具名报错文本。`check` 与调用方共用同一句话，避免两处措辞漂移。
pub const MISSING_PROVENANCE : String = "provenance is required: pass Provenance::new(source).with_zone(...) so the result can be traced back to its base data"

///|
/// 带 provenance 的结果 JSON：在 `power_flow_result_to_json` 的文档上加一个
/// `provenance` 键。
///
/// `prov` 为 `None`、来源为空或没有声明任何电压区基准时返回 `Err`——这是
/// 「缺 provenance 必须报错，不能静默省略」的落点：调用方拿不到一份没有
/// 基准来源的结果字符串。
pub fn power_flow_result_to_json_traced(
  net : DistNet,
  solved : SweepOk,
  prov : Provenance?,
) -> Result[String, String] {
  let p = match prov {
    None => return Err(MISSING_PROVENANCE)
    Some(p) => p
  }
  match p.check() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let doc = @json.parse(power_flow_result_to_json(net, solved)) catch {
    err =>
      return Err("internal: result json round trip failed: " + err.to_string())
  }
  let o = match doc {
    @json.Json::Object(o) => o
    _ => return Err("internal: result json is not an object")
  }
  o["provenance"] = p.to_json()
  Ok(@json.Json::object(o).stringify())
}
