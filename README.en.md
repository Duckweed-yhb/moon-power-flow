# moon-power-flow

> Local verification (2026-12-08): native, js, wasm-gc and wasm each pass 207/207 tests.

[中文](./README.md) · English

A pure-MoonBit **three-phase unbalanced distribution-network backward/forward sweep power-flow kernel** for radial distribution systems: per-phase independent loads, branch 3x3 complex impedance matrices (retaining mutual phase impedances), and no balanced-three-phase assumption.

A **single-phase balanced Gauss-Seidel (GS) solver** is kept in the same repository as a comparison baseline, to show what the balanced assumption misses under the same network parameters. The two lines are separate packages with separate tests.

> Scope note: the three-phase side covers "one slack (substation head) + radial tree topology"; it excludes meshed networks and PV nodes. The neutral wire is a first-order approximation only (a uniform or per-edge neutral conductor impedance gives the neutral-point displacement), not a full three-phase four-wire model; ZIP covers only the three static characteristics (constant power / current / impedance). The single-phase side models one Slack plus several PQ nodes (plus a ZIP variant). Planned items are listed under "Planned" and are not claimed as implemented.

After a closed-loop tap run, `run.tap_hunting()` reports whether the last three solved positions follow A–B–A. Inspect `run.moves()` for the voltages at those taps.

## Quick start

Local verification toolchain: moon 0.1.20261126 (moonc v1.0.0-rc1+3c0520448). Run commands from the repository root; both the default target and explicit targets work.

| Purpose | Command |
|---|---|
| Add to another MoonBit project | `moon add Duckweed/moon-power-flow@0.2.7` |
| Static check (native, warnings as errors) | `moon check --target native --deny-warn` |
| Run tests (native) | `moon test --target native` |
| Static check (wasm-gc) | `moon check --target wasm-gc --deny-warn` |
| Run tests (wasm-gc) | `moon test --target wasm-gc` |
| Three-phase distribution demo (native) | `moon run examples/dist_demo --target native` |
| Single-phase balanced demo (native) | `moon run examples/demo --target native` |

The mooncakes namespace is `Duckweed` while the GitHub repository lives under the `Duckweed-yhb` account. Same author: `moon add` uses the former, repository URLs use the latter.

CI (`.github/workflows/ci.yml`) runs `moon fmt --check`, a wasm / wasm-gc / js / native matrix of `check --deny-warn` + `build` + `test`, plus native example runs.

## Package layout

```text
moon-power-flow/
├── dist/       Three-phase unbalanced distribution: phasors, 3x3 impedance matrix, radial topology validation, backward/forward sweep, transformer branches, OLTC tap regulation, per-phase switching (open phase)
├── model/      Single-phase balanced model: buses, branches, network; consistency validation and structured errors
├── ybus/       Single-phase nodal complex admittance matrix Ybus assembly
├── solver/     Single-phase GS iteration, convergence criterion, branch complex power flow and losses
├── cases/      Built-in single-phase three-bus case and default convergence parameters
├── examples/demo/        Single-phase GS demo
└── examples/dist_demo/   Three-phase backward/forward sweep demo
```

## Units, base values, and tolerances

