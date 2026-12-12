# scripts/bench_memory_rss.ps1 — 宿主侧采样 bench_memory 进程的 WorkingSet64。
#
# 口径（与 docs/VERIFICATION.md §4.2 一致）：
#
# - 指标为进程 RSS（Windows WorkingSet64，物理内存驻留集，字节），含 MoonBit
#   native 运行时、静态数据与 GC 已分配但尚未回收的驻留页；native AOT 无 JIT。
# - 采样方式：进程启动后在 PowerShell 内紧循环读取 WorkingSet64，采样间隔受
#   操作系统调度限制，是尽力而为的紧循环，不保证 1 ms 节拍；峰值取存活期内
#   最大值，另记录末次采样值（重复求解口径下即稳态驻留 RSS）。
# - repeats = 1：单次求解后退出，对应单次峰值 RSS。小网架进程可能在首次读取
#   前退出，此时 samples 为 0，如实记未测，不用估算填充。
# - repeats > 1：进程内对同一网架重复求解 N 次，宿主采到的是重复求解后的
#   稳态驻留 RSS，不是单次峰值；该口径只用于让短寿命小网架活到采样窗口内。
# - 分配器累计分配峰值无进程内接口，本脚本不读、不估算。
# - -HoldMs：求解完成后让程序在进程内自旋指定毫秒再退出，给紧循环采样留窗口。
#   自旋期间不分配，所以峰值仍是单次求解期的峰值；这是修 repeats=1 时 samples=0
#   的末测口径，而不是新口径。
#
# 用法（仓库根目录）：
#   pwsh -File scripts/bench_memory_rss.ps1 -Nodes 4 -Repeats 5000
#   pwsh -File scripts/bench_memory_rss.ps1 -Nodes 1000 -HoldMs 500

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][int]$Nodes,
    [int]$Repeats = 1,
    [int]$HoldMs = 0,
    [string]$Exe = ""
)

$ErrorActionPreference = 'Stop'

$scriptDir = $PSScriptRoot
if (-not $scriptDir) { $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path }
$repoRoot = Split-Path -Parent $scriptDir

if (-not $Exe) {
    $Exe = Join-Path $repoRoot '_build\native\debug\build\examples\bench_memory\bench_memory.exe'
}
if (-not (Test-Path $Exe)) {
    throw ("找不到 native 产物：{0}`n先执行 moon build --target native examples/bench_memory" -f $Exe)
}

$stdoutFile = Join-Path $env:TEMP ('bench_memory_rss_{0}.txt' -f $Nodes)
$sw = [Diagnostics.Stopwatch]::StartNew()
$process = Start-Process -FilePath $Exe -ArgumentList @([string]$Nodes, [string]$Repeats, [string]$HoldMs) `
    -PassThru -RedirectStandardOutput $stdoutFile -WindowStyle Hidden

$samples = New-Object System.Collections.Generic.List[long]
while (-not $process.HasExited) {
    $process.Refresh()
    $samples.Add($process.WorkingSet64)
}
$process.WaitForExit()
$sw.Stop()

$elapsedMs = $sw.Elapsed.TotalMilliseconds
Write-Output ("nodes: {0}" -f $Nodes)
Write-Output ("repeats: {0}" -f $Repeats)
Write-Output ("hold_ms: {0}" -f $HoldMs)
Write-Output ("elapsed_ms: {0:N1}" -f $elapsedMs)
Write-Output ("samples: {0}" -f $samples.Count)

if ($samples.Count -gt 0) {
    $peak = ($samples | Measure-Object -Maximum).Maximum
    $last = $samples[$samples.Count - 1]
    Write-Output ("peak_bytes: {0}" -f $peak)
    Write-Output ("peak_mib: {0:N3}" -f ($peak / 1048576.0))
    Write-Output ("last_bytes: {0}" -f $last)
    Write-Output ("last_mib: {0:N3}" -f ($last / 1048576.0))
} else {
    Write-Output "peak_bytes: unmeasured"
    Write-Output "last_bytes: unmeasured"
}

if (Test-Path $stdoutFile) {
    Write-Output "--- program stdout ---"
    Get-Content $stdoutFile
}
