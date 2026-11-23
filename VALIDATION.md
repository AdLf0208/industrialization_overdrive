# Validation — the SDK ladder (0.1.1, review fixes, 2026-11-23)

The `.hmod` ladder at the campaign pin, nightly
`0a875da91dbb0fdcb7ba8c42c11341aa229af51a` / mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0`,
package **0.1.1**, built by **`launcher@0.2.92`**.

Every step ran through `ports/tools/build-slot.sh` (`--job W1-industrialization_overdrive`,
`BUILD_LOCAL=1`: the second box has no SDK, no `wasm32-unknown-unknown` target and not the SDK
toolchain), `CARGO_INCREMENTAL=0`, no `--target-dir`, no private slot directory.

| Step | Command | Result |
|---|---|---|
| transfer decision (red) | `cargo test --offline`, tests written first | **10 errors** (`transfer_count`/`Target` absent), exit 101 — `sdk-test-red-0.1.1.log` |
| overflow rule (red) | the three new tests against the old tick logic (restored, run, reverted) | **3 failed / 2 passed**, exit 101 — `sdk-test-red-overflow-0.1.1.log` |
| recipe selection (red) | the new test with the first-row-only selection | **0 passed / 1 failed** (`left: 0, right: 1`), exit 101 — `sdk-test-red-livelock-0.1.1.log` |
| pure core | `cargo test --offline` | **30 passed; 0 failed** — `sdk-test.log` |
| lints | `cargo clippy --offline --all-targets -- -D warnings` | exit 0, 0 warnings — `sdk-clippy.log` |
| format | `cargo fmt --check` | clean |
| package build | `cargo horizon-mod build` (twice, `rm -f Cargo.lock` before each; the packer's added lock stripped from each) | byte-identical (`cmp`), no packed `Cargo.lock` — `sdk-build.log` |
| package shape | `cargo horizon-mod check industrialization_overdrive.hmod` | exit 0, **53,521 B**, SHA-256 `c4bca2573a5f6f114ccd1d61517bf5f79c4f06849a7b625bfc929f3dc6397509`, **21 entries**, `0.1.1 (native-mod, format native-1/0a875da…/e59da909…, for 26.3)` — `sdk-check-artifact.log` |
| forward fit | `cargo horizon-mod fits industrialization_overdrive.hmod --build 0a875da` | `0a875da  made for`, exit 0 — `sdk-fits.log` |
| forward fit (a later build) | `cargo horizon-mod fits industrialization_overdrive.hmod --build 0b14f8a` | `0b14f8a  fits`, exit 0 — `sdk-fits.log` |
| package gate | `python3 ports/tools/verify-sdk-package.py industrialization_overdrive` | **1/1** |
| dependency, build refuses without the parent | `horizon-launcher native-build <bundle with only this package> --instance e2e --trust-native-code` | exit 1: `industrialization_overdrive requires missing mod modern_industrialization (…reason… https://…)` — `dependency-refusal.log` |
| dependency, game refuses without the parent | the exported two-package game with `horizon-native-mods/modern_industrialization` and `libmodern_industrialization.so` removed, launched headless | exit 1: `Horizon: mod load refused: industrialization_overdrive requires missing mod modern_industrialization (…)` — `dependency-refusal-game.log` |
| in-game game | `tools/build-two-mod.sh rebuild` | `Compiling modern_industrialization (1 of 2)` + `Compiling industrialization_overdrive (2 of 2)`, `native-0a875da-269df7c1…` → `~/.cache/horizon-e2e/0a875da/industrialization_overdrive-two-mod/` — `industrialization_overdrive-e2e/two-mod-build.log` |
| in-game (modded) | `tools/e2e.sh` on that game | **PASS** + `EXIT:0`, legs A–J — `industrialization_overdrive-e2e/e2e-launcher-two-mod-full.log` |
| in-game (control) | the same command with `GAME=$CONTROL_GAME` | **FAIL** + `EXIT:1` — `e2e-control.log` (`Unknown block type 'industrialization_overdrive:pyrolyse_oven'`) |
| fail-capability (freeze, leg E) | `SELFTEST=1` | **FAIL** + `EXIT:1` — `e2e-selftest.log` (`SELFTEST: the frozen run did not advance`) |
| fail-capability (overflow, leg I) | `SELFTEST=overflow` | **FAIL** + `EXIT:1` — `e2e-selftest-overflow.log` (`SELFTEST: expected the old code to consume the 32 logs; slot 0 is 'minecraft:oak_log x33'`) |
| fail-capability (components, leg J) | `SELFTEST=component` | **FAIL** + `EXIT:1` — `e2e-selftest-component.log` (`SELFTEST: expected the rebuilt stack to read no component; got '… components [minecraft:custom_name]'`) |
| log gate | `python3 ports/tools/check-e2e-logs.py industrialization_overdrive-e2e --strict` | logs=12 ok=12, 0 missing-exit, 0 bad-exit |
| skills gate | `python3 ports/tools/check-skills.py --notes ports/industrialization_overdrive --strict` | PASS |
| parent surface | `python3 ports/industrialization_overdrive/tools/parent_surface.py` | **9/33 present** — the 24 still absent are the other four families' ids plus three Java class surfaces this port implements itself — `parent-surface-matrix-slice1.log` |

## The in-game legs (transcript in the log; the new legs quoted in full)

```
== I: a batch the output cannot hold takes nothing and spends nothing ==
  shell(8,101,18) = 33 members (3 hatches)
  has(9,102,21) minecraft:charcoal x64: ok          (the output hatch is full)
  controller slots: 0=minecraft:oak_log x1, 1=minecraft:charcoal x60
  has(8,101,18) minecraft:oak_log x33: ok           (32 through the hatch merged into the one)
  set_energy(9,100,18) = 25600 FE
  oven(8 101 18) after 200 ticks: … 25600/32000 FE (2560 EU), progress 0/1000 … active none
  controller slot 0 = minecraft:oak_log x33, slot 1 = minecraft:charcoal x60
  has(9,102,21) minecraft:charcoal x64: ok          (nothing taken, nothing spent, nothing made)
== J: a named stack pumped through a hatch keeps its component ==
  shell(-6,101,0) = 33 members (3 hatches)
  input hatch(-7,100,0) after the merge: []         (the pump already moved it)
  controller slot 0: slot 0 at -6,101,0: minecraft:oak_log x4, damage 0, components [minecraft:custom_name]
  empty(-7,100,0): ok
  the component crossed the hatch intact
```

The earlier legs A–H are unchanged: the controller alone is unformed (A), the 33-member shell forms
and names its hatches and tier (B), 4 logs + 12,800 FE make 5 charcoal through the hatches (C), a
2 EU-short buffer makes nothing (D), a broken coil freezes the run and the coil back resumes it (E),
the parent's coke recipes are read by type `own 1 + proxied 2` (F), the block is given and placed
and an unknown id refused (G), and the kanthal tier pays exactly 9,000 FE (H).

## Notes on the ladder

- The packer adds a `Cargo.lock` to a package whose `horizon-mod.toml` declares `[dependencies]`
  (measured: 21 entries without the table, 22 with). The launcher builds a dependent against the
  **game's** lock (`--locked`) and never reads a mod's, and this crate has no registry dependency,
  so the lock is stripped from each build before `cmp`; both stripped builds are byte-identical.
- The launcher reuses a build whose mod trees are unchanged: the first `rebuild` after the version
  bump compiled both mods, and a second one said *Up to date (no build needed)* — the trap the
  brief names. No source edit followed between that build and the e2e runs.