- All quantities are per-unit (p.u.). **The two sides do not share a base**: the three-phase `dist` built-in cases use `S_B = 100 kVA` with 230 V base phase voltage (`Z_B = 230²/(100e3/3) ≈ 1.587 Ω`, see the comment in `dist/cases.mbt`), while the single-phase `cases` / `solver` cases use `S_B = 100 MVA`. Cross-side comparison is only meaningful for dimensionless quantities (VUF, power-balance residual); do not compare p.u. numbers across the two sides.
- Phasor angles in the result JSON/CSV `angle` fields are **radians**; only the transformer vector-group shift `shift_deg` is entered in **degrees**. Power and voltage are p.u. only: the library produces no MW/Mvar physical units and does not convert between physical units and p.u.
- The library ships **no Ω→p.u. helper**: compute `Z_B = U_ph² / (S_B / 3)` (three-phase, phase-voltage base) yourself and divide the ohmic value by it. A wrong base does not raise an error — it silently drives voltage drop, losses and VUF toward zero, which is the easiest mistake to make and the hardest to notice here.
- Impedance `z = r + jx`, admittance `y = 1/z`; injected power convention `S = P + jQ`.
- Single-phase GS: loads are expressed as negative net injection; nodal current `I_i = conj(S_i) / conj(V_i)`; convergence requires the maximum modulus difference of complex voltages across all PQ nodes in one sweep to stay below threshold.
- Three-phase sweep: loads are entered with "consumed positive"; backward current `I_load = conj(S_load / V)`, forward `V_to = V_from − Z · I_branch`; convergence criterion is the maximum modulus difference of non-root three-phase complex voltages.
- Test tolerances: Ybus entries vs hand calculation `1e-9`; three-phase voltages vs an independent Python sweep `1e-9`; single-phase converged voltage anchors `1e-6`. Floating-point results differ in last digits across backends, so assertions always use tolerances.

## Implemented

### Three-phase unbalanced (`dist/`, main line)

