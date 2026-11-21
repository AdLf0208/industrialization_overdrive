# Validation — the SDK ladder (slice 1, 2026-11-22)

The `.hmod` ladder at the campaign pin, nightly
`0a875da91dbb0fdcb7ba8c42c11341aa229af51a` / mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0`,
package **0.1.0**, built by **`launcher@0.2.92`**.

Every step ran through `ports/tools/build-slot.sh` (`--job W1-industrialization_overdrive`,
`BUILD_LOCAL=1`: the second box has no SDK, no `wasm32-unknown-unknown` target and not the SDK
toolchain), `CARGO_INCREMENTAL=0`, no `--target-dir`, no private slot directory.

| Step | Command | Result |
|---|---|---|
| pure core (red) | `cargo test --offline` with the tests and no implementation | **133 errors**, exit 101 — `sdk-test-red.log` |
| pure core | `cargo test --offline` | **26 passed; 0 failed** — `sdk-test.log` |
| lints | `cargo clippy --offline --all-targets -- -D warnings` | exit 0, 0 warnings — `sdk-clippy.log` |
| format | `cargo fmt --check` | clean |
| package build | `cargo horizon-mod build` (twice, `rm -f Cargo.lock` before each) | byte-identical (`cmp`), no packed `Cargo.lock` — `sdk-build.log` |
| package shape | `cargo horizon-mod check industrialization_overdrive.hmod` | exit 0, **49,707 B**, SHA-256 `cc3125fe89bc197c5ed30332871c6fbbd226aefe78a8e13ef62e4dae5ee3cbef`, **21 entries**, `0.1.0 (native-mod, format native-1/0a875da…/e59da909…, for 26.3)` — `sdk-check-artifact.log` |
| forward fit | `cargo horizon-mod fits industrialization_overdrive.hmod --build 0a875da` | `0a875da  made for`, exit 0 — `sdk-fits.log` |
| forward fit (a later build) | `cargo horizon-mod fits industrialization_overdrive.hmod --build 0b14f8a` | `0b14f8a  fits`, exit 0 — `sdk-fits.log` |
| package gate | `python3 ports/tools/verify-sdk-package.py industrialization_overdrive` | **1/1** |
| API surface | `cargo horizon-mod check` | 358 API items (4 Part kinds, 1 capability, 84 fields or variants, 12 hooks, 23 hook arguments, 2 macros, 114 methods, 27 traits, 91 types) |
| in-game game | `tools/build-two-mod.sh rebuild` | `Compiling industrialization_overdrive (1 of 2)` + `modern_industrialization (2 of 2)`, `native-0a875da-…` → `~/.cache/horizon-e2e/0a875da/industrialization_overdrive-two-mod/` — `industrialization_overdrive-e2e/two-mod-build.log` |
| in-game (modded) | `tools/e2e.sh` on that game | **PASS** + `EXIT:0`, legs A–H — `industrialization_overdrive-e2e/e2e-launcher-two-mod-full.log` (the run's stdout + the guard's tail buffer, both raw files kept beside it) |
| in-game (control) | the same command with `GAME=$CONTROL_GAME` | **FAIL** + `EXIT:1` — `e2e-control.log` (`block(8,101,0) = minecraft:air`, the id is unknown without the package) |
| fail-capability | `SELFTEST=1` (inverts "a broken shell froze the run") | **FAIL** + `EXIT:1` — `e2e-selftest.log` (`SELFTEST: the frozen run did not advance`) |
| log gate | `python3 ports/tools/check-e2e-logs.py industrialization_overdrive-e2e --strict` | logs=9 ok=9, 0 missing-exit, 0 bad-exit |
| skills gate | `python3 ports/tools/check-skills.py --notes ports/industrialization_overdrive --strict` | PASS |
| parent surface | `python3 ports/industrialization_overdrive/tools/parent_surface.py` | **9/33 present** (was 0/33), exit 1 — the 24 still absent are the other four families' ids plus three Java class surfaces this port implements itself — `parent-surface-matrix-slice1.log` |

## The in-game legs (transcript in the mirror log)

```
== A: the controller alone is unformed and names the 33 missing members ==
  block(8,101,0) = industrialization_overdrive:pyrolyse_oven
  ... formed false, missing 33, hatches 0 []
