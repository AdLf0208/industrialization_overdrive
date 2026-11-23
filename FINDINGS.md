# Industrialization Overdrive 1.14.0 — what the artefact contains

Read for the first port of `industrialization_overdrive` in the ATM10 campaign (2026-11-21/22).
Three read-only artefacts:

- the jar the pack ships, `industrialization_overdrive-1.14.0+1.21.1.jar`
  (178,359 B, SHA-256 `8b0a920a49d43ef4ba884c478e9e64ebc700913cc6ba257d4e89c4d7131cb545`,
  kept at `ports/_shared/licence-cache/`; `META-INF/neoforge.mods.toml` declares `license="MIT"`,
  `authors="White_Phantom"`), and
- the public repository `WhitePhant0m/Industrialization-Overdrive` at **`master` `ca57bf0`**
  (cloned to `/tmp/opencode/io-upstream`, deleted after this file was written), and
- the parent, `ports/modern_industrialization` 0.2.3 (the campaign's port), whose blocks and
  recipes this add-on builds on.

The 1.14.0 tag is **gone from the remote**: `git ls-remote --tags` lists only `1.15.0` and
`1.15.1`, and the earlier slice's `8a97e1d` is not fetchable. The jar's own data files are the
authority for every number this port ships, and `master` was read for the shape (which is
unchanged between 1.14.0 and 1.15.x — `initTiers` builds the same template, and the datagen still
writes `eu 8`, `duration 32*20/4 = 160`). Analysis only: nothing below is copied Java, and the
port is a clean-room Rust rewrite.

The mod is **an add-on to Modern Industrialization 2.5.x** (`neoforge.mods.toml` requires
`modern_industrialization [2.5.4, 2.6-)` and `tesseract_api [1.12.16, 1.13-)`, both required). Its
own description says so: *"Addon for Modern Industrialization that adds more machines."*

## The whole content of the jar

| kind | what | where |
|---|---|---|
| block | `industrialization_overdrive:pyrolyse_oven` | `IOBlocks`/`IOMachines` (code), blockstate + model + 2 textures |
| block | `industrialization_overdrive:multi_processing_array` | `IOBlocks`/`IOMachines` (code), blockstate + model + 2 textures |
| item | `industrialization_overdrive:terminal` (Multiblock Builder) | `IOItems`, 3 models |
| item | `industrialization_overdrive:upgrade_stacker` (+ `_filled`) | `IOItems`, model + 2 textures |
| item | `industrialization_overdrive:vajra` | `IOItems`, model + animated texture (`.png.mcmeta`) |
| recipes | 2 shaped crafting (`terminal`, `upgrade_stacker`), 2 block `craft` shaped, 3 `modern_industrialization:assembler` | `data/.../recipe/**` |
| recipe | 1 *own-type* machine recipe, `pyrolyse_oven/charcoal_from_logs` | `data/.../recipe/pyrolyse_oven/` |
| data map | `pyrolyse_oven_tier` on `modern_industrialization:cupronickel_coil` (8, x1.0) and `kanthal_coil` (32, x0.75) | `data/.../data_maps/block/` |
| tags | `minecraft:mineable/pickaxe`, `needs_stone_tool`; item tags `axes`/`hoes`/`pickaxes`/`shovels`, five `enchantable/*`; own `multi_processing_array_blacklist` = `modern_industrialization:fusion_reactor` | `data/**` |
| loot | one self-drop table per block | `data/.../loot_table/blocks/` |
| guide book | 5 markdown pages under `assets/modern_industrialization/mi_guidebook/io_guide/` | (GuideME, the parent's book) |

No entities, no worldgen, no dimensions, no commands, no config beyond two numbers (batch limits),
no menus of its own: every screen is the parent's `MachineScreen`.

## Slice 1: the Pyrolyse Oven, read from the artefact

`PyrolyseOvenBlockEntity extends` Tesseract's
`AbstractElectricMultipliedCraftingMultiblockBlockEntity` (which extends MI's
`AbstractElectricCraftingMultiblockBlockEntity` → `MultiblockMachineBlockEntity`).

### The shell (`PyrolyseOvenBlockEntity.initTiers`, master `ca57bf0`)

```java
SimpleMember casing = SimpleMember.forBlock(MI.id("bronze_plated_bricks"));
HatchFlags hatches = new HatchFlags.Builder()
        .with(HatchTypes.FLUID_INPUT, HatchTypes.FLUID_OUTPUT,
              HatchTypes.ITEM_INPUT, HatchTypes.ITEM_OUTPUT, HatchTypes.ENERGY_INPUT)
        .build();
for (int z = 0; z < 4; z++) {
    boolean isFront = z == 0, isBack = z == 3;
    for (int x = -1; x <= 1; x++)
        for (int y = -1; y <= 1; y++) {
            boolean isCenter = x == 0 && y == 0;
            if (isFront || isBack) builder.add(x, y, z, casing, hatches);
            else if (!isCenter) builder.add(x, y, z, coil);
        }
}
```

One template per tier (`SHAPE_TEMPLATES[TIERS.size()]`), and `build()` removes the controller's own
position. That is **3 wide × 3 tall × 4 deep**, 34 positions less the controller = **33 members**:
**17 casing positions** (the two end layers, 9 each, less the controller) — every one of them
hatchable with the five kinds above, **no energy output** — and **16 coil positions** (the two
middle layers, 9 each less the centre), which are coil only. The centres `(0,0,1)` and `(0,0,2)`
are not part of the shape at all.

### The tier (`data_maps/block/pyrolyse_oven_tier.json`)

```json
{"values": {
  "modern_industrialization:cupronickel_coil": {"batch_size": 8,  "eu_cost_multiplier": 1.0},
  "modern_industrialization:kanthal_coil":     {"batch_size": 32, "eu_cost_multiplier": 0.75}}}
```

`initTiers` sorts the map by `batch_size`, so cupronickel is template 0. `getMaxMultiplier()` is
the tier's batch size and `EuCostTransformer` is `EuCostTransformers.percentage(tier)` — a
percentage of the recipe's own EU/t, not a flat rate.

### The recipe (`data/industrialization_overdrive/recipe/pyrolyse_oven/charcoal_from_logs.json`)

`type industrialization_overdrive:pyrolyse_oven`, `eu 8`, `duration 160`,
`item_inputs [4 × #minecraft:logs_that_burn]`, `item_outputs [5 × minecraft:charcoal]`,
`fluid_outputs [1000 mB modern_industrialization:creosote]` (the datagen writes
`32 * 20 / 4 = 160` ticks).

**One item result, and that is all the shipped data has.** Every row this oven can read here has a
single `item_outputs` entry: this jar's file above, and the parent's `coke_oven/coke.json` and
`coke_oven/coke_dust.json` (`item_outputs` one item each, plus a fluid). The *format* is a list on
both sides — MI's `MachineRecipe` holds `List<ItemStack>` for its outputs, and `item_outputs` is a
JSON array in this jar and a JSON object in MI's files — so a data pack can declare a row with two
distinct item results for the `pyrolyse_oven` kind **or** for the proxied `coke_oven` kind. The port
accepts such a row at parse time and refuses to run it in game, because its output is one slot
(0.1.2, review round two); the shipped table never triggers the rule.

### The recipe type

`PyrolyseOvenRecipeType extends ProxyableMachineRecipeType` and serves its own recipes **plus every
`MIMachineRecipeTypes.COKE_OVEN` recipe** at runtime; the guide book promises exactly that
(*"capable of processing the same recipes as the Coke Oven"*) plus the 4:5 wood-to-charcoal bonus.

### The tick

`AbstractElectricMultipliedCraftingMultiblockBlockEntity`: the multiblock draws EU from its energy
hatches each tick (`appendEnergyInputs`), runs up to `getMaxMultiplier()` copies of the same recipe
at once (batch crafting), and costs `eu × tier multiplier` a tick per copy. The creosote leaves
through a fluid output hatch.

## What this slice ships, and where the rewrite differs

| Upstream | This port (0.1.0) | Why |
|---|---|---|
| the shape match, the hatches and `MultiblockMachineBlockEntity` are MI's code | the match, the hatch set and the aggregation are this port's own, from the pin's block-entity API (`block_changed` + `level_tick_post`) | the SDK at `0a875da` has no multiblock framework (`grep -ri multiblock` over the pin's crates: 0 hits); the parent port's coke oven is the same shape, and its slice 3/4 is the proof it works |
| the controller draws EU straight out of every energy hatch's component | the controller keeps one FE buffer, and `level_tick_post` moves the hatches' energy into it each tick | a block-entity tick carries no level, so it cannot address a hatch; same deviation the parent's coke oven records |
| the run's EU is `eu × tier multiplier` a tick per copy | the same, in milli-EU so kanthal's `×0.75` stays exact (2 EU/t → 1.5 EU/t) | integer arithmetic; a 0.75 multiplier is not always a whole EU |
| the oven reads the parent's coke recipes through `MIMachineRecipeTypes.COKE_OVEN` in memory | it reads them at run time through `Host::recipes_of_type("modern_industrialization:coke_oven")`, the kind the parent package registers | that is the pin's mod-readable machine recipe kind; the readout prints `own 1 + proxied 2` so the resolution is evidence, not a claim |
| the creosote by-product leaves through a fluid output hatch | **not ported**: the recipe's fluid output is dropped, the fluid hatch is a shell member with a declared 4,000 mB tank | a mod fluid cannot live in a block-entity tank through the pin's `fluid_insert` (`enderstorage`'s measured gap); upstream itself drops a chance output when a machine has nowhere to put it |
| the block's model is the parent's `modern_industrialization:machine` loader (casing + overlays) | a port-authored plain cube model with the parent's casing texture and this jar's own front overlay | the custom model loader is a client-side parent feature |
| the machine's GUI is the parent's `MachineScreen` | no GUI; `/industrialization_overdrive info` is the readout | menus are a later slice; the command is the harness's way in |
| the block craft recipe (2 × electronic_circuit, 2 × advanced_machine_hull, 2 × cupronickel_wire_magnetic, 2 × coke_oven, 3 × bronze_plated_bricks) | **not carried** — three of its five ingredients are parent items the parent port does not ship | a carried recipe that can never be crafted is dead data (parity rule); recorded as `blocked(modern_industrialization:electronic_circuit, advanced_machine_hull, cupronickel_wire_magnetic)` |
| the assembler recipe | **not carried** — `modern_industrialization:assembler` does not exist in the parent port | `blocked(modern_industrialization:assembler)` |
| the guide-book page | **not carried** — it is the parent's GuideME book, which the parent port does not ship | `not ported (parent book)` |

## The other four families, and what each binds to

| family | state at this pin |
|---|---|
| **Multi Processing Array** | `blocked(no-multiblock-input-surface)`: its inventory takes **complete MI electric multiblocks as items**, and its tick is a mixin into the parent's `AbstractElectricMultipliedCraftingMultiblock`; its shell (`solid_titanium_machine_casing`, `titanium_machine_casing_pipe`) and its recipe (`processing_unit`, `large_advanced_motor`) are absent from the parent port |
| **Upgrade Stacker** | `blocked(modern_industrialization:turbo_upgrade, no-parent-upgrade-slot)`: MI's upgrade item and `UpgradeComponent`, plus the `SlotPanel` its mixin patches; the parent port has neither |
| **Vajra** | `blocked(modern_industrialization:advanced_motor, digital_circuit, turbo_upgrade, overdrive_module, sodium_battery, diesel_mining_drill, diesel_chainsaw, cryofluid)`: seven parent items and a fluid its assembler recipe names, and the parent's `DynamicToolItem`. The pin *does* expose `hook:player_break_speed`, so the speed modes are expressible — the artefacts are not |
| **Multiblock Builder** (`terminal`) | `blocked(no-client-action-path, no-parent-shape-api)`: it builds MI multiblocks from `ShapeTemplate` members, has a client renderer and a keybind, and the parent port exposes no shape-matching API to another mod |

## Upstream defects

None to record. The 4:5 wood-to-charcoal ratio is deliberate and documented in the guide book, and
the data map's two rows are consistent with the two coils MI 2.5 ships. The one thing a reader may
trip over is the *object vs array* form of `item_inputs`: the add-on's own file writes an array, the
parent's carried coke files write a single object. Both are MI's own machine-recipe style, so this
port's reader accepts both (and a test pins each).
