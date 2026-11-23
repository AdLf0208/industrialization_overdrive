//! Industrialization Overdrive for Horizon — the Pyrolyse Oven (slice 1).
//!
//! Upstream's oven is a Tesseract/MI multiblock: a `ShapeTemplate` of its parent's casing and
//! coil blocks, a batch size and EU cost multiplier keyed on the coil, and a recipe type that
//! serves the parent's coke-oven recipes. At this pin the SDK has no multiblock framework, so
//! the shell match, the hatches and the energy aggregation are this port's own, built from the
//! same primitives the parent port's coke oven uses: a controller block entity, `block_changed`
//! to match the shape (the level is read-only there), and `level_tick_post` to write the answer
//! and pump the hatches (that hook is where the writer is). Every number and rule lives in
//! [`runtime`], which is pure; this file is the glue.
//!
//! The shell is made of the **parent's** blocks (`bronze_plated_bricks`, the coils, the bronze
//! and energy hatches), so the package is only usable beside `modern_industrialization` — the
//! dependency its own `neoforge.mods.toml` declares. The two-package game is what
//! `tools/build-two-mod.sh` builds for the in-game leg.
pub mod runtime;

use std::sync::{Arc, Mutex, MutexGuard};

use mod_api::{
    self, BlockChangedEvent, BlockEntityEvent, BlockEntityOnLoadEvent, BlockEntityPart,
    BlockEntityRef, BlockEntityTickEvent, BlockEntityTickReply, BlockEntityTicksEvent, BlockPart,
    Command, CommandArgumentValue, CommandInvocation, Compound, Flow, Hooks, Host, HostSide,
    Identifier, ItemKey, ItemStack, LevelHost, LevelRef, LevelSide, LevelTickPostEvent,
    ModContainer, ModEnergyBuffer, RegisterCommandsEvent, Registrar, RegistrationContext,
    RunModCommandEvent, ServerHost, Tag, Text, Transaction,
};

use runtime::{
    CoilTier, FE_PER_EU, Hatch, OVEN_CAPACITY_FE, OVEN_ID, Oven, OvenRecipe, PROXIED_KIND,
    RECIPE_KIND, ReadRecipe, RecipeInput, Saved, Slots, Status, Target, builtin_recipes,
    hatch_offsets, match_shape, merge_recipes, move_energy_count, recipes_from, shell_relevant,
    transfer_count,
};

/// The block entity type's name, `industrialization_overdrive:pyrolyse_oven`: the same path as
/// the block's, so one string names both halves.
const ENTITY_TYPE: &str = "pyrolyse_oven";

/// The controller's item input slot, which the shell's input hatch feeds.
const INPUT_SLOT: usize = 0;

/// The controller's item output slot, which the shell's output hatch drains.
const OUTPUT_SLOT: usize = 1;

/// The controller's two slots.
const SLOTS: usize = 2;

/// The same two slots as the item-slot API takes them.
const INPUT_SLOT_ID: u32 = 0;
const OUTPUT_SLOT_ID: u32 = 1;

/// The marker this port keeps in its first data slot — no menu shows it — meaning "the engine
/// has sized this entity's item slots". `data` is the one payload field nothing saves, so it is
/// empty on a fresh entity and after every reload, which is exactly when the slots are grown.
const SLOTS_READY: i32 = 1;

/// The mod: no settings of its own, so its state is the game's.
#[derive(Default)]
struct Mod;

#[mod_api::horizon_mod]
impl Hooks for Mod {
    /// Declare the oven: its block entity type with the Part that answers for it, the two
    /// capabilities the block exposes (its slots and its buffer), and its recipe kind, so the
    /// jar's own recipe loads and another mod can read it by type.
    fn register(&self, r: &mut dyn Registrar, _cx: &RegistrationContext) {
        let block = r.block_key(OVEN_ID);
        let kind = r
            .block_entity_type(ENTITY_TYPE)
            .blocks(&[ENTITY_TYPE])
            .build();
        // The type is this mod's own and the Part is attached once, so neither refusal (a vanilla
        // type, or the same Part twice) can happen here.
        let _ = r.block_entity_part(&kind, OvenPart);
        // Two slots: the run's own input and output buffers, which `pump_hatches` feeds and
        // drains from the shell's item hatches (a block-entity tick has no level to reach them
        // with).
        r.block_container(
            &block,
            ModContainer {
                slots: SLOTS,
                faces: std::array::from_fn(|_| (0..SLOTS).collect()),
                inputs: vec![INPUT_SLOT],
                outputs: vec![OUTPUT_SLOT],
                ..Default::default()
            },
        );
        // The controller's buffer: an electric multiblock inserts and nothing drains it through
        // the capability; the shell's energy hatches are what fills it.
        // The literal names every field the buffer has at this pin: the `check` report says so,
        // and a later build that adds one is what `fits` is for.
        r.block_energy(
            &block,
            ModEnergyBuffer {
                capacity: OVEN_CAPACITY_FE,
                max_insert: OVEN_CAPACITY_FE,
                max_extract: 0,
                insert_faces: [true; 6],
                extract_faces: [false; 6],
            },
        );
        // The jar's own recipe kind: `data/industrialization_overdrive/recipe/pyrolyse_oven/`
        // loads against it, and `Host::recipes_of_type` gives its id and file to this port (and
        // to anyone else) at run time.
        r.register_recipe_type(RECIPE_KIND);
        r.register_raw_recipe_serializer(RECIPE_KIND, RECIPE_KIND);
    }