- `Phasor`: a/b/c three-phase complex phasor with per-phase add/subtract, conjugate, per-phase division, and maximum modulus.
- `Z3`: symmetric 3x3 complex impedance matrix (three self impedances + three mutual impedances); matrix times phasor yields the three-phase voltage drop.
- Radial validation (`build_topology`): unique ids, root exists, endpoints exist, edge count = node count − 1, root reaches every node; failures return structured `TopoErr` instead of panicking.
- BFS topological order, parent edge, parent node, and child table; backward sweep uses reverse order and forward sweep uses source-to-leaf order.
- Backward/forward sweep (`sweep`): flat start, three-phase coupled voltage drops, convergence criterion, iteration cap; non-convergence returns `SweepErr::NotConverged`.
- Seven basic built-in cases: four-node unbalanced, four-node balanced (three-phase degenerate check), two-node with mutual impedance, two-node transformer, two-node open-phase line, two-node transformer-branch open phase, two-node scrambled ids; plus one combined case (line → transformer → open-phase line, node 3 as the OLTC controlled bus, break on phase b of line 3→4) so the three capabilities hold on one feeder at the same time.
- Transformer branch (`TxSpec`): off-nominal ratio `k = V_sec/V_pri`, leakage impedance 3x3 referred to the secondary, and an optional vector-group shift `shift_deg`. With k=1 and zero shift the model degenerates to a plain line with the same impedance; forward `V_sec = k·T(θ)·V_pri − Z_t·I_sec`, primary current `I_pri = k·T(−θ)·I_sec`, voltage rotated by +θ and current by −θ per sequence, so complex power is conserved; loss uses secondary leakage impedance and secondary current. The primary-current reflection also holds when the transformer sits behind a line, not only when it hangs directly off the root. The shift rotates the positive sequence by +θ and the negative sequence by −θ; the zero sequence is left alone, and zero-sequence paths are not modelled, so that part is an approximation on unbalanced cases carrying zero sequence. No magnetizing branch.
- OLTC tap regulation (`dist/oltc.mbt`): integer tap `[tap_min, tap_max]`, per-step ratio change, target voltage magnitude plus deadband; states distinguish in-band / raise / lower / upper limit / lower limit; `run_oltc` closes the loop by repeatedly sweeping, reading the controlled bus a-phase voltage, moving and clamping taps until in-band, hitting a limit, or exhausting moves. `run_oltc_zip` keeps the same control law but scales the load by its ZIP characteristic (`alpha + beta*V + gamma*V^2`) on every sweep, so tap moves, voltage changes and load draw sit in one loop; `scan_taps_zip` walks every tap and returns the complete tap-to-voltage curve. Non-transformer controlled edge or missing node returns structured `OltcErr::Control`; a zero a-phase voltage on the controlled bus (that phase opened by an open-phase branch) also returns `OltcErr::Control` instead of treating the dead phase as undervoltage and walking the tap up. The criterion is selectable: `VoltageCriterion::PhaseA` (a-phase only, the old behaviour) or `WorstPhase` (the smallest of the three phase magnitudes), reachable through `run_oltc_zip_worst_phase` and `scan_taps_zip_worst_phase`. On an unbalanced load the a-phase can sit inside the deadband while the weakest phase is still out of band; the worst-phase criterion keeps moving taps until that phase is inside. An open phase still reports `Control`.
- Per-phase switching / open phase (`Switch`): an open phase carries zero branch current and a dead downstream phase; the other two phases serve loads normally; power balance holds on closed phases only.
- ZIP static loads (shared `model/zip.mbt`): `S(V) = S0·(α + β·|V| + γ·|V|²)`; the three-phase `sweep_zip` scales each phase by its own voltage magnitude, the single-phase `gauss_seidel_zip` scales net injection by node voltage; with α=1 each side matches the constant-power solver. `examples/dist_demo` ends with the same load on one heavily loaded three-node chain (1 → 2 → 3, `0.30+j0.10 p.u.` at each node) under four compositions: bus 3 `|V3_a|` comes out at 0.96877 (constant power), 0.96965 (constant current), 0.97046 (constant impedance) and 0.96939 p.u. (5:3:2 mix), with actual active demand 1.8 / 1.7544 / 1.7123 / 1.7681 p.u. A constant-impedance load draws less as voltage sags, so its voltage sits highest while constant power is the stiffest.
- Symmetric components and VUF (`dist/unbalance.mbt`): Fortescue decomposition into zero / positive / negative sequence; `VUF = |V2|/|V1| × 100%`. When the positive sequence is near zero (pure negative or zero sequence) it returns 0 instead of inf/NaN; a floating-point residual would otherwise inflate the ratio to 1e17, which has no engineering meaning. `dist_demo` prints VUF at every bus.
- Neutral-point displacement (`dist/neutral.mbt`, first-order four-wire approximation): the neutral conductor shares the topology, and the neutral branch current is the negative of the three-phase current sum. `neutral_voltages` takes a uniform neutral impedance, `neutral_voltages_per_edge` takes a per-edge impedance array; `phase_to_neutral` gives the load-end phase-to-neutral voltage.
- Branch losses and power balance (`dist/loss.mbt`): per-phase `S_p = (Z3·I)_p · conj(I_p)`, mutual phase impedance already included in `(Z3·I)`; `branch_losses` gives per-branch three-phase losses, `total_loss_active` gives network active loss, and `load_demand_active` / `root_injection_active` feed the balance check. The power balance check uses conservation: root injection = load demand + losses.
- Batch load profiles (`dist/profile.mbt`): `run_load_profile` solves an ordered sequence of load multipliers against the same base feeder and records voltage extremes, active loss, root injection, violation count and iteration count for every step. Errors retain the failing step index, and `profile_to_csv` emits a stable numeric CSV report. Run `moon run examples/profile_demo --target native` for a complete example.
- Timestamped node-level snapshots: `run_node_load_profile` applies independent per-node multipliers to each snapshot while unspecified nodes retain their base load. Unknown nodes, duplicates and invalid factors report the failing snapshot index; `timed_profile_to_csv` quotes and escapes timestamps for downstream analysis.
- Engineering risk summary: `summarize_profile` and `summarize_timed_profile` count violation samples, total per-node/per-phase violations and the longest consecutive violation run, and locate the minimum-voltage and peak-loss steps. For uniformly spaced samples, multiplying run length by the sampling period gives violation duration; `profile_risk_to_csv` exports the summary.
- Duration conversion: `violation_duration_hours` and `longest_violation_duration_hours` validate a positive finite sampling interval and convert sampled violations into cumulative and longest-continuous operating hours without double-counting simultaneous node/phase violations.
- Timestamped risk location: `summarize_timed_profile_with_labels` maps the minimum-voltage and peak-loss operating points back to their source timestamps, while `timed_profile_risk_to_csv` emits a directly traceable report row.
- Network model JSON I/O: `dist_net_to_json` serializes the network with a fixed, replayable key order; `dist_net_from_json` validates strictly and returns `Err` with a location message instead of aborting. `dist_net_from_csv` accepts a sectioned CSV (`[meta]` / `[nodes]` / `[edges]`); it builds the same document shape as JSON and reuses the same validation and failure paths. `power_flow_result_to_json` exports per-phase voltage/current magnitude and angle, iteration count, maximum voltage deviation and four power metrics (load demand, loss, root injection, balance residual). `solve_validated` is the validated single solver entry: it runs `build_topology` before `sweep`. Rejection paths cover unknown node references, duplicate ids, negative or all-zero self impedance, illegal phase keys (only a/b/c accepted), missing fields, non-finite NaN/Inf values, and non-`pu` unit declarations. The module accepts per-unit values only and does not convert physical units. `power_flow_result_to_csv` / `power_flow_result_from_csv` export and read back a result CSV whose sectioned fields mirror the result JSON one-to-one; read-back values agree with the JSON within a 1e-12 p.u. round-trip tolerance. Neither network-input nor result CSV supports quoted cells (free text belongs in JSON); a mismatched header/column count, non-numeric cell or illegal boolean also returns `Err`.
- Wall-clock benchmark: `examples/bench_wallclock` solves the validated entry 20 times each on 4 / 13 / 100 / 1000-node chain feeders and reports median, min, max and mean per-solve time in µs from the monotonic clock. The numbers describe this implementation's own scale trend on the benchmark machine only; no cross-language or cross-solver timing comparison is claimed. Environment, statistics and measured table: `docs/VERIFICATION.md` §4.1.
- Memory RSS sample and 5000-node single run: `examples/bench_memory` builds the same chain for one requested size and exits after solving. RSS is sampled host-side by `scripts/bench_memory_rss.ps1` in a tight loop from the process `WorkingSet64` (includes runtime and GC-resident pages; native AOT, no JIT); the allocator cumulative peak has no in-process API and is marked unmeasured, no estimate filled in. Two bases are kept separate: `repeats=1` is the single-solve peak RSS; this round every short-lived process exited before the first sample (`samples=0`), so the single-run peak stays unmeasured. `repeats=5000` is the steady-state resident RSS after in-process repeated solving (not a single-run peak, see §4.2.2): this round 4 / 13 / 100 / 1000 nodes resident 8.098 / 8.062 / 8.133 / 8.816 (peak) MiB. The 5000-node record is a 2026-12-07 archived single run with no statistics: 5 iterations, max|dV| 8.132e-12 p.u., 68 ms single solve, peak RSS about 11.79 MiB. Method and table: `docs/VERIFICATION.md` §4.2, §4.2.1, §4.2.2, §4.3.

