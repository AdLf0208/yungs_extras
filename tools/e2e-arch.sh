#!/usr/bin/env bash
# Fail-capable in-game proof for the registered swamp_arch FeatureType.
#
#   GAME=<launcher build carrying this package> CTL=<same build's ctl> tools/e2e-arch.sh
#   GAME=$CONTROL_GAME ...                  # unmodified game: the feature id is absent, must FAIL
#   SELFTEST=1 ...                          # the inverted (false) chasm claim must FAIL
#
# /place feature runs the configured feature through the registered
# yungsextras:swamp_arch FeatureType placer (surface walk + the two 4-down foot
# checks + centred template + SwampFeatureProcessor rules). The second leg is
# the differential the old minecraft:template route could not pass: over a
# one-block platform with air 4 below the feet, upstream refuses and the placer
# must refuse too. This is a /place proof, stated as such: natural biome
# generation of arches is proven by tools/e2e-decoration.sh, not here.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-arch.sock}
SELFTEST=${SELFTEST:-0}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -f "$PORT/yungsextras.hmod" ] || { echo "missing package: $PORT/yungsextras.hmod" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-arch.XXXXXX)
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
brick() { printf '%s' "$1" | jq '[.counts | to_entries[] | select(.key | test("stone_brick")) | .value] | add // 0'; }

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
ctl open YungsExtrasArch 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "forceload add -32 -32 48 48" >/dev/null || true
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 20

# Solid leg. Origin (16,80,0): the placer walks down air to the shelf top
# (y=76), the two foot checks 4 below (y=72) land inside the 5-thick shelf, and
# the 5x6x1 arch centres on the surface: x 14..18, y 76..81, z 0.
say "solid shelf leg"
clear_box 6 70 -8 30 94 8
ctl command "fill 12 72 0 20 76 0 minecraft:stone" >/dev/null
reply=$(ctl command "place feature yungsextras:swamp/arches/swamp_arch_0 16 80 0")
echo "place feature reply: $reply"
reply_text=$(printf '%s' "$reply" | jq -r '.chat[0] // ""')
echo "place feature chat: $reply_text"
case "$reply_text" in
    *'Placed "yungsextras:swamp/arches/swamp_arch_0"'*) : ;;
    *) fail "place feature did not run ('$reply_text')" ;;
esac
ctl wait 2

# Above the base row (y 77..81): swamp_arch_0's 13 non-base blocks, all
# stone-brick family after processing.
body=$(ctl blocks 14 77 0 18 81 0)
echo "arch body blocks (raw): $body"
body_total=$(total "$body")
body_brick=$(brick "$body")
body_gray=$(printf '%s' "$body" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
body_light=$(printf '%s' "$body" | jq -r '.counts["minecraft:light_gray_stained_glass"] // 0')
echo "parsed arch body: $body_total blocks, $body_brick stone-brick, $body_gray gray marker, $body_light light-gray marker"

# Base row replaced the shelf top inside the footprint: the 2 gray feet became
# stone-brick family at y=76.
base=$(ctl blocks 14 76 0 18 76 0)
base_brick=$(brick "$base")
base_gray=$(printf '%s' "$base" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
echo "parsed arch base row: $base_brick stone-brick blocks, $base_gray gray marker"

[ "$body_total" -eq 13 ] || fail "the placed arch has $body_total body blocks above its base row (expected 13 = 15 template blocks - 2 base-row cells)"
[ "$body_brick" -eq 13 ] || fail "$body_brick of $body_total body blocks are stone-brick family (expected all 13: the processor ran)"
[ "$body_gray" -eq 0 ] || fail "$body_gray gray_stained_glass marker(s) survive: the arch processor did not run"
[ "$body_light" -eq 0 ] || fail "$body_light light_gray_stained_glass marker(s) survive"
[ "$base_brick" -eq 2 ] || fail "the arch base row has $base_brick stone-brick blocks (expected 2 processed gray feet)"
[ "$base_gray" -eq 0 ] || fail "$base_gray gray_stained_glass marker(s) survive in the base row"

# Chasm leg: the same feature over a ONE-block platform with air below the feet
# (SwampArchFeature:36-41 refuses when either foot is air 4 down). The old
# minecraft:template route had no terrain checks and would have placed here.
say "chasm differential leg (one-block platform, air 4 below the feet)"
clear_box 6 70 -8 30 94 8
ctl command "fill 14 76 0 18 76 0 minecraft:stone" >/dev/null
reply=$(ctl command "place feature yungsextras:swamp/arches/swamp_arch_0 16 80 0")
echo "place feature reply (chasm): $reply"
chasm_text=$(printf '%s' "$reply" | jq -r '.chat[0] // ""')
echo "place feature chat (chasm): $chasm_text"
ctl wait 2
above=$(ctl blocks 14 77 0 18 81 0)
chasm_above=$(total "$above")
chasm_base=$(ctl blocks 14 76 0 18 76 0)
chasm_base_brick=$(brick "$chasm_base")
echo "parsed chasm leg: $chasm_above blocks above, $chasm_base_brick stone-brick at the platform row"

if [ "$SELFTEST" = 1 ]; then
    # The false claim: the arch still placed over air. It must fail here.
    [ "$chasm_above" -ne 0 ] || fail "SELFTEST: the false claim failed as required (observed $chasm_above blocks above the platform over air; the inverted claim expected a placement)"
    fail "SELFTEST: the false claim held (observed $chasm_above blocks) - the assertion is vacuous"
fi

case "$chasm_text" in
    *'Failed to place feature'*) : ;;
    *) fail "the arch did not refuse over a chasm ('$chasm_text') - the 4-down foot checks are not in force" ;;
esac
[ "$chasm_above" -eq 0 ] || fail "the arch wrote $chasm_above block(s) above a platform with air below its feet (expected 0)"
[ "$chasm_base_brick" -eq 0 ] || fail "the arch wrote $chasm_base_brick stone-brick block(s) at the platform row (expected 0: refused before placing)"

echo "PASS: /place feature placed the arch via the registered FeatureType; $body_total parsed body blocks (0 gray, 0 light-gray), base row $base_brick stone-brick; over air below the feet it refused with 0 blocks"