    /// `/industrialization_overdrive recipes|info|stack`: the readout, the proxied table, and one
    /// item slot of a block entity.
    ///
    /// The literal usage is registered **first**: at this pin the first usage of a command
    /// loses its argument nodes (`info <x:integer>…` first arrived with no arguments, and so did
    /// a later probe usage), so the usage without arguments takes that place. Recorded in
    /// `notes.md` as a pin finding; the parent's `modern_industrialization` registers its literal
    /// usages first for the same reason. A command takes at most four usages at this pin.
    fn register_commands(&self, _host: &mut dyn ServerHost, event: &mut RegisterCommandsEvent<'_>) {
        event
            .commands
            .push(Command::new("industrialization_overdrive recipes"));
        event.commands.push(Command::new(
            "industrialization_overdrive info <x:integer> <y:integer> <z:integer>",
        ));
        event.commands.push(Command::new(
            "industrialization_overdrive stack <x:integer> <y:integer> <z:integer> <slot:integer>",
        ));
    }

    /// The three command bodies.
    fn run_mod_command(
        &self,
        host: &mut dyn ServerHost,
        event: &mut RunModCommandEvent<'_>,
    ) -> Flow {
        let literals = &event.command.literals;
        if literals.first().map(String::as_str) != Some("industrialization_overdrive") {
            return Flow::Continue;
        }
        match literals.get(1).map(String::as_str) {
            Some("info") => {
                report(host, event.command);
                Flow::Cancel
            }
            Some("stack") => {
                report_stack(host, event.command);
                Flow::Cancel
            }
            Some("recipes") => {
                list_recipes(host);
                Flow::Cancel
            }
            _ => Flow::Continue,
        }
    }

    /// A block the authoritative server wrote: if it is a shell member, a hatch or a controller,
    /// re-match every controller that position belongs to and queue the answer. Upstream keeps
    /// its `ShapeMatcher` current on block updates for the same reason.
    fn block_changed(&self, level: &dyn LevelHost, event: &mut BlockChangedEvent) {
        let (Some(old), Some(new)) = (level.state_block(event.old), level.state_block(event.new))
        else {
            return;
        };
        if !shell_relevant(old) && !shell_relevant(new) {
            return;
        }
        let dimension = event.dimension.key().id();
        let pos = [event.pos.x, event.pos.y, event.pos.z];
        for offset in controller_offsets() {
            let controller = [pos[0] - offset[0], pos[1] - offset[1], pos[2] - offset[2]];
            if level_block(level, controller) != Some(OVEN_ID) {
                continue;
            }
            let matched = match_shape(&LevelShell { level }, controller);
            queue_match(dimension, controller, matched);
        }
    }

    /// The end of a level's tick: write the queued shape matches into the controllers' saved
    /// data (which is where the tick and the readout read `formed` from), then pump every formed
    /// oven's hatches.
    fn level_tick_post(&self, host: HostSide<'_>, event: &mut LevelTickPostEvent) {
        let HostSide::Server(host) = host else {
            return;
        };
        let Some(dimension) = event.level.dimension().id(&*host) else {
            return;
        };
        for entry in take_matches(&dimension) {
            let Some(entity) = host.block_entity(event.level, entry.pos) else {
                if entry.retries > 0 {
                    queue_retry(entry);
                }
                continue;
            };
            let (kind, nbt) = {
                let base: &dyn Host = &*host;
                (
                    entity.kind(base).map(|kind| kind.id(base)),
                    entity.data(base),
                )
            };
            if kind.as_deref() != Some(OVEN_ID) {
                continue;
            }
            let Some(nbt) = nbt else {
                if entry.retries > 0 {
                    queue_retry(entry);
                }
                continue;
            };
            let codes = hatch_codes(&entry.hatches);
            let saved = match nbt.get(&"hatchKinds".into()) {
                Some(Tag::IntArray(values)) => values.clone(),
                _ => Vec::new(),
            };
            let coil = entry.coil.map_or(-1, CoilTier::code);
            if be_int(&nbt, "formed") != i32::from(entry.formed)
                || be_int(&nbt, "shellMissing") != i32::from(entry.missing)
                || be_int(&nbt, "coilTier") != coil
                || saved != codes
            {
                let mut patch = Compound::new();
                patch.insert("formed".into(), Tag::Int(i32::from(entry.formed)));
                patch.insert("shellMissing".into(), Tag::Int(i32::from(entry.missing)));
                patch.insert("coilTier".into(), Tag::Int(coil));
                patch.insert("hatchKinds".into(), Tag::IntArray(codes));
                let _ = entity.merge_data(host, patch);
            }
            set_formed(&dimension, entry.pos, entry.formed);
        }
        // Every formed oven pumps its hatches once a tick: the run's own two slots are internal,
        // and the shell's hatches are the inventory a hopper, a pipe or a player reaches.
        for pos in formed_in(&dimension) {
            if !pump_hatches(host, event.level, pos) {
                set_formed(&dimension, pos, false);
            }
        }
    }
}

