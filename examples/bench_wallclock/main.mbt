///|
/// 小规模墙钟基准：同一实现内，链式辐射网在 4 / 13 / 100 / 1000 节点下的
/// 单次求解耗时趋势。
///
/// 口径说明：
///
/// - 网架：与 `scale_demo` 相同的链式馈线，总阻抗与总负荷不随节点数变化，
///   只拉长馈线；tol = 1e-9 p.u.，max_iter = 2000。
/// - 计时对象：一次经校验求解 `solve_validated`（含拓扑构建 + 潮流回代）。
/// - 统计：`core/bench` 单调时钟，单位微秒（µs）；每档重复 20 轮，
///   报告中位数、最小值、最大值与均值；批次大小由 bench 包按单轮耗时自适应。
/// - 边界：本基准只反映本实现在本机 native 后端的规模趋势，
///   不与 OpenDSS / pandapower 等外部求解器做耗时或结论对比。
///
/// 运行：`moon run examples/bench_wallclock --target native`
fn build_chain(n : Int32) -> @dist.DistNet {
  let segments = (n - 1).to_double()
  let per_seg = @model.cx(0.02 / segments, 0.04 / segments)
  let z3 = @dist.z3_diag(per_seg, per_seg, per_seg)
  let per_node = @model.cx(0.3 / segments, 0.1 / segments)
  let nodes : Array[@dist.DistNode] = []
  let edges : Array[@dist.DistEdge] = []
  let mut i = 1
  while i <= n {
    let s = if i == 1 {
      @dist.Phasor::zero()
    } else {
      @dist.Phasor::uniform(per_node)
    }
    nodes.push(@dist.DistNode::make(i, s))
    if i > 1 {
      edges.push(@dist.DistEdge::make(i - 1, i, z3))
    }
    i = i + 1
  }
  @dist.DistNet::make(nodes, edges, 1, @dist.Phasor::balanced(1.0, 0.0))
}

///|
fn bench_num(obj : Map[String, @json.Json], key : String) -> Double {
  match obj.get(key) {
    Some(@json.Json::Number(v, ..)) => v
    _ => 0.0
  }
}

///|
fn main {
  let sizes : Array[Int32] = [4, 13, 100, 1000]
  println(
    "nodes\truns\tbatch\tmedian_us\tmin_us\tmax_us\tmean_us\titers\tmax_dV(pu)",
  )
  for n in sizes {
    let net = build_chain(n)
    let mut last_iter = 0
    let mut last_dv = 0.0
    let bencher = @bench.Bench()
    bencher.bench(name="solve_" + n.to_string(), count=20, fn() {
      match @dist.solve_validated(net, 1.0e-9, 2000) {
        Ok(r) => {
          bencher.keep(r)
          last_iter = r.iter()
          last_dv = r.max_dv()
        }
        Err(_) => ()
      }
    })
    let doc = @json.parse(bencher.dump_summaries()) catch {
      _ => fail("bench report parse failed")
    }
    let obj = match doc {
      @json.Json::Array(arr) =>
        match arr[0] {
          @json.Json::Object(o) => o
          _ => fail("bench report entry is not an object")
        }
      _ => fail("bench report is not an array")
    }
    println(
      n.to_string() +
      "\t" +
      bench_num(obj, "runs").to_int().to_string() +
      "\t" +
      bench_num(obj, "batch_size").to_int().to_string() +
      "\t" +
      bench_num(obj, "median").to_string() +
      "\t" +
      bench_num(obj, "min").to_string() +
      "\t" +
      bench_num(obj, "max").to_string() +
      "\t" +
      bench_num(obj, "mean").to_string() +
      "\t" +
      last_iter.to_string() +
      "\t" +
      last_dv.to_string(),
    )
  }
}
