#!/usr/bin/env bash
# In-game check for Industrialization Overdrive slice 1: the Pyrolyse Oven.
#
# The oven's shell is made of the PARENT's blocks, so the game this runs on carries two packages:
#
#   ports/industrialization_overdrive/tools/build-two-mod.sh        # modern_industrialization + this
#   eval "$(ports/industrialization_overdrive/tools/build-two-mod.sh env)"
#   build-slot.sh run --job W1-industrialization_overdrive --port ports/industrialization_overdrive \
#       --step e2e -- bash ports/industrialization_overdrive/tools/e2e.sh
#
# `tools/build-two-mod.sh` prints `GAME`, `CTL`, `CONTROL_GAME`, `RES`, `E2E_TMP` and `SOCK`.
#
# The shape is upstream's `PyrolyseOvenBlockEntity.initTiers` template: 3 wide (x), 3 tall (y),
# 4 deep (z), the controller at (0,0,0), 17 casing positions on the two end layers (every one may
# hold an item, fluid or ENERGY_INPUT hatch) and 16 coil positions on the two middle layers whose
# centres (0,0,1) and (0,0,2) are not part of the shape.
#
# Legs (Overworld, stone floor at y=99; oven A's controller at 8,101,0, oven B's at 8,101,6):
#  A  the controller alone is `formed false, missing 33`;
#  B  the 33-member shell of 17 bronze-plated bricks, 16 cupronickel coils and three hatches (one
#     `lv_energy_input_hatch`, one bronze item input and one bronze item output) forms it:
#     `formed true, missing 0, hatches 3` and the readout names the tier (`cupronickel, batch 8`);
#  C  4 oak logs into the ITEM INPUT HATCH and exactly 12,800 FE into the ENERGY HATCH: one run of
#     the jar's own recipe (8 EU/t x 160 t at 10 FE/EU) makes 5 charcoal in the OUTPUT HATCH, and
#     the controller, the energy hatch and both item hatches are left empty (the energy is spent
#     to the last FE, the logs are consumed);
#  D  the same shell and inputs in oven B with 12,780 FE — 2 EU short — makes NO charcoal after
#     200 ticks and drains the buffer (the short-fill differential);
#  E  a shell member broken mid-run (one coil) flips `formed false, missing 1` and the run freezes:
#     no progress, no energy, no product over 120 ticks; a BRICK where the coil belongs is still
#     unformed (`missing 1`); putting the coil back re-forms the oven and the paused run finishes
#     with its 5 charcoal, still having spent its one 12,800 FE;
#  F  `/industrialization_overdrive recipes` reads BOTH kinds back by type: `own 1 + proxied 2` —
#     this package's own file and the parent's two coke-oven recipes — with their eu/duration;
#  G  the block is placed and given and read back, and an unknown id is refused;
#  I  a batch the output slot cannot hold takes nothing: oven D's output hatch and controller
#     output slot are filled (64 + 60 charcoal, room for 4), 33 logs sit in its input slot and
#     25,600 FE in its energy hatch, and after 200 ticks NOTHING was taken and NO energy was
#     spent — the batch is limited before the spend (the old code consumed the 32 logs, started 8
#     batches and lost the product);
#  J  a NAMED stack (`minecraft:custom_name`) merged into the input hatch is pumped into the
#     controller with its component intact — vanilla's `/data get block -6 101 0 Items` reads
#     `minecraft:custom_name: "Pumped Logs"` (the old rebuild from the item id read none, and the
#     release carries no item-slot command of its own: vanilla's read is the harness's);
#  K  a hatch move is sized by the stack's **effective** limit: 64 cobblestone carrying
#     `minecraft:max_stack_size:16` move 16 into the controller and leave 48 in the hatch, with the
#     component on both sides — 64 items, none destroyed. (The old pump sized by the item's
#     registered 64, asked for a 64-count write the limit refuses, ignored the refusal and lost the
#     whole stack: `SELFTEST=limit` inverts that.)
#  L  a recipe with **two distinct results** is refused until its whole result fits: a data pack's
#     coke-oven row (bamboo -> charcoal AND coke) into an empty output slot starts nothing, takes
#     no input and spends no energy; the same row rewritten with one result runs and pays its
#     1,600 FE (`SELFTEST=outputs` inverts the refusal).
#  M  a world save + relaunch keeps a formed oven pumping: after the reload (no `block_changed`
#     fires) a fresh stack in the input hatch still reaches the controller, which only
#     `block_entity_on_load` can arrange (`SELFTEST=reload` inverts it).
#  N  a fluid hatch is a shell member like the item and energy ones: a fresh oven with
#     `bronze_fluid_input_hatch` in a casing position forms (`formed true, missing 0, hatches 3`)
#     and `info` names it in the layout; breaking it reads `formed false, missing 1` and drops it
#     from the layout; restoring it re-forms (`SELFTEST=fluid` inverts the formed assertion).
#  O  the jar's shaped craft recipes are carried and the crafting table runs them:
#     given exactly their nine ingredients, the table shows one pyrolyse_oven and
#     one multi_processing_array; taking each consumes every ingredient, leaves the
#     grid empty and puts the machine in the inventory (the MPA read through
#     vanilla's `/data get entity @s Inventory`); the same placement with one
#     ingredient swapped for a stick makes nothing (`SELFTEST=craft` inverts the
#     positive assertions).
#  P  the Multi Processing Array: its controller alone is unformed (26 missing); the shell of
#     titanium casing, a pipe centre column, glass windows and three hatches forms it
#     (`formed true, missing 0, hatches 3`, shape 0, max machines 8); two oven items in its
#     machine slot run two batches of the oven recipe for 10 charcoal at 25,600 FE; with the
#     machine slot cleared the same feed makes nothing and spends nothing over 200 ticks; a
#     broken casing reads `formed false, missing 1` and restoring it re-forms; one frame is
#     captured for the visual verdict.
#
# SELFTEST=1 (or `SELFTEST=freeze`) inverts leg E, `SELFTEST=overflow` inverts leg I,
# `SELFTEST=component` inverts leg J, `SELFTEST=limit` inverts leg K, `SELFTEST=outputs` inverts
# leg L, `SELFTEST=reload` inverts leg M, `SELFTEST=fluid` inverts leg N and `SELFTEST=craft`
# inverts leg O, so each assertion is
# shown to be able to fail. The
# control leg is the same Nightly WITHOUT either package (`GAME=$CONTROL_GAME`), where the
# controller id is unknown and the first `setblock` fails.
set -Eeuo pipefail
export LC_ALL=C

CLONE=${CLONE:-$PWD}
PORT=${PORT:-$CLONE}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
# `/tmp` is a 7.5 GB tmpfs; the two-mod builder exports a scratch root on /home.
E2E_TMP=${E2E_TMP:-/tmp/opencode}
SOCK=${SOCK:-$E2E_TMP/industrialization_overdrive-e2e.sock}
SHOT_DIR=${SHOT_DIR:-$E2E_TMP/industrialization_overdrive-shots}
GAME=${GAME:-}
CONTROL_GAME=${CONTROL_GAME:-}
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
SELFTEST=${SELFTEST:-0}
KEEP=${KEEP:-0}
WORLD=IndustrializationOverdriveE2E

