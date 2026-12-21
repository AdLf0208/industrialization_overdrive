#!/usr/bin/env python3
"""Craft this package's machines in a crafting table from the jar's own shaped recipes.

Called by tools/e2e.sh (leg O) with the open game's socket, the control
client, the crafting table's position and the recipe to prove. It gives
exactly the jar's nine ingredients, opens the table, places them at the
pattern's positions (slots 100..108 row-major, result 200), and asserts:

1. the result slot is exactly one of the recipe's result item;
2. taking it leaves the grid empty and consumes every ingredient: the
   inventory holds one result and none of the given ingredient stacks is left
   (the MPA's inventory is read through vanilla's `/data get entity @s Inventory`);
3. the differential: the same placement with one key ingredient swapped for a
   stick makes nothing - it is the recipe that matched, not the items.

With SHOT_DIR set, the frame showing the result in the crafting table is saved
there (the pin renders only offscreen, which is why the harness launches with
`--offscreen`).

The mode argument inverts the positive assertion for a SELFTEST run:

  craft_check.py SOCK CTL X Y Z 0     [oven|mpa]   # the real assertions
  craft_check.py SOCK CTL X Y Z craft [oven|mpa]   # inverted: exit 0 iff the machine WAS made

In the inverted mode the table is expected to make the machine; the harness
then reports the SELFTEST failure itself. Exits 1 on any mismatch, and every
ctl call is bounded (a wedged game fails the leg instead of hanging it).
"""
import json
import os
import re
import subprocess
import sys

GRID = list(range(100, 109))  # the 3x3 grid, row-major
RESULT = 200
CALL_TIMEOUT_S = 120  # a wedged game must fail the leg, not hang the run

# The jar's two shaped recipes, carried as data in this package:
#   machines/pyrolyse_oven/craft.json           MCM/OHO/BCB -> 1 pyrolyse_oven
#   machines/multi_processing_array/craft.json  ADA/CSC/ADA -> 1 multi_processing_array
# `swap` is the differential: one ingredient of that glyph replaced by a stick.
RECIPES = {
    "oven": {
        "pattern": ["MCM", "OHO", "BCB"],
        "items": {
            "M": "modern_industrialization:cupronickel_wire_magnetic",
            "C": "modern_industrialization:electronic_circuit",
            "O": "modern_industrialization:coke_oven",
            "H": "modern_industrialization:advanced_machine_hull",
            "B": "modern_industrialization:bronze_plated_bricks",
        },
        "result": "industrialization_overdrive:pyrolyse_oven",
        "swap": ("C", "minecraft:stick"),
        "shot": "io-craft-result.png",
    },
    "mpa": {
        "pattern": ["ADA", "CSC", "ADA"],
        "items": {
            "A": "modern_industrialization:large_advanced_motor",
            "C": "modern_industrialization:solid_titanium_machine_casing",
            "D": "modern_industrialization:processing_unit",
            "S": "modern_industrialization:assembler",
        },
        "result": "industrialization_overdrive:multi_processing_array",
        "swap": ("D", "minecraft:stick"),
        "shot": "io-mpa-craft-result.png",
    },
}


def layout(pattern):
    """The pattern's grid slots and ingredient counts, glyph by glyph."""
    placement, amounts = {}, {}
    for row, glyphs in enumerate(pattern):
        for col, glyph in enumerate(glyphs):
            placement.setdefault(glyph, []).append(100 + row * 3 + col)
            amounts[glyph] = amounts.get(glyph, 0) + 1
    return placement, amounts