/// The controller's block entity Part: its data, its tick, and the item slots its hatches carry.
///
/// The `formed` flag is not written here: it is the shape match's answer, written by
/// [`Hooks::level_tick_post`] because a block-entity tick has no level to read the shell with.
struct OvenPart;

#[mod_api::horizon_part]
impl BlockPart for OvenPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for OvenPart {
    /// A fresh controller starts empty, and unformed until a match says otherwise.
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    /// The controller ticks on the server, so an unformed oven is still seen to be idle.
    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// A loaded controller that saved `formed` rejoins the pump list: a world reload fires no
    /// `block_changed`, so without this the hatches of an oven that was already built would stop
    /// moving items after a restart.
    fn block_entity_on_load(&self, host: HostSide<'_>, event: &mut BlockEntityOnLoadEvent) {
        let HostSide::Server(host) = host else {
            return;
        };
        let base: &dyn Host = &*host;
        let (Some(level), Some(pos), Some(nbt)) = (
            event.entity.level(base),
            event.entity.position(base),
            event.entity.data(base),
        ) else {
            return;
        };
        let Some(dimension) = level.dimension().id(base) else {
            return;
        };
        if be_int(&nbt, "formed") != 0 {
            set_formed(&dimension, pos, true);
        }
    }

    /// One tick of the oven: start a run if the shell is whole and the input slot fits, spend the
    /// run's EU out of the buffer, and finish it into the output slot.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let fields = &mut *event.entity;
        // The engine sizes a mod block entity's own `items` only on a tick that answers
        // `Changed`; `Unchanged` discards the payload, and a fresh or reloaded entity starts with
        // an empty `items` (the save keeps only the occupied slots). The shape match writes
        // `formed` with `merge_data`, which reloads the entity, so the length check catches that
        // as well. `data` is the one payload field nothing saves, so an empty `data` is exactly
        // "this entity has not been materialised in this session yet".
        let fresh = !fields.data.is_empty() && fields.items.len() >= SLOTS;
        if !fresh {
            fields.items.resize(SLOTS, None);
            fields.data = vec![SLOTS_READY];
        }
        let before = oven_state(&fields.nbt);
        let mut state = before.clone();
        let table = recipe_table(host);
        let ticked = {
            let mut slots = SlotsView {
                host,
                items: &mut fields.items,
            };
            state.tick(&mut slots, &table)
        };
        if ticked.active || ticked.crafted.is_some() || state != before {
            store(&mut fields.nbt, &state);
        } else if fresh {
            // Nothing ran and nothing moved, and the slots are already there: no chunk dirty,
            // no comparator update, and the original payload is kept.
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

/// The block entity's slots seen through [`Slots`]: slot 0 in, slot 1 out, each one stack of the
/// item's own `max_stack_size`.
struct SlotsView<'a> {
    host: &'a mut dyn ServerHost,
    items: &'a mut Vec<Option<ItemStack>>,
}

impl SlotsView<'_> {
    fn base(&self) -> &dyn Host {
        &*self.host
    }

    fn slot(&self, index: usize) -> Option<&ItemStack> {
        self.items.get(index).and_then(Option::as_ref)
    }

    /// Whether `key` is what `ing` names: the item itself, or a member of its tag.
    fn matches(&self, key: ItemKey, ing: &RecipeInput) -> bool {
        let host = self.base();
        match ing {
            RecipeInput::Id(id) => key.id(host) == *id,
            RecipeInput::Tag(tag) => item_in_tag(host, key, tag),
        }
    }

    fn key(&self, item: &str) -> Option<ItemKey> {
        self.base().item_key(&Identifier::parse(item).ok()?)
    }

    fn stack_size(&self, key: ItemKey) -> u32 {
        self.base()
            .max_stack_size(key)
            .unwrap_or(runtime::STACK_SIZE)
    }
}

