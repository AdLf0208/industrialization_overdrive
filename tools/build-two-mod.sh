#!/usr/bin/env bash
# Build and export the TWO-package game the Pyrolyse Oven needs:
# `modern_industrialization` (the parent, >=0.2.3) + `industrialization_overdrive` (this port).
#
# The oven's shell is made of the **parent's** blocks (`bronze_plated_bricks`, the coils, the
# bronze and the energy hatches), so a game carrying only this package cannot build it — the
# dependency the mod's own `neoforge.mods.toml` declares. The launcher's `native-build` takes a
# folder of mod folders and refuses a game whose packages disagree on `[native] horizon`, so the
# two pins are checked here before anything is built (HANDOVER §9n is the run that cost a
# scenario when they disagreed).
#
# The pattern is `ports/_shared/evidence/rftoolsbase-e2e/three-game.sh`, proven for three
# packages at this pin.
#
#   build-two-mod.sh            # build + export, then print the e2e environment
#   build-two-mod.sh env        # print the environment of the last export
#   build-two-mod.sh rebuild    # force a fresh launcher build
#
# Nothing is written outside `$BUNDLE` (under the e2e cache root, never /tmp) and
# `~/.cache/horizon-e2e/`; the ports are only read.
set -euo pipefail

CAMPAIGN=${CAMPAIGN:-/home/adlf/Desktop/all_the_mods_10_rust_rewrite}
PIN=7ec3f5b46c2cd06bff377e8080bffef3e7edff19
MIXINS=e59da9094f0c2fdda6c627fe9eff22dec6a906f0
PIN8=${PIN:0:7}
MODS="modern_industrialization industrialization_overdrive"
NAME=industrialization_overdrive-two-mod
E2E_ROOT=${HORIZON_E2E_ROOT:-$HOME/.cache/horizon-e2e}
BUNDLE=${BUNDLE:-$E2E_ROOT/scratch/$NAME-bundle}
OUT=$E2E_ROOT/$PIN8/$NAME
CONTROL=$E2E_ROOT/$PIN8/control
LAUNCHER=$CAMPAIGN/ports/_shared/bin/launcher-0.2.110/horizon-launcher
VERSIONS=$E2E_ROOT/root/data/horizon-launcher/versions
TAG_NIGHTLY=nightly-2026-12-13-$PIN8
RES=$VERSIONS/$TAG_NIGHTLY/.local/horizon-client/26.3

launcher() {
    env XDG_DATA_HOME=$E2E_ROOT/root/data XDG_CONFIG_HOME=$E2E_ROOT/root/config \
        HORIZON_SDK_BASE=$CAMPAIGN/ports/_shared/sdk/7ec3f5b/channel \
        HOME=$E2E_ROOT/root/home "$LAUNCHER" "$@"
}

env_block() {
    printf 'export GAME=%q\n' "$OUT/horizon-client"
    printf 'export CTL=%q\n' "$OUT/horizon-ctl"
    printf 'export CONTROL_GAME=%q\n' "$CONTROL/horizon-client"
    printf 'export RES=%q\n' "$RES"
    printf 'export HORIZON_RES=%q\n' "$RES"
    printf 'export E2E_TMP=%q\n' "$E2E_ROOT/scratch"
    printf 'export SOCK=%q\n' "$E2E_ROOT/scratch/industrialization_overdrive-e2e.sock"
}

if [ "${1:-build}" = env ]; then
    env_block
    exit 0
fi

[ -x "$LAUNCHER" ] || { echo "missing launcher: $LAUNCHER (run ports/tools/launcher-game.sh ensure)" >&2; exit 1; }
[ -d "$RES" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }

for mod in $MODS; do
    python3 - "$CAMPAIGN/ports/$mod/horizon-mod.toml" "$PIN" "$MIXINS" <<'PY' || exit 3
import sys, tomllib
path, pin, mixins = sys.argv[1:]
m = tomllib.load(open(path, "rb"))
native = m.get("native") or {}
if native.get("horizon") != pin or native.get("mixins") != mixins:
    print(f"{path}: horizon={native.get('horizon')} mixins={native.get('mixins')}, "
          f"expected {pin} / {mixins}", file=sys.stderr)
    raise SystemExit(1)
print(f"{m.get('id')} {m.get('version')}: {native['horizon'][:7]} / {native['mixins'][:7]}")
PY
done

if [ "${1:-build}" = rebuild ] || [ ! -x "$OUT/horizon-client" ]; then
    rm -rf "$BUNDLE"
    mkdir -p "$BUNDLE" "$E2E_ROOT/scratch"
    for mod in $MODS; do
        tar -C "$CAMPAIGN/ports" -cf - --exclude=.horizon --exclude=target --exclude=tmp \
            --exclude=Cargo.lock --exclude="*.hmod" "$mod" | tar -C "$BUNDLE" -xf -
    done

    before=$(launcher versions --installed --json | python3 -c 'import json,sys; print(" ".join(json.load(sys.stdin).get("installed",[])))')
    launcher native-build "$BUNDLE" --instance e2e --trust-native-code --json >&2
    after=$(launcher versions --installed --json | python3 -c 'import json,sys; print(" ".join(json.load(sys.stdin).get("installed",[])))')

    tag=""
    for t in $after; do
        case " $before " in *" $t "*) continue ;; esac
        ok=1
        for mod in $MODS; do [ -d "$VERSIONS/$t/horizon-native-mods/$mod" ] || ok=0; done
        [ "$ok" = 1 ] && tag=$t
    done
    if [ -z "$tag" ]; then
        # The launcher reuses a build whose manifests are unchanged: take the newest version
        # carrying both packages.
        tag=$(ls -1dt "$VERSIONS"/native-$PIN8-* 2>/dev/null | while read -r d; do
            ok=1
            for mod in $MODS; do [ -d "$d/horizon-native-mods/$mod" ] || ok=0; done
            [ "$ok" = 1 ] && { echo "${d##*/}"; break; }
        done)
    fi
    [ -n "$tag" ] || { echo "native-build produced no version carrying both packages" >&2; exit 4; }

    export_one() { # tag outdir
        local t=$1 o=$2 f
        rm -rf "$o"
        mkdir -p "$o"
        for f in "$VERSIONS/$t"/horizon-client "$VERSIONS/$t"/horizon-ctl \
                 "$VERSIONS/$t"/lib*.so "$VERSIONS/$t"/horizon-wasm-std.wasm \
                 "$VERSIONS/$t"/research-lock.json "$VERSIONS/$t"/PLAY.txt; do
            [ -e "$f" ] && { ln -f "$f" "$o/" 2>/dev/null || cp -a "$f" "$o/"; }
        done
        cp -a "$VERSIONS/$t/horizon-native-mods" "$o/"
        [ -f "$VERSIONS/$t/native-mods.json" ] && cp -a "$VERSIONS/$t/native-mods.json" "$o/"
    }

    export_one "$tag" "$OUT"
    [ -x "$CONTROL/horizon-client" ] || export_one "$TAG_NIGHTLY" "$CONTROL"
    echo "exported $tag to $OUT" >&2
    ls -1 "$OUT/horizon-native-mods" >&2
fi
env_block