# The jar's numbers.
CAPACITY=32000          # the controller's buffer (LV 3,200 EU x 10 FE/EU)
RATE=80                 # 8 EU/t x 10 FE/EU
RUN_FE=12800            # 8 EU/t x 160 ticks x 10 FE/EU
SHORT_FE=12780          # 2 EU short: the run stalls one tick before its product
CHARCOAL=5              # 4 logs -> 5 charcoal
MEMBERS=33              # 17 casing + 16 coil
A_AT="8 101 0"          # oven A's controller
B_AT="8 101 6"          # oven B's controller
C_AT="8 101 12"         # oven C's controller (the kanthal tier)
D_AT="8 101 18"         # oven D's controller (the full-output leg)
E_AT="-6 101 0"         # oven E's controller (the named-stack leg)
F_AT="-6 101 6"         # oven F's controller (the effective-limit leg)
G_AT="-6 101 12"        # oven G's controller (the two-result leg)
H_AT="8 101 24"         # oven H's controller (the fluid member leg)
MPA_AT="20 101 0"       # the Multi Processing Array's controller
MPA_MEMBERS=26         # the smallest MPA shell: 18 casing + 6 glass + 2 pipe
MPA_ITEM=industrialization_overdrive:pyrolyse_oven   # the one hostable machine

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL (set CTL=)" >&2; exit 1; }
if [ -z "$GAME" ]; then
    echo "missing GAME: the two-package game is built by tools/build-two-mod.sh" >&2
    echo "  eval \"\$(ports/industrialization_overdrive/tools/build-two-mod.sh env)\"" >&2
    exit 1
fi
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
mkdir -p "$E2E_TMP"
SCRATCH=$(mktemp -d "$E2E_TMP/industrialization_overdrive-home.XXXXXX")
export HORIZON_HOME=$SCRATCH/game
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1
mkdir -p "$(dirname "$SOCK")" "$XDG_CONFIG_HOME"
rm -f "$SOCK"

ctl() { "$CTL" --socket "$SOCK" "$@"; }
say() { ctl chat "/$1" >/dev/null; }
# The log dump goes first and the FAIL verdict last: check-slice.py reads the verdict in the
# last 12 lines, and a 60-line dump after FAIL pushed it out of the window.
fail() { timeout 30 "$CTL" --socket "$SOCK" logs --lines 60 >&2 || true; echo "FAIL: $*" >&2; exit 1; }
on_error() { ctl logs --lines 40 >&2 || true; echo "FAIL: line $1: '$2' exited $?" >&2; }
trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR

cleanup() {
    local status=$?
    timeout 30 "$CTL" --socket "$SOCK" quit >/dev/null 2>&1 || true
    sleep 1
    if [ "$KEEP" = 1 ]; then
        echo "kept scratch: $SCRATCH" >&2
    else
        rm -rf "$SCRATCH" 2>/dev/null || true
    fi
    # Last line of every run: `check-e2e-logs.py` reads it as the verdict.
    echo "EXIT:$status"
}
trap cleanup EXIT

# `--offscreen`, not `--headless`: leg O clicks the crafting table's grid
# slots, and a slot click needs the screen's rendered layout (actuallyadditions'
# measured note: under `--headless` it answers "no renderer yet"). Nothing else
# in the scenario depends on the renderer.
launch() { # launch [WORLD]
    local world=${1:-$WORLD}
    rm -f "$SOCK"
    cd "$SCRATCH"
    echo "  launch: the launcher-built game carries modern_industrialization + industrialization_overdrive" >&2
    "$CTL" --socket "$SOCK" launch --game "$GAME" --world "$world" --seed 20261105 --creative \
        --offscreen --wait --resources "$RES" >/dev/null
    ctl wait-ready 120
    ctl wait 40
}

block_name() { ctl block "$1" "$2" "$3" | jq -r '.name // .block // empty'; }
slots() { ctl container "$1" "$2" "$3" | jq -c '[.slots[] | select(. != null)]'; }
slot_count() { ctl container "$1" "$2" "$3" | jq -r '.slots | length'; }
# slot_item X Y Z SLOT: "item xN" for an occupied slot, "empty" otherwise.
slot_item() {
    ctl container "$1" "$2" "$3" \
        | jq -r --argjson i "$4" '.slots[$i] | if . == null then "empty" else "\(.item) x\(.count)" end'
}

has() { # has X Y Z ITEM COUNT
    local got
    got=$(slots "$1" "$2" "$3")
    jq -e --arg item "$4" --argjson count "$5" \
        '[.[] | select(.item == $item) | .count] | add // 0 | . == $count' <<<"$got" >/dev/null \
        || fail "expected $5 x $4 at $1,$2,$3; got $got"
    echo "  has($1,$2,$3) $4 x$5: ok"
}

has_none() { # has_none X Y Z
    local got
    got=$(slots "$1" "$2" "$3")
    jq -e 'length == 0' <<<"$got" >/dev/null \
        || fail "expected the container at $1,$2,$3 to be empty; got $got"
    echo "  empty($1,$2,$3): ok"
}

# The arena: a stone floor at y=99 and clear air above, in the Overworld.
arena() {
    ctl tp 0.5 101 3.5 >/dev/null
    ctl wait 20
    ctl command "fill -8 99 -8 24 99 24 minecraft:stone" >/dev/null
    ctl command "fill -8 100 -8 24 110 24 minecraft:air" >/dev/null
    ctl command "kill @e[type=!player]" >/dev/null
    ctl tp 0.5 101 3.5 >/dev/null
    ctl wait 20
    local y feet floor
    y=$(ctl state | jq -r '.player.position[1] // 0')
    feet=$(block_name 0 101 3)
    floor=$(block_name 0 99 3)
    echo "  arena: y=$y floor(0,99,3)=$floor feet(0,101,3)=$feet"
    [ "$floor" = "minecraft:stone" ] || fail "the arena floor is missing ($floor at 0,99,3)"
    [ "$feet" = "minecraft:air" ] || fail "the arena volume is not clear ($feet at 0,101,3)"
}

place() { # place X Y Z ID
    ctl command "setblock $1 $2 $3 $4" >/dev/null
    ctl wait 4
    local got
    got=$(block_name "$1" "$2" "$3")
    echo "  block($1,$2,$3) = $got"
    [ "$got" = "$4" ] || fail "expected $4 at $1,$2,$3, got '$got'"
}

# feed_item CONTROLLER IN_POS ITEM COUNT ENERGY_POS AMOUNT: one stack into the input hatch
# (the pump moves it into the run), then AMOUNT FE into the energy hatch.
feed_item() { # feed_item CONTROLLER IN_POS ITEM COUNT ENERGY_POS AMOUNT
    local ix iy iz reply
    read -r ix iy iz <<<"$2"
    if ! reply=$(ctl container "$ix" "$iy" "$iz" "$3" "$4" 2>&1); then
        fail "the input hatch at $ix,$iy,$iz refused $4 x $3: $reply"
    fi
    echo "  insert $ix,$iy,$iz $3 x$4 = $reply"
    ctl wait 4
    has $1 "$3" "$4"
    set_energy $5 "$6"
}

# info X Y Z: this port's readout, after a fresh reply (the t= field makes each reply unique).
info() { # info X Y Z
    local out line before
    before=$(ctl messages 20 | jq -r '.chat[]' | grep -E " at $1,$2,$3:" | head -1 || true)
    say "industrialization_overdrive info $1 $2 $3"
    for _ in $(seq 1 25); do
        ctl wait 4 >/dev/null
        out=$(ctl messages 20)
        line=$(jq -r '.chat[]' <<<"$out" | grep -E " at $1,$2,$3:|No block entity" | head -1 || true)
        if [ -n "$line" ] && [ "$line" != "$before" ]; then
            echo "$line"
            return
        fi
    done
    echo "NO-INFO $(jq -c '{chat,action_bar}' <<<"$out")"
}