### Single-phase balanced (`model/` + `ybus/` + `solver/`, comparison)

- Bus types Slack / PQ (PV only reserved as an enum value), network validation and structured `NetErr`.
- Ybus assembly: diagonal entries are the sum of connected branch admittances; off-diagonal entries are negated.
- GS iteration, convergence criterion, iteration cap, branch complex power and losses.
- One three-bus case and a GS demo.

## Browser demo (`docs/demo`)

`examples/web_demo` runs `build_topology` + `sweep` and prints one `DATA` JSON line per panel; `docs/demo/index.html` captures those lines and draws bar charts and a line chart. Every voltage, unbalance figure and iteration count comes from the library - there is no second copy of the power-flow equations in JavaScript.

Four panels: per-phase voltage magnitudes and per-bus VUF for the four-node case, the three-phase voltages with an open branch (downstream phase b at 0 pu, VUF 50%), and two parameter sliders on top of the last two.

The sliders select results computed at build time. This demo does not expose a callable solver interface to the page.

- Load scaling 0.5 / 1.0 / 1.5 / 2.0 / 2.5, five steps. Each step replaces the injection of every non-root node through `DistNode::make` plus `Phasor::scale`, rebuilds the `DistNet`, and reruns `build_topology` + `sweep`. At 2.5x, bus 3 phase a drops to 0.9909 pu and VUF rises to 0.2997%, with iteration count going from 4 to 5.
- Transformer tap -4..+4, nine steps at 1.25% each. Each step rebuilds the network with a new ratio and reports per-bus phase-a voltage, VUF and iteration count; `|V2_a|` runs from 0.9466 to 1.0469 pu, with a nine-row table for all steps.

