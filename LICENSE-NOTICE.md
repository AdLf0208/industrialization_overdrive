# Licence notice — `industrialization_overdrive` (Horizon port)

This package is a **clean-room Rust rewrite** of *Industrialization Overdrive* 1.14.0 by
WhitePhant0m, for Horizon 26.3, and it is distributed under the same **MIT** licence the upstream
mod uses (`META-INF/neoforge.mods.toml`: `license="MIT"`; `LICENSE.md` in the upstream repository,
`Copyright (c) 2024 WhitePhant0m`). The full text is in [`LICENSE`](LICENSE).

What comes from where:

- **Code** (`src/`): written for this port from the behaviour of the artefact — the shell in
  `PyrolyseOvenBlockEntity.initTiers` and `MultiProcessingArrayBlockEntity`'s static block, the
  tier data map, the recipe files and the parent's block semantics, as `FINDINGS.md` records. No
  Java was translated.
- **Data** (`data/industrialization_overdrive/recipe/pyrolyse_oven/charcoal_from_logs.json`,
  `data/industrialization_overdrive/recipe/machines/pyrolyse_oven/craft.json`,
  `data/industrialization_overdrive/recipe/machines/multi_processing_array/craft.json`,
  `data/industrialization_overdrive/loot_table/blocks/pyrolyse_oven.json`,
  `data/industrialization_overdrive/loot_table/blocks/multi_processing_array.json`): the jar's
  own files, carried as data.
- **Textures** (`assets/industrialization_overdrive/textures/block/machines/pyrolyse_oven/*.png`
  and `.../multi_processing_array/*.png`): the jar's own textures, SHA-256
  `0d1de77da8066ccadb9f3f4ed14479a6059075b31045245bd61448c88f3f1088`
  (`pyrolyse_oven/overlay_front`) and
  `77f1000173f9f39205b4c6e46300c102c0c254b4dadfa8a2bf83f3de6b58a560`
  (`pyrolyse_oven/overlay_front_active`), `123fb347e407f691a9b39abc79e22c09c3b74af77ba47deeeba1b40e765cbaa6`
  (`multi_processing_array/overlay_front`) and
  `00bef3b54b6a253ecb38aab889bab08f85fa8e12e6a7c525c29f0fd146651b23`
  (`multi_processing_array/overlay_front_active`), carried unchanged.
- **The casing textures and every shell block** are the parent mod's
  (`modern_industrialization`), which this package references by id and does not ship. Neither
  machine can be built without it — the dependency the upstream `neoforge.mods.toml` declares
  (`modern_industrialization [2.5.4, 2.6-)`).
- **The block models** are port-authored (plain cubes, as the parent port's blocks are): the
  upstream models are JSON files for MI's `modern_industrialization:machine` loader, a client-side
  parent feature that is not ported.
- **`data/minecraft/tags/block/{mineable/pickaxe,needs_stone_tool}.json`** carry this jar's own tag
  entries, with the block ids it declares.