impl Slots for SlotsView<'_> {
    fn count(&self, ing: &RecipeInput) -> u32 {
        match self.slot(INPUT_SLOT) {
            Some(stack) if self.matches(stack.item(), ing) => stack.count(),
            _ => 0,
        }
    }

    fn take(&mut self, ing: &RecipeInput, amount: u32) -> u32 {
        let taken = match self.items.get(INPUT_SLOT).and_then(Option::as_ref) {
            Some(stack) if self.matches(stack.item(), ing) => stack.count().min(amount),
            _ => return 0,
        };
        if taken > 0 {
            // The remainder keeps the stack's component patch: a name, damage or enchantment
            // belongs to the items that were not consumed.
            self.items[INPUT_SLOT] = self.items[INPUT_SLOT]
                .take()
                .and_then(|stack| stack.shrink(taken));
        }
        taken
    }

    fn room(&self, item: &str, amount: u32) -> u32 {
        let Some(key) = self.key(item) else {
            return 0;
        };
        let stack_size = self.stack_size(key);
        let mut room = 0;
        for index in OUTPUT_SLOT..self.items.len() {
            match self.slot(index) {
                Some(stack) if stack.item() == key => {
                    room += stack_size.saturating_sub(stack.count());
                }
                Some(_) => {}
                None => room += stack_size,
            }
        }
        room.min(amount)
    }

    fn put(&mut self, item: &str, amount: u32) -> u32 {
        let Some(key) = self.key(item) else {
            return amount;
        };
        let stack_size = self.stack_size(key);
        let mut left = amount;
        for index in OUTPUT_SLOT..self.items.len() {
            if left == 0 {
                break;
            }
            match self.items.get_mut(index).and_then(Option::as_mut) {
                Some(stack) if stack.item() == key => {
                    // Growing the stack keeps its component patch; rebuilding it from the id
                    // would silently strip a name or an enchantment the slot already held.
                    let fits = stack_size.saturating_sub(stack.count()).min(left);
                    if stack.grow(fits).is_ok() {
                        left -= fits;
                    }
                }
                Some(_) => {}
                None => {
                    let fits = stack_size.min(left);
                    self.items[index] = ItemStack::new(key, fits);
                    left -= fits;
                }
            }
        }
        left
    }
}

/// Whether `item` is in the server's merged item tag `tag`; an unknown tag answers false.
fn item_in_tag(host: &dyn Host, item: ItemKey, tag: &str) -> bool {
    let Ok(tag) = Identifier::parse(tag) else {
        return false;
    };
    let Some(key) = host.tags().key(&tag) else {
        return false;
    };
    host.tags().is_in_tag(item, key).unwrap_or(false)
}

/// A saved int of the block entity's compound, 0 when absent.
fn be_int(nbt: &Compound, key: &str) -> i32 {
    match nbt.get(&key.into()) {
        Some(Tag::Int(value)) => *value,
        _ => 0,
    }
}

fn set_be_int(nbt: &mut Compound, key: &str, value: i32) {
    nbt.insert(key.into(), Tag::Int(value));
}

/// A saved long of the block entity's compound, 0 when absent.
fn be_long(nbt: &Compound, key: &str) -> i64 {
    match nbt.get(&key.into()) {
        Some(Tag::Long(value)) => *value,
        _ => 0,
    }
}

fn set_be_long(nbt: &mut Compound, key: &str, value: i64) {
    nbt.insert(key.into(), Tag::Long(value));
}

/// A saved string of the block entity's compound.
fn be_string(nbt: &Compound, key: &str) -> Option<String> {
    match nbt.get(&key.into()) {
        Some(Tag::String(value)) => Some(value.to_string_lossy()),
        _ => None,
    }
}

fn set_be_string(nbt: &mut Compound, key: &str, value: Option<&str>) {
    match value {
        Some(value) => {
            nbt.insert(key.into(), Tag::String(value.into()));
        }
        None => {
            nbt.remove(&key.into());
        }
    }
}

/// The saved hatch layout: one code per hatchable position, `-1` for a position holding none.
fn be_hatch_codes(nbt: &Compound) -> Vec<i32> {
    match nbt.get(&"hatchKinds".into()) {
        Some(Tag::IntArray(values)) => values.clone(),
        _ => Vec::new(),
    }
}

/// The saved hatch layout as kinds, `None` where a position holds no hatch.
fn be_hatch_kinds(nbt: &Compound) -> Vec<Option<Hatch>> {
    let codes = be_hatch_codes(nbt);
    hatch_offsets()
        .into_iter()
        .enumerate()
        .map(|(index, _)| {
            codes
                .get(index)
                .copied()
                .filter(|code| *code >= 0)
                .and_then(Hatch::from_code)
        })
        .collect()
}

/// The saved oven; `formed`, `shellMissing`, `hatchKinds` and `coilTier` are the shape match's
/// answer, written by [`Hooks::level_tick_post`] rather than by the tick.
fn oven_state(nbt: &Compound) -> Oven {
    let hatches = be_hatch_kinds(nbt).iter().flatten().count();
    Oven::from_saved(&Saved {
        energy: be_int(nbt, "energy"),
        used_milli_fe: be_long(nbt, "usedEnergy"),
        run_milli_fe: be_long(nbt, "recipeEnergy"),
        per_tick_milli_fe: be_long(nbt, "recipeMaxEu"),
        batches: u32::try_from(be_int(nbt, "batches").max(0)).unwrap_or(0),
        active: be_string(nbt, "activeRecipe"),
        formed: be_int(nbt, "formed") != 0,
        missing: u8::try_from(be_int(nbt, "shellMissing").clamp(0, 33)).unwrap_or(0),
        hatches: u32::try_from(hatches).unwrap_or(u32::MAX),
        coil: CoilTier::from_code(be_int(nbt, "coilTier")).unwrap_or_default(),
    })
}