def main():
    sock, ctl, x, y, z = sys.argv[1:6]
    mode = sys.argv[6] if len(sys.argv) > 6 else "0"
    which = sys.argv[7] if len(sys.argv) > 7 else "oven"
    recipe = RECIPES[which]
    placement, amounts = layout(recipe["pattern"])
    machine = recipe["result"]
    shot_dir = os.environ.get("SHOT_DIR", "")

    def run(*args):
        print(f"  ctl {' '.join(args)}", file=sys.stderr)
        try:
            out = subprocess.run([ctl, "--socket", sock, *args], text=True,
                                 capture_output=True, timeout=CALL_TIMEOUT_S)
        except subprocess.TimeoutExpired:
            raise SystemExit(f"ctl {' '.join(args)} timed out after {CALL_TIMEOUT_S}s")
        try:
            return json.loads(out.stdout)
        except json.JSONDecodeError:
            raise SystemExit(f"ctl {' '.join(args)}: {out.stdout}{out.stderr}")

    def wait(ticks=4):
        run("wait", str(ticks))

    def slots():
        screen = run("screen")
        if "slots" not in screen:
            raise SystemExit(f"no menu is open: {screen}")
        return screen["slots"]

    def find(slot_id):
        for slot in slots():
            if slot.get("slot") == slot_id:
                return slot
        raise SystemExit(f"slot {slot_id} is not in the open menu: {slots()}")

    def find_item(item):
        for slot in slots():
            if slot.get("item") == item:
                return slot["slot"]
        raise SystemExit(f"missing ingredient {item} in the inventory: {slots()}")

    def open_table():
        # A non-block in the selected hand: right-clicking the table while holding
        # a block would place it beside the table instead of opening the menu.
        run("give", "minecraft:stick", "1")
        run("select", "minecraft:stick")
        run("look-at-block", x, y, z)
        wait()
        run("interact", x, y, z)
        wait(5)
        # The harness numbers the crafting grid 100..108 and the result 200; a
        # menu that agreed with neither would make every slot assertion a lie.
        missing = [slot_id for slot_id in GRID + [RESULT]
                   if not any(slot.get("slot") == slot_id for slot in slots())]
        if missing:
            raise SystemExit(f"the crafting menu lacks slots {missing}: {slots()}")

    def result():
        stack = find(RESULT)
        return stack if stack.get("item") else None

    def place(item, targets):
        source = find_item(item)
        run("click-slot", str(source))
        wait(1)
        for target in targets:
            run("click-slot", str(target), "right")
            wait(1)
        run("click-slot", str(source))
        wait(2)

    def setup(items):
        try:
            run("close")
        except SystemExit:
            pass  # no menu was open
        wait(3)
        run("command", "clear @s")
        for item, count in items:
            run("give", item, str(count))
        wait(3)
        open_table()

    def take_result():
        run("click-slot", str(RESULT))
        wait(5)
        # The result is on the cursor: put it into the first empty inventory
        # slot (never a grid slot, which would give it straight back).
        empty = [slot["slot"] for slot in slots()
                 if not slot.get("item") and slot.get("slot") not in GRID + [RESULT]]
        if not empty:
            raise SystemExit(f"no empty inventory slot for the crafted machine: {slots()}")
        run("click-slot", str(empty[0]))
        wait(5)

    def entity_data(path):
        """Vanilla's `/data get entity @s <path>` reply, waiting for a fresh one."""
        before = sum(1 for line in run("messages", "40").get("chat", [])
                     if "has the following entity data" in line)
        run("command", f"data get entity @s {path}")
        chat = []
        for _ in range(20):
            wait(3)
            chat = run("messages", "40").get("chat", [])
            hits = [line for line in chat if "has the following entity data" in line]
            if len(hits) > before:
                return hits[0].split("has the following entity data:", 1)[1].strip()
        raise SystemExit(f"no /data get entity reply for {path}: {chat[:3]}")

    failures = []

    # The real recipe, from exactly the jar's nine ingredients.
    given = [(item, amounts[glyph]) for glyph, item in recipe["items"].items()]
    setup(given)
    for glyph, targets in placement.items():
        place(recipe["items"][glyph], targets)
    got = result()
    print(f"the jar's {which} pattern ->", json.dumps(got))
    if mode == "craft":
        run("close")
        if got and got.get("item") == machine:
            print(f"the inverted assertion is hit: the table made {machine}")
            return
        print(f"the table did not make {machine}: {got}")
        raise SystemExit(1)
    if not got or got.get("item") != machine or got.get("count") != 1:
        failures.append(f"the jar's pattern did not craft one {machine}: {got}")
    else:
        if shot_dir:
            os.makedirs(shot_dir, exist_ok=True)
            shot = os.path.join(shot_dir, recipe["shot"])
            run("screenshot", shot)
            print("screenshot:", shot)
        take_result()
        counts = run("inventory").get("counts", {})
        if counts.get(machine) != 1:
            failures.append(f"the crafted machine did not reach the inventory: {counts.get(machine)}")
        left = {glyph: counts.get(item, 0) for glyph, item in recipe["items"].items()}
        if any(left.values()):
            failures.append(f"an ingredient was not consumed: {left}")
        grid = [find(slot_id) for slot_id in GRID]
        if any(slot.get("item") for slot in grid):
            failures.append(f"the crafting grid was not consumed: {grid}")
        if which == "mpa":
            # The brief's own read: vanilla's inventory NBT, not a mod readout.
            inventory = entity_data("Inventory")
            print("  /data get entity @s Inventory ->", inventory)
            entries = [e for e in re.findall(r"\{[^{}]*\}", inventory) if machine in e]
            if len(entries) != 1:
                failures.append(f"the inventory NBT holds {len(entries)} matching entries: {inventory}")
            elif not re.search(r"count: 1b?[,}]", entries[0]):
                failures.append(f"the held machine is not one: {entries[0]}")
        print(f"crafted one {which}; ingredients left {left}; grid empty")

    # The differential: one ingredient swapped for a stick makes nothing.
    swapped, stick = recipe["swap"]
    diff = [(item, amounts[glyph] - (1 if glyph == swapped else 0))
            for glyph, item in recipe["items"].items()]
    diff.append((stick, 1))
    setup(diff)
    for glyph, targets in placement.items():
        place(recipe["items"][glyph], targets)
    place(stick, [placement[swapped][-1]])
    got = result()
    print(f"one {swapped} swapped for a stick ->", json.dumps(got))
    if got is not None:
        failures.append(f"the wrong ingredient still crafted {got['item']}")

    run("close")
    if failures:
        for failure in failures:
            print(f"FAIL: {failure}", file=sys.stderr)
        raise SystemExit(1)
    print(f"craft PASS: the jar's {which} pattern makes one machine and consumes its "
          f"ingredients, and a wrong ingredient makes nothing")


if __name__ == "__main__":
    main()