```
pwsh -File scripts/build-demo.ps1      # build the JS artifact and copy it into docs/demo
python -m http.server 8765             # run from the repo root, then open http://127.0.0.1:8765/docs/demo/
```

The artifact sits next to the page and needs no CDN, so opening `docs/demo/index.html` directly also works. Grid sizes live in `examples/web_demo/main.mbt`, and changing them means updating the slider range in the page as well. GitHub Pages hosting needs `docs/` to be set as the publishing source in the repository settings; that step is outside the repo.

## Verified (local runs, 2026-12-08)

- Current working tree: native, js, wasm and wasm-gc each pass 207/207 (measured 2026-12-08).
- OpenDSS comparisons run locally (2026-12-08, `opendssdirect.py` 0.9.4; environment and numbers in [docs/VERIFICATION.md](./docs/VERIFICATION.md) §3.1) and are re-run in the CI ubuntu job. pandapower 3.5.6 installs and imports locally; a first best-effort comparison script `scripts/check_ieee13_pandapower.py` is committed but fails tolerance and is not accepted as a second-implementation evidence point (§3.2, §6.2), and OpenDSS results are not used as a pandapower substitute. Local metrics, tolerance basis, scale behaviour and the list of items not run locally are recorded in [docs/VERIFICATION.md](./docs/VERIFICATION.md).
- `scan_single_phase_outages` opens every branch phase independently and records convergence, voltage extrema/violations, active loss and iterations. Each scenario carries a `ContingencyStatus` (`Rejected` / `NonConverged` are solver failures; `Nominal` / `VoltageViolation` / `DeEnergized` are successful solves), plus affected nodes, de-energized phases, fully isolated nodes, unserved active demand (pu) and a severity score. `rank_phase_contingencies` sorts by severity descending with an edge/phase tie-break; `phase_contingencies_to_csv` and `phase_contingencies_to_json` export deterministic review artifacts. This is single-conductor contingency screening, not full three-phase branch outage, network reconfiguration, or protection coordination.

