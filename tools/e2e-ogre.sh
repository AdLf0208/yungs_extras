#!/usr/bin/env bash
# Fail-capable in-game proof for the registered swamp_ogre FeatureType.
#
#   GAME=<launcher build carrying this package> CTL=<same build's ctl> tools/e2e-ogre.sh
#   GAME=$CONTROL_GAME ...                  # unmodified game: the feature id is absent, must FAIL
#   SELFTEST=1 ...                          # the inverted (false) block count must FAIL
#
# Census (gate log): body above the base row == 25 non-air blocks (28
# template entries above y0 minus 3 air); gray/light-gray markers 0 (the
# template carries none); foreign = outside the template palette set.
# Ogre checks fire at surface level, so the shelf covers z -4..2 at y76.
# /place proof only, stated as such.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-ogre.sock}
SELFTEST=${SELFTEST:-0}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -f "$PORT/yungsextras.hmod" ] || { echo "missing package: $PORT/yungsextras.hmod" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-ogre.XXXXXX)
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1
mkdir -p "$(dirname "$SOCK")"
rm -f "$SOCK"
cd "$SCRATCH"

ctl() { "$CTL" --socket "$SOCK" "$@"; }
fail() { echo "FAIL: $*" >&2; exit 1; }
say() { echo "+ $*"; }
clear_box() { ctl command "fill $1 $2 $3 $4 $5 $6 minecraft:air" >/dev/null; }
total() { printf '%s' "$1" | jq '[.counts[]] | add // 0'; }
foreign() { printf '%s' "$1" | jq '[.counts | to_entries[] | select(.key | test("grass_block|dirt|oak_log|oak_planks|spruce_planks|cauldron|spruce_door|spruce_trapdoor|spruce_slab") | not) | .value] | add // 0'; }

finish() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    rm -rf "$SCRATCH" || true
    echo "E2E EXIT:$status"
}
trap finish EXIT

say "launch (headless, creative, pin-matched 26.3 resources)"
HORIZON_HOME=$SCRATCH/game "$CTL" --socket "$SOCK" launch \
    --game "$GAME" --headless --resources "$RES" --no-pause
ctl open YungsExtrasOgre 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "forceload add -32 -32 48 48" >/dev/null || true
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 20

# Origin (16,80,0): surface walk to shelf top y=76; centred corner
# (14,76,-1); ogre checks at surface level (14,76,-2),(14,76,1),(17,76,-2),
# (17,76,1) — shelf x12..20 z-4..2 y72..76 covers them all.
# Footprint x 14..17, y 76..80, z -1..1.
clear_box 6 70 -8 30 94 8
ctl command "fill 12 72 -4 20 76 2 minecraft:stone" >/dev/null
reply=$(ctl command "place feature yungsextras:swamp/misc/swamp_ogre 16 80 0")
echo "place feature reply: $reply"
reply_text=$(printf '%s' "$reply" | jq -r '.chat[0] // ""')
echo "place feature chat: $reply_text"
case "$reply_text" in
    *'Placed "yungsextras:swamp/misc/swamp_ogre"'*) : ;;
    *) fail "place feature did not run ('$reply_text')" ;;
esac
ctl wait 2

body=$(ctl blocks 14 77 -1 17 80 1)
echo "ogre body blocks (raw): $body"
body_total=$(total "$body")
body_foreign=$(foreign "$body")
body_gray=$(printf '%s' "$body" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
body_light=$(printf '%s' "$body" | jq -r '.counts["minecraft:light_gray_stained_glass"] // 0')
echo "parsed ogre body: $body_total blocks, $body_gray gray marker, $body_light light-gray marker, $body_foreign foreign"

if [ "$SELFTEST" = 1 ]; then
    [ "$body_total" -ne 25 ] || fail "SELFTEST: the false claim failed as required (observed $body_total ogre body blocks, gray=$body_gray, foreign=$body_foreign; the inverted claim expected a different count)"
    fail "SELFTEST: the false claim held (observed $body_total blocks) — the assertion is vacuous"
fi

[ "$body_total" -eq 25 ] || fail "the placed ogre has $body_total non-air body blocks above its base row (expected 25 = 28 template entries above y0 - 3 air)"
[ "$body_gray" -eq 0 ] || fail "$body_gray gray_stained_glass block(s) present (template carries none)"
[ "$body_light" -eq 0 ] || fail "$body_light light_gray_stained_glass block(s) present (template carries none)"
[ "$body_foreign" -eq 0 ] || fail "$body_foreign body block(s) are outside the template palette set"

base=$(ctl blocks 14 76 -1 17 76 1)
base_template=$(printf '%s' "$base" | jq '[.counts | to_entries[] | select(.key | test("grass_block|dirt|cauldron")) | .value] | add // 0')
base_gray=$(printf '%s' "$base" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
echo "parsed ogre base row: $base_template template blocks (grass/dirt/cauldron), $base_gray gray marker"
[ "$base_template" -eq 10 ] || fail "the ogre base row has $base_template template-palette blocks (expected 10: grass 4, dirt 5, cauldron 1)"
[ "$base_gray" -eq 0 ] || fail "$base_gray gray_stained_glass block(s) present in the base row"

echo "PASS: /place feature placed the ogre via the registered FeatureType; $body_total parsed body blocks (0 gray, 0 light-gray, 0 foreign), base row $base_template template blocks"