energy_of() { sed -nE 's/.*: ([0-9]+)\/[0-9]+ FE .*/\1/p' <<<"$1"; }
formed_of() { sed -nE 's/.*formed (true|false).*/\1/p' <<<"$1"; }
missing_of() { sed -nE 's/.*missing ([0-9]+),.*/\1/p' <<<"$1"; }
hatches_of() { sed -nE 's/.*hatches ([0-9]+) \[.*/\1/p' <<<"$1"; }
progress_of() { sed -nE 's/.*progress ([0-9]+)\/1000.*/\1/p' <<<"$1"; }
rate_of() { sed -nE 's/.*, ([0-9]+) FE\/t,.*/\1/p' <<<"$1"; }
tier_of() { sed -nE 's/.*tier ([a-z]+) \(batch ([0-9]+), x[0-9.]+\).*/\1 \2/p' <<<"$1"; }
recipes_of() { sed -nE 's/.*recipes own ([0-9]+) \+ proxied ([0-9]+).*/\1 \2/p' <<<"$1"; }
# own_proxied_of: the same two counts from the `recipes` command's summary line
# (`…: own 1 + proxied 3 (4 recipes)`), which is what `recipes_line` returns.
own_proxied_of() { sed -nE 's/.*own ([0-9]+) \+ proxied ([0-9]+).*/\1 \2/p' <<<"$1"; }

# data_get X Y Z PATH: vanilla's `/data get block`, which is the item readout now that the release
# carries none — it prints the block entity's saved items, component patch included. A repeated
# read of unchanged data is the same line, so this counts the matching lines and waits for one more.
data_get() { # data_get X Y Z PATH
    local out before count
    local pattern="^$1, $2, $3 has the following block data:"
    before=$(ctl messages 40 | jq -r '.chat[]' | grep -cE "$pattern" || true)
    ctl command "data get block $1 $2 $3 $4" >/dev/null
    for _ in $(seq 1 20); do
        ctl wait 4 >/dev/null
        out=$(ctl messages 40)
        count=$(jq -r '.chat[]' <<<"$out" | grep -cE "$pattern" || true)
        if [ "${count:-0}" -gt "${before:-0}" ]; then
            # `.chat[]` is newest first: the newest matching line is the one just printed.
            jq -r '.chat[]' <<<"$out" | grep -E "$pattern" | head -1
            return
        fi
    done
    echo "NO-DATA $(jq -c '{chat}' <<<"$out")"
}

# inverts LEG: whether this run inverts that leg's assertion (`SELFTEST=1` still means the freeze
# leg, the first one that had a counterfactual).
inverts() {
    [ "$SELFTEST" = "$1" ] || { [ "$SELFTEST" = 1 ] && [ "$1" = "freeze" ]; }
}
# recipes_line: the `/industrialization_overdrive recipes` readout, after a fresh reply. The table
# is re-read from the game on every call, which is also how a data pack's row is picked up.
recipes_line() {
    local out line before
    before=$(ctl messages 30 | jq -r '.chat[]' | grep -E "^industrialization_overdrive:pyrolyse_oven: own " | head -1 || true)
    say "industrialization_overdrive recipes"
    for _ in $(seq 1 25); do
        ctl wait 4 >/dev/null
        out=$(ctl messages 30)
        line=$(jq -r '.chat[]' <<<"$out" | grep -E "^industrialization_overdrive:pyrolyse_oven: own " | head -1 || true)
        if [ -n "$line" ] && [ "$line" != "$before" ]; then
            echo "$line"
            return
        fi
    done
    echo "NO-RECIPES $(jq -c '{chat}' <<<"$out")"
}

# expect_oven X Y Z FORMED MISSING [HATCHES]
expect_oven() {
    local line formed missing hatches
    line=$(info "$1" "$2" "$3")
    echo "  oven($1,$2,$3): $line"
    formed=$(formed_of "$line")
    missing=$(missing_of "$line")
    [ "$formed" = "$4" ] || fail "expected formed $4 at $1,$2,$3, got '$formed'"
    [ "$missing" = "$5" ] || fail "expected missing $5 at $1,$2,$3, got '$missing'"
    if [ $# -ge 6 ]; then
        hatches=$(hatches_of "$line")
        [ "$hatches" = "$6" ] || fail "expected hatches $6 at $1,$2,$3, got '$hatches'"
    fi
}

expect_progress() { # expect_progress X Y Z MIN MAX
    local line progress
    line=$(info "$1" "$2" "$3")
    progress=$(progress_of "$line")
    [ -n "$progress" ] || fail "no progress in '$line'"
    [ "$progress" -ge "$4" ] && [ "$progress" -le "$5" ] \
        || fail "expected progress $4..$5 at $1,$2,$3, got $progress"
    echo "  progress($1,$2,$3) = $progress"
}

# set_energy X Y Z AMOUNT: the parent's harness control, which fills a machine's or an energy
# hatch's buffer (the hatch is the parent's block). The reply names what landed.
set_energy() { # X Y Z AMOUNT
    local want=$4 out
    say "modern_industrialization energy $want $1 $2 $3"
    for _ in $(seq 1 20); do
        ctl wait 2 >/dev/null
        out=$(ctl messages 20 | jq -r '.chat[]' || true)
        if grep -q "Energy set to $want FE." <<<"$out"; then
            echo "  set_energy($1,$2,$3) = $want FE"
            return
        fi
    done
    fail "could not set $1,$2,$3 to $want FE: $(ctl messages 10 | jq -c .chat)"
}

# build_oven X Y Z IN OUT ENERGY COIL: the 33-member shell around a controller already placed at
# X,Y,Z, with the three hatches at the given positions and every middle-layer non-centre `COIL`.
build_oven() { # X Y Z P_IN P_OUT P_ENERGY COIL
    local x=$1 y=$2 z=$3 p_in=$4 p_out=$5 p_energy=$6 coil=$7
    local built=0 hatches=0 dx dy dz px py pz id
    for dz in 0 1 2 3; do
        for dx in -1 0 1; do
            for dy in -1 0 1; do
                if [ "$dx" = 0 ] && [ "$dy" = 0 ] && [ "$dz" = 0 ]; then
                    continue   # the controller's own position
                fi
                px=$((x + dx)); py=$((y + dy)); pz=$((z + dz))
                id=""
                if [ "$dz" = 0 ] || [ "$dz" = 3 ]; then
                    id=modern_industrialization:bronze_plated_bricks
                    case "$px $py $pz" in
                        "$p_in") id=modern_industrialization:bronze_item_input_hatch; hatches=$((hatches + 1)) ;;
                        "$p_out") id=modern_industrialization:bronze_item_output_hatch; hatches=$((hatches + 1)) ;;
                        "$p_energy") id=modern_industrialization:lv_energy_input_hatch; hatches=$((hatches + 1)) ;;
                    esac
                else
                    if [ "$dx" = 0 ] && [ "$dy" = 0 ]; then
                        continue   # the two interior centres are not part of the shape
                    fi
                    id=$coil
                fi
                ctl command "setblock $px $py $pz $id" >/dev/null
                built=$((built + 1))
            done
        done
    done
    ctl wait 6
    echo "  shell($x,$y,$z) = $built members ($hatches hatches)"
    [ "$built" = "$MEMBERS" ] || fail "the shape built $built members, expected $MEMBERS"
    [ "$hatches" = 3 ] || fail "the shape placed $hatches hatches, expected 3"
}