`ContingencyStatus::from_sweep_error` maps a public `SweepErr` to a status; `contingency_failed` is the public constructor for a failure scenario row, so an external screening loop that solves its own scenarios can record failures with the same row schema. The built-in scan does not emit per-scenario `Rejected` / `NonConverged` rows on a valid radial base: a scenario only changes switch states, topology and solver options are shared with the base, and a non-convergent base rejects the whole scan up front. Those failure rows target callers that solve externally built scenarios one by one.
- This round: `moon check --target native --deny-warn` passed.
- Transformer comparison: k=1 matches a plain line bit-for-bit; k=1.05 raises secondary voltage; larger leakage lowers it; transformer feeder active-power balance holds. A transformer placed behind a line keeps the balance too, and the upstream line current equals `k` times the secondary current. OLTC: invalid config rejected, tap-ratio mapping correct, limits clamped, closed loop does not worsen the target, open controlled phase reports an error instead of exhausting the move budget. ZIP regulation: a constant-power ZIP reproduces `run_oltc`'s final tap, move trace and stop state bit for bit; a mixed load (alpha=0.5 beta=0.2 gamma=0.3) still lands in band; at the same tap a constant-impedance load draws less below nominal (higher voltage than constant power) and more above nominal (lower voltage), so the correction flips sign across rated voltage; the scan covers all 13 taps from -6 to +6 with voltage rising monotonically; a plain line and a missing node both report `Control` on the scan path too. Open phase: open phase current/voltage zero, closed phases normal, balance on closed phases; the same holds when the break sits on the transformer branch (the transformer is modelled as one series branch, so both sides are the same branch) - secondary b-phase voltage and branch b-phase current are zero while a/c still reach the load through the ratio and leakage impedance.
- Combined case (second half of the same `dist_demo` output): line → transformer → open-phase line, node 3 is the OLTC controlled bus with target `0.97 ± 0.005 pu`. The initial `0.9946 pu` sits above the band, so the tap walk is `tap 0: 0.99455 > tap -1: 0.98203 > tap -2: 0.96950`, settling at `tap -2` (ratio `0.975`) inside the band; in the same solution `|I_b| = 0`, `|V4_b| = 0`, `|V4_a| = 0.96867 pu`. The transformer ratio and the open-phase switch do not mask each other.
- ZIP versus tap control (`moon run examples/oltc_zip_demo --target native`; the js build prints identical numbers): one transformer (leakage `0.03 + j0.05`) feeding a `0.28 + j0.09` balanced load, target `0.99 +/- 0.01 pu`, taps -6..+6 at 2% per step. At the same tap the three load models give three voltages: at `tap 0` constant power reads `0.98686`, mixed `0.98700`, constant impedance `0.98720 pu` (below nominal the impedance load draws less and holds the voltage slightly higher); at `tap 6` the order flips - `1.10831` / `1.10725` / `1.10567 pu`. All three loops stop at `tap 0` after one move, which says the load here is too light for the model difference to change the tap decision - pushing the load until constant power just leaves the band is what would make it show up in the tap.
- Three-phase demo (`moon run examples/dist_demo --target native`; js also run): the four-node unbalanced case converges in 4 sweeps, `max |dV| ≈ 4.6e-10`; bus 2 three-phase voltages are about `0.9974 pu @ -0.16°`, `0.9991 pu @ -120.05°`, `0.9985 pu @ 119.91°` — the three phases no longer match, exactly what a balanced assumption would erase.
- Tap sweep (end of the same `dist_demo` output): on the two-node `1 -transformer-> 2` network, taps run from −4 to +4 at 1.25% per step with only the ratio changed. Bus 2 `|V2_a|` climbs monotonically from `0.94661 pu` at `tap -4` through `0.98424` at `tap -1` and `0.99678` at `tap 0` to `1.04694 pu` at `tap 4` - about 1.27% voltage per 1.25% ratio step, so both the direction and the size of regulation are measured rather than asserted. The OLTC segment shows how to reach a target; this segment shows the tap-to-voltage mapping.
- Independent baseline: the 18 voltage components of the three non-root buses in the four-node case are computed by `scripts/gen_dist_fixtures.py` (an independent Python backward/forward sweep) and hard-coded in `dist/fixtures_test.mbt`; they are not taken from this library's output.
- IEEE/OpenDSS baseline: `cases/ieee4/4Bus-YY-Bal.DSS` preserves EPRI OpenDSS's IEEE 4-bus Y-Y balanced feeder. `python scripts/check_ieee4_opendss.py` runs OpenDSSDirect and MoonBit independently and compares all 12 bus-phase voltage magnitudes within `1.5e-4 pu`; local max error `1.077e-4 pu`. The tap=1.05 variant (`check_ieee4_tap_opendss.py`) compares 12 phases within `2.0e-4 pu`, local max `9.624e-5 pu`. The MoonBit model intentionally omits line shunt capacitance, the tiny source impedance and the magnetising branch; those boundaries are documented rather than hidden in the tolerance.
- IEEE 13 series profile: `python scripts/check_ieee13_opendss.py` compares 32 energized phase magnitudes within `3.0e-4 pu`, local max `4.028e-5 pu`. The two shunt capacitor banks (cap1 600 kvar@675, cap2 100 kvar@611.3) are included on both sides. `python scripts/check_ieee13_angles_opendss.py` adds a per-phase angle check on the same profile: the OpenDSS source 30° offset is shifted back to the MoonBit root reference, 32 energized phases compared within `0.02°` (~3.5e-4 rad, derived from the magnitude tolerance 3.0e-4 p.u. / nominal |V|≈0.87 p.u.); local max angle error `7.921e-4°`, covering the 611 and 652 single-phase nodes and the 645 two-phase node. A delta-connection variant of the same topology (`python scripts/check_ieee13_delta_opendss.py`) connects 671 (three-phase), 646 (b-c branch) and 692 (c-a branch) per official `conn=delta` through `s_delta` branch powers; against the OpenDSS delta variant DSS the 32 energized phases show max magnitude error `3.027e-5 pu` and max angle error `6.277e-4°`. Fixed-tap regulator variants (`python scripts/check_ieee13_reg_opendss.py`) put a three-phase equal-tap branch between source 650 and RG60 on both sides, tap fixed at 1.0 with no RegControl: the wye + regulator group shows max `4.050e-5 pu` / `7.930e-4°`, the delta + regulator group `3.046e-5 pu` / `6.320e-4°`. Regulators, the 633→634 transformer and line shunt capacitance remain bypassed on both sides, so this does not claim the full official feeder.
- Full official feeder reference (OpenDSS-side ledger only): `cases/ieee13/IEEE13-official.dss` transcribes the three single-phase regulators with RegControl, the two shunt capacitor banks, the 671/646/692 delta loads and the 633→634 multi-base transformer; `scripts/dump_ieee13_official.py` exports the per-bus per-phase snapshot to `IEEE13-official.snapshot.txt`. The model-layer gap for each element class is listed in `docs/VERIFICATION.md` §6.1: shunt capacitors are solved; the delta load equation is solved and enabled in the delta variant profile with an OpenDSS same-input comparison; the fixed-tap regulator branch and its two variant profiles are enabled and compared, the LDC compensation conversion and direction judge are landed in `dist/ldc.mbt`, and a synthetic-feeder closed-loop tap driver is landed in `dist/ldc_loop.mbt`, while wiring the loop into the real IEEE 13 profile, per-phase independent positioning and the multi-base transformer remain model-layer unsupported, not faked with a wye equivalent or fixed ratio. Scope note: the wye baseline profile keeps 671/646/692 as equal-total-power wye equivalents as a comparison baseline; the dedicated delta variant profile carries the official delta connection.
- Single-phase side: the three-bus GS case converges in 8 sweeps; expected Ybus values are hand-calculated.
- Package version: `Duckweed/moon-power-flow@0.2.7`, published 2026-12-09. This release ships the delta-connection load equation and its OpenDSS-compared variant profile, node shunt admittance, the nameplate-to-per-unit transformer base conversion layer, fixed-tap regulator profiles, the LDC compensation judge and its synthetic-feeder closed-loop tap driver, network JSON/CSV input with strict validation, result CSV export/read-back, and the wall-clock / RSS benchmark harnesses. The pandapower comparison remains a recorded FAIL and is not claimed as second-implementation evidence. Earlier `0.2.6` (2026-12-07) does not contain these; see the changelog for the per-version split.

