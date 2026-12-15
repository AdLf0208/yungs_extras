#!/usr/bin/env bash
# Fail-capable in-game proof for the registered swamp_pillar FeatureType.
#
#   GAME=<launcher build carrying this package> CTL=<same build's ctl> tools/e2e-pillar.sh
#   GAME=$CONTROL_GAME ...                  # unmodified game: the feature id is absent, must FAIL
#   SELFTEST=1 ...                          # the inverted (false) block count must FAIL
#
# /place feature runs the configured feature through the registered
# yungsextras:swamp_pillar FeatureType placer (surface walk + centred
# template + SwampFeatureProcessor rules). This is a /place proof, stated as
# such: natural biome generation of pillars is not forced by this harness.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-pillar.sock}
SELFTEST=${SELFTEST:-0}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -f "$PORT/yungsextras.hmod" ] || { echo "missing package: $PORT/yungsextras.hmod" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-pillar.XXXXXX)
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
foreign() { printf '%s' "$1" | jq '[.counts | to_entries[] | select(.key | test("stone_brick") | not) | .value] | add // 0'; }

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
ctl open YungsExtrasPillar 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "forceload add -32 -32 48 48" >/dev/null || true
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 20

# Origin (16,80,0): the placer walks down air to the shelf top (y=76), tones
# the 4x4 template corner checks 4 below (y=72, inside the shelf), and
# centres swamp_pillar_0 (4x7x4) on the surface: x 14..17, y 76..82, z -2..1.
# The shelf is 5 thick (y 72..76) so the fill-down under the gray base row
# stops immediately on stone.
clear_box 6 70 -8 30 94 8
ctl command "fill 12 72 -2 20 76 2 minecraft:stone" >/dev/null
reply=$(ctl command "place feature yungsextras:swamp/pillars/swamp_pillar_0 16 80 0")
echo "place feature reply: $reply"
reply_text=$(printf '%s' "$reply" | jq -r '.chat[0] // ""')
echo "place feature chat: $reply_text"
case "$reply_text" in
    *'Placed "yungsextras:swamp/pillars/swamp_pillar_0"'*) : ;;
    *) fail "place feature did not run ('$reply_text')" ;;
esac
ctl wait 2

# Above the base row (y 77..82): the template's 29 non-base blocks, all
# stone-brick family after processing (light_gray became stairs).
body=$(ctl blocks 14 77 -2 17 82 1)
echo "pillar body blocks (raw): $body"
body_total=$(total "$body")
body_foreign=$(foreign "$body")
body_gray=$(printf '%s' "$body" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
body_light=$(printf '%s' "$body" | jq -r '.counts["minecraft:light_gray_stained_glass"] // 0')
echo "parsed pillar body: $body_total blocks, $body_gray gray marker, $body_light light-gray marker, $body_foreign foreign"

if [ "$SELFTEST" = 1 ]; then
    # The false claim: the pillar body is NOT 29 blocks. It must fail here.
    [ "$body_total" -ne 29 ] || fail "SELFTEST: the false claim failed as required (observed $body_total pillar body blocks; the inverted claim expected a different count)"
    fail "SELFTEST: the false claim held (observed $body_total blocks) — the assertion is vacuous"
fi

[ "$body_total" -eq 29 ] || fail "the placed pillar has $body_total body blocks above its base row (expected 29 = 41 template blocks - 12 base-row cells)"
[ "$body_gray" -eq 0 ] || fail "$body_gray gray_stained_glass marker(s) survive: the pillar processor did not run"
[ "$body_light" -eq 0 ] || fail "$body_light light_gray_stained_glass marker(s) survive: the stairs processor did not run"
[ "$body_foreign" -eq 0 ] || fail "$body_foreign body block(s) are not stone-brick family: processing invented foreign blocks"

# Base row replaced the shelf top inside the footprint: 12 gray cells became
# stone-brick family at y=76 (the 4 template-empty corners keep shelf stone).
base=$(ctl blocks 14 76 -2 17 76 1)
base_brick=$(printf '%s' "$base" | jq '[.counts | to_entries[] | select(.key | test("stone_brick")) | .value] | add // 0')
base_gray=$(printf '%s' "$base" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
echo "parsed pillar base row: $base_brick stone-brick blocks, $base_gray gray marker"
[ "$base_brick" -eq 12 ] || fail "the pillar base row has $base_brick stone-brick blocks (expected 12 processed gray cells)"
[ "$base_gray" -eq 0 ] || fail "$base_gray gray_stained_glass marker(s) survive in the base row"

echo "PASS: /place feature placed the pillar via the registered FeatureType; $body_total parsed body blocks (0 gray, 0 light-gray, 0 foreign), base row $base_brick stone-brick blocks"