# feed CONTROLLER IN_POS ENERGY_POS AMOUNT: 4 oak logs into the input hatch through its
# container capability (the controller's pump moves them into the run's input slot on the next
# tick), then AMOUNT FE into the energy hatch through the parent's harness control.
feed() { # feed CONTROLLER IN_POS ENERGY_POS AMOUNT
    local ix iy iz got
    read -r ix iy iz <<<"$2"
    if ! ctl container "$ix" "$iy" "$iz" minecraft:oak_log 4 >/dev/null; then
        fail "the input hatch at $ix,$iy,$iz refused the logs: $(ctl container "$ix" "$iy" "$iz" 2>&1)"
    fi
    ctl wait 4
    got=$(slots "$ix" "$iy" "$iz")
    echo "  input hatch($ix,$iy,$iz) after the pump = $got (empty is the pump working)"
    has $1 minecraft:oak_log 4
    set_energy $3 "$4"
}

# ---------------------------------------------------------------------------
# Legs
# ---------------------------------------------------------------------------

leg_a() {
    echo "== A: the controller alone is unformed and names the 33 missing members =="
    place $A_AT industrialization_overdrive:pyrolyse_oven
    expect_oven $A_AT false "$MEMBERS" 0
}

leg_b() {
    echo "== B: 17 bricks + 16 cupronickel coils + three hatches form the oven =="
    build_oven $A_AT "7 100 0" "9 102 3" "9 100 0" modern_industrialization:cupronickel_coil
    expect_oven $A_AT true 0 3
    local line tier
    line=$(info $A_AT)
    tier=$(tier_of "$line")
    echo "  tier = $tier"
    [ "$tier" = "cupronickel 8" ] || fail "expected the cupronickel tier (batch 8), got '$tier'"
    [ "$(rate_of "$line")" = "0" ] || fail "an idle oven reports no rate: $line"
    # The three hatches are real containers: one slot each, and the controller has its two.
    [ "$(slot_count 7 100 0)" = "1" ] || fail "the item input hatch exposes no slot"
    [ "$(slot_count 9 102 3)" = "1" ] || fail "the item output hatch exposes no slot"
    [ "$(slot_count 8 101 0)" = "2" ] || fail "the controller exposes no two slots"
}

leg_c() {
    echo "== C: 4 logs + exactly 12,800 FE through the hatches make 5 charcoal =="
    feed "$A_AT" "7 100 0" "9 100 0" "$RUN_FE"
    # The pump moves the hatch's whole buffer into the controller, and the run takes 160 ticks.
    ctl wait 200
    has 9 102 3 minecraft:charcoal "$CHARCOAL"
    has_none 9 100 0
    expect_oven $A_AT true 0 3
    local line energy
    line=$(info $A_AT)
    energy=$(energy_of "$line")
    echo "  controller after the run: $line"
    [ "$energy" = "0" ] || fail "the controller kept $energy FE of its 12,800"
    [ "$(progress_of "$line")" = "0" ] || fail "the run did not clear: $line"
}

leg_d() {
    echo "== D: 12,780 FE (2 EU short) makes NO charcoal — the short-fill differential =="
    place $B_AT industrialization_overdrive:pyrolyse_oven
    build_oven $B_AT "7 100 6" "9 102 9" "9 100 6" modern_industrialization:cupronickel_coil
    expect_oven $B_AT true 0 3
    feed "$B_AT" "7 100 6" "9 100 6" "$SHORT_FE"
    ctl wait 260
    has_none 9 102 9
    local line energy
    line=$(info $B_AT)
    energy=$(energy_of "$line")
    echo "  controller after the short fill: $line"
    [ "$energy" = "0" ] || fail "the short run should have drained the buffer, kept $energy FE"
}

leg_e() {
    echo "== E: a broken coil unforms the oven and freezes the run; a brick is not a coil =="
    # Clear oven A's output hatch by breaking and replacing it: a block entity's contents leave
    # with the block, and the whole shell re-forms the oven at once.
    ctl command "setblock 9 102 3 minecraft:air" >/dev/null
    ctl wait 4
    place 9 102 3 modern_industrialization:bronze_item_output_hatch
    ctl wait 6
    expect_oven $A_AT true 0 3
    feed "$A_AT" "7 100 0" "9 100 0" "$RUN_FE"
    ctl wait 40
    # Mid-run window: 40 ticks of the 160-tick run plus ctl-command latency (measured 287 and
    # 325 at this pin); anything strictly between started and finished serves the freeze leg.
    expect_progress $A_AT 150 450
    # Break one coil in a middle layer: (9,101,1) is offset [1,0,1].
    ctl command "setblock 9 101 1 minecraft:air" >/dev/null
    ctl wait 6
    expect_oven $A_AT false 1 3
    local before after
    before=$(progress_of "$(info $A_AT)")
    ctl wait 120
    after=$(progress_of "$(info $A_AT)")
    echo "  progress before the pause: $before, after 120 ticks: $after"
    if inverts freeze; then
        # The counterfactual: a paused run must be seen to advance while the shell is broken.
        [ "$after" != "$before" ] || fail "SELFTEST: the frozen run did not advance (expected this failure)"
        echo "  SELFTEST: the run advanced while the shell was broken — as the inversion demands"
    else
        [ "$after" = "$before" ] || fail "the run advanced while the shell was broken ($before -> $after)"
    fi
    has_none 9 102 3
    # A brick where the coil belongs is still not the shell.
    place 9 101 1 modern_industrialization:bronze_plated_bricks
    ctl wait 6
    expect_oven $A_AT false 1 3
    # Put the coil back: the oven re-forms and the paused run finishes with its one run's product.
    place 9 101 1 modern_industrialization:cupronickel_coil
    ctl wait 6
    expect_oven $A_AT true 0 3
    ctl wait 200
    has 9 102 3 minecraft:charcoal "$CHARCOAL"
    local line
    line=$(info $A_AT)
    [ "$(energy_of "$line")" = "0" ] || fail "the resumed run kept energy: $line"
}

leg_h() {
    echo "== H: the kanthal tier — a 1.5 EU/t coke run paid by exactly 9,000 FE =="
    place $C_AT industrialization_overdrive:pyrolyse_oven
    build_oven $C_AT "7 100 12" "9 102 15" "9 100 12" modern_industrialization:kanthal_coil
    local line tier
    line=$(info $C_AT)
    echo "  oven($C_AT): $line"
    [ "$(formed_of "$line")" = "true" ] || fail "the kanthal shell did not form: $line"
    tier=$(tier_of "$line")
    echo "  tier = $tier"
    [ "$tier" = "kanthal 32" ] || fail "expected the kanthal tier (batch 32), got '$tier'"
    feed_item "$C_AT" "7 100 12" minecraft:coal 1 "9 100 12" 9000
    # 2 EU/t x 0.75 = 1.5 EU/t = 15 FE/t, 600 ticks = 9,000 FE.
    ctl wait 620
    has 9 102 15 modern_industrialization:coke 1
    line=$(info $C_AT)
    echo "  oven($C_AT) after the run: $line"
    [ "$(energy_of "$line")" = "0" ] || fail "the kanthal run did not spend its 9,000 FE: $line"
    [ "$(progress_of "$line")" = "0" ] || fail "the kanthal run did not finish: $line"
}