/// Writes the run back under upstream's own field names, leaving the match's four keys alone.
fn store(nbt: &mut Compound, state: &Oven) {
    let saved = state.saved();
    set_be_int(nbt, "energy", saved.energy);
    set_be_long(nbt, "usedEnergy", saved.used_milli_fe);
    set_be_long(nbt, "recipeEnergy", saved.run_milli_fe);
    set_be_long(nbt, "recipeMaxEu", saved.per_tick_milli_fe);
    set_be_int(
        nbt,
        "batches",
        i32::try_from(saved.batches).unwrap_or(i32::MAX),
    );
    set_be_string(nbt, "activeRecipe", saved.active.as_deref());
}

/// A shape match waiting for the level's tick to end, so it can be written into the
/// controller's saved data (a `block_changed` host is read-only).
#[derive(Debug, Clone)]
struct PendingMatch {
    dimension: String,
    pos: [i32; 3],
    formed: bool,
    missing: u8,
    hatches: Vec<([i32; 3], Hatch)>,
    coil: Option<CoilTier>,
    retries: u8,
}

/// How many times a match may wait for its controller's block entity.
const PENDING_RETRIES: u8 = 4;

/// How many matches may wait at once: a whole shell built in one tick is 33 positions, and a
/// queue that can never be drained must not grow without bound.
const PENDING_CAP: usize = 512;

/// The matches waiting for their level's tick to end.
static PENDING: Mutex<Vec<PendingMatch>> = Mutex::new(Vec::new());

fn pending() -> MutexGuard<'static, Vec<PendingMatch>> {
    PENDING
        .lock()
        .expect("the match queue's lock is not poisoned")
}

/// Queues a match, replacing an older answer for the same controller.
fn queue_match(dimension: &str, pos: [i32; 3], matched: runtime::ShapeMatch) {
    let mut queue = pending();
    queue.retain(|entry| !(entry.dimension == dimension && entry.pos == pos));
    if queue.len() >= PENDING_CAP {
        queue.remove(0);
    }
    queue.push(PendingMatch {
        dimension: dimension.to_owned(),
        pos,
        formed: matched.formed,
        missing: matched.missing,
        hatches: matched.hatches,
        coil: matched.coil,
        retries: PENDING_RETRIES,
    });
}

/// Queues an entry again for the next tick.
fn queue_retry(mut entry: PendingMatch) {
    entry.retries -= 1;
    let mut queue = pending();
    if queue.len() >= PENDING_CAP {
        return;
    }
    queue.push(entry);
}

/// Takes this level's queued matches out of the queue.
fn take_matches(dimension: &str) -> Vec<PendingMatch> {
    let mut queue = pending();
    let (mine, others) = std::mem::take(&mut *queue)
        .into_iter()
        .partition(|entry: &PendingMatch| entry.dimension == dimension);
    *queue = others;
    mine
}

/// The controllers whose shell matched, so `level_tick_post` pumps their hatches every tick: a
/// block-entity tick has no level, so the transfer cannot live there.
static FORMED: Mutex<Vec<(String, [i32; 3])>> = Mutex::new(Vec::new());

fn formed() -> MutexGuard<'static, Vec<(String, [i32; 3])>> {
    FORMED
        .lock()
        .expect("the formed-oven list's lock is not poisoned")
}

/// Records whether the controller at `pos` matches, keeping the list bounded by the number of
/// controllers that are actually formed.
fn set_formed(dimension: &str, pos: [i32; 3], formed_now: bool) {
    let mut list = formed();
    list.retain(|(at, p)| !(at == dimension && *p == pos));
    if formed_now {
        list.push((dimension.to_owned(), pos));
    }
}

/// The formed controllers of one level.
fn formed_in(dimension: &str) -> Vec<[i32; 3]> {
    formed()
        .iter()
        .filter(|(at, _)| at == dimension)
        .map(|(_, pos)| *pos)
        .collect()
}

/// Every position a controller can stand at relative to a changed block: each shell member's
/// offset (the same for both tiers — only the blocks differ) and the controller's own.
fn controller_offsets() -> Vec<[i32; 3]> {
    let mut offsets: Vec<[i32; 3]> = runtime::shell(CoilTier::Cupronickel)
        .into_iter()
        .map(|member| member.offset)
        .collect();
    offsets.push([0, 0, 0]);
    offsets
}

/// The `hatchKinds` array a controller saves: one code per hatchable position, in
/// [`hatch_offsets`] order, `-1` for a position holding no hatch.
fn hatch_codes(hatches: &[([i32; 3], Hatch)]) -> Vec<i32> {
    hatch_offsets()
        .into_iter()
        .map(|offset| {
            hatches
                .iter()
                .find(|(at, _)| *at == offset)
                .map(|(_, kind)| kind.code())
                .unwrap_or(-1)
        })
        .collect()
}

