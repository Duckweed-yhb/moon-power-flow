///|
/// 用自己的网架跑潮流：不经内置算例，直接把一段 `moon-power-flow/dist-net/1`
/// JSON 喂进 `dist_net_from_json`，再用 `solve_validated` 求解。
///
/// 运行：`moon run examples/json_io --target native`
///
/// 这里的 JSON 是内联字符串，方便单文件复制；实际用法是把 `@fs` 读到的文件
/// 内容（或你系统里导出的 JSON/CSV）直接传给 `dist_net_from_json`。
/// 单位口径：功率与电压都是 p.u.，负荷消耗为正，角度为弧度。

///|
/// 两节点最小网架：根母线 1 三相对称 1.0 p.u.，母线 2 挂 a/b 两相负荷，
/// 没挂 c 相——用来确认「缺相」是逐相传播的，不是整条支路消失。
let tiny_grid : String =
  #|{
  #|  "schema": "moon-power-flow/dist-net/1",
  #|  "units": { "power": "pu", "voltage": "pu" },
  #|  "root_id": 1,
  #|  "v_root": {
  #|    "a": { "mag": 1.0, "angle": 0.0 },
  #|    "b": { "mag": 1.0, "angle": -2.0943951023931953 },
  #|    "c": { "mag": 1.0, "angle": 2.0943951023931953 }
  #|  },
  #|  "nodes": [
  #|    { "id": 1, "load": { "a": { "p": 0.0, "q": 0.0 }, "b": { "p": 0.0, "q": 0.0 }, "c": { "p": 0.0, "q": 0.0 } } },
  #|    { "id": 2, "load": { "a": { "p": 0.05, "q": 0.02 }, "b": { "p": 0.04, "q": 0.015 }, "c": { "p": 0.0, "q": 0.0 } } }
  #|  ],
  #|  "edges": [
  #|    {
  #|      "from": 1,
  #|      "to": 2,
  #|      "z": {
  #|        "aa": { "r": 0.02, "x": 0.01 },
  #|        "bb": { "r": 0.02, "x": 0.01 },
  #|        "cc": { "r": 0.02, "x": 0.01 },
  #|        "ab": { "r": 0.0, "x": 0.0 },
  #|        "ac": { "r": 0.0, "x": 0.0 },
  #|        "bc": { "r": 0.0, "x": 0.0 }
  #|      },
  #|      "tx": null,
  #|      "switch": { "a": true, "b": true, "c": true }
  #|    }
  #|  ]
  #|}

///|
fn main {
  // 1. 读入并校验网架：失败是 Err 带定位说明，不会 abort。
  let net = match @dist.dist_net_from_json(tiny_grid) {
    Ok(n) => n
    Err(e) => {
      println("invalid grid: " + e)
      return
    }
  }
  println(
    "loaded: nodes=" +
    net.node_count().to_string() +
    " edges=" +
    net.edge_count().to_string() +
    " root=" +
    net.root_id().to_string(),
  )
  // 2. 求解：solve_validated 内部先 build_topology 做辐射状与连通性校验。
  let solved = match @dist.solve_validated(net, 1.0e-9, 100) {
    Ok(r) => r
    Err(e) => {
      println("solve failed: " + e.describe())
      return
    }
  }
  println(
    "converged in " +
    solved.iter().to_string() +
    " sweeps, max |dV| = " +
    solved.max_dv().to_string(),
  )
  // 3. 逐母线打印三相幅值与不平衡度。
  let v = solved.voltages()
  let mut i = 0
  while i < v.length() {
    let p = v[i]
    println(
      "bus " +
      (i + 1).to_string() +
      ": a=" +
      @model.cx_abs(p.a()).to_string() +
      " b=" +
      @model.cx_abs(p.b()).to_string() +
      " c=" +
      @model.cx_abs(p.c()).to_string() +
      "  vuf%=" +
      @dist.voltage_unbalance_percent(p).to_string(),
    )
    i = i + 1
  }
  // 4. 结果可再序列化回 JSON，便于与其它实现逐字段比对。
  let dumped = @dist.power_flow_result_to_json(net, solved)
  println("result json bytes=" + dumped.length().to_string())
}
