# Industrialization Overdrive → Horizon — slice 1, the Pyrolyse Oven (2026-11-21/22, review fixes 2026-11-23, review round two 2026-11-23)

Ported from **Industrialization Overdrive 1.14.0+1.21.1**
(`WhitePhant0m/Industrialization-Overdrive`, **MIT**, read from the jar's
`META-INF/neoforge.mods.toml` and the repository's `LICENSE.md`), the exact ATM10 jar
`industrialization_overdrive-1.14.0+1.21.1.jar` (178,359 B, SHA-256 `8b0a920a…b545`, kept at
`ports/_shared/licence-cache/` for re-audit). Upstream behaviour was read from the jar's data
files and from the public repository at `master` `ca57bf0` (the 1.14.0 tag is gone from the
remote: `git ls-remote --tags` lists only 1.15.0/1.15.1), analysis only — what was read and what
it says is [`FINDINGS.md`](FINDINGS.md).

Status: **0.1.3 — re-cut at pin `11cd443`, slice 1 re-proven in game; the Multi Processing Array
stays `blocked(no-multiblock-input-surface)`** (parent-surface matrix re-run at start and end of the
repin slice: 9/33 present, unchanged — see *Repin slice at 11cd443 (0.1.3)* below). **0.1.2 — slice 1
ported and verified in game.** 0.1.1 fixed the first review's three
points (the declared parent dependency, the output-room limit before the spend with a deferred
completion, and the component-preserving hatch pump). **0.1.2 fixes the three points of review round
two** (`NikitaMGrimm`, check confirmed green at `028c598339a9`): a hatch move is sized by the
stack's **effective** limit and **aborts** on a refused read or write instead of half-moving, the
tick validates the **complete** craft result against the oven's one slot before consuming anything
(so a **two-result** recipe is refused), and the **inventory diagnostic is gone from the release**
rather than left available to every player. Details under *Code review fixes (0.1.2)*.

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
- **Version 0.1.2, first publication still open (PR #1663).** 0.1.0 was the first submission and each
  review round appended a new version to the same PR (never a second one), so the title stays
  `Add industrialization_overdrive 0.1.2` (the id is not on `main`). The wave brief's prose says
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
   the controller as `components [minecraft:custom_name]` (leg J), read by the harness readout
   `/industrialization_overdrive stack <pos> <slot>` at 0.1.1 — **removed in 0.1.2** (review round
   two, point 3); leg J reads the same items with vanilla's `/data get block <pos> Items`.

### Code review fixes (0.1.2, review round two)

Reviewer `NikitaMGrimm` confirmed the check passes at `028c598339a9` and that the declared parent is
satisfied, and left three points. Each is fixed with a test first and a leg in game.

1. **A hatch move must use the stack's effective limit, and abort when a write fails.**
   `pump_item` sized a move with `Host::max_stack_size(item)` — the *registered* limit — and ignored
   both writes' answers (`let _ = …`). A stack that carries its own `minecraft:max_stack_size`
   override is written at *that* limit by the game's write boundary, so the pump asked for a count
   the boundary refuses; with the answer ignored, the source was cleared and the destination stayed
   empty — the items were gone. `pump_energy` had the same shape (`let _ = merge_data`), where a
   refused credit after a debit destroys energy and a refused debit after a credit creates it.
   Now: `effective_stack_size` reads the stack's own override (an explicit removal is vanilla's
   limit of one) and falls back to the registered limit, aborting when neither answers; the three
   read answers are distinct (`runtime::SlotRead::{Holds,Empty,Failed}` — a refused read is never
   taken for an empty slot); a write counts only when it reports a change
   (`runtime::WriteOutcome::{Changed,Unchanged,Denied}` with `both`); and `pump_hatches` closes the
   tick's transaction with `commit = false` as soon as one move aborts, so **both sides of every
   move in that tick roll back**.
   In game: the controller holds 12 of a 16-limited stack and the hatch 8 of the same, so the room is
   4 — exactly 4 move and 4 stay (`K1`, 20 items in and 20 accounted for). The counterfactual build
   (this tree with the 0.1.1 pump, everything else identical) empties the hatch and leaves the
   controller at 12 under the same scenario: 8 items destroyed
   (`e2e-counterfactual-0.1.1-pump.log`). `K2` is a state the boundary refuses (64 of a 16-limited
   stack, so the 48-count remainder is over its own limit): no legal move exists, the pump aborts,
   and both sides are exactly as they were.
2. **The complete craft result must be validated against the one output slot before inputs or energy
   are spent.** `outputs_fit` asked `Slots::room(item, amount)` once per distinct result. With one
   output slot, two distinct results each see the same free slot — each "fits" alone, neither fits
   together — so the batch started, took its inputs, spent its energy and then dropped the half that
   had no room. Now `Slots::room_all` answers for the **whole** result: `runtime::stores_all`
   simulates `Slots::put` over the implementation's own slots (a slot takes one item; a second
   distinct result needs a second slot), `outputs_fit` delegates to it, and `batches_that_fit` steps
   the batch down until the complete result fits (`0` when no batch does), so a refused row is
   skipped by the start search and cannot block a later row that fits.
   *The truth about the artefact:* the oven **cannot produce two distinct item results with the data
   it ships**. The jar's own `pyrolyse_oven/charcoal_from_logs.json` has one `item_outputs` entry,
   the parent's two coke-oven files have one each, and its one fluid output is dropped by this port
   (no fluid tank at the pin). The **format** is a list on both sides (MI's `MachineRecipe` holds
   `List<ItemStack>`), and a data pack can declare a row for the `pyrolyse_oven` or the proxied
   `coke_oven` kind with two — which is exactly how the leg installs one. So the guard is not dead
   code; it is the rule that keeps a data-pack row from consuming a craft it cannot store, and the
   shipped table never triggers it.
   In game (`L`): a data pack's coke-oven row (`1 bamboo -> charcoal + coke`, unique input) is read
   by type (`own 1 + proxied 3`), and the oven takes **no** bamboo and spends **none** of its 12,800
   FE over 100 ticks; the same row rewritten with one result runs and pays exactly 1,600 FE. That
   differential is what proves the refusal is about the second result and not about the input.
