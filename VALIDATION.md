# Validation — the SDK ladder (0.1.2, review round two, 2026-11-23)

The `.hmod` ladder at the campaign pin, nightly
`0a875da91dbb0fdcb7ba8c42c11341aa229af51a` / mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0`,
package **0.1.2**, built by **`launcher@0.2.92`**.

Every step ran through `ports/tools/build-slot.sh` (`--job W1-industrialization_overdrive`,
`BUILD_LOCAL=1`: the second box has no SDK, no `wasm32-unknown-unknown` target and not the SDK
toolchain), `CARGO_INCREMENTAL=0`, no `--target-dir`, no private slot directory.

| Step | Command | Result |
|---|---|---|
| complete-result rule (red) | the three new tests against 0.1.1's `outputs_fit`/`batches_that_fit` | **3 failed / 30 passed**, exit 101 — `sdk-test-red-two-outputs-0.1.2.log` |
| pump rule (red, in game) | a counterfactual build (this tree with 0.1.1's `pump_item`) on the same e2e | **FAIL** at leg K1 — the hatch emptied, the controller left at 12, 8 items destroyed — `industrialization_overdrive-e2e/e2e-counterfactual-0.1.1-pump.log` |
| pure core | `cargo test --offline` | **36 passed; 0 failed** — `sdk-test.log` |
| lints | `cargo clippy --offline --all-targets -- -D warnings` | exit 0, 0 warnings — `sdk-clippy.log` |
| format | `cargo fmt --check` | `FMT_CLEAN` — `sdk-fmt.log` |
| API count | `cargo horizon-mod check` (tree) | 382 items (12 hooks), exit 0; only the two pre-existing literal notes — `sdk-check.log` |
| package build | `cargo horizon-mod build` twice (`rm -f Cargo.lock` before each; the packer's added lock stripped from each), `cmp` | byte-identical, no packed `Cargo.lock`, **21 entries** — `sdk-build.log` |
| package shape | `cargo horizon-mod check industrialization_overdrive.hmod` | exit 0, **57,441 B**, SHA-256 `111f3e09e39a4e11be65fdf8467d8bcc925b6e71f80918b8863cb89fd0fbe383`, `0.1.2 (native-mod, format native-1/0a875da…/e59da909…, for 26.3)` — `sdk-check-artifact.log` |
| forward fit | `cargo horizon-mod fits industrialization_overdrive.hmod --build 0a875da` | `0a875da  made for`, exit 0 — `sdk-fits.log` |
| forward fit (a later build) | `cargo horizon-mod fits industrialization_overdrive.hmod --build 0b14f8a` | `0b14f8a  fits`, exit 0 — `sdk-fits.log` |
| package gate | `python3 ports/tools/verify-sdk-package.py industrialization_overdrive` | **1/1** (`package matches the tree`, runtime byte-identical, no packed lock, tests, clippy, check, fits, skills) |
| recipe types | `python3 ports/tools/check-recipe-types.py industrialization_overdrive` | `ok` |
| dependency, build refuses without the parent | `horizon-launcher native-build <bundle with only this package> --instance e2e --trust-native-code` | exit 1: `industrialization_overdrive requires missing mod modern_industrialization (…reason… https://…)` — `dependency-refusal-0.1.2.log` |
| dependency, game refuses without the parent | the exported two-package game with `horizon-native-mods/modern_industrialization` removed, launched headless | exit 1: `Horizon: Compiled native mods cannot be loaded: modern_industrialization 0.2.3 …` — `dependency-refusal-game-0.1.2.log` |
| in-game game | `tools/build-two-mod.sh rebuild` | `Compiling modern_industrialization (1 of 2)` + `Compiling industrialization_overdrive (2 of 2)`, `native-0a875da-10b782f52c23` → `~/.cache/horizon-e2e/0a875da/industrialization_overdrive-two-mod/` — `industrialization_overdrive-e2e/two-mod-build.log` |
| in-game (modded) | `tools/e2e.sh` on that game | **PASS** + `EXIT:0`, legs A–L — `industrialization_overdrive-e2e/e2e-launcher-two-mod-0.1.2.log` |
| in-game (control) | the same command with `GAME=$CONTROL_GAME` | **FAIL** + `EXIT:1` — `e2e-control-0.1.2.log` (`expected industrialization_overdrive:pyrolyse_oven at 8,101,0, got 'minecraft:air'`) |
| fail-capability (freeze, leg E) | `SELFTEST=1` | **FAIL** + `EXIT:1` — `e2e-selftest-freeze-0.1.2.log` (`SELFTEST: the frozen run did not advance`) |
| fail-capability (overflow, leg I) | `SELFTEST=overflow` | **FAIL** + `EXIT:1` — `e2e-selftest-overflow-0.1.2.log` (`expected the old code to consume the 32 logs; slot 0 is 'minecraft:oak_log x33'`) |
| fail-capability (components, leg J) | `SELFTEST=component` | **FAIL** + `EXIT:1` — `e2e-selftest-component-0.1.2.log` (`expected the rebuilt stack to carry no component; got '… components: {"minecraft:custom_name": "Pumped Logs"} …'`) |
| fail-capability (effective limit, leg K1) | `SELFTEST=limit` | **FAIL** + `EXIT:1` — `e2e-selftest-limit-0.1.2.log` (`expected the old pump to empty the hatch; it holds 'minecraft:cobblestone x4'`) |
| fail-capability (two results, leg L) | `SELFTEST=outputs` | **FAIL** + `EXIT:1` — `e2e-selftest-outputs-0.1.2.log` (`expected the old code to start the two-result row; progress is 0`) |
| log gate | `python3 ports/tools/check-e2e-logs.py industrialization_overdrive-e2e --strict` | logs=20 ok=20, 0 missing-exit, 0 bad-exit |
| skills gate | `python3 ports/tools/check-skills.py --notes ports/industrialization_overdrive --strict` | PASS |

## The 0.1.2 legs (transcript in the log; the new legs quoted in full)

```
== J: a named stack pumped through a hatch keeps its component ==
  shell(-6,101,0) = 33 members (3 hatches)
  input hatch(-7,100,0) after the merge: []         (the pump already moved it)
  controller items: -6, 101, 0 has the following block data: [{components: {"minecraft:custom_name": "Pumped Logs"}, count: 4, Slot: 0b, id: "minecraft:oak_log"}]
  empty(-7,100,0): ok
  the component crossed the hatch intact
== K: a hatch move uses the stack's own limit, and a refused write loses nothing ==
  shell(-6,101,6) = 33 members (3 hatches)
  K1 input hatch(-7,100,6) slot 0 = minecraft:cobblestone x4
  K1 input hatch items = -7, 100, 6 has the following block data: [{components: {"minecraft:max_stack_size": 16}, count: 4, Slot: 0b, id: "minecraft:cobblestone"}]
  K1 controller items = -6, 101, 6 has the following block data: [{components: {"minecraft:max_stack_size": 16}, count: 16, Slot: 0b, id: "minecraft:cobblestone"}]
  4 moved, 4 kept: 20 items, the limit (not the registered 64) decided the move
  K2 controller items = -6, 101, 6 has the following block data: [{components: {"minecraft:max_stack_size": 16}, count: 64, Slot: 1b, id: "minecraft:diorite"}]
  K2 output hatch slot 0 = empty
  K2 aborted: the refused write consumed nothing
== L: a recipe with two distinct results is refused until its whole result fits ==
  table after the data pack: own/proxied = 1 3
  shell(-6,101,12) = 33 members (3 hatches)
  insert -7,100,12 minecraft:bamboo x1 = {"slots":[{"count":1,"item":"minecraft:bamboo"}]}
  has(-6,101,12) minecraft:bamboo x1: ok
  set_energy(-5,100,12) = 12800 FE
  oven(-6 101 12) after 100 ticks with the two-result row: … 12800/32000 FE, progress 0/1000, 0 FE/t, formed true, …, active none
  empty(-5,102,15): ok
  has(-6,101,12) minecraft:bamboo x1: ok
  refused: no input consumed, no energy spent, nothing made
  has(-5,102,15) minecraft:charcoal x1: ok
  oven(-6 101 12) after the single-result run: … 11200/32000 FE …
  the same input runs once the whole result fits in one slot
PASS: …
EXIT:0
```

The earlier legs A–I are unchanged from 0.1.1 and run in the same log: the controller alone is
unformed (A), the 33-member shell forms and names its hatches and tier (B), 4 logs + 12,800 FE make 5
charcoal through the hatches (C), a 2 EU-short buffer makes nothing (D), a broken coil freezes the run
and the coil back resumes it (E), the proxy table reads `own 1 + proxied 2` (F), the block is given
and placed and an unknown id refused (G), the kanthal tier pays exactly 9,000 FE (H), and a batch the
output cannot hold takes nothing (I).

## The counterfactual build (0.1.1's pump, everything else 0.1.2)

`/tmp/opencode/io-cf` held this tree with `pump_item` restored to the 0.1.1 shape (registered limit,
`let _ =` writes) and `pump_energy` keeping its shape but ignoring the answers (it predates the
identifier renames of the same round — `SlotRead::Holds` / `WriteOutcome::Denied` — which change no
behaviour); it was built by a copy
of `build-two-mod.sh` with its own bundle and export name (`industrialization_overdrive-two-mod-cf`,
version `0.1.1-cf`) so nothing replaced the delivered game. The same e2e failed exactly at the new
assertion:

```
== K: a hatch move uses the stack's own limit, and a refused write loses nothing ==
  K1 input hatch(-7,100,6) slot 0 = empty
  K1 input hatch items = NO-DATA {"chat":["Found no elements matching Items", …]}
  K1 controller items = -6, 101, 6 has the following block data: [{components: {"minecraft:max_stack_size": 16}, count: 12, Slot: 0b, id: "minecraft:cobblestone"}]
FAIL: 4 must move: the room under the stack's own 16 limit (12 + 4): '… count: 12 …'
EXIT:1
```

## Notes on the ladder

- The packer adds a `Cargo.lock` to a package whose `horizon-mod.toml` declares `[dependencies]`
  (measured: 21 entries without the table, 22 with). The launcher builds a dependent against the
  **game's** lock (`--locked`) and never reads a mod's, and this crate has no registry dependency,
  so the lock is stripped from each build before `cmp`; both stripped builds are byte-identical.
- The launcher reuses a build whose mod trees are unchanged, so the version was bumped to **0.1.2**
  before the game build; it compiled `industrialization_overdrive (2 of 2)`, the parent being the
  `1 of 2`. Every leg above ran on that build, which is the tree the delivered package was built
  from (`verify-sdk-package.py`: `package matches the tree`).
- The e2e's game legs ran with `E2E_GUARD=0`: with the guard wrapping the leg, the log the guard
  keeps was complete but the redirected copy was truncated mid-run (measured twice), and the evidence
  must end with its own `EXIT:` line.