== B: 17 bricks + 16 cupronickel coils + three hatches form the oven ==
  shell(8,101,0) = 33 members (3 hatches)
  ... formed true, missing 0, hatches 3 [bronze_item_input_hatch, lv_energy_input_hatch, bronze_item_output_hatch],
      tier cupronickel (batch 8, x1), recipes own 1 + proxied 2
== C: 4 logs + exactly 12,800 FE through the hatches make 5 charcoal ==
  has(8,101,0) minecraft:oak_log x4: ok          (through the input hatch, the pump moved them)
  set_energy(9,100,0) = 12800 FE
  has(9,102,3) minecraft:charcoal x5: ok         (through the output hatch)
  ... 0/32000 FE, progress 0/1000                (12,800 FE spent to the last FE)
== D: 12,780 FE (2 EU short) makes NO charcoal ==
  ... 0/32000 FE, progress 998/1000, active …charcoal_from_logs   (stalled one tick short)
== E: a broken coil unforms the oven and freezes the run; a brick is not a coil ==
  progress before the pause: 337, after 120 ticks: 337
  block(9,101,1) = modern_industrialization:bronze_plated_bricks → formed false, missing 1
  block(9,101,1) = modern_industrialization:cupronickel_coil → formed true, missing 0
  has(9,102,3) minecraft:charcoal x5: ok          (the paused run finished, energy 0)
== H: the kanthal tier — a 1.5 EU/t coke run paid by exactly 9,000 FE ==
  ... formed true, missing 0, hatches 3 …, tier kanthal (batch 32, x0.75)
  has(8,101,12) minecraft:coal x1: ok
  set_energy(9,100,12) = 9000 FE
  has(9,102,15) modern_industrialization:coke x1: ok
  ... 0/32000 FE, progress 0/1000                (2 EU/t x 0.75 = 1.5 EU/t = 15 FE/t x 600)
== F: the recipe kinds are read back by type — own 1 + proxied 2 ==
  industrialization_overdrive:pyrolyse_oven: own 1 + proxied 2 (3 recipes)
  modern_industrialization:coke_oven/coke: 1 x minecraft:coal -> 1 x modern_industrialization:coke, 2 EU/t, 600 ticks
  industrialization_overdrive:pyrolyse_oven/charcoal_from_logs: 4 x #minecraft:logs_that_burn -> 5 x minecraft:charcoal, 8 EU/t, 160 ticks
== G: the block is given, placed and read back; an unknown id is refused ==
  give(pyrolyse_oven) = {"given":2,"ok":true}
  give(no_such_item) = {"error":"unknown item industrialization_overdrive:no_such_item"}
  block(3,101,2) after an unknown id = 'minecraft:air'
PASS: the pyrolyse oven forms from the parent's blocks, runs the jar recipe through an energy hatch, and freezes on a broken shell
EXIT:0
```

## What the numbers prove

- The **shell is the artefact's**: 33 members, `formed true, missing 0, hatches 3` on a shape of 17
  bronze-plated bricks + 16 cupronickel coils + one `lv_energy_input_hatch` and two bronze item
  hatches; `missing 33` with the controller alone; `missing 1` with one coil broken; still
  `missing 1` with a **brick** where the coil belongs (the shell is block-specific per layer).
- The **run is the jar's**: 4 oak logs (taken through the input hatch's capability, moved into the
  run by the pump) and exactly **12,800 FE** (8 EU/t × 160 t × 10 FE/EU) through the **energy
  hatch** produce **5 charcoal** in the output hatch, leaving the controller, the energy hatch and
  both item hatches empty. No other path can produce that: the harness never touched the
  controller.
- The **short fill is a real differential**: 12,780 FE reaches `998/1000` and stalls with 0 FE and
  no charcoal.
- The **broken shell freezes the run**: progress does not move for 120 ticks while `formed false`,
  and the same run finishes after the coil is put back — so the pause is a pause, not a cancel.
- The **tier is the coil's**: the kanthal shell reads `batch 32, x0.75` and a coke recipe costs
  exactly 9,000 FE (1.5 EU/t × 600 t) — the ×0.75 multiplier, not a rounded 2 EU/t.
- The **proxied kind resolves across packages**: `recipes_of_type("modern_industrialization:coke_oven")`
  answers the parent's two recipes inside *this* package, beside this package's own file read from
  its own kind — `own 1 + proxied 2`.