/// Pumps the formed controller's hatches once, answering whether the controller's block entity
/// is still there.
fn pump_hatches(host: &mut dyn ServerHost, level: LevelRef, pos: [i32; 3]) -> bool {
    let Some(controller) = host.block_entity(level, pos) else {
        return false;
    };
    let kinds = {
        let base: &dyn Host = &*host;
        controller
            .data(base)
            .map(|nbt| be_hatch_kinds(&nbt))
            .unwrap_or_default()
    };
    if kinds.iter().all(Option::is_none) {
        return true;
    }
    let offsets = hatch_offsets();
    let seal = host.transaction_open();
    {
        let transaction = seal.transaction();
        for (index, kind) in kinds.iter().enumerate() {
            let Some(kind) = *kind else {
                continue;
            };
            let Some(offset) = offsets.get(index) else {
                continue;
            };
            let hatch_pos = [pos[0] + offset[0], pos[1] + offset[1], pos[2] + offset[2]];
            let Some(hatch) = host.block_entity(level, hatch_pos) else {
                continue;
            };
            match kind {
                Hatch::ItemInput | Hatch::ItemOutput => {
                    pump_item(host, transaction, controller, hatch, kind);
                }
                Hatch::EnergyInput(_) => pump_energy(host, controller, hatch, kind),
                Hatch::FluidInput | Hatch::FluidOutput => {}
            }
        }
    }
    host.transaction_close(&seal, true);
    true
}

/// Moves energy between one energy hatch and the controller's own buffer once a tick: an input
/// hatch fills the controller. Upstream's electric multiblock draws straight out of the hatches'
/// `EnergyComponent`s; this port's controller keeps the run's buffer itself, so the same energy is
/// moved into it here, through the saved `energy` key the declared capability reads.
fn pump_energy(
    host: &mut dyn ServerHost,
    controller: BlockEntityRef,
    hatch: BlockEntityRef,
    kind: Hatch,
) {
    let capacity = kind.capacity_fe();
    if capacity == 0 {
        return;
    }
    let (hatch_energy, controller_energy) = {
        let base: &dyn Host = &*host;
        let (Some(hatch_nbt), Some(controller_nbt)) = (hatch.data(base), controller.data(base))
        else {
            return;
        };
        (
            be_int(&hatch_nbt, "energy").clamp(0, capacity),
            be_int(&controller_nbt, "energy").clamp(0, OVEN_CAPACITY_FE),
        )
    };
    let moved = move_energy_count(hatch_energy, controller_energy, OVEN_CAPACITY_FE, i32::MAX);
    if moved <= 0 {
        return;
    }
    // Only the `energy` key is merged, so the hatch's or the controller's other keys (the run,
    // `formed`, the hatch layout) stay as they are.
    let mut source = Compound::new();
    source.insert("energy".into(), Tag::Int(hatch_energy - moved));
    let _ = hatch.merge_data(host, source);
    let mut target = Compound::new();
    target.insert("energy".into(), Tag::Int(controller_energy + moved));
    let _ = controller.merge_data(host, target);
}

/// Moves one stack between one item hatch and the controller's internal slots: an input hatch
/// feeds the run's input slot, an output hatch drains the run's output slot.
///
/// The stacks themselves move: a split keeps the component patch on both halves, and a merge grows
/// the stack the target already holds. A plain stack merges only into a stack of the same item
/// *and* the same components, as a hopper does — rebuilding either side from its item id would
/// drop a name, an enchantment or damage that the moved items carried.
fn pump_item(
    host: &mut dyn ServerHost,
    transaction: &Transaction,
    controller: BlockEntityRef,
    hatch: BlockEntityRef,
    kind: Hatch,
) {
    let (from, from_slot, to, to_slot) = match kind {
        Hatch::ItemInput => (hatch, 0, controller, INPUT_SLOT_ID),
        Hatch::ItemOutput => (controller, OUTPUT_SLOT_ID, hatch, 0),
        _ => return,
    };
    // Plan under a shared borrow; the writes need the host mutably.
    struct Move {
        from: BlockEntityRef,
        from_slot: u32,
        to: BlockEntityRef,
        to_slot: u32,
        source: ItemStack,
        target: Option<ItemStack>,
        moved: u32,
    }
    let plan = {
        let base: &dyn Host = &*host;
        let Some(source) = from.item_slot(base, from_slot).ok().flatten() else {
            return;
        };
        let target = to.item_slot(base, to_slot).ok().flatten();
        let stack_size = base
            .max_stack_size(source.item())
            .unwrap_or(runtime::STACK_SIZE);
        let target_state = match &target {
            None => Target::Empty,
            Some(held) if held.is_stackable_with(&source) => Target::Mergeable(held.count()),
            Some(_) => Target::Mismatched,
        };
        let moved = transfer_count(source.count(), target_state, stack_size);
        if moved == 0 {
            return;
        }
        Move {
            from,
            from_slot,
            to,
            to_slot,
            source,
            target,
            moved,
        }
    };
    let split = plan.source.split(plan.moved);
    let target_after = match plan.target {
        Some(mut held) => {
            if held.grow(plan.moved).is_err() {
                return;
            }
            Some(held)
        }
        None => split.taken,
    };
    let _ = plan
        .from
        .set_item_slot(host, transaction, plan.from_slot, split.remainder);
    let _ = plan
        .to
        .set_item_slot(host, transaction, plan.to_slot, target_after);
    let _ = plan.from.set_changed(host);
    let _ = plan.to.set_changed(host);
}

