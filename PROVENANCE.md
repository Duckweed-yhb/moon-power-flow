# Provenance and licensing

This file records where the code, the design references, and the test data of
`moon-power-flow` come from.

## Origin of the source code

All MoonBit source under `dist/`, `model/`, `ybus/`, `solver/`, `cases/`, and
`examples/` was written for this project. No source file was copied from another
project.

## Design references

| Reference | Licence | What was taken |
|---|---|---|
| Public power-system textbooks (backward/forward sweep, nodal impedance, per-unit conventions) | — | The algorithm and the modelling conventions. Implemented independently. |
| `Zcxssxx/gridflow` | Apache-2.0 | Scope comparison only: it is a balanced positive-sequence NR solver and its README excludes unbalanced distribution models. No code, data, or test case copied. |
| `SupremeHuaji/MoonElec` | Apache-2.0 | Scope comparison only: it is a formula collection without network topology or iterative solving. No code copied. |

Neither project's source was read into this repository. The differentiation is
documented in the README's "查重状态" section.

## Test data

- `dist/fixtures_test.mbt` uses expected values produced by
  `scripts/gen_dist_fixtures.py`, an in-house Python script that implements the
  same backward/forward sweep independently of the MoonBit library.
- `scripts/check_combo_reference.py` computes independent reference voltages for the transformer and open-phase case. It solves the connected buses’ complex current-balance equations by Newton iteration with a real finite-difference Jacobian. `dist/combo_test.mbt` checks the MoonBit sweep against those values. The reference uses Python’s standard library and the published parameters from `dist/cases.mbt`.
- `cases/ieee4/4Bus-YY-Bal.DSS` is a compact transcription of EPRI OpenDSS's IEEE 4-bus Y-Y balanced test case (`Distrib/IEEETestCases/4Bus-YY-Bal`, BSD-3-Clause project). `scripts/check_ieee4_opendss.py` executes OpenDSSDirect 0.9.4 and compares 12 bus-phase voltage magnitudes with the MoonBit series-element model; `scripts/check_ieee4_tap_opendss.py` compares the tap 1.05 variant the same way.
- `cases/ieee13/IEEE13-series-profile.dss` is a documented derivative validation profile from `tshort/OpenDSS`'s `Distrib/IEEETestCases/13Bus/IEEE13Nodeckt.dss` (BSD-3-Clause). It retains the official series impedance matrices, line lengths, phase layout, selected loads and the two shunt capacitor banks (cap1 600 kvar@675, cap2 100 kvar@611.3), while explicitly bypassing unsupported regulators and the 634 transformer; the 671/646/692 delta loads are represented as equal-total-power wye equivalents in this baseline profile; line shunt capacitance remains omitted. `cases/ieee13/README.md` records every transformation; `scripts/check_ieee13_opendss.py` compares the 32 energized bus-phase magnitudes against OpenDSSDirect 0.9.4, and `scripts/check_ieee13_angles_opendss.py` compares the same 32 per-phase angles after shifting the OpenDSS source 30° offset back to the MoonBit root reference.
- `cases/ieee13/IEEE13-series-delta.dss` is the delta-connection variant of the same derivative profile: topology, line matrices, shunt capacitors and wye loads match `IEEE13-series-profile.dss`; 671 (three-phase), 646 (b-c branch) and 692 (c-a branch) are connected per official `conn=delta`, and both sides flatten load characteristics to constant PQ (model=1). `scripts/check_ieee13_delta_opendss.py` compares the 32 energized bus-phase magnitudes and angles against OpenDSSDirect 0.9.4; the wye baseline profile is retained as a comparison baseline.
- `cases/ieee13/IEEE13-series-xfm1.dss` and `cases/ieee13/IEEE13-series-xfm1-delta.dss` are the cross-base variants of the same derivative profiles: they add bus 634 and the 633→634 xfm1 transformer plus the three 634 wye loads, with the nameplate copied verbatim from the official ledger (`buses=[633,634] conns=[wye,wye] kVs=[4.16,0.48] kVAs=[500,500] XHL=2.0 %Rs=[0.55,0.55] taps=[1,1]`). `%Rs` is a per-winding value, so the total series resistance is 1.1%; this was confirmed by probing the compiled OpenDSS circuit, and it corrects an earlier ledger note in this repository that read 0.55% as the total. Both sides declare two voltage zones (`Set VoltageBases=[4.16, 0.48]`) sharing a 5000 kVA capacity base. `scripts/check_ieee13_xfm1_opendss.py` runs both variants against OpenDSSDirect 0.9.4, comparing 35 energized bus-phase magnitudes and angles plus a unit-independent 634 kV LN readout.
- `cases/ieee13/IEEE13-official.dss` and `cases/ieee13/IEEE13-official.snapshot.txt` are a reference transcription of EPRI OpenDSS's `Distrib/IEEETestCases/13Bus/IEEE13Nodeckt.dss` (BSD-3-Clause). The element command text was cross-checked against the dss-extensions official export JSON and the Saving notebook; regulator/RegControl parameters, capacitor kvar/kV, delta load bus-phase/kV/kW/kvar/model and the xfm1 rating are copied verbatim, not estimated. `scripts/dump_ieee13_official.py` compiles and solves it under OpenDSSDirect 0.9.4 and dumps per-bus per-phase pu magnitude/angle; this is an OpenDSS-side ledger only and is not compared against the MoonBit simplified profile (gap layers in `docs/VERIFICATION.md` §6.1).
- `scripts/bench_memory_rss.ps1` is an in-house host-side sampler that reads the native child process `WorkingSet64` in a tight loop; it records peak and last resident set size and sample count. No third-party memory profiler is bundled.
- `cases/ieee33/case33bw.json` is the Baran & Wu 33-bus distribution feeder exported from `pandapower.networks.case33bw()` (pandapower 3.5.6, BSD-3-Clause). The file records `source` (package, version, call) and that solver's own solution under `pandapower_solution`; `dist/case33.mbt` is generated from the fixture by a fixed formula (`Z_base = 12.66²/10` Ω, per-phase `S_pu = (P+jQ)/10`), so no value was hand-copied. `scripts/check_ieee33_pandapower.py` compares per-bus voltages and losses against that stored solution; this is the same-input / same-equation layer defined in `docs/VERIFICATION.md` §3.0 and detailed in §3.7, and it is not merged with the IEEE 13 known difference.
- `pandapower` 3.5.6 runs inside a session-local venv (Python 3.13.5, numpy 2.4.6, pandas 2.3.3). `scripts/check_ieee13_pandapower.py` reconstructs the IEEE 13 wye baseline in `runpp_3ph`. The first revision took the phase self impedance as the positive-sequence impedance; deriving `z1`/`z0` from the 3x3 phase matrix instead cuts the local residual from 7.828e-2 to 1.236e-2 pu (angle 3.841° → 0.548°). That is still outside the OpenDSS tolerance, so the comparison is reported as a documented known difference with its magnitude and per-bus sign structure, NOT as a second-implementation evidence point, and no OpenDSS result is used as a pandapower substitute. Attribution is listed in `docs/VERIFICATION.md` §3.2 / §6.2.
- `dist/closed_form_test.mbt` uses a closed-form solution derived from the
  two-node quadratic equation; the derivation is written in the test file.
- The built-in cases (`dist/cases.mbt`, `cases/case_three_bus.mbt`) are authored
  for this repository. They are not MATPOWER or PGLib data.
- No third-party capture, corpus, or dataset is included.

## AI assistance

AI coding tools were used for package scaffolding, test drafts, and
documentation drafts. The choice of topic (three-phase unbalanced distribution
instead of balanced positive-sequence), the differentiation analysis, the
topology validation rules, and the fixture parameters were done by the author.
AI-generated tests were checked against the textbook formulas before being kept.

## Identity

All commits are authored by the GitHub account `Duckweed-yhb`, the same person
who registered the project. No other person's name, account, or identity is used.

## Licence

MIT. See `LICENSE`.
