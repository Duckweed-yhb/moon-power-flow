#!/usr/bin/env python3
"""Dump the OpenDSS snapshot of the full official IEEE 13-bus reference case.

This script compiles ``cases/ieee13/IEEE13-official.dss`` (transcribed from the
EPRI OpenDSS ``IEEE13Nodeckt.dss`` command text) and prints per-bus per-phase
pu voltage magnitude / angle in the same line formats as ``examples/ieee13_demo``:

- ``bus a b c``  : pu magnitude, missing phase -> 0
- ``ang bus a_rad b_rad c_rad`` : angle in radians (OpenDSS native frame)

It also prints regulator tap positions and capacitor states for the record.

Scope: this is an OpenDSS-only reference snapshot. The MoonBit kernel does not
model regulator controllers, shunt capacitors, delta loads or the multi-base
633->634 transformer (see docs/VERIFICATION.md §6.1), so this output is NOT
compared against the MoonBit demo by the ``check_*_opendss.py`` scripts.
"""

from __future__ import annotations

import math
import pathlib
import sys

import opendssdirect as dss

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODEL = ROOT / "cases" / "ieee13" / "IEEE13-official.dss"


def main() -> int:
    dss.Text.Command("compile " + str(MODEL.resolve()))
    if not dss.Solution.Converged():
        raise RuntimeError("OpenDSS did not converge on the official reference case")

    buses = dss.Circuit.AllBusNames()
    for bus in buses:
        dss.Circuit.SetActiveBus(bus)
        nodes = dss.Bus.Nodes()
        mag = [0.0, 0.0, 0.0]
        ang = [0.0, 0.0, 0.0]
        pairs = dss.Bus.puVmagAngle()
        for node, mag_v, ang_deg in zip(nodes, pairs[0::2], pairs[1::2]):
            if node in (1, 2, 3):
                mag[node - 1] = mag_v
                ang[node - 1] = math.radians(ang_deg)
        print(bus + " " + " ".join(f"{v:.12f}" for v in mag))
        print("ang " + bus + " " + " ".join(f"{v:.12f}" for v in ang))

    print("--- regulator taps ---")
    for name in dss.RegControls.AllNames():
        dss.RegControls.Name(name)
        print(f"{name} tap={dss.RegControls.TapNumber()}")

    print("--- capacitors ---")
    for name in dss.Capacitors.AllNames():
        dss.Capacitors.Name(name)
        print(f"{name} kvar={dss.Capacitors.kvar()} states={dss.Capacitors.States()}")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"Official IEEE 13 dump failed: {error}", file=sys.stderr)
        raise SystemExit(1)