/// The block id at `pos` in a read-only level (the `block_changed` view).
fn level_block(level: &dyn LevelHost, pos: [i32; 3]) -> Option<&str> {
    level.state_block(level.block_state(pos)?)
}

/// The shape match's view of a level.
struct LevelShell<'a> {
    level: &'a dyn LevelHost,
}

impl runtime::Shell for LevelShell<'_> {
    fn block_at(&self, pos: [i32; 3]) -> Option<String> {
        level_block(self.level, pos).map(str::to_owned)
    }
}

/// The recipe table this session runs: the jar's own row plus every recipe the game holds for
/// the two kinds, read once and kept (a data-pack change is picked up by
/// `/industrialization_overdrive recipes`, which re-reads it).
static TABLE: Mutex<Option<Arc<Vec<OvenRecipe>>>> = Mutex::new(None);

fn table_slot() -> MutexGuard<'static, Option<Arc<Vec<OvenRecipe>>>> {
    TABLE
        .lock()
        .expect("the recipe table's lock is not poisoned")
}

/// The cached table, read now when the cache is empty.
fn recipe_table(host: &dyn Host) -> Arc<Vec<OvenRecipe>> {
    if let Some(table) = table_slot().clone() {
        return table;
    }
    let table = Arc::new(read_table(host));
    *table_slot() = Some(Arc::clone(&table));
    table
}

/// Re-reads the table from the game, replacing the cache.
fn refresh_table(host: &dyn Host) -> Arc<Vec<OvenRecipe>> {
    let table = Arc::new(read_table(host));
    *table_slot() = Some(Arc::clone(&table));
    table
}

/// Reads both recipe kinds through `Host::recipes_of_type` and merges them over the builtin
/// row. An empty answer (another package's kind not registered, or no world) leaves the builtin
/// table in place, which is why the readout names the counts: the evidence says which happened.
fn read_table(host: &dyn Host) -> Vec<OvenRecipe> {
    let mut read = Vec::new();
    for kind in [RECIPE_KIND, PROXIED_KIND] {
        for recipe in host.recipes_of_type(kind).iter() {
            read.push(ReadRecipe {
                id: recipe.id.clone(),
                json: recipe.json.to_string(),
            });
        }
    }
    merge_recipes(builtin_recipes(), recipes_from(&read))
}

/// How many of a table's rows this package ships itself (its own recipe kind) and how many are
/// the parent's, read by type.
fn table_counts(table: &[OvenRecipe]) -> (usize, usize) {
    let own = table
        .iter()
        .filter(|recipe| recipe.id.starts_with("industrialization_overdrive:"))
        .count();
    (own, table.len() - own)
}

/// The integer argument of a usage whose parser already validated it.
fn integer(command: &CommandInvocation, name: &str) -> Option<i32> {
    match command.argument(name)? {
        CommandArgumentValue::Integer(value) => Some(*value),
        _ => None,
    }
}

/// The block position the three coordinate arguments name.
fn block_pos(command: &CommandInvocation) -> Option<[i32; 3]> {
    Some([
        integer(command, "x")?,
        integer(command, "y")?,
        integer(command, "z")?,
    ])
}

/// Answers the command's source, as vanilla's success feedback does.
fn say(host: &mut dyn ServerHost, line: impl Into<String>) {
    let _ = host.commands().feedback(Text::literal(line.into()));
}

/// The block entity the command's `pos` names, in the command's own execution level.
fn entity_at(
    host: &dyn Host,
    command: &CommandInvocation,
    pos: [i32; 3],
) -> Option<BlockEntityRef> {
    let dimension = command.dimension.id(host)?;
    let level = host.level(&dimension)?;
    host.block_entity(level, pos)
}

/// `/industrialization_overdrive info <pos>`: the oven's buffer, run, tier and shell.
fn report(host: &mut dyn ServerHost, command: &CommandInvocation) {
    let Some(pos) = block_pos(command) else {
        say(host, "Usage: /industrialization_overdrive info <x> <y> <z>");
        return;
    };
    let Some(entity) = entity_at(host, command, pos) else {
        say(host, "No block entity there.");
        return;
    };
    let line = {
        let base: &dyn Host = host;
        let Some(nbt) = entity.data(base) else {
            say(host, "No block entity there.");
            return;
        };
        let id = entity
            .kind(base)
            .map(|kind| kind.id(base))
            .unwrap_or_default();
        if id != OVEN_ID {
            say(
                host,
                "That block entity is not this mod's pyrolyse oven; nothing was read.",
            );
            return;
        }
        let status: Status = oven_state(&nbt).status();
        let table = recipe_table(base);
        let (own, proxied) = table_counts(&table);
        let now = entity
            .level(base)
            .and_then(|level| level.game_time(base))
            .unwrap_or(0);
        let active = status.active.as_deref().unwrap_or("none");
        let formed = if status.formed { "true" } else { "false" };
        let names = be_hatch_kinds(&nbt)
            .iter()
            .flatten()
            .map(|kind| kind.name())
            .collect::<Vec<_>>()
            .join(", ");
        let eu = status.energy / FE_PER_EU;
        format!(
            "{id} at {},{},{}: {}/{} FE ({} EU), progress {}/1000, {} FE/t, formed {formed}, missing {}, hatches {} [{names}], tier {} (batch {}, x{}), recipes own {own} + proxied {proxied}, active {active}, t={now}",
            pos[0],
            pos[1],
            pos[2],
            status.energy,
            OVEN_CAPACITY_FE,
            eu,
            status.progress_permille,
            status.fe_per_tick,
            status.missing,
            status.hatches,
            status.coil.name(),
            status.coil.batch(),
            cost_multiplier(status.coil),
        )
    };
    say(host, line);
}