leg_f() {
    echo "== F: the recipe kinds are read back by type — own 1 + proxied 2 =="
    local out line counts
    say "industrialization_overdrive recipes"
    for _ in $(seq 1 20); do
        ctl wait 4 >/dev/null
        out=$(ctl messages 30)
        if jq -r '.chat[]' <<<"$out" | grep -q "recipe"; then
            break
        fi
    done
    # Not `tee /dev/stderr`: that opens a second file description at offset 0 when stdout and
    # stderr are the same redirected file, overwriting the head of the log with NULs.
    { jq -r '.chat[]' <<<"$out" | grep -E "industrialization_overdrive|charcoal_from_logs|coke" || true; } \
        | while IFS= read -r line; do printf '%s\n' "$line" >&2; done
    counts=$(jq -r '.chat[]' <<<"$out" | sed -nE 's/.*own ([0-9]+) \+ proxied ([0-9]+).*/\1 \2/p' | head -1)
    echo "  own/proxied = $counts"
    [ "$counts" = "1 2" ] \
        || fail "expected own 1 + proxied 2 (the parent's coke recipes read by type), got '$counts'"
    jq -r '.chat[]' <<<"$out" | grep -q "4 x #minecraft:logs_that_burn -> 5 x minecraft:charcoal, 8 EU/t, 160 ticks" \
        || fail "the jar's own recipe was not in the read: $out"
    jq -r '.chat[]' <<<"$out" | grep -q "1 x minecraft:coal -> 1 x modern_industrialization:coke, 2 EU/t, 600 ticks" \
        || fail "the parent's coke recipe was not read by type: $out"
}

leg_g() {
    echo "== G: the block is given, placed and read back; an unknown id is refused =="
    local known unknown
    known=$(ctl give industrialization_overdrive:pyrolyse_oven 2)
    echo "  give(pyrolyse_oven) = $known"
    jq -e '.ok == true' <<<"$known" >/dev/null || fail "give of the oven's item failed: $known"
    unknown=$(ctl give industrialization_overdrive:no_such_item 1 || true)
    echo "  give(no_such_item) = $unknown"
    if jq -e '.ok == true' <<<"$unknown" >/dev/null 2>&1; then
        fail "an unknown item id was accepted: $unknown"
    fi
    place 2 101 2 industrialization_overdrive:pyrolyse_oven
    local out
    ctl command "setblock 3 101 2 industrialization_overdrive:not_a_block" >/dev/null 2>&1 || true
    ctl wait 4
    out=$(block_name 3 101 2)
    echo "  block(3,101,2) after an unknown id = '$out'"
    [ "$out" != "industrialization_overdrive:not_a_block" ] \
        || fail "an unknown id was placed"
}

# The overflow leg: a full output hatch pins a charcoal slot in the controller, so the next batch's
# product has room for 4 while one craft makes 5. The batch must be limited BEFORE the inputs and
# the energy are spent; the old code took all 32 logs, ran 8 batches and dropped 36 of the 40
# charcoal into a 4-room slot.
leg_i() {
    echo "== I: a batch the output cannot hold takes nothing and spends nothing =="
    place $D_AT industrialization_overdrive:pyrolyse_oven
    build_oven $D_AT "7 100 18" "9 102 21" "9 100 18" modern_industrialization:cupronickel_coil
    expect_oven $D_AT true 0 3
    # A full output hatch is what keeps the controller's own output slot from draining.
    ctl container 9 102 21 minecraft:charcoal 64 >/dev/null
    ctl wait 4
    has 9 102 21 minecraft:charcoal 64
    # Slot 0 takes the one log, so the next insert lands in slot 1: 60 charcoal, room for 4.
    ctl container $D_AT minecraft:oak_log 1 >/dev/null
    ctl wait 4
    ctl container $D_AT minecraft:charcoal 60 >/dev/null
    ctl wait 4
    echo "  controller slots: 0=$(slot_item $D_AT 0), 1=$(slot_item $D_AT 1)"
    # 32 logs through the input hatch; the pump merges them into the one already in slot 0.
    ctl container 7 100 18 minecraft:oak_log 32 >/dev/null
    ctl wait 6
    has $D_AT minecraft:oak_log 33
    set_energy 9 100 18 25600
    ctl wait 200
    local line energy progress logs charcoal
    line=$(info $D_AT)
    echo "  oven($D_AT) after 200 ticks: $line"
    energy=$(energy_of "$line")
    progress=$(progress_of "$line")
    logs=$(slot_item $D_AT 0)
    charcoal=$(slot_item $D_AT 1)
    echo "  controller slot 0 = $logs, slot 1 = $charcoal; output hatch = $(slots 9 102 21)"
    if inverts overflow; then
        # The counterfactual: the old code took the 32 logs, started 8 batches and lost the product.
        [ "$logs" = "minecraft:oak_log x1" ] \
            || fail "SELFTEST: expected the old code to consume the 32 logs; slot 0 is '$logs' (expected this failure)"
        [ "$progress" != "0" ] \
            || fail "SELFTEST: expected the old code to have started a run; progress is $progress (expected this failure)"
        echo "  SELFTEST: the batch was consumed before it could fit — as the inversion demands"
    else
        [ "$logs" = "minecraft:oak_log x33" ] \
            || fail "the batch was limited before the spend: slot 0 must keep 33 logs, got '$logs'"
        [ "$charcoal" = "minecraft:charcoal x60" ] \
            || fail "the output slot must be untouched at 60 charcoal, got '$charcoal'"
        [ "$energy" = "25600" ] \
            || fail "no energy may be spent for a batch that cannot fit; buffer is $energy"
        [ "$progress" = "0" ] || fail "no run may start; progress is $progress"
        has 9 102 21 minecraft:charcoal 64
    fi
}

# The component leg: a named stack merged into the input hatch must arrive in the controller with
# its component, read through vanilla's `/data get block` (the release carries no item-slot
# readout). A pump that rebuilt the stack from its item id would print no component.
leg_j() {
    echo "== J: a named stack pumped through a hatch keeps its component =="
    place $E_AT industrialization_overdrive:pyrolyse_oven
    build_oven $E_AT "-7 100 0" "-5 102 3" "-5 100 0" modern_industrialization:cupronickel_coil
    expect_oven $E_AT true 0 3
    ctl command 'data merge block -7 100 0 {Items:[{Slot:0b,id:"minecraft:oak_log",count:4,components:{"minecraft:custom_name":"Pumped Logs"}}]}' >/dev/null
    ctl wait 6
    echo "  input hatch(-7,100,0) after the merge: $(slots -7 100 0)"
    local items
    items=$(data_get $E_AT Items)
    echo "  controller items: $items"
    if inverts component; then
        grep -q "minecraft:custom_name" <<<"$items" \
            && fail "SELFTEST: expected the rebuilt stack to carry no component; got '$items' (expected this failure)"
        echo "  SELFTEST: the component was lost on the way — as the inversion demands"
    else
        grep -q 'count: 4,' <<<"$items" \
            || fail "the named stack did not reach the controller: '$items'"
        grep -q 'minecraft:custom_name": "Pumped Logs"' <<<"$items" \
            || fail "the component was lost in the pump: '$items'"
        has_none -7 100 0
        echo "  the component crossed the hatch intact"
    fi
}

