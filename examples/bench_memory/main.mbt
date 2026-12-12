///|
/// 内存与运行基准：按命令行节点数构建同一链式馈线，求解后退出。
///
/// 口径说明：
///
/// - 网架：与 `scale_demo` / `bench_wallclock` 相同的链式辐射网，总阻抗与总
///   负荷不随节点数变化，只拉长馈线；`tol = 1e-9 p.u.`，`max_iter = 2000`。
/// - 内存：进程内没有分配器峰值 / RSS 统计接口，本示例不自己报内存；峰值 RSS
///   由宿主侧（PowerShell）在进程存活期间按固定间隔采样 `WorkingSet64` 得到，
///   见 `docs/VERIFICATION.md` §4.2。分配器累计分配峰值未测。
/// - 重复次数：第二个可选参数 `repeats`，默认 1。`repeats = 1` 为单次求解后
///   退出，对应单次峰值 RSS 口径；`repeats > 1` 在同一进程内对同一网架重复求解
///   N 次，让短寿命的小网架进程活到宿主采样窗口内，此时宿主采到的是重复求解
///   后的稳态驻留 RSS，**不是单次峰值**，单列口径，见 §4.2 末档说明。
/// - 存活窗口：第三个可选参数 `hold_ms`（默 0）。求解完成后在进程内自旋到指定
///   毫秒数再退出，让宿主侧的紧循环采样能拿到样本。自旋期间**不分配**，所以
///   采到的峰值仍然是单次求解期的峰值，不会把窗口长度混进内存数字。这是为了
///   修「repeats=1 时 samples=0」那条未测项，不是新口径。
///
/// 运行：`moon run examples/bench_memory --target native -- 1000`
/// 单次峰值采样：`moon run examples/bench_memory --target native -- 1000 1 500`
/// 稳态驻留采样：`moon run examples/bench_memory --target native -- 4 5000`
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
fn parse_node_count(args : Array[String]) -> Int32 {
  if args.length() < 2 {
    return 1000
  }
  @string.parse_int(args[1]) catch {
    _ => 1000
  }
}

///|
fn parse_repeats(args : Array[String]) -> Int32 {
  if args.length() < 3 {
    return 1
  }
  let parsed = @string.parse_int(args[2]) catch { _ => 1 }
  if parsed < 1 {
    return 1
  }
  parsed
}

///|
/// 存活窗口（毫秒）：第三个可选参数，缺省 0 即求解完立即退出。
fn parse_hold_ms(args : Array[String]) -> Int32 {
  if args.length() < 4 {
    return 0
  }
  let parsed = @string.parse_int(args[3]) catch { _ => 0 }
  if parsed < 0 {
    return 0
  }
  parsed
}

///|
fn main raise {
  let args = @env.args()
  let n = parse_node_count(args)
  let repeats = parse_repeats(args)
  let hold_ms = parse_hold_ms(args)
  let net = build_chain(n)
  let t0 = @env.now()
  let mut last = match @dist.solve_validated(net, 1.0e-9, 2000) {
    Ok(r) => r
    Err(e) => fail(n.to_string() + "\tsweep error: " + e.describe())
  }
  let mut k = 1
  while k < repeats {
    last = match @dist.solve_validated(net, 1.0e-9, 2000) {
      Ok(r) => r
      Err(e) => fail(n.to_string() + "\tsweep error: " + e.describe())
    }
    k = k + 1
  }
  let t1 = @env.now()
  let elapsed_ms = (t1 - t0).to_double()
  // 存活窗口：自旋到 hold_ms（不分配，不改变峰值口径）。
  if hold_ms > 0 {
    while (@env.now() - t1).to_double() < hold_ms.to_double() {
      ()
    }
  }
  println(
    n.to_string() +
    "\t" +
    last.iter().to_string() +
    "\t" +
    last.max_dv().to_string() +
    "\t" +
    elapsed_ms.to_string() +
    "\t" +
    repeats.to_string(),
  )
}
