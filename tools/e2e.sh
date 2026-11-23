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
#     controller with its component intact — `stack 8 101 -6 0` reads
#     `components [minecraft:custom_name]` (the old rebuild from the item id read none).
#
# SELFTEST=1 (or `SELFTEST=freeze`) inverts leg E, `SELFTEST=overflow` inverts leg I and
# `SELFTEST=component` inverts leg J, so each assertion is shown to be able to fail. The control leg
# is the same Nightly WITHOUT either package (`GAME=$CONTROL_GAME`), where the controller id is
# unknown and the first `setblock` fails.
set -Eeuo pipefail
export LC_ALL=C

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/industrialization_overdrive
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
# `/tmp` is a 7.5 GB tmpfs; the two-mod builder exports a scratch root on /home.
E2E_TMP=${E2E_TMP:-/tmp/opencode}
SOCK=${SOCK:-$E2E_TMP/industrialization_overdrive-e2e.sock}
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
fail() { echo "FAIL: $*" >&2; ctl logs --lines 60 >&2 || true; exit 1; }
on_error() { echo "FAIL: line $1: '$2' exited $?" >&2; ctl logs --lines 40 >&2 || true; }
trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR

cleanup() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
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

launch() { # launch [WORLD]
    local world=${1:-$WORLD}
    rm -f "$SOCK"
    cd "$SCRATCH"
    echo "  launch: the launcher-built game carries modern_industrialization + industrialization_overdrive" >&2
    "$CTL" --socket "$SOCK" launch --game "$GAME" --world "$world" --seed 20261105 --creative \
        --headless --wait --resources "$RES" >/dev/null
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
    local ix iy iz
    read -r ix iy iz <<<"$2"
    ctl container "$ix" "$iy" "$iz" "$3" "$4" >/dev/null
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

# stack_at X Y Z SLOT: this port's item-slot readout, after a fresh reply (the line names the
# slot and position, and the t-free command has no other uniqueness, so compare with the previous
# line and wait for a new one).
stack_at() { # stack_at X Y Z SLOT
    local out line before
    before=$(ctl messages 20 | jq -r '.chat[]' | grep -E "^slot $4 at $1,$2,$3:" | head -1 || true)
    say "industrialization_overdrive stack $1 $2 $3 $4"
    for _ in $(seq 1 25); do
        ctl wait 4 >/dev/null
        out=$(ctl messages 20)
        line=$(jq -r '.chat[]' <<<"$out" | grep -E "^slot $4 at $1,$2,$3:|No block entity" | head -1 || true)
        if [ -n "$line" ] && [ "$line" != "$before" ]; then
            echo "$line"
            return
        fi
    done
    echo "NO-STACK $(jq -c '{chat,action_bar}' <<<"$out")"
}

# inverts LEG: whether this run inverts that leg's assertion (`SELFTEST=1` still means the freeze
# leg, the first one that had a counterfactual).
inverts() {
    [ "$SELFTEST" = "$1" ] || { [ "$SELFTEST" = 1 ] && [ "$1" = "freeze" ]; }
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
    expect_progress $A_AT 200 300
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
    { jq -r '.chat[]' <<<"$out" | grep -E "industrialization_overdrive|charcoal_from_logs|coke" || true; } | tee /dev/stderr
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
# its component. `stack` reads the same item-slot capability the pump moves through, so a rebuild
# from the item id (the old pump) reads `components []`.
leg_j() {
    echo "== J: a named stack pumped through a hatch keeps its component =="
    place $E_AT industrialization_overdrive:pyrolyse_oven
    build_oven $E_AT "-7 100 0" "-5 102 3" "-5 100 0" modern_industrialization:cupronickel_coil
    expect_oven $E_AT true 0 3
    ctl command 'data merge block -7 100 0 {Items:[{Slot:0b,id:"minecraft:oak_log",count:4,components:{"minecraft:custom_name":"Pumped Logs"}}]}' >/dev/null
    ctl wait 6
    echo "  input hatch(-7,100,0) after the merge: $(slots -7 100 0)"
    local line
    line=$(stack_at $E_AT 0)
    echo "  controller slot 0: $line"
    if inverts component; then
        grep -q "components \[\]" <<<"$line" \
            || fail "SELFTEST: expected the rebuilt stack to read no component; got '$line' (expected this failure)"
        echo "  SELFTEST: the component was lost on the way — as the inversion demands"
    else
        grep -q "minecraft:oak_log x4," <<<"$line" \
            || fail "the named stack did not reach the controller: '$line'"
        grep -q "components \[minecraft:custom_name\]" <<<"$line" \
            || fail "the component was lost in the pump: '$line'"
        has_none -7 100 0
        echo "  the component crossed the hatch intact"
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
}

launch
legs
echo "PASS: the pyrolyse oven forms from the parent's blocks, runs the jar recipe through an energy hatch, freezes on a broken shell, limits a batch to the output room and moves a named stack with its component"