# The effective-limit leg: the pump must size a move by the stack's own `minecraft:max_stack_size`
# override, because that is the count the game's write boundary enforces.
#
# K1 (a legal state): the controller's input slot holds 12 of a 16-limited stack and the hatch 8 of
# the same, both carrying the patch. The room is 16 - 12 = 4; sized by the *registered* 64 the old
# pump asked for all 8, the 20-count target write was refused, the refusal was ignored and the 8
# logs of the move vanished with the source cleared.
#
# K2 (a state the boundary refuses): a stack of 64 carrying `max_stack_size:16` cannot be written
# back (a 48 remainder is over its own limit), so no legal move exists. The abort must leave both
# sides exactly as they were; the old pump cleared the source and lost all 64.
leg_k() {
    echo "== K: a hatch move uses the stack's own limit, and a refused write loses nothing =="
    place $F_AT industrialization_overdrive:pyrolyse_oven
    build_oven $F_AT "-7 100 6" "-5 102 9" "-5 100 6" modern_industrialization:cupronickel_coil
    expect_oven $F_AT true 0 3
    # K1: a legal 12-of-16 in the controller and 8-of-16 in the hatch: room for 4.
    ctl command 'data merge block -6 101 6 {Items:[{Slot:0b,id:"minecraft:cobblestone",count:12,components:{"minecraft:max_stack_size":16}}]}' >/dev/null
    ctl wait 6
    ctl command 'data merge block -7 100 6 {Items:[{Slot:0b,id:"minecraft:cobblestone",count:8,components:{"minecraft:max_stack_size":16}}]}' >/dev/null
    ctl wait 20
    local hatch kept slot0
    hatch=$(slot_item -7 100 6 0)
    kept=$(data_get -7 100 6 Items)
    slot0=$(data_get $F_AT Items)
    echo "  K1 input hatch(-7,100,6) slot 0 = $hatch"
    echo "  K1 input hatch items = $kept"
    echo "  K1 controller items = $slot0"
    if inverts limit; then
        # The counterfactual: sized by the registered 64 the whole 8 is taken, the 20-count write
        # is refused, the refusal is ignored and the hatch is left empty.
        [ "$hatch" = "empty" ] \
            || fail "SELFTEST: expected the old pump to empty the hatch; it holds '$hatch' (expected this failure)"
        echo "  SELFTEST: the move was sized by the registered limit and lost its tail — as the inversion demands"
    else
        grep -q 'id: "minecraft:cobblestone"' <<<"$slot0" \
            || fail "the controller must keep its stack: '$slot0'"
        grep -q 'count: 16,' <<<"$slot0" \
            || fail "4 must move: the room under the stack's own 16 limit (12 + 4): '$slot0'"
        grep -q '"minecraft:max_stack_size": 16' <<<"$slot0" \
            || fail "the moved half keeps the limit component: '$slot0'"
        grep -q 'count: 4,' <<<"$kept" \
            || fail "4 must stay in the hatch (12 + 8 = 20 items, none destroyed): '$kept'"
        echo "  4 moved, 4 kept: 20 items, the limit (not the registered 64) decided the move"
    fi
    # K2: a state the write boundary refuses. The controller's own output slot holds 64 of a
    # 16-limited stack and the output hatch is empty, so the move is planned (the target is empty,
    # the limit says 16) and the source's 48-count remainder is over its own limit: the write is
    # refused, the pair does not commit, and the tick's transaction rolls both sides back.
    ctl command 'data merge block -6 101 6 {Items:[{Slot:1b,id:"minecraft:diorite",count:64,components:{"minecraft:max_stack_size":16}}]}' >/dev/null
    ctl wait 20
    local source out_hatch
    source=$(data_get $F_AT Items)
    out_hatch=$(slot_item -5 102 9 0)
    echo "  K2 controller items = $source"
    echo "  K2 output hatch slot 0 = $out_hatch"
    grep -q 'id: "minecraft:diorite"' <<<"$source" \
        || fail "a refused move must leave the source stack in place: '$source'"
    grep -q 'count: 64,' <<<"$source" \
        || fail "a refused move must not rewrite the source stack: '$source'"
    [ "$out_hatch" = "empty" ] \
        || fail "a refused move must write nothing to the destination; the hatch holds '$out_hatch'"
    echo "  K2 aborted: the refused write consumed nothing"
}

# The two-result leg: the oven's output is ONE slot, so a craft that makes two distinct items can
# never be stored atomically. The jar's and the parent's shipped rows each make one item; the
# recipe format (a list) lets a data pack declare two, which is what this leg installs. The result
# must be refused before any input or energy is spent, and the same row with one result must run —
# the differential that says the refusal is about the second result, not about the input.
leg_l() {
    echo "== L: a recipe with two distinct results is refused until its whole result fits =="
    local pack file counts line energy progress
    ctl command 'datapack create io_probe "e2e two-result probe"' >/dev/null
    ctl wait 4
    pack=$(find "$SCRATCH" -type d -path "*/datapacks/io_probe" 2>/dev/null | head -1)
    [ -n "$pack" ] || fail "the world's datapacks folder was not created"
    file=$pack/data/io_probe/recipe/two_outputs.json
    mkdir -p "$pack/data/io_probe/recipe"
    cat > "$file" <<'JSON'
{
  "type": "modern_industrialization:coke_oven",
  "eu": 8,
  "duration": 20,
  "item_inputs": { "item": "minecraft:bamboo", "amount": 1 },
  "item_outputs": [
    { "item": "minecraft:charcoal", "amount": 1 },
    { "item": "modern_industrialization:coke", "amount": 1 }
  ]
}
JSON
    ctl command "reload" >/dev/null
    ctl wait 20
    counts=$(own_proxied_of "$(recipes_line)")
    echo "  table after the data pack: own/proxied = ${counts:-<none>}"
    [ "$counts" = "1 3" ] \
        || fail "the data pack's coke-oven row was not read by type (expected own 1 + proxied 3): '${counts:-<none>}'"
    place $G_AT industrialization_overdrive:pyrolyse_oven
    build_oven $G_AT "-7 100 12" "-5 102 15" "-5 100 12" modern_industrialization:cupronickel_coil
    expect_oven $G_AT true 0 3
    feed_item "$G_AT" "-7 100 12" minecraft:bamboo 1 "-5 100 12" 12800
    ctl wait 100
    line=$(info $G_AT)
    energy=$(energy_of "$line")
    progress=$(progress_of "$line")
    echo "  oven($G_AT) after 100 ticks with the two-result row: $line"
    if inverts outputs; then
        # The counterfactual: a row checked per result (not as a whole) starts and drops half.
        [ "$progress" != "0" ] \
            || fail "SELFTEST: expected the old code to start the two-result row; progress is $progress (expected this failure)"
        echo "  SELFTEST: the two-result row was started — as the inversion demands"
    else
        [ "$progress" = "0" ] || fail "a two-result row must not start: progress $progress"
        [ "$energy" = "12800" ] || fail "no energy may be spent on a craft that cannot be stored: buffer $energy"
        has_none -5 102 15
        has $G_AT minecraft:bamboo 1
        echo "  refused: no input consumed, no energy spent, nothing made"
    fi
    # The differential: the same row with ONE result runs, so the refusal was the second result.
    cat > "$file" <<'JSON'
{
  "type": "modern_industrialization:coke_oven",
  "eu": 8,
  "duration": 20,
  "item_inputs": { "item": "minecraft:bamboo", "amount": 1 },
  "item_outputs": { "item": "minecraft:charcoal", "amount": 1 }
}
JSON
    ctl command "reload" >/dev/null
    ctl wait 20
    # The same summary line as before, so re-read the table by running the command again (it
    # re-reads the game's recipes on every call) rather than by a "new line" poll.
    say "industrialization_overdrive recipes"
    ctl wait 20
    ctl wait 200
    has -5 102 15 minecraft:charcoal 1
    line=$(info $G_AT)
    energy=$(energy_of "$line")
    echo "  oven($G_AT) after the single-result run: $line"
    [ "$energy" = "11200" ] \
        || fail "the one-result run pays 8 EU/t x 20 t x 10 FE/EU = 1,600 FE of 12,800; buffer is $energy"
    echo "  the same input runs once the whole result fits in one slot"
}