## Planned (not implemented this round, not counted as delivered)

- Full three-phase four-wire model (per-phase loads between phase and neutral, neutral modelled segment by segment); only the first-order neutral-point displacement exists today.
- Meshed / weakly meshed networks and multi-root (multi-source) distribution systems.
- Distributed generation (PV-type nodes) and reactive power limits.
- Newton-Raphson and continuation power flow (voltage collapse margin). The GitHub reference `Zcxssxx/gridflow` (not published to mooncakes) covers balanced positive-sequence NR; this project prioritizes the unbalanced distribution gap.
- IEEE 123 / 34 node standard cases, sparse storage, and large-scale networks.
- Closed-loop per-phase independent regulator controllers (PT/CT ratios and R+jX line-drop compensation conversion are implemented in `dist/ldc.mbt`, and a synthetic-feeder closed-loop driver in `dist/ldc_loop.mbt`; wiring the loop into the real profile, the minimum action interval and per-phase positioning are not); line shunt capacitance; and transformers spanning a second voltage base. Delta (line-voltage) loads are implemented and enabled in the IEEE 13 delta variant profile (the wye baseline is kept as a comparison baseline). Node shunt capacitors (phase-to-ground admittance) are supported; line shunt capacitance and JSON/CSV round-trip export of the shunt admittance are not yet. Gap layers per element class: `docs/VERIFICATION.md` §6.1.

