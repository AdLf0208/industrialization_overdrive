# Industrialization Overdrive — Pyrolyse Oven and Multi Processing Array (Horizon)

A Horizon 26.3 port of [Industrialization Overdrive](https://github.com/WhitePhant0m/Industrialization-Overdrive)
1.14.0 by WhitePhant0m (MIT). This package ships two of the mod's machines: the **Pyrolyse Oven**
and the **Multi Processing Array**.

**Requires `modern_industrialization`** (the campaign's port, 0.2.3 or newer; the package declares
it in `horizon-mod.toml`, so a game without the parent refuses to load it by name): the oven is
built out of that mod's `bronze_plated_bricks`, its coils and its hatches, exactly as upstream is
built out of the parent's blocks.

## The Pyrolyse Oven

A 3 wide × 3 tall × 4 deep multiblock. The controller goes at the front-centre of the bottom
layer; the two end layers are bronze-plated bricks (any of those 17 positions may hold an item
input/output hatch, a fluid hatch or an **energy input** hatch), and the two middle layers are 16
coil blocks around a hollow centre.

The coil decides the machine's tier:

| coil | batch | EU cost |
|---|---|---|
| `modern_industrialization:cupronickel_coil` | up to 8 crafts at once | ×1.0 |
| `modern_industrialization:kanthal_coil` | up to 32 crafts at once | ×0.75 |

It runs **every coke-oven recipe** for the same inputs as a coke oven, plus its own
**4 × any burning log → 5 × charcoal** at 8 EU/t for 160 ticks (20 seconds). Energy comes from an
energy input hatch in the shell; items go in and out through item hatches, and a moved stack keeps
its name, damage and enchantments. A batch the output slot cannot hold is not started (its inputs
and energy stay where they are), and a run that finishes when the output has filled waits for room
instead of discarding its product. A move is sized by the stack's own `minecraft:max_stack_size`
and both of its writes must succeed, so a slot the game refuses leaves the items where they were. A
recipe that would make **two distinct items** is refused: the oven's output is one slot, so the
whole result could not be stored atomically, and nothing is spent on it.

The ore-processing by-product (creosote) is **not** produced yet: Horizon cannot store another
mod's fluid in a block-entity tank at this version, so that output is dropped. The oven **is**
craftable now: the jar's own shaped recipe (`MCM/OHO/BCB` - electronic circuits, coke ovens, an
advanced machine hull, cupronickel wire and bronze-plated bricks) is carried in this package and
runs in a crafting table; its parent-machine (`assembler`) variant is not carried, because the
parent's assembler only runs its own compiled-in rows and never reads another package's recipe
file.

## The Multi Processing Array

A 3 wide × 3 tall × N deep multiblock (N = 3, 5, 7 or 9) of the parent's
`solid_titanium_machine_casing`, a `titanium_machine_casing_pipe` centre column and glass windows.
The controller is the front-centre on the middle row. The front face takes energy input hatches,
the top row item and fluid input hatches, the bottom row item and fluid output hatches. The four
nested sizes cap the hosted machines at 8, 16, 32 and 64 (the largest shell it can prove wins).

Its machine slot takes a stack of **electric crafting multiblock** items - this package's own
`pyrolyse_oven` is the one this campaign ships - and it runs that machine's recipes in batches:
one batch per hosted machine, at the MPA's own EU cost multiplier (upstream's default ×1.0). With
no machine in the slot nothing runs and no energy is spent.

It is craftable too: the jar's own shaped recipe (`ADA/CSC/ADA` - four large advanced motors, two
solid titanium machine casings, two processing units and an assembler) is carried in this package
and runs in a crafting table. Its `assembler` variant is not carried, for the same reason as the
oven's.

## Commands

| command | what it answers |
|---|---|
| `/industrialization_overdrive info <x> <y> <z>` | a controller's buffer, run progress, rate, `formed`, how many members are missing, the hatch layout, and for the oven the tier and recipe counts, for the MPA the shell size, its machine cap, the hosted machines and the recipe count |
| `/industrialization_overdrive recipes` | the oven's recipe table: its own recipe and the parent's coke recipes read by type |

Both are read-only readouts of **this oven's own** state (upstream has a GUI instead). They read no
other holder's inventory: `/data get block <x> <y> <z> Items` is vanilla's own read when a harness
or an operator needs one item slot, components included.

## Licence

MIT, as upstream. Textures and the recipe/loot data come from the jar; the code is a clean-room
Rust rewrite. See `LICENSE` and `LICENSE-NOTICE.md`.