# The reload leg: a controller that saved `formed` must rejoin the hatch pump when the world is
# reloaded. A reload fires no `block_changed`, so `block_entity_on_load` is the only path that
# re-adds it; without that the oven still reads `formed true` from its saved NBT while its hatches
# are never pumped again. The differential is the same oven, the same hatch and the same stack
# before and after the relaunch: the stack reaches the controller only if the pump list survived.
leg_m() {
    echo "== M: a reloaded controller rejoins the hatch pump =="
    local hatch kept
    ctl command "save-all flush" >/dev/null
    ctl wait 10
    ctl quit >/dev/null 2>&1 || true
    for _ in $(seq 1 120); do
        ctl state >/dev/null 2>&1 || break
        sleep 1
    done
    echo "  the game left; relaunching the same world"
    launch
    expect_oven $A_AT true 0 3
    # A fresh stack in oven A's input hatch: only the pump can move it, and only if on_load
    # re-added this controller to the pump list of the reloaded level.
    ctl command 'data merge block 7 100 0 {Items:[{Slot:0b,id:"minecraft:oak_log",count:4}]}' >/dev/null
    ctl wait 20
    hatch=$(slot_item 7 100 0 0)
    kept=$(data_get $A_AT Items)
    echo "  input hatch(7,100,0) slot 0 after the reload = $hatch"
    echo "  controller items after the reload = $kept"
    if inverts reload; then
        [ "$hatch" != "empty" ] \
            || fail "SELFTEST: expected the pump to be lost after a reload; the hatch emptied (expected this failure)"
        echo "  SELFTEST: the controller did not rejoin the pump after the reload — as the inversion demands"
    else
        [ "$hatch" = "empty" ] || fail "the reloaded controller did not pump its hatch; it holds '$hatch'"
        grep -q 'id: "minecraft:oak_log"' <<<"$kept" || fail "the logs did not reach the controller: '$kept'"
        grep -q 'count: 4,' <<<"$kept" || fail "the pump moved the wrong count: '$kept'"
        echo "  the reloaded controller pumped the hatch"
    fi
}

# The fluid-member leg: the jar's HatchFlags allow fluid hatches in the oven's casing positions,
# and the runtime already has the rule (a unit test forms the shell with a fluid hatch). What was
# never proven is the whole in-game path: setblock of the parent's fluid hatch, the shell match
# accepting it, the saved hatch layout naming it, and the readout following a break and a restore.
leg_n() {
    echo "== N: a fluid hatch is a shell member, named by the layout =="
    place $H_AT industrialization_overdrive:pyrolyse_oven
    build_oven $H_AT "7 100 24" "9 102 27" "9 100 24" modern_industrialization:cupronickel_coil
    # Put a fluid input hatch where the energy hatch was: still three hatches, one of them fluid.
    place 9 100 24 modern_industrialization:bronze_fluid_input_hatch
    ctl wait 6
    local line
    line=$(info $H_AT)
    echo "  oven($H_AT) with a fluid hatch: $line"
    if inverts fluid; then
        # The counterfactual: a shell that refuses a fluid hatch would read unformed here.
        [ "$(formed_of "$line")" = "false" ] \
            || fail "SELFTEST: expected the fluid hatch to unform the oven; it formed (expected this failure)"
        echo "  SELFTEST: the fluid hatch was not accepted as a member - as the inversion demands"
    else
        [ "$(formed_of "$line")" = "true" ] || fail "the fluid hatch is a shell member; the oven reads unformed: $line"
        [ "$(missing_of "$line")" = "0" ] || fail "the fluid-hatch shell is complete; missing is not 0: $line"
        [ "$(hatches_of "$line")" = "3" ] || fail "expected 3 hatches (2 item + 1 fluid): $line"
        if ! grep -q "bronze_fluid_input_hatch" <<<"$line"; then
            fail "the layout does not name the fluid hatch: $line"
        fi
        if grep -q "lv_energy_input_hatch" <<<"$line"; then
            fail "the layout still names the energy hatch the fluid one replaced: $line"
        fi
        echo "  the fluid hatch forms the shell and the layout names it"
    fi
    # Break it: one member missing, and the layout no longer names it.
    ctl command "setblock 9 100 24 minecraft:air" >/dev/null
    ctl wait 6
    line=$(info $H_AT)
    echo "  oven($H_AT) with the fluid hatch broken: $line"
    if inverts fluid; then
        [ "$(missing_of "$line")" = "0" ] \
            || fail "SELFTEST: expected a broken fluid hatch to leave the shell complete; missing is $(missing_of "$line") (expected this failure)"
        echo "  SELFTEST: a broken fluid hatch still counted - as the inversion demands"
    else
        [ "$(formed_of "$line")" = "false" ] || fail "a broken fluid hatch must unform the oven: $line"
        [ "$(missing_of "$line")" = "1" ] || fail "exactly one member is missing after the break: $line"
        if grep -q "bronze_fluid_input_hatch" <<<"$line"; then
            fail "the layout still names the broken fluid hatch: $line"
        fi
    fi
    # Restore it: the shell re-forms.
    place 9 100 24 modern_industrialization:bronze_fluid_input_hatch
    ctl wait 6
    line=$(info $H_AT)
    echo "  oven($H_AT) after restoring the fluid hatch: $line"
    if inverts fluid; then
        [ "$(formed_of "$line")" = "false" ] \
            || fail "SELFTEST: expected the restored shell to stay unformed; it formed (expected this failure)"
        echo "  SELFTEST: the restored fluid hatch did not re-form the oven - as the inversion demands"
    else
        [ "$(formed_of "$line")" = "true" ] || fail "the restored fluid hatch must re-form the oven: $line"
        [ "$(missing_of "$line")" = "0" ] || fail "the restored shell must be complete: $line"
        echo "  the fluid hatch is a shell member across form, break and restore"
    fi
}

# The craft leg: the jar's shaped recipe for the oven is carried data, and the crafting table
# runs it. tools/craft_check.py drives the menu (grid 100..108, result 200) and asserts the
# result, the consumption and the wrong-ingredient differential; SELFTEST=craft inverts it.
# machines_of LINE / max_machines_of LINE / shape_of LINE: the MPA readout's fields.
machines_of() { sed -nE 's/.*machines ([0-9]+) \[.*/\1/p' <<<"$1"; }
max_machines_of() { sed -nE 's/.*\(max machines ([0-9]+)\).*/\1/p' <<<"$1"; }
shape_of() { sed -nE 's/.*shape ([0-9]+) \(.*/\1/p' <<<"$1"; }

# build_mpa X Y Z ENERGY IN OUT: the 26-member smallest MPA shell around a controller already
# placed at X,Y,Z: titanium casing, a pipe centre column, glass windows at mid-height, and the
# three hatches at the given positions.
build_mpa() { # X Y Z P_ENERGY P_IN P_OUT
    local x=$1 y=$2 z=$3 p_energy=$4 p_in=$5 p_out=$6
    local built=0 hatches=0 dx dy dz px py pz id
    for dz in 0 1 2; do
        for dx in -1 0 1; do
            for dy in -1 0 1; do
                if [ "$dx" = 0 ] && [ "$dy" = 0 ] && [ "$dz" = 0 ]; then
                    continue   # the controller's own position
                fi
                px=$((x + dx)); py=$((y + dy)); pz=$((z + dz))
                if [ "$dx" = 0 ] && [ "$dy" = 0 ]; then
                    id=modern_industrialization:titanium_machine_casing_pipe
                elif [ "$dy" = 0 ] && [ "$dx" != 0 ]; then
                    id=minecraft:glass
                else
                    id=modern_industrialization:solid_titanium_machine_casing
                    case "$px $py $pz" in
                        "$p_energy") id=modern_industrialization:lv_energy_input_hatch; hatches=$((hatches + 1)) ;;
                        "$p_in") id=modern_industrialization:bronze_item_input_hatch; hatches=$((hatches + 1)) ;;
                        "$p_out") id=modern_industrialization:bronze_item_output_hatch; hatches=$((hatches + 1)) ;;
                    esac
                fi
                ctl command "setblock $px $py $pz $id" >/dev/null
                built=$((built + 1))
            done
        done
    done
    ctl wait 6
    echo "  mpa shell($x,$y,$z) = $built members ($hatches hatches)"
    [ "$built" = "$MPA_MEMBERS" ] || fail "the MPA shape built $built members, expected $MPA_MEMBERS"
    [ "$hatches" = 3 ] || fail "the MPA shape placed $hatches hatches, expected 3"
}