## Validation and failure-path coverage

| Failure case | Returned value | Covered by |
|---|---|---|
| Single-phase: missing Slack | `Err(NoSlack)` | `model/validate_test.mbt` |
| Single-phase: more than one Slack | `Err(MultipleSlack(n))` | `model/validate_test.mbt` |
| Single-phase: duplicate bus id | `Err(DuplicateId(id))` | `model/validate_test.mbt` |
| Single-phase: unknown branch endpoint | `Err(UnknownEndpoint(k, id))` | `model/validate_test.mbt` |
| Single-phase: zero branch impedance | `Err(ZeroImpedance(k))` | `model/validate_test.mbt` |
| Single-phase: GS non-convergence | `Err(NotConverged(iter, dV))` | `solver/solver_test.mbt` |
| Three-phase: root missing | `Err(RootNotFound)` | `dist/dist_test.mbt` |
| Three-phase: duplicate node id | `Err(DuplicateNodeId(id))` | `dist/dist_test.mbt` |
| Three-phase: meshed (edges ≠ n−1) | `Err(NotRadial)` | `dist/dist_test.mbt` |
| Three-phase: disconnected graph | `Err(Disconnected(id))` | `dist/dist_test.mbt` |
| Three-phase: sweep non-convergence | `Err(NotConverged(iter, dV))` | `dist/dist_test.mbt` |

## Known limits and scope

- The three-phase side applies only to radial tree networks; meshed and weakly meshed networks need separate handling and are currently rejected.
- The three-phase side is three-wire: branch coupling is a 3×3 phase impedance matrix; the neutral conductor does not enter the power-flow iteration and appears only as a post-processing neutral-point displacement. ZIP static loads (constant power / current / impedance) are included.
- No sparse storage; dense matrices are used as node count grows, so this is not aimed at large-scale systems.
- The single-phase side targets small networks with mild parameters; high R/X ratios or near-singular cases may fail to converge and return a structured error.
- The complex-number type is a lightweight record defined in this library, covering only the operations needed by the solver; it does not aim for a complete general math library.
- Feeding an unvalidated topology straight into `solver/flow.mbt` or `ybus/ybus.mbt` aborts on an out-of-bounds index; this is a caller-contract violation, not a recoverable solver path. Callers should validate via `build_topology` first, or use `solve_validated`.

## Duplicate-check status (measured 2026-11-09)

- `moon search loadflow`: no module found.
- `moon search power`: hits `SupremeHuaji/MoonElec@0.1.0`, an electrical-engineering formula library (circuits, three-phase power, transformers, motors, signal and control). It is a formula collection with no network topology, Ybus assembly, or iterative power-flow solving, and does not overlap this library.
- Public GitHub repository `Zcxssxx/gridflow` (https://github.com/Zcxssxx/gridflow , Apache-2.0): a MoonBit balanced positive-sequence AC power-flow library using polar-coordinate Newton-Raphson, PQ/PV/slack, a MATPOWER case subset, and PGLib-OPF 14/30/118 bus validation; it has not been published to mooncakes.io (`moon view Zcxssxx/gridflow` returns 404 and `moon search gridflow` has no hit). It targets the **balanced positive-sequence** direction, distinct from this library's three-phase unbalanced main line.
- Difference: this library's main line is **three-phase unbalanced distribution** (per-phase independent loads, 3x3 mutual-coupled impedance, radial backward/forward sweep); gridflow explicitly excludes unbalanced distribution models. The single-phase GS part serves only as a comparison baseline, not the main selling point.

## License

MIT; see `LICENSE`.

Actual served constant-power demand is available through `served_load_demand_active(net, result)`. `load_demand_active(net)` retains nominal demand semantics. `load_demand_active_zip` now excludes disconnected phases using the supply masks stored by the solver, including upstream outages. Use a result from the same network.