3. **The inventory diagnostic is out of the release.** `/industrialization_overdrive stack <pos>
   <slot>` read *any* block entity's item slot (id, count, damage, components) and every player could
   run it. It is **removed** — `register_commands` now carries only `recipes` and `info`, both of
   which read this oven's own saved keys. Nothing was lost for the harness or an operator: vanilla's
   `/data get block <x> <y> <z> Items` prints the same items with their component patch
   (`Horizon`'s command path serialises a mod block entity through `encode_block_entity`, which writes
   its `Items`), and leg J now asserts the component through it. (Requiring operator permission was
   the other allowed answer; removal was chosen because it deletes the class instead of gating one
   command.)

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

### 0.1.2 reds (review round two)

The complete-result rule came first as three failing tests against the 0.1.1 code
(`sdk-test-red-two-outputs-0.1.2.log`, exit 101):

```
test runtime::tests::a_recipe_with_two_distinct_results_is_refused_even_into_an_empty_output_slot ... FAILED
test runtime::tests::a_two_result_recipe_takes_nothing_and_spends_nothing ... FAILED
test runtime::tests::a_two_result_row_does_not_block_a_single_result_row_that_fits ... FAILED

the two results cannot both be stored in one slot
assertion `left == right` failed: no run may start for an unstorable result
  left: 1
 right: 0
assertion `left == right` failed
  left: Some("test:two")
 right: Some("test:one")

test result: FAILED. 30 passed; 3 failed
```

Then the fix (plus the read/write-answer types and the store simulation, each with its own test) and
**36 tests** green.

The pump's rule has no unit test that can reach the glue (`pump_item` needs a host), so its red is a
**counterfactual game build**: this tree with `pump_item` restored to the 0.1.1 shape (registered
limit, `let _ =` writes) and everything else identical — the same e2e, the same scenario, the same
data (`e2e-counterfactual-0.1.1-pump.log`):

```
== K: a hatch move uses the stack's own limit, and a refused write loses nothing ==
  K1 input hatch(-7,100,6) slot 0 = empty
  K1 input hatch items = NO-DATA {"chat":["Found no elements matching Items", …]}
  K1 controller items = -6, 101, 6 has the following block data: [{components: {"minecraft:max_stack_size": 16}, count: 12, Slot: 0b, id: "minecraft:cobblestone"}]
FAIL: 4 must move: the room under the stack's own 16 limit (12 + 4): '… count: 12 …'
```