# expect_mpa X Y Z FORMED MISSING [HATCHES]
expect_mpa() {
    local line formed missing hatches
    line=$(info "$1" "$2" "$3")
    echo "  mpa($1,$2,$3): $line"
    formed=$(formed_of "$line")
    missing=$(missing_of "$line")
    [ "$formed" = "$4" ] || fail "expected formed $4 at $1,$2,$3, got '$formed'"
    [ "$missing" = "$5" ] || fail "expected missing $5 at $1,$2,$3, got '$missing'"
    if [ $# -ge 6 ]; then
        hatches=$(hatches_of "$line")
        [ "$hatches" = "$6" ] || fail "expected hatches $6 at $1,$2,$3, got '$hatches'"
    fi
}

# leg_p: the Multi Processing Array: the shell of titanium casing, pipe and glass forms; its
# machine slot takes hostable multiblocks; two hosted ovens run two batches at twice the cost;
# with no machine nothing runs; a broken member unforms it.
leg_p() {
    echo "== P: the MPA shell forms, hosts two machines and runs two batches at twice the cost =="
    place $MPA_AT industrialization_overdrive:multi_processing_array
    local line formed missing machines maxm shape
    line=$(info $MPA_AT)
    echo "  mpa alone: $line"
    [ "$(formed_of "$line")" = false ] || fail "the MPA controller alone formed: $line"
    [ "$(missing_of "$line")" = "$MPA_MEMBERS" ] \
        || fail "expected $MPA_MEMBERS missing members, got $(missing_of "$line")"

    build_mpa $MPA_AT "19 102 0" "20 102 1" "20 100 1"
    expect_mpa $MPA_AT true 0 3
    line=$(info $MPA_AT)
    shape=$(shape_of "$line"); maxm=$(max_machines_of "$line")
    echo "  shape=$shape max machines=$maxm"
    [ "$shape" = 0 ] || fail "expected the smallest shell (shape 0), got $shape"
    [ "$maxm" = 8 ] || fail "expected the smallest shell's 8 machines, got $maxm"
    [ "$(slot_count 20 101 0)" = 3 ] || fail "the MPA controller exposes no three slots"

    # A hosted machine: the machine slot takes a stack of this package's oven items.
    ctl command "data merge block 20 101 0 {Items:[{Slot:2b,id:\"$MPA_ITEM\",count:2}]}" >/dev/null
    ctl wait 10
    line=$(info $MPA_AT)
    machines=$(machines_of "$line")
    echo "  machines after the merge: $machines"
    [ "$machines" = 2 ] || fail "expected machines 2, got '$machines' in '$line'"

    # Two batches: 8 logs at 2 machines = 2 crafts, 2 x 12,800 FE.
    feed_item "$MPA_AT" "20 102 1" minecraft:oak_log 8 "19 102 0" 25600
    ctl wait 220
    has 20 100 1 minecraft:charcoal 10
    line=$(info $MPA_AT)
    echo "  MPA after the run: $line"
    [ "$(energy_of "$line")" = 0 ] || fail "the MPA kept $(energy_of "$line") FE of its 25,600"

    # The counterfactual: no hosted machine, so the same feed makes nothing and spends nothing.
    ctl command "data merge block 20 101 0 {Items:[]}" >/dev/null
    ctl wait 10
    feed_item "$MPA_AT" "20 102 1" minecraft:oak_log 4 "19 102 0" 12800
    ctl wait 200
    has 20 100 1 minecraft:charcoal 10
    line=$(info $MPA_AT)
    echo "  MPA without a machine after 200 ticks: $line"
    [ "$(energy_of "$line")" = 12800 ] \
        || fail "the MPA without a machine spent its energy: $(energy_of "$line") FE left"
    [ "$(machines_of "$line")" = 0 ] || fail "the cleared machine slot still counts: $line"

    # One member broken unforms it, and restoring it re-forms.
    place 21 102 1 minecraft:air
    expect_mpa $MPA_AT false 1
    place 21 102 1 modern_industrialization:solid_titanium_machine_casing
    expect_mpa $MPA_AT true 0 3

    # The frame the visual verdict reads: the controller's front from the north.
    ctl tp 20.5 101 -4.5 >/dev/null
    ctl wait 10
    ctl look-at-block 20 101 0 >/dev/null
    ctl wait 10
    ctl screenshot "$SHOT_DIR/io-mpa.png"
    echo "  shot: $SHOT_DIR/io-mpa.png"
}

leg_o() {
    echo "== O: the jar's shaped craft recipes make the oven and the MPA and consume their ingredients =="
    ctl command "setblock 20 100 20 minecraft:crafting_table" >/dev/null
    ctl tp 20.5 100 22.5 >/dev/null
    ctl wait 10
    local made=""
    if inverts craft; then
        # Both positive assertions are inverted in one run: a recipe the table
        # did make is the SELFTEST failure this leg must produce.
        SHOT_DIR="$SHOT_DIR" python3 "$PORT/tools/craft_check.py" "$SOCK" "$CTL" 20 100 20 craft oven \
            && made="the oven"
        SHOT_DIR="$SHOT_DIR" python3 "$PORT/tools/craft_check.py" "$SOCK" "$CTL" 20 100 20 craft mpa \
            && made="${made:+$made and }the MPA"
        if [ -n "$made" ]; then
            fail "SELFTEST: the crafting table made $made (selftest: must fail)"
        fi
        fail "SELFTEST=craft: the table made neither the oven nor the MPA, so the inversion proved nothing"
    else
        SHOT_DIR="$SHOT_DIR" python3 "$PORT/tools/craft_check.py" "$SOCK" "$CTL" 20 100 20 0 oven \
            || fail "the oven crafting-table check failed"
        SHOT_DIR="$SHOT_DIR" python3 "$PORT/tools/craft_check.py" "$SOCK" "$CTL" 20 100 20 0 mpa \
            || fail "the MPA crafting-table check failed"
    fi
}

legs() {
    arena
    leg_a
    leg_b
    leg_c
    leg_d
    leg_e
    leg_h
    leg_f
    leg_g
    leg_i
    leg_j
    leg_k
    leg_l
    leg_m
    leg_n
    leg_p
    leg_o
}

launch
legs
echo "PASS: the pyrolyse oven forms from the parent's blocks, runs the jar recipe through an energy hatch, freezes on a broken shell, limits a batch to the output room, moves a named stack with its component, sizes a hatch move by the stack's own limit, aborts a write the boundary refuses, refuses a two-result recipe until its whole result fits, keeps pumping its hatch after a world reload, treats a fluid hatch as a shell member, is crafted by the jar's own shaped recipe, the multi processing array forms from titanium casing, pipe and glass, hosts two machines and runs two batches at twice the cost while an empty machine slot runs nothing, and is crafted by its own jar shaped recipe with its inventory read through vanilla's data command"
