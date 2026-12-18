#!/usr/bin/env python3
"""Does Industrialization Overdrive's parent surface exist at this pin?

Industrialization Overdrive is an add-on: its five families bind to Modern
Industrialization's *machine framework* — a multiblock shell, coil-keyed batch
tiers, parent recipe types, parent blocks/items/fluids and the parent's upgrade
slot. AGENTS.md (ruling 2026-11-21, "An add-on needs the parent's *surface*, not
its status") requires that surface to be checked before any code is written.

This script is the check, and it is reproducible: it greps the parent port's
shipped tree and the pinned SDK's api-source for every name the add-on binds to,
and answers `present` / `ABSENT` per symbol with the file count it found.

    python3 ports/industrialization_overdrive/tools/parent_surface.py
    python3 ports/industrialization_overdrive/tools/parent_surface.py --json

Exit 0 when every required symbol is present, 1 when any is absent (the port is
blocked).
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
PARENT = ROOT / "ports/modern_industrialization"
# The campaign pin's SDK store ships its api-source unpacked as `crates/`
# (`ports/_shared/sdk/<pin7>/crates`); the older layout kept a copy at
# `api-source/crates`. Use whichever exists.
PIN = "7ec3f5b"
SDK = next(
    (p for p in (ROOT / f"ports/_shared/sdk/{PIN}/crates",
                 ROOT / f"ports/_shared/sdk/{PIN}/api-source/crates") if p.is_dir()),
    ROOT / f"ports/_shared/sdk/{PIN}/crates",
)
UPSTREAM = ROOT / "ports/_shared/upstream/industrialization_overdrive"

# Every `modern_industrialization:` id the add-on's own jar names, with where it
# names it. Provenance: the recipe/tag/data-map JSONs in the jar
# (`data/industrialization_overdrive/**`), the block models, and upstream's
# Java at tag 1.14.0 (`src/main/java/**`), all read for this inventory.
PARENT_IDS = [
    ("modern_industrialization:assembler", "recipe type + item: vajra, multi_processing_array"),
    ("modern_industrialization:electronic_circuit", "terminal + upgrade_stacker + pyrolyse_oven recipes"),
    ("modern_industrialization:advanced_machine_hull", "pyrolyse_oven recipe"),
    ("modern_industrialization:bronze_plated_bricks", "pyrolyse_oven shell + casing"),
    ("modern_industrialization:coke_oven", "pyrolyse_oven recipe + proxied recipe type"),
    ("modern_industrialization:cupronickel_wire_magnetic", "pyrolyse_oven recipe"),
    ("modern_industrialization:solid_titanium_machine_casing", "multi_processing_array shell + recipe"),
    ("modern_industrialization:titanium_machine_casing_pipe", "multi_processing_array shell"),
    ("modern_industrialization:processing_unit", "multi_processing_array recipe"),
    ("modern_industrialization:large_advanced_motor", "multi_processing_array recipe"),
    ("modern_industrialization:advanced_motor", "vajra recipe"),
    ("modern_industrialization:digital_circuit", "vajra recipe"),
    ("modern_industrialization:turbo_upgrade", "vajra recipe + batch upgrade slot"),
    ("modern_industrialization:overdrive_module", "vajra recipe"),
    ("modern_industrialization:sodium_battery", "vajra recipe"),
    ("modern_industrialization:diesel_mining_drill", "vajra recipe"),
    ("modern_industrialization:diesel_chainsaw", "vajra recipe"),
    ("modern_industrialization:cupronickel_coil", "pyrolyse_oven_tier data map (batch 8, cost x1.0)"),
    ("modern_industrialization:kanthal_coil", "pyrolyse_oven_tier data map (batch 32, cost x0.75)"),
    ("modern_industrialization:fusion_reactor", "multi_processing_array blacklist tag"),
    ("modern_industrialization:creosote", "pyrolyse_oven fluid output (1,000 mB a run)"),
    ("modern_industrialization:cryofluid", "vajra assembler fluid input (1,000 mB)"),
    ("modern_industrialization:machine", "block model loader (casing + overlay model)"),
]

# The parent *behaviour* each family binds to. `where` says which tree must carry
# it; `required` is what the family cannot exist without. A surface the pin does
# have is listed too, so the matrix shows what is *not* the reason for the
# verdict (a reader can then see the gap is the parent, not the platform).
SURFACES = [
    # (family, symbol, kind, where, pattern, required)
    ("pyrolyse oven + multi processing array", "multiblock shell (ShapeTemplate / SimpleMember / HatchFlags)",
     "sdk", SDK, r"multiblock|Multiblock", True),
    ("pyrolyse oven + multi processing array", "any multiblock surface at all",
     "parent", PARENT, r"ShapeTemplate|SimpleMember|HatchFlags|ShapeMatcher|MultiblockMachineBlockEntity", True),
    ("pyrolyse oven + multi processing array", "hatches (HatchTypes / HatchBlockEntity) in the parent",
     "parent", PARENT, r"HatchTypes|HatchBlockEntity|HatchFlags", True),
    ("pyrolyse oven", "coil-keyed batch tier of the parent (data map on a parent block)",
     "parent", PARENT, r"cupronickel_coil|kanthal_coil|PYROLYSE|data_maps", True),
    ("pyrolyse oven", "MachineRecipeType / ProxyableMachineRecipeType in the parent",
     "parent", PARENT, r"MachineRecipeType|ProxyableMachineRecipeType|MIMachineRecipeTypes", True),
    ("pyrolyse oven", "a mod-registered *machine* recipe kind in the SDK",
     "sdk", SDK, r"MachineRecipe|machine_recipe", True),
    ("upgrade stacker", "the parent's upgrade slot (UpgradeComponent / SlotPanel)",
     "parent", PARENT, r"UpgradeComponent|SlotPanel", True),
    ("vajra", "the parent's DynamicToolItem",
     "parent", PARENT, r"DynamicToolItem", True),
    ("vajra", "a player's block break speed is hookable in the SDK (present: the vajra's speed modes are not what blocks it)",
     "sdk", SDK, r"player_break_speed", False),
    ("multiblock builder", "a client->server action path for a keybind",
     "sdk", SDK, r"send_to_server|client_action|action_request", True),
    ("multiblock builder", "the parent's shape matching the builder walks",
     "parent", PARENT, r"ShapeTemplate|ShapeMatcher|SimpleMember", True),
    # What the pin *does* offer: a mod may declare its own fluid and give a block
    # entity tanks. It cannot declare one in another mod's namespace, which is
    # what `modern_industrialization:creosote` would need — that is the ID check
    # in the table above, not a missing API.
    ("pyrolyse oven (by-product)", "a mod may declare a tank-only fluid of its own",
     "sdk", SDK, r"declare_fluid|ModFluidTanks|block_fluids", False),
]
for _fam, _sym, _kind, _where, _pattern, _req in list(SURFACES):
    if _kind == "sdk" or _kind == "parent":
        SURFACES.append((_fam, f"{_sym} — the add-on's own use of it", "jar", None, _pattern, False))

# The pack's jar is the evidence for *why* each symbol is in the list, and it
# stays on disk (`licence-cache/`), so the provenance column is reproducible
# without the upstream clone.
JAR = ROOT / "ports/_shared/licence-cache/industrialization_overdrive-1.14.0+1.21.1.jar"


def jar_hits(pattern: str) -> list[str]:
    """Text entries of the jar (data, assets, mods.toml, guide book) naming `pattern`."""
    import zipfile

    if not JAR.is_file():
        return []
    found: list[str] = []
    with zipfile.ZipFile(JAR) as zf:
        for name in zf.namelist():
            if not name.endswith((".json", ".toml", ".md", ".mcmeta", ".cfg")):
                continue
            text = zf.read(name).decode("utf-8", "replace")
            if re.search(pattern, text):
                found.append(name)
    return found


def hits(where: Path, pattern: str) -> list[str]:
    """Files in `where` whose shipped code (not a comment) matches `pattern`."""
    if not where.is_dir():
        return []
    out = subprocess.run(
        # Only shipped files count: a name in a port's `notes.md`/`FINDINGS.md`
        # prose is a *claim* about upstream, never a registered surface.
        ["grep", "-rnE", pattern, str(where), "--include=*.rs", "--include=*.java",
         "--include=*.json", "--include=*.toml",
         "--exclude-dir=target", "--exclude-dir=.horizon"],
        capture_output=True, text=True).stdout.splitlines()
    hits: list[str] = []
    for line in out:
        path, _, rest = line.partition(":")
        _, _, text = rest.partition(":")
        stripped = text.lstrip()
        # A doc/inline comment naming a parent class is not a surface the game
        # can call: `/// The item input slot (MachineRecipeType.MACERATOR…)`.
        if stripped.startswith("//") or stripped.startswith("*") or stripped.startswith("/*"):
            continue
        found = re.search(pattern, text)
        if found and "//" in text[: found.start()]:
            continue
        rel = str(Path(path).relative_to(ROOT))
        if rel not in hits:
            hits.append(rel)
    return hits


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args()

    rows = []
    for ident, why in PARENT_IDS:
        found = hits(PARENT, re.escape(ident))
        rows.append({"symbol": ident, "kind": "parent-id", "used_by": why,
                     "required": True, "found": found, "present": bool(found)})
    for family, symbol, kind, where, pattern, required in SURFACES:
        if kind == "jar":
            continue
        found = hits(where, pattern)
        rows.append({"symbol": symbol, "kind": kind, "used_by": family,
                     "required": required, "found": found, "present": bool(found)})

    own = []
    for family, symbol, kind, _where, pattern, _required in SURFACES:
        if kind != "jar":
            continue
        own.append({"symbol": symbol, "used_by": family, "found": jar_hits(pattern)})

    missing = [r for r in rows if r["required"] and not r["present"]]
    if args.json:
        print(json.dumps({"sdk": str(SDK.relative_to(ROOT)), "rows": rows,
                          "own_use": own, "blocked": bool(missing)}, indent=1))
    else:
        print(f"parent tree: {PARENT.relative_to(ROOT)} (ledger status: ported-partial)")
        print(f"SDK:         {SDK.relative_to(ROOT)} (pin {PIN})\n")
        print(f"{'symbol':72} {'required':8} {'present':8} found")
        print("-" * 118)
        for row in rows:
            mark = "present" if row["present"] else "ABSENT"
            need = "yes" if row["required"] else "—"
            first = row["found"][0] if row["found"] else ""
            print(f"{row['symbol'][:72]:72} {need:8} {mark:8} {first}")
        print("\nthe add-on's own use of the same names (provenance, not a verdict; the jar\nholds data/assets only, so a Java-only name such as `HatchTypes` has 0 jar hits\nby construction — FINDINGS.md cites the class that uses it):")
        for row in own:
            print(f"  {row['symbol'][:88]:88} {len(row['found'])} file(s)")
        print(f"\nrequired: {sum(1 for r in rows if r['required'])}; "
              f"present: {sum(1 for r in rows if r['required'] and r['present'])}; "
              f"ABSENT: {len(missing)}")
        if missing:
            print("\nBLOCKED on:")
            for row in missing:
                print(f"  - {row['symbol']}  ({row['used_by']})")
        else:
            print("\nno required symbol is absent")
    return 0 if not missing else 1


if __name__ == "__main__":
    sys.exit(main())
