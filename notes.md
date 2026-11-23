# Industrialization Overdrive → Horizon — slice 1, the Pyrolyse Oven (2026-11-21/22, review fixes 2026-11-23)

Ported from **Industrialization Overdrive 1.14.0+1.21.1**
(`WhitePhant0m/Industrialization-Overdrive`, **MIT**, read from the jar's
`META-INF/neoforge.mods.toml` and the repository's `LICENSE.md`), the exact ATM10 jar
`industrialization_overdrive-1.14.0+1.21.1.jar` (178,359 B, SHA-256 `8b0a920a…b545`, kept at
`ports/_shared/licence-cache/` for re-audit). Upstream behaviour was read from the jar's data
files and from the public repository at `master` `ca57bf0` (the 1.14.0 tag is gone from the
remote: `git ls-remote --tags` lists only 1.15.0/1.15.1), analysis only — what was read and what
it says is [`FINDINGS.md`](FINDINGS.md).

Status: **0.1.1 — slice 1 ported and verified in game**, and the three points of the first
publication's static review (`levzzz5154`, of `5d34ff9d`) fixed: the archive now **declares its
parent dependency**, the oven **limits a batch to the output room before it spends** and **defers
a completion the output cannot hold**, and the hatch pump **moves the stacks themselves** so a
named or enchanted stack keeps its components. Details under *Code review fixes (0.1.1)*.

The **Pyrolyse Oven**: a 33-member 3 wide × 3 tall × 4 deep multiblock of the parent's
`bronze_plated_bricks` and coils, a coil-keyed batch tier (cupronickel 8 at ×1.0, kanthal 32 at
×0.75), the jar's own `4 × #minecraft:logs_that_burn → 5 × minecraft:charcoal` at 8 EU/t for 160
ticks, and the parent's coke-oven recipes proxied **by recipe type through
`Host::recipes_of_type`**. Its energy comes out of an LV (or any tier's) energy input hatch, its
items through bronze item hatches, and `/industrialization_overdrive info` reports `formed`, the
missing members, the hatch layout, the tier and the recipe counts.

The rest of the mod — the **Multi Processing Array**, the **Upgrade Stacker**, the **Vajra** and the
**Multiblock Builder** — is a recorded gap with the exact parent surface each needs (below). The
creosote by-product is a recorded gap too: a mod fluid cannot live in a block-entity tank at this
pin.

## Class + tier, approach, licence

- **Class `content`, tier `machines`** (`ports/ledger.csv`, mirrored from
  `horizon/docs/modpacks/atm10-mods.csv`); **core/add-on: add-on** (its parent is
  `modern_industrialization`, required by its own `neoforge.mods.toml`).
- Approach from `horizon/docs/modpacks.md`: a `machines` feature is a block entity, its
  capabilities (item container, energy buffer), its tick and its readout — and this jar's two
  machines are *multiblocks* built out of the parent's blocks, so the shell match, the hatch set
  and the energy aggregation are this slice's own code on the pin's block-entity API (the SDK has
  no multiblock framework; `grep -ri multiblock` over its crates: 0 hits). The parent's coke oven
  (slices 2–4 of `ports/modern_industrialization`, same pin) is the proven shape this follows.
- **Licence MIT → rank 0** (permissive; read from the jar, confirmed by
  `python3 var/autopilot/dispatch-gate.py industrialization_overdrive` → exit 0,
  `python3 ports/tools/audit_licences.py --mod industrialization_overdrive --fetch` → *declared
  MIT, effective MIT, matches True*). Nothing was relicensed. The two textures the jar ships are
  carried unchanged, with their sha256 in `LICENSE-NOTICE.md`; the block model is port-authored
  (the jar's is a JSON for MI's client-side `machine` loader).
- **Version 0.1.1, first publication still open (PR #1663).** 0.1.0 was the first submission; this
  is a new version appended to the same PR (never a second one), so the title stays
  `Add industrialization_overdrive 0.1.1` (the id is not on `main`). The wave brief's prose says
  0.2.0; the dispatcher's instruction ("first publication (0.1.0)") and AGENTS.md's `kind` ruling (a
  native mod must start at a version it can keep) win.
  `python3 var/autopilot/dispatch-gate.py industrialization_overdrive` → exit 0, not on `main`.

### Code review fixes (0.1.1)

Reviewer `levzzz5154` filed one blocker and two real defects against the static review of
`5d34ff9d`. All three are fixed, each with a failing test first and an in-game assertion:

1. **Blocker — the archive omitted its required parent.** The only machine cannot form without
   `modern_industrialization`'s casing, coils and hatches. The pinned resolver reads the manifest's
   `[dependencies]` table (`launcher/src/native_mods/dependencies.rs`, the code behind
   `horizon-launcher native-build 0.2.92`), not block ids or prose, so `horizon-mod.toml` now
   declares `modern_industrialization = { version = ">=0.2.3", reason = …, url = https://… }`.
   Evidence: with the parent absent the **build** refuses the bundle
   (`industrialization_overdrive requires missing mod modern_industrialization (…reason… url)`,
   exit 1 — `dependency-refusal.log`), the **game** refuses to load it by name
   (`Horizon: mod load refused: …`, exit 1 — `dependency-refusal-game.log`), and the two-package
   game still builds and runs every leg (now compiling the parent first).
   *Packaging note:* the packer adds a test-generated `Cargo.lock` to a package whose manifest has
   a `[dependencies]` table. This crate has no *registry* dependency — the launcher builds a
   dependent against the **game's** lock (`--locked`) and never reads a mod's — so the lock is
   stripped from the deliverable, as `verify-sdk-package.py` requires and as the 0.1.0 package
   shipped. Two builds after the same strip are `cmp`-identical.
2. **Real defect — the oven discarded overflow at completion.** `Oven::tick` checked only the inputs
   when it started a run, then ignored the uninserted count `Slots::put` returns, so a batch bigger
   than the output slot's room lost items after the inputs and the energy were spent.
   `OvenRecipe::batches_that_fit` now limits the batch by the **output room as well as the input
   supply** *before* `take_inputs`, and a row whose whole product cannot fit is **skipped** so it
   cannot block a later row that would fit. A run that finishes when the output has filled since it
   started **waits** (`outputs_fit`) instead of dropping its product: it holds at 100 %, spends
   nothing more, and completes when room appears. Red (old logic, tests kept): the batch started 8
   where 2 fit, started at all with room for 4 and a craft of 5, and `put` returned 3 uninserted —
   `sdk-test-red-overflow-0.1.1.log` (verbatim below); and the first row that merely had inputs hid
   the row that fit (`sdk-test-red-livelock-0.1.1.log`).
3. **Real defect — the hatch pump destroyed components.** `pump_item` compared item **ids** and
   rebuilt both sides with `ItemStack::new`, so a moved stack's component patch vanished (and a
   merge stripped the target's). It now moves the actual stacks: `ItemStack::split` keeps the patch
   on both halves, the target is grown in place, and a merge happens only when
   `is_stackable_with` says item **and** components match (the decision is the pure
   `transfer_count`/`Target` pair). `SlotsView::take` and `put` are fixed the same way: a partial
   consume shrinks the stack (keeps its patch) and a put grows the stack that is there instead of
   rebuilding it. In game, a `minecraft:custom_name` stack merged into the input hatch arrives in
   the controller as `components [minecraft:custom_name]` (leg J), read by the new harness readout
   `/industrialization_overdrive stack <pos> <slot>`.

## The slice, and why it is the core family

The oven is what the mod is *for*: its guide book calls it the electric upgrade of the parent's
coke oven, with coil-keyed batching. Everything it needs exists at this pin now — the parent
0.2.2 shipped `bronze_plated_bricks`, the two coils, the four bronze hatches and the mod-readable
coke recipe kind; 0.2.3 shipped the ten energy hatches and the aggregation — which is why the
earlier `blocked(no-parent-addon-surface)` verdict is now retired.

### The jar inventory, family by family

| family | state | where it is / why not |
|---|---|---|
| block + block entity `pyrolyse_oven` | **ported, tested** | blockstate/model/item model/lang/loot/tags + block declaration |
| multiblock `pyrolyse_oven` (3×3×4, 33 members) | **ported, tested** | `runtime::shell`, `match_shape`; the block set is the parent's |
| coil-keyed tier (`pyrolyse_oven_tier`) | **ported, tested** | `runtime::CoilTier` (batch 8/32, cost 1000/750 ‰) |
| recipe `pyrolyse_oven/charcoal_from_logs` | **ported, tested** | the jar's file is carried **and** read by type; `builtin_recipes()` is the rule |
| proxied `modern_industrialization:coke_oven` recipes | **ported, tested in game** | `Host::recipes_of_type` at run time, parsed by this port's reader |
| energy input hatch aggregation | **ported, tested** | `level_tick_post` pump, `move_energy_count` |
| item hatches in/out (components preserved) | **ported, tested** | `pump_item` + `transfer_count`/`Target`; leg J moves a `custom_name` stack |
| fluid hatches | **shell member only** | the hatch declares a 4,000 mB tank; the oven's recipe has no fluid *input* |
| creosote by-product (1,000 mB a run) | `blocked(fluid_insert)` | the pin cannot fill/read a mod fluid in a BE tank (`enderstorage`'s measured gap); the fluid output is dropped |
| craft recipe `machines/pyrolyse_oven/craft` | `blocked(modern_industrialization:electronic_circuit, advanced_machine_hull, cupronickel_wire_magnetic)` | 3 of its 5 ingredients are parent items the parent port does not ship; a carried recipe that cannot be crafted is dead data |
| assembler recipe `machines/pyrolyse_oven/assembler` | `blocked(modern_industrialization:assembler)` | the parent has no assembler |
| block + machine `multi_processing_array` | `blocked(no-multiblock-input-surface)` | its inventory takes complete MI multiblocks as items and its tick is a mixin into the parent's `AbstractElectricMultipliedCraftingMultiblock`; its shell/recipe items are absent |
| item `upgrade_stacker` (+ `_filled`) | `blocked(modern_industrialization:turbo_upgrade, no-parent-upgrade-slot)` | MI's upgrade item and `UpgradeComponent`/`SlotPanel` |
| item `vajra` | `blocked(modern_industrialization:advanced_motor, digital_circuit, turbo_upgrade, overdrive_module, sodium_battery, diesel_mining_drill, diesel_chainsaw, cryofluid)` | seven parent items and a parent fluid; the pin *does* hook break speed, so the modes are expressible — the artefacts are not |
| item `terminal` (Multiblock Builder) | `blocked(no-client-action-path, no-parent-shape-api)` | it builds MI multiblocks from `ShapeTemplate` members, with a client renderer and a keybind |
| tags `mineable/pickaxe`, `needs_stone_tool` | **ported** | this jar's own entries for its own block |
| item tool/enchantable tags | `not ported` | they name items this package does not ship (the vajra, the terminal) |
| `multi_processing_array_blacklist` tag | `not ported` | names `modern_industrialization:fusion_reactor`, which the parent does not ship |
| guide book (5 pages) | `not ported` | it is the parent's GuideME book, which the parent port does not ship |

## Red → green

The family's rule as failing tests first. `sdk-test-red.log` is the red verbatim:

```
$ cargo test --offline      # tests written, nothing implemented
error[E0433]: failed to resolve: use of undeclared type `CoilTier`
error[E0425]: cannot find function `shell` in this scope
error[E0425]: cannot find function `match_shape` in this scope
error[E0599]: no method named `from_coil` found for enum `runtime::CoilTier`
error: could not compile `industrialization_overdrive` (lib test) due to 133 previous errors
```

Then the implementation, then a **second red** the suite itself caught: the first full run had 24
of 25 green and `the_controller_and_its_two_interior_centres_are_not_members` failed on my own
wrong expectation (`17 + 1`, while the controller is a casing *position* but not a member) —
corrected to 17 with the reason in the assertion. A third red, in the same style, was the saved-run
guard: the test `a_saved_run_with_no_cost_is_dropped_rather_than_completing_for_free` failed
because a dropped run correctly starts a *new* one from the logs in the slot; the test now asserts
that, and the guard (`from_saved` filters a run whose cost is 0) stays.

25 → **26 tests**, all green (`sdk-test.log`).

### 0.1.1 reds (review fixes)

The transfer decision had its test first and failed to compile (`transfer_count`/`Target` absent):

```
$ cargo test --offline
error[E0433]: cannot find type `Target` in this scope
error[E0425]: cannot find function `transfer_count` in this scope
error: could not compile `industrialization_overdrive` (lib test) due to 10 previous errors
```

The oven's overflow rule is a **behaviour** red: with the new tests in place and the old tick logic
restored, three failed and printed exactly the defect (`sdk-test-red-overflow-0.1.1.log`):

```
test runtime::tests::a_batch_is_limited_by_the_output_room_before_the_inputs_are_spent ... FAILED
test runtime::tests::a_run_whose_output_cannot_hold_the_batch_starts_nothing_and_spends_nothing ... FAILED
test runtime::tests::a_run_whose_output_filled_mid_craft_waits_rather_than_losing_its_product ... FAILED
  assertion `left == right` failed: only the crafts whose product fits start
    left: 8
   right: 2
  assertion `left == right` failed: a craft whose whole product cannot fit must not start
    left: 8
   right: 0
  assertion `left == right` failed: the output room check precedes the put
    left: 3
   right: 0
test result: FAILED. 2 passed; 3 failed
```

Then the fix, and **30 tests** green. The last test added, `a_recipe_whose_product_cannot_fit_does
_not_block_one_that_can`, was red against the old "first row that has inputs" selection (`left: 0`,
`right: 1` — `sdk-test-red-livelock-0.1.1.log`); the start path now uses `find_map` over
`batches_that_fit`, and `can_start` is gone (its rule is implied).

## What was built, file by file

| piece | where |
|---|---|
| `RecipeInput` (item id or tag), `OvenRecipe` (inputs/outputs/eu/duration, per-tick and whole-run cost in milli-FE), `builtin_recipes`, `merge_recipes`, `recipes_from` | `src/runtime.rs` |
| a non-panicking JSON reader for MI's machine-recipe files (object **and** array forms), refusing a fluid input, an alternative list, or a missing field | `src/runtime.rs` |
| `CoilTier` (batch, cost permille, coil id, saved code), `EnergyTier` (five tiers, buffer `30*20*eu` EU), `Hatch` (the five kinds the jar's `HatchFlags` name, `ENERGY_INPUT` only) | `src/runtime.rs` |
| `Member`, `shell(coil)` (33 members, exact `initTiers` shape), `match_shell`, `match_shape` (first whole tier, else the closest), `hatch_offsets`, `shell_relevant` | `src/runtime.rs` |
| `Oven` (buffer, run in milli-FE, batches, tier), `tick` (start → spend → finish, a whole FE at a time; the batch limited by the output room before the spend, a completion the output cannot hold deferred), `status`, `Saved`/`from_saved`/`saved` | `src/runtime.rs` |
| `OvenRecipe::output_totals` / `outputs_fit` / `batches_that_fit`, `transfer_count` + `Target` (the merge decision, components included), `move_energy_count` | `src/runtime.rs` |
| the block entity type + `OvenPart` (`block_entity`, `block_entity_ticks`, `block_entity_on_load`, `block_entity_tick`), the two capabilities, the recipe kinds | `src/lib.rs` |
| the shape match in `block_changed` and the queued write + hatch pump in `level_tick_post` | `src/lib.rs` |
| `SlotsView` (tag-aware through `Tags::is_in_tag`), the recipe table cache and its re-read | `src/lib.rs` |
| `/industrialization_overdrive info <x> <y> <z>`, `/industrialization_overdrive recipes` and `/industrialization_overdrive stack <x> <y> <z> <slot>` (readout, re-read, and one item slot with its components; all harness-read-only additions, recorded below) | `src/lib.rs` |
| the `[dependencies]` table naming the parent, with the reason and the URL the resolver prints when it is missing | `horizon-mod.toml` |

**Hooks:** the slice uses 12 hooks; the API count is 374 items at `check` (`sdk-check.log`).

## Deviations from upstream (each a decision, not an omission)

1. **No multiblock framework at the pin.** The shell match runs in `block_changed` (read-only
   level) and is written in `level_tick_post` (the writer); both the parent's coke oven and this
   port do it that way because a block-entity tick carries no level.
2. **The controller owns one buffer.** Upstream draws EU straight out of the hatches' components;
   here the energy hatches' saved `energy` is moved into the controller once a tick, which is the
   same store the declared `block_energy` capability and the tick read. An *energy output* hatch is
   not a shell member: the jar's `HatchFlags` names `ENERGY_INPUT` only, and a test pins that.
3. **Cost in milli-EU.** `eu × tier multiplier` is kept exact in thousandths, so the kanthal 2 EU/t
   coke recipe costs 1.5 EU/t (15 FE/t) rather than being rounded to 1 or 2.
4. **A tick spends whole FE.** A buffer short by less than one tick's bill stops at the amount it
   holds: 12,780 FE pays 159 ticks of 12,800 and makes nothing (the differential the e2e runs).
5. **The batch runs as one timer.** Upstream runs N copies in parallel; here a run's cost and its
   whole bill are multiplied by the batch, and every output by the same number — the product is
   identical, and `batches_for` never takes more inputs than one copy needs times the batch.
6. **The creosote output is dropped.** See the gap table; upstream itself drops a chance output
   when a machine has nowhere to put it.
7. **A batch is limited by the output room, and a finished run waits for room.** One output slot of
   64 and five charcoal a craft: a batch that cannot fit is never started (its inputs and energy are
   not spent), and a run whose output filled meanwhile holds at 100 % until the hatch drains instead
   of discarding its product. Upstream runs its copies into a larger output buffer; this is the
   same guarantee inside one slot. Review fix 0.1.1 (defect 2).
8. **The proxied table is cached per session** and re-read by `/industrialization_overdrive
   recipes` (a data-pack change is picked up by that command). The tick does not re-read per tick.
9. **`info`, `recipes` and `stack` are harness additions** (upstream has neither; it has a GUI),
   like the parent's `info`/`energy`/`shape`. `stack <pos> <slot>` reads one item slot through the
   same capability the pump uses, including the component keys — the only way an in-game leg can
   see that a move kept a name (`ctl container` prints id and count only).
10. **The controller's two internal slots** are the run's buffer; the shell's hatches are the
    automation surface, and the pump moves one stack/one buffer a tick.
11. **An unformed shell reports the default tier.** When no template matches, the saved `coilTier`
    is `-1` and the readout prints the cupronickel row (the default) beside `formed false` — the
    field that says the shell is incomplete. The run's own bill is fixed at start, so a tier change
    mid-run cannot reprice it.

## Coverage (every family this slice ships, proven in game or refused)

| family | state |
|---|---|
| the block, its item, its loot and its tags | **tested** — leg G: given, placed, read back; an unknown id refused |
| the 33-member shell (17 casing + 16 coil) | **tested** — leg A: controller alone `formed false, missing 33`; leg B: the whole shell `formed true, missing 0, hatches 3`; leg E: a broken coil `missing 1`, a brick where a coil belongs still unformed, the coil back re-forms |
| the coil-keyed tier | **tested in both rows** — leg B reads `cupronickel (batch 8, x1)` and leg H builds the kanthal shell, reads `kanthal (batch 32, x0.75)` and finishes a coke recipe on exactly 9,000 FE (1.5 EU/t × 600 t) |
| the jar's own recipe (4 logs → 5 charcoal, 8 EU/t, 160 t) | **tested** — leg C: exactly 12,800 FE through the energy hatch, 5 charcoal in the output hatch, both buffers at 0 |
| the parent's coke recipes, read by type | **tested** — leg F: `own 1 + proxied 2`, with the coal→coke row's `2 EU/t, 600 ticks` printed |
| the energy hatch aggregation | **tested** — leg C: the harness fills the *hatch*, the product is made, both are empty |
| the item hatches in and out | **tested** — leg C: the logs enter through the input hatch and the charcoal leaves through the output hatch |
| a moved stack's components | **tested** — leg J: a `custom_name` stack merged into the input hatch arrives in the controller as `components [minecraft:custom_name]` (`SELFTEST=component` inverts it) |
| a batch limited by the output room | **tested** — leg I: 33 logs, room for 4 and a craft of 5 take nothing and leave 25,600 FE unspent (`SELFTEST=overflow` inverts it) |
| a short fill (the differential) | **tested** — leg D: 12,780 FE, no charcoal, buffer drained |
| the declared parent dependency | **tested** — the build refuses a bundle without the parent by name (`dependency-refusal.log`) and so does the game (`dependency-refusal-game.log`); the two-package build compiles the parent first and every leg runs |
| a broken shell freezing the run | **tested** — leg E (and `SELFTEST=1` inverts it) |
| the fluid hatches as shell members | **partly** — a unit test forms the shell with a fluid hatch in a casing position; the by-product itself is `blocked(fluid_insert)` |
| the hatch pump after a save + reload | **not tested in game** — `block_entity_on_load` re-adds a controller that saved `formed` to the pump list (the parent's slice-3 leg proves the same path); this e2e never reloads the world, and the saved state (`energy`, `usedEnergy`, `recipeEnergy`, `activeRecipe`, `formed`, `hatchKinds`, `coilTier`) round-trips only in the unit test `a_half_finished_run_resumes_from_the_saved_state` |
| the other four families | `blocked(<symbol>)` — see the family table |
| the craft/assembler recipes, the guide book, the item tags | `not ported` — see the family table |

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review

## Verification

| Step | Command | Result |
|---|---|---|
| parent-surface matrix (re-run) | `python3 ports/industrialization_overdrive/tools/parent_surface.py` | **9/33 present** (was 0/33), exit 1 — `evidence/industrialization_overdrive/parent-surface-matrix-slice1.log` |
| licence read from the jar | `python3 ports/tools/audit_licences.py --mod industrialization_overdrive --fetch` | *declared MIT, effective MIT, matches True* |
| dispatch gate | `python3 var/autopilot/dispatch-gate.py industrialization_overdrive` | exit 0 (licence ok, not on `main`: first publication) |
| dependency, build refuses without the parent | `horizon-launcher native-build <this package alone>` | exit 1, `industrialization_overdrive requires missing mod modern_industrialization (…reason… url)` — `dependency-refusal.log` |
| dependency, game refuses without the parent | the exported two-package game with the parent's folder and library removed, launched | exit 1, `Horizon: mod load refused: industrialization_overdrive requires missing mod modern_industrialization (…)` — `dependency-refusal-game.log` |
| pure core (red, 0.1.0) | `cargo test --offline`, tests written first | **133 errors**, exit 101 — `sdk-test-red.log` |
| transfer decision (red, 0.1.1) | `cargo test --offline` | **10 errors** (`transfer_count`/`Target` absent), exit 101 — `sdk-test-red-0.1.1.log` |
| overflow rule (red, 0.1.1) | the three new tests against the old tick | **3 failed / 2 passed**, exit 101 — `sdk-test-red-overflow-0.1.1.log` |
| recipe selection (red, 0.1.1) | the new test with the first-row-only selection | **0 passed / 1 failed** (`left: 0, right: 1`), exit 101 — `sdk-test-red-livelock-0.1.1.log` |
| pure core | `cargo test --offline` | **30 passed; 0 failed** — `sdk-test.log` |
| lints / format | `cargo clippy --offline --all-targets -- -D warnings`, `cargo fmt --check` | exit 0, 0 warnings; clean — `sdk-clippy.log` |
| package | `cargo horizon-mod build` twice (`rm -f Cargo.lock` between, the same `zip -d Cargo.lock` on each) | byte-identical, no packed lock — `sdk-build.log` |
| package shape | `cargo horizon-mod check industrialization_overdrive.hmod` | 53,521 B, SHA-256 `c4bca257…7509`, 21 entries, `0.1.1 (native-mod … for 26.3)` — `sdk-check-artifact.log` |
| forward fit | `fits --build 0a875da` / `fits --build 0b14f8a` | `0a875da  made for` / `0b14f8a  fits` — `sdk-fits.log` |
| package gate | `python3 ports/tools/verify-sdk-package.py industrialization_overdrive` | **1/1** |
| in-game (modded) | `tools/build-two-mod.sh rebuild` then `tools/e2e.sh` | `Compiling modern_industrialization (1 of 2)` + `Compiling industrialization_overdrive (2 of 2)`; **PASS** + `EXIT:0` (legs A–J) — `evidence/industrialization_overdrive-e2e/e2e-launcher-two-mod-full.log` |
| in-game (control) | the same with `GAME=$CONTROL_GAME` | **FAIL** + `EXIT:1` (`Unknown block type 'industrialization_overdrive:pyrolyse_oven'`) |
| fail-capability | `SELFTEST=1` (inverts the broken-shell freeze) | **FAIL** + `EXIT:1` |
| log gate | `python3 ports/tools/check-e2e-logs.py industrialization_overdrive-e2e --strict` | logs=9 ok=9 |
| skills gate | `python3 ports/tools/check-skills.py --notes ports/industrialization_overdrive --strict` | PASS |

The ladder in full, with the transcript: [`VALIDATION.md`](VALIDATION.md).

## Pin findings (for the next slice, and for any add-on)

1. **Another package's machine recipe kind resolves at this pin.** `Host::recipes_of_type("modern_industrialization:coke_oven")`
   returned the parent's two recipes inside *this* package, with their file JSON, beside this
   package's own kind — the readout says `own 1 + proxied 2`. The parse is this port's (MI's
   object **and** array forms of `item_inputs`/`item_outputs`; a fluid input refuses the row).
2. **A command's first usage loses its argument nodes.** With `info <x:integer> <y:integer>
   <z:integer>` registered first, the handler arrived with `literals ["industrialization_overdrive",
   "info"]` and **no** arguments; a *later* usage with identical arguments arrived complete
   (`["…","probe"] args [x=Integer(8); y=Integer(101); z=Integer(0)]`). Registering the literal
   usage (`recipes`) first and the argument usage second makes both work, and registrations past
   the fifth usage in one command were dropped entirely (`oven`/`state`/`bbq`/`zzz` all answered
   *Incorrect argument for command*). Evidence: the probe transcripts in the run logs
   (`e2e-run1.log`, and the guard mirror). **Keep a command to ≤4 usages and put a literal-only
   usage first.**
3. **The hatch pump is what makes `ctl container` look lossy.** Inserting into the input hatch and
   reading the *hatch* a tick later shows empty — because the controller's pump already moved the
   stack into the run. Assert on the controller (or on the product), not on the hatch.
4. **A machine inside its own shell is unreachable by a click** (as the brief warned): every step
   here is a position, not a click, so this never bit — recorded for a later GUI slice.
5. **The `fits` false-fail trap is real and cheap to avoid**: a local type named `Ingredient`, a
   variant named `Item`, a variant named `Text` and three separate `<x:integer>` arguments each
   produced a `check` note ("built field by field … a new field will break this line") that would
   have been read against the SDK's own `Ingredient`/`Item`/`Text`/`BlockPos`. Renamed
   (`RecipeInput`, `RecipeInput::Id`, `Json::Word`) and the note went away; only the two `Default`
   literals remain, which `check` reports as safe. The 0.1.1 local enum `Target` and the new
   `stack <x> <y> <z> <slot>` usage added no note.
6. **`/data merge block` reaches a mod block entity's item slots, components included.** A named
   stack can be put in a hatch with
   `data merge block <pos> {Items:[{Slot:0b,id:"minecraft:oak_log",count:4,components:{"minecraft:custom_name":"…"}}]}`:
   the merge goes through the same `loadWithComponents` as the block's loader, and the components
   round-trip (leg J). `Slot` is a byte, `count` an int — the shape `horizon-items`' `encode_items`
   writes.
7. **A mod-to-mod `[dependencies]` entry makes the packer add a `Cargo.lock`.** `cargo horizon-mod
   build` packs one only when `horizon-mod.toml` declares a dependency (the identical tree without
   the table packs 21 entries and no lock; with it, 22 and a lock). This crate has no *registry*
   dependency and the launcher builds a dependent against the **game's** lock (`--locked`), never a
   mod's, so the lock is stripped (`zip -d Cargo.lock`) from the deliverable both times; the two
   stripped builds are `cmp`-identical. If a later pin's clean build genuinely needs a mod lock,
   `verify-sdk-package.py`'s rule has to learn about `horizon-mod.toml`'s `[dependencies]` table.


## Next slice

The next slice is the **Multi Processing Array**, the mod's second machine.

- **The gap line it comes from:** the family table's
  `multi_processing_array → blocked(no-multiblock-input-surface)` row, and the parent-surface
  matrix's four still-absent ids it needs: `solid_titanium_machine_casing`,
  `titanium_machine_casing_pipe`, `processing_unit`, `large_advanced_motor`. Until the parent ships
  them nothing can be built, so the row stays blocked; re-run `tools/parent_surface.py` at every new
  pin and start the slice the moment they are present.
- **Why it fits the tier:** it is a `machines`/multiblock feature of the same shape as this one —
  a 3×3×4 shell of the parent's casing around a controller, hatches, and a tick — so this slice's
  `match_shape`, `Hatch`, `Slots` and pump are the framework it needs. What it adds is a run that
  hosts *other* multiblocks: an inventory into which complete MI electric multiblocks are inserted
  as items, and their recipes run in batches.
- **The in-game assertion that would prove it:** place an MPA controller at `8,101,18`, build its
  shell from `modern_industrialization:solid_titanium_machine_casing` with a
  `titanium_machine_casing_pipe` face and an item input/output + energy hatch, put an assembled
  `modern_industrialization:electric_macerator` *item* in its machine slot, feed iron ore through
  the input hatch and 4,000 FE through the energy hatch, and assert
  `/industrialization_overdrive info 8 101 18` reads `formed true, missing 0, machines 1` before the
  run and the output hatch holds iron dust after it — with the counterfactual that the same MPA
  with **no** machine item makes nothing over 200 ticks. That needs the parent's macerator **as an
  item**, which the parent's slice 1 does not ship; the slice therefore starts with a parent check,
  not with code.

Behind it: the **Upgrade Stacker** (`blocked(modern_industrialization:turbo_upgrade,
no-parent-upgrade-slot)`), the **Vajra** (seven parent items + `cryofluid`), the **Multiblock
Builder** (`blocked(no-client-action-path, no-parent-shape-api)`), and the two recipe carries
(`machines/pyrolyse_oven/craft` and `.assembler`) once their parent ingredients exist.