Eight of the twenty items destroyed by a refused write whose answer was ignored. On 0.1.2 the same
leg reads `4 moved, 4 kept: 20 items, the limit (not the registered 64) decided the move`.

## What was built, file by file

| piece | where |
|---|---|
| `RecipeInput` (item id or tag), `OvenRecipe` (inputs/outputs/eu/duration, per-tick and whole-run cost in milli-FE), `builtin_recipes`, `merge_recipes`, `recipes_from` | `src/runtime.rs` |
| a non-panicking JSON reader for MI's machine-recipe files (object **and** array forms), refusing a fluid input, an alternative list, or a missing field | `src/runtime.rs` |
| `CoilTier` (batch, cost permille, coil id, saved code), `EnergyTier` (five tiers, buffer `30*20*eu` EU), `Hatch` (the five kinds the jar's `HatchFlags` name, `ENERGY_INPUT` only) | `src/runtime.rs` |
| `Member`, `shell(coil)` (33 members, exact `initTiers` shape), `match_shell`, `match_shape` (first whole tier, else the closest), `hatch_offsets`, `shell_relevant` | `src/runtime.rs` |
| `Oven` (buffer, run in milli-FE, batches, tier), `tick` (start → spend → finish, a whole FE at a time; the batch limited by the output room before the spend, a completion the output cannot hold deferred), `status`, `Saved`/`from_saved`/`saved` | `src/runtime.rs` |
| `OvenRecipe::output_totals` / `outputs_fit` / `batches_that_fit` (the **complete** result, stepped down until it fits), `Slots::room_all` + `stores_all` (the put simulation), `transfer_count` + `Target` (the merge decision, components included), `SlotRead` (Holds/Empty/Failed), `WriteOutcome` + `both` (Changed/Unchanged/Denied), `move_energy_count` | `src/runtime.rs` |
| the block entity type + `OvenPart` (`block_entity`, `block_entity_ticks`, `block_entity_on_load`, `block_entity_tick`), the two capabilities, the recipe kinds | `src/lib.rs` |
| the shape match in `block_changed` and the queued write + hatch pump in `level_tick_post` | `src/lib.rs` |
| `SlotsView` (tag-aware through `Tags::is_in_tag`), the recipe table cache and its re-read | `src/lib.rs` |
| `/industrialization_overdrive info <x> <y> <z>` and `/industrialization_overdrive recipes` (this oven's own readout and the table re-read) | `src/lib.rs` |
| `pump_item` / `pump_energy` (the stack's effective limit, three-way reads, write-outcome checks, and a transaction that commits only when every move did) and `effective_stack_size` | `src/lib.rs` |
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
9. **`info` and `recipes` are harness additions** (upstream has a GUI instead), like the parent's
   `info`/`energy`/`shape`, and both read only **this oven's own** saved keys and recipe table. The
   item-slot readout 0.1.1 added (`stack <pos> <slot>`) is **removed in 0.1.2**: it read any block
   entity's inventory and every player could run it. Vanilla's `/data get block <pos> Items` prints
   the same items with their component patch (`encode_block_entity` writes a mod block entity's
   `Items`), so the harness lost nothing and the release ships no inventory diagnostic.
10. **The controller's two internal slots** are the run's buffer; the shell's hatches are the
    automation surface, and the pump moves one stack/one buffer a tick.
11. **A hatch move is sized by the stack's effective limit and both writes must commit.**
    `minecraft:max_stack_size` on the stack wins over the item's registered limit, because that is
    the number the game's write boundary enforces; a refused read, an unknown limit or a write that
    does not report a change aborts the tick's hatch transaction, so a move is never kept on one
    side only. Review fix 0.1.2 (point 1).
12. **Two distinct results are refused, not split across a slot.** The oven's output is one slot;
    the complete result is simulated against the real slots before any input or energy is spent, and
    a row whose whole result cannot be stored is skipped. The shipped table never qualifies (one
    item result per row); a data-pack row can, and is refused. Review fix 0.1.2 (point 2).
13. **An unformed shell reports the default tier.** When no template matches, the saved `coilTier`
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
| a moved stack's components | **tested** — leg J: a `custom_name` stack merged into the input hatch arrives in the controller as `components: {"minecraft:custom_name": "Pumped Logs"}` in vanilla's `/data get block -6 101 0 Items` (`SELFTEST=component` inverts it) |
| a move sized by the stack's own limit | **tested** — leg K1: 12 of a 16-limited stack in the controller and 8 of the same in the hatch move exactly 4 (the room) and keep 4, so 20 items are still 20; the 0.1.1 pump loses 8 under the same scenario (`e2e-counterfactual-0.1.1-pump.log`), and `SELFTEST=limit` inverts the assertion |
| an aborted move consumes nothing | **tested** — leg K2: a 64-count stack that carries a 16 limit cannot be written back (its 48 remainder is over its own limit), so the source write is refused, the transaction rolls both sides back, and the controller and the output hatch are untouched |
| a recipe with two distinct results | **tested** — leg L: a data pack's coke-oven row (`bamboo -> charcoal + coke`) is read (`own 1 + proxied 3`) and refused: no input taken, none of 12,800 FE spent, nothing made; the same row with one result runs and pays 1,600 FE (`SELFTEST=outputs` inverts the refusal). No shipped row has two item results — see the review-fix note |
| an inventory diagnostic in the release | **none shipped** — the `stack` readout was removed in 0.1.2; `info`/`recipes` read this oven's own keys only |
| a batch limited by the output room | **tested** — leg I: 33 logs, room for 4 and a craft of 5 take nothing and leave 25,600 FE unspent (`SELFTEST=overflow` inverts it) |
| a short fill (the differential) | **tested** — leg D: 12,780 FE, no charcoal, buffer drained |
| the declared parent dependency | **tested** — the build refuses a bundle without the parent by name (`dependency-refusal.log`) and so does the game (`dependency-refusal-game.log`); the two-package build compiles the parent first and every leg runs |
| a broken shell freezing the run | **tested** — leg E (and `SELFTEST=1` inverts it) |
| the fluid hatches as shell members | **partly** — a unit test forms the shell with a fluid hatch in a casing position; the by-product itself is `blocked(fluid_insert)` |
| the hatch pump after a save + reload | **not tested in game** — `block_entity_on_load` re-adds a controller that saved `formed` to the pump list (the parent's slice-3 leg proves the same path); this e2e never reloads the world, and the saved state (`energy`, `usedEnergy`, `recipeEnergy`, `activeRecipe`, `formed`, `hatchKinds`, `coilTier`) round-trips only in the unit test `a_half_finished_run_resumes_from_the_saved_state` |
| the other four families | `blocked(<symbol>)` — see the family table |
| the craft/assembler recipes, the guide book, the item tags | `not ported` — see the family table |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Repin slice at 11cd443 (0.1.3)

Re-cut from the retired pin `0a875da` (its SDK assets answer HTTP 404) to the campaign pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…` (`repin-port.sh --bump patch --apply`;
manifest version 0.1.2 → 0.1.3, `Cargo.toml` matched). No Rust source changed — the additive pin move
needed none: 36 unit tests, clippy `-D warnings` and fmt are green at `11cd443`, and
`cargo horizon-mod check` counts 383 API items (was 382), same two pre-existing advisories
(`ModContainer` safe, `ModEnergyBuffer` field-by-field). Package rebuilt twice remotely, `Cargo.lock`
stripped with the local `zip -d` both times, the two stripped builds `cmp`-identical:
**`industrialization_overdrive.hmod`, 57,464 B, SHA-256
`fb492da4f871106a9c805a85e0cf4d65c4fe018f7376ddabb3db1afaa878a69d`**, 21 entries, no packed lock;
`check` on the artifact and `fits --build 11cd443` both exit 0 ("11cd443 made for").

**Parent-surface gate (the slice's stop condition), run at start and at end:**
`python3 ports/industrialization_overdrive/tools/parent_surface.py` → exit 1, **required 33; present 9;
ABSENT 24**, byte-identical matrices (`parent-surface-start.log` / `parent-surface-end.log` in
`ports/_shared/evidence/industrialization_overdrive/repin-11cd443/`). The four ids the Multi Processing
Array needs are still absent from the parent port (re-cut in parallel at 0.2.4):
`modern_industrialization:solid_titanium_machine_casing`, `:titanium_machine_casing_pipe`,
`:processing_unit`, `:large_advanced_motor` — all ABSENT at both runs. So per the brief the slice is
the re-cut plus a re-proof of the existing oven legs, and the MPA family stays
**`blocked(no-multiblock-input-surface)`**. No MPA code was started.

**In-game re-proof at 11cd443** (two-package launcher build `native-11cd443-d264b6bfaeed`, parent
0.2.4 + this 0.1.3, `Compiling … (1 of 2)` / `(2 of 2)`): legs A–L all pass — shell forms at 33
members with `own 1 + proxied 2`, the jar recipe spends exactly 12,800 FE for 5 charcoal, the
12,780 FE short-fill differential makes nothing, a broken coil freezes the run at 337/1000 and the
repaired shell finishes it, the kanthal tier pays 9,000 FE for one coke, and legs I/J/K/L (output
room, component pump, effective-limit move, two-result refusal) hold.
`e2e-default.log` ends `PASS … EXIT:0`; `SELFTEST=1` inverts leg E to
`FAIL: SELFTEST: the frozen run did not advance (expected this failure) EXIT:1`
(`e2e-selftest-freeze.log`); the unmodded control game fails at the first placement
(`expected industrialization_overdrive:pyrolyse_oven at 8,101,0, got 'minecraft:air'`, `EXIT:1`,
`e2e-control.log`).

Two harness-only fixes in `tools/e2e.sh` (tools are not packed; package bytes unaffected):
leg E's mid-run progress window widened 200–300 → 150–450 after measuring 287 on the first
11cd443 run and 325 on the second (40 ticks of the 160-tick run plus `ctl` latency; the freeze
assertion itself stays an exact equality), and leg F's `tee /dev/stderr` replaced with a
stderr loop — `tee /dev/stderr` opens a second file description at offset 0 when stdout and
stderr are the same redirected file and overwrote the log head with a ~15 KB NUL hole
(measured: 15,444 NUL bytes, legs A–H destroyed, PASS present). `fail()`/`on_error()` also now
dump the ctl log before printing the FAIL verdict, so the verdict stays inside `check-slice.py`'s
last-12-lines window; the SELFTEST and control legs were re-run after that change. `tools/build-two-mod.sh` now
pins `11cd443` and passes `HORIZON_SDK_BASE=…/sdk/11cd443/channel` to the launcher (without it
native-build answers "The mod tools for the Dec 6 update were refused: missing SDK assets:
runtime-x86_64-unknown-linux-gnu.tar.xz").

| Step | Command | Result |
|---|---|---|
| parent-surface matrix (start + end) | `python3 ports/industrialization_overdrive/tools/parent_surface.py` | exit 1, **9/33 present**, matrices identical — `repin-11cd443/parent-surface-start.log`, `…-end.log` |
| unit / clippy / fmt (remote) | `build-slot.sh run --step test -- cargo test --offline && cargo clippy --offline --all-targets -- -D warnings && cargo fmt --check` | **36 passed**, 0 warnings, clean, exit 0 — `repin-11cd443/sdk-test.log` |
| SDK source check (remote) | `build-slot.sh run --step check -- cargo horizon-mod check` (`HORIZON_SDK_BASE` exported) | exit 0, 383 API items, made for 11cd443 — `repin-11cd443/sdk-check.log` |
| package build ×2 (remote), lock strip (local) | `cargo horizon-mod build` twice, `zip -d Cargo.lock` on each, `cmp` | byte-identical, 57,464 B, SHA-256 `fb492da4…a69d`, 21 entries — `repin-11cd443/sdk-build.log`, `sdk-build-2.log` |
| artifact check + fits (local slot) | `cargo horizon-mod check <hmod> && cargo horizon-mod fits <hmod> --build 11cd443` | exit 0, "11cd443 made for" — `repin-11cd443/sdk-check-artifact.log` |
| two-package game build (local slot) | `build-two-mod.sh rebuild` | `native-11cd443-d264b6bfaeed`, both mods compile, exit 0 — `repin-11cd443/launcher-build.log` |
| in-game default | `build-slot.sh run --step e2e` (local; game leg) `tools/e2e.sh` | legs A–L, **PASS + EXIT:0** — `repin-11cd443/e2e-default.log` |
| in-game SELFTEST | `SELFTEST=1 tools/e2e.sh` | **FAIL + EXIT:1** at the freeze inversion — `repin-11cd443/e2e-selftest-freeze.log` |
| in-game control | `GAME=$CONTROL_GAME tools/e2e.sh` | **FAIL + EXIT:1**, oven id unknown — `repin-11cd443/e2e-control.log` |
| package gate | `python3 ports/tools/verify-sdk-package.py industrialization_overdrive` | 1/1 (note: it reads the pre-repin root evidence logs for test/clippy/fits) |
| recipe types | `python3 ports/tools/check-recipe-types.py industrialization_overdrive` | ok |

Compile steps (test/clippy/check/build) ran on the remote runner; the artifact `check`/`fits`,
the two-package launcher build and the game legs ran locally (`BUILD_LOCAL=1`) because they name
local absolute paths (SDK channel, launcher cache, exported game) that do not exist on the remote
box — the first remote e2e attempt failed with `missing horizon-ctl: /home/deepseek/atm10/…`
(EXIT:1, discarded).

## Changelog

- **0.1.3** — re-cut at pin `11cd443` (was `0a875da`); no behaviour change. Package 57,464 B,
  SHA-256 `fb492da4f871106a9c805a85e0cf4d65c4fe018f7376ddabb3db1afaa878a69d`. MPA re-checked and
  still `blocked(no-multiblock-input-surface)`.

## Verification

| Step | Command | Result |
|---|---|---|
| parent-surface matrix (re-run) | `python3 ports/industrialization_overdrive/tools/parent_surface.py` | **9/33 present** (was 0/33), exit 1 — `evidence/industrialization_overdrive/parent-surface-matrix-slice1.log` |
| licence read from the jar | `python3 ports/tools/audit_licences.py --mod industrialization_overdrive --fetch` | *declared MIT, effective MIT, matches True* |
| dispatch gate | `python3 var/autopilot/dispatch-gate.py industrialization_overdrive` | exit 0 (licence ok, not on `main`: first publication) |
| dependency, build refuses without the parent (0.1.2) | `horizon-launcher native-build <this package alone>` | exit 1, `industrialization_overdrive requires missing mod modern_industrialization (…reason… url)` — `dependency-refusal-0.1.2.log` (the 0.1.1 log is kept beside it) |
| dependency, game refuses without the parent (0.1.2) | the exported two-package game with `horizon-native-mods/modern_industrialization` removed, launched headless | exit 1, `Horizon: Compiled native mods cannot be loaded: modern_industrialization 0.2.3 …` — `dependency-refusal-game-0.1.2.log` (the engine refuses before any mod code runs; the 0.1.1 log shows our own load-time message) |
| pure core (red, 0.1.0) | `cargo test --offline`, tests written first | **133 errors**, exit 101 — `sdk-test-red.log` |
| transfer decision (red, 0.1.1) | `cargo test --offline` | **10 errors** (`transfer_count`/`Target` absent), exit 101 — `sdk-test-red-0.1.1.log` |
| overflow rule (red, 0.1.1) | the three new tests against the old tick | **3 failed / 2 passed**, exit 101 — `sdk-test-red-overflow-0.1.1.log` |
| recipe selection (red, 0.1.1) | the new test with the first-row-only selection | **0 passed / 1 failed** (`left: 0, right: 1`), exit 101 — `sdk-test-red-livelock-0.1.1.log` |
| complete-result rule (red, 0.1.2) | the three new tests against the 0.1.1 `outputs_fit`/`batches_that_fit` | **3 failed / 30 passed**, exit 101 — `sdk-test-red-two-outputs-0.1.2.log` |
| pump rule (red, 0.1.2, in game) | the counterfactual build (this tree with the 0.1.1 `pump_item`) on the same e2e | **FAIL** at leg K1: the hatch emptied, the controller left at 12 — 8 items destroyed — `industrialization_overdrive-e2e/e2e-counterfactual-0.1.1-pump.log` |
| pure core | `cargo test --offline` | **36 passed; 0 failed** — `sdk-test.log` |
| lints / format | `cargo clippy --offline --all-targets -- -D warnings`, `cargo fmt --check` | exit 0, 0 warnings; clean — `sdk-clippy.log`, `sdk-fmt.log` |
| SDK item count | `cargo horizon-mod check` on the tree | 382 items of the API (12 hooks), exit 0, only the two pre-existing `Default`/field notes — `sdk-check.log` |
| package | `cargo horizon-mod build` twice (`rm -f Cargo.lock` between, the same `zip -d Cargo.lock` on each), `cmp` | byte-identical, no packed lock, 21 entries — `sdk-build.log` |
| package shape | `cargo horizon-mod check industrialization_overdrive.hmod` | 57,441 B, SHA-256 `111f3e09…e383`, 21 entries, `0.1.2 (native-mod … for 26.3)` — `sdk-check-artifact.log` |
| forward fit | `fits --build 0a875da` / `fits --build 0b14f8a` | `0a875da  made for` / `0b14f8a  fits`, both exit 0 — `sdk-fits.log` |
| package gate | `python3 ports/tools/verify-sdk-package.py industrialization_overdrive` | **1/1** (`package matches the tree`, runtime byte-identical) |
| recipe types | `python3 ports/tools/check-recipe-types.py industrialization_overdrive` | `ok` (its own kind registered with type **and** serializer) |
| in-game (modded) | the two-package build, then `tools/e2e.sh` | `Compiling industrialization_overdrive (2 of 2)`; **PASS** + `EXIT:0`, legs A–L — `industrialization_overdrive-e2e/e2e-launcher-two-mod-0.1.2.log` |
| in-game (control) | the same with `GAME=$CONTROL_GAME` | **FAIL** + `EXIT:1` (`expected … got 'minecraft:air'`) — `e2e-control-0.1.2.log` |
| fail-capability ×5 | `SELFTEST=1` (freeze), `=overflow`, `=component`, `=limit`, `=outputs` | **FAIL** + `EXIT:1` each — `e2e-selftest-freeze-0.1.2.log`, `…-overflow-0.1.2.log`, `…-component-0.1.2.log`, `…-limit-0.1.2.log`, `…-outputs-0.1.2.log` |
| log gate | `python3 ports/tools/check-e2e-logs.py industrialization_overdrive-e2e --strict` | logs=20 ok=20, 0 missing-exit, 0 bad-exit |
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
8. **A world data pack reaches another package's recipe kind — and this port's table.** `/datapack
   create <id> <description>` (the description argument is required, and the subcommand is level 4)
   writes the pack and its `pack.mcmeta` with the engine's own data-pack format; a recipe file under
   `<world>/datapacks/<id>/data/<ns>/recipe/` plus `/reload` makes `Host::recipes_of_type` return it.
   This is how leg L installs a two-result coke-oven row and reads `own 1 + proxied 3`. The world
   root is `<HORIZON_HOME>/saves/<world>/datapacks`.
9. **`/data get block <pos> Items` is the item readout a release should use.** It serialises a mod
   block entity through `encode_block_entity`, which writes its container's `Items` including the
   component patch (`{components: {"minecraft:max_stack_size": 16}, count: 64, Slot: 0b, id: …}`), so
   an in-game leg can assert components and the mod needs no item-slot command of its own.
10. **`op`/`deop` exist only on a dedicated server at this pin.** They are registered by
    `register_dedicated`, so in a singleplayer world the harness cannot lower its own permission
    level to prove an operator gate from the negative side; a command block runs at game-master (2)
    and a function at `function-permission-level` (2 unless a dedicated server sets it). That is why
    review round two's point 3 was answered by **removing** the inventory diagnostic instead of
    gating it: the gate could be shown to work for an op, but not shown to refuse in this harness.


## Next slice

The next slice is the **Multi Processing Array**, the mod's second machine.

- **The gap line it comes from:** the family table's
  `multi_processing_array → blocked(no-multiblock-input-surface)` row, and the parent-surface
  matrix's four still-absent ids it needs: `solid_titanium_machine_casing`,
  `titanium_machine_casing_pipe`, `processing_unit`, `large_advanced_motor`. Until the parent ships
  them nothing can be built, so the row stays blocked; re-run `tools/parent_surface.py` at every new
  pin and start the slice the moment they are present. **Re-checked at `11cd443` (0.1.3 slice, start
  and end runs): still 9/33 present, all four ids ABSENT — the MPA slice remains
  `blocked(no-multiblock-input-surface)`; re-run the matrix when the parent next lands a slice.**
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
