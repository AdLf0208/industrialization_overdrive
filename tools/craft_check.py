#!/usr/bin/env python3
"""Craft the pyrolyse oven in a crafting table from the jar's own shaped recipe.

Called by tools/e2e.sh (leg O) with the open game's socket, the control client
and the crafting table's position. It gives exactly the jar's nine ingredients,
opens the table, places them at the pattern's positions (MCM/OHO/BCB, slots
100..108 row-major, result 200), and asserts:

1. the result slot is exactly one `industrialization_overdrive:pyrolyse_oven`;
2. taking it leaves the grid empty and consumes every ingredient: the inventory
   holds one oven and none of the given ingredient stacks is left;
3. the differential: the same placement with one `electronic_circuit` swapped
   for a stick makes nothing - it is the recipe that matched, not the items.

With SHOT_DIR set, the frame showing the result in the crafting table is saved
there (the pin renders only offscreen, which is why the harness launches with
`--offscreen`).

The mode argument inverts the positive assertion for a SELFTEST run:

  craft_check.py SOCK CTL X Y Z 0       # the real assertions
  craft_check.py SOCK CTL X Y Z craft   # inverted: exit 0 iff the oven WAS made

In the inverted mode the table is expected to make the oven; the harness then
reports the SELFTEST failure itself. Exits 1 on any mismatch, and every ctl
call is bounded (a wedged game fails the leg instead of hanging it).
"""
import json
import os
import subprocess
import sys

GRID = list(range(100, 109))  # the 3x3 grid, row-major
RESULT = 200
CALL_TIMEOUT_S = 120  # a wedged game must fail the leg, not hang the run

# The jar's pattern MCM/OHO/BCB: each glyph and the slots it occupies.
PLACEMENT = {
    "M": [100, 102],
    "C": [101, 107],
    "O": [103, 105],
    "H": [104],
    "B": [106, 108],
}
ITEMS = {
    "M": "modern_industrialization:cupronickel_wire_magnetic",
    "C": "modern_industrialization:electronic_circuit",
    "O": "modern_industrialization:coke_oven",
    "H": "modern_industrialization:advanced_machine_hull",
    "B": "modern_industrialization:bronze_plated_bricks",
}
# What the recipe needs of each, exactly: one craft's worth, nothing spare.
AMOUNTS = {"M": 2, "C": 2, "O": 2, "H": 1, "B": 2}
OVEN = "industrialization_overdrive:pyrolyse_oven"


def main():
    sock, ctl, x, y, z = sys.argv[1:6]
    mode = sys.argv[6] if len(sys.argv) > 6 else "0"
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
            raise SystemExit(f"no empty inventory slot for the crafted oven: {slots()}")
        run("click-slot", str(empty[0]))
        wait(5)

    failures = []

    # The real recipe, from exactly the jar's nine ingredients.
    given = [(ITEMS[glyph], AMOUNTS[glyph]) for glyph in ("M", "C", "O", "H", "B")]
    setup(given)
    for glyph, targets in PLACEMENT.items():
        place(ITEMS[glyph], targets)
    got = result()
    print("the jar's pattern ->", json.dumps(got))
    if mode == "craft":
        run("close")
        if got and got.get("item") == OVEN:
            print("the inverted assertion is hit: the table made the oven")
            return
        print(f"the table did not make the oven: {got}")
        raise SystemExit(1)
    if not got or got.get("item") != OVEN or got.get("count") != 1:
        failures.append(f"the jar's pattern did not craft one {OVEN}: {got}")
    else:
        if shot_dir:
            os.makedirs(shot_dir, exist_ok=True)
            shot = os.path.join(shot_dir, "io-craft-result.png")
            run("screenshot", shot)
            print("screenshot:", shot)
        take_result()
        counts = run("inventory").get("counts", {})
        if counts.get(OVEN) != 1:
            failures.append(f"the crafted oven did not reach the inventory: {counts.get(OVEN)}")
        left = {glyph: counts.get(ITEMS[glyph], 0) for glyph in AMOUNTS}
        if any(left.values()):
            failures.append(f"an ingredient was not consumed: {left}")
        grid = [find(slot_id) for slot_id in GRID]
        if any(slot.get("item") for slot in grid):
            failures.append(f"the crafting grid was not consumed: {grid}")
        print(f"crafted one oven; ingredients left {left}; grid empty")

    # The differential: one circuit swapped for a stick makes nothing.
    setup([(ITEMS["M"], 2), (ITEMS["C"], 1), ("minecraft:stick", 1),
           (ITEMS["O"], 2), (ITEMS["H"], 1), (ITEMS["B"], 2)])
    for glyph, targets in PLACEMENT.items():
        place(ITEMS[glyph], targets)
    place("minecraft:stick", [107])
    got = result()
    print("one circuit swapped for a stick ->", json.dumps(got))
    if got is not None:
        failures.append(f"the wrong ingredient still crafted {got['item']}")

    run("close")
    if failures:
        for failure in failures:
            print(f"FAIL: {failure}", file=sys.stderr)
        raise SystemExit(1)
    print("craft PASS: the jar's pattern makes one oven and consumes its ingredients, "
          "and a wrong ingredient makes nothing")


if __name__ == "__main__":
    main()