/// `/industrialization_overdrive stack <pos> <slot>`: one item slot of a block entity as the
/// harness reads it — the item, its count, its damage and the components the stack carries.
///
/// The item-slot capability is the one the pump uses, so this reads exactly what a transfer moves.
/// A harness addition (upstream has a GUI instead): it exists so an in-game leg can assert that a
/// named or enchanted stack survived a move, which `ctl container` (item id and count only) cannot
/// show.
fn report_stack(host: &mut dyn ServerHost, command: &CommandInvocation) {
    let Some(pos) = block_pos(command) else {
        say(
            host,
            "Usage: /industrialization_overdrive stack <x> <y> <z> <slot>",
        );
        return;
    };
    let Some(slot) = integer(command, "slot") else {
        say(
            host,
            "Usage: /industrialization_overdrive stack <x> <y> <z> <slot>",
        );
        return;
    };
    let Some(entity) = entity_at(host, command, pos) else {
        say(host, "No block entity there.");
        return;
    };
    let line = {
        let base: &dyn Host = host;
        match entity.item_slot(base, u32::try_from(slot).unwrap_or(u32::MAX)) {
            Err(_) => format!(
                "slot {slot} at {},{},{}: not an item slot",
                pos[0], pos[1], pos[2]
            ),
            Ok(None) => format!("slot {slot} at {},{},{}: empty", pos[0], pos[1], pos[2]),
            Ok(Some(stack)) => {
                let id = stack.item().id(base);
                let count = stack.count();
                let damage = stack.damage();
                let components = stack.components().map_or_else(String::new, |patch| {
                    patch
                        .as_nbt()
                        .keys()
                        .map(|key| key.to_string_lossy())
                        .collect::<Vec<_>>()
                        .join(",")
                });
                format!(
                    "slot {slot} at {},{},{}: {id} x{count}, damage {damage}, components [{components}]",
                    pos[0], pos[1], pos[2],
                )
            }
        }
    };
    say(host, line);
}

/// The cost multiplier as the readout prints it (`1.0`, `0.75`).
fn cost_multiplier(coil: CoilTier) -> String {
    let permille = coil.cost_permille();
    if permille.is_multiple_of(1_000) {
        format!("{}", permille / 1_000)
    } else {
        format!("{}.{:02}", permille / 1_000, permille % 1_000 / 10)
    }
}

/// `/industrialization_overdrive recipes`: the table the oven runs, re-read from the game. The
/// two counts are the proof of what the cross-package read answered: `own 1` is this package's
/// own recipe file, `proxied 2` the parent's coke-oven recipes read by type.
fn list_recipes(host: &mut dyn ServerHost) {
    let table = refresh_table(host);
    let (own, proxied) = table_counts(&table);
    say(
        host,
        format!(
            "{RECIPE_KIND}: own {own} + proxied {proxied} ({} recipes)",
            table.len()
        ),
    );
    for recipe in table.iter() {
        let inputs = recipe
            .inputs
            .iter()
            .map(|(ing, amount)| match ing {
                RecipeInput::Id(id) => format!("{amount} x {id}"),
                RecipeInput::Tag(tag) => format!("{amount} x #{tag}"),
            })
            .collect::<Vec<_>>()
            .join(" + ");
        let outputs = recipe
            .outputs
            .iter()
            .map(|(item, amount)| format!("{amount} x {item}"))
            .collect::<Vec<_>>()
            .join(" + ");
        say(
            host,
            format!(
                "  {}: {inputs} -> {outputs}, {} EU/t, {} ticks",
                recipe.id, recipe.eu, recipe.duration,
            ),
        );
    }
    // The shell this world can build right now, so a reader of the log sees the two tiers and
    // the roof positions without a second command.
    for coil in CoilTier::ALL {
        let members = runtime::shell(coil);
        say(
            host,
            format!(
                "  shell {}: {} members, {} casing + {} coil, batch {} at x{}",
                coil.name(),
                members.len(),
                members
                    .iter()
                    .filter(|member| member.block != coil.coil())
                    .count(),
                members
                    .iter()
                    .filter(|member| member.block == coil.coil())
                    .count(),
                coil.batch(),
                cost_multiplier(coil),
            ),
        );
    }
}
