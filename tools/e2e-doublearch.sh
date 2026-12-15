#!/usr/bin/env bash
# Fail-capable in-game proof for the registered swamp_double_arch FeatureType.
#
#   GAME=<launcher build carrying this package> CTL=<same build's ctl> tools/e2e-doublearch.sh
#   GAME=$CONTROL_GAME ...                  # unmodified game: the feature id is absent, must FAIL
#   SELFTEST=1 ...                          # the inverted (false) block count must FAIL
#
# Census (gate log): body above the base row == 22 (25 template blocks - 3
# gray feet); gray/light-gray markers 0 over the footprint; foreign = any
# block outside the stone-brick family. /place proof only, stated as such.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-doublearch.sock}
SELFTEST=${SELFTEST:-0}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -f "$PORT/yungsextras.hmod" ] || { echo "missing package: $PORT/yungsextras.hmod" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-doublearch.XXXXXX)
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
ctl open YungsExtrasDoubleArch 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "forceload add -32 -32 48 48" >/dev/null || true
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 20

# Origin (16,80,0): surface walk to shelf top y=76; centred corner
# (16-9/2, 76, 0) = (12,76,0); double-arch checks at (12,72,0) and (20,72,0)
# — both inside the 5-thick shelf (y 72..76). Footprint x 12..20, z 0.
clear_box 6 70 -8 30 94 8
ctl command "fill 10 72 -2 22 76 2 minecraft:stone" >/dev/null
reply=$(ctl command "place feature yungsextras:swamp/double_arches/swamp_double_arch_0 16 80 0")
echo "place feature reply: $reply"
reply_text=$(printf '%s' "$reply" | jq -r '.chat[0] // ""')
echo "place feature chat: $reply_text"
case "$reply_text" in
    *'Placed "yungsextras:swamp/double_arches/swamp_double_arch_0"'*) : ;;
    *) fail "place feature did not run ('$reply_text')" ;;
esac
ctl wait 2

body=$(ctl blocks 12 77 0 20 81 0)
echo "double arch body blocks (raw): $body"
body_total=$(total "$body")
body_foreign=$(foreign "$body")
body_gray=$(printf '%s' "$body" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
body_light=$(printf '%s' "$body" | jq -r '.counts["minecraft:light_gray_stained_glass"] // 0')
echo "parsed double arch body: $body_total blocks, $body_gray gray marker, $body_light light-gray marker, $body_foreign foreign"

if [ "$SELFTEST" = 1 ]; then
    [ "$body_total" -ne 22 ] || fail "SELFTEST: the false claim failed as required (observed $body_total double-arch body blocks, gray=$body_gray, foreign=$body_foreign; the inverted claim expected a different count)"
    fail "SELFTEST: the false claim held (observed $body_total blocks) — the assertion is vacuous"
fi

[ "$body_total" -eq 22 ] || fail "the placed double arch has $body_total body blocks above its base row (expected 22 = 25 template blocks - 3 gray feet)"
[ "$body_gray" -eq 0 ] || fail "$body_gray gray_stained_glass marker(s) survive: the pillar processor did not run"
[ "$body_light" -eq 0 ] || fail "$body_light light_gray_stained_glass marker(s) survive: the stairs processor did not run"
[ "$body_foreign" -eq 0 ] || fail "$body_foreign body block(s) are not stone-brick family: processing invented foreign blocks"

base=$(ctl blocks 12 76 0 20 76 0)
base_brick=$(printf '%s' "$base" | jq '[.counts | to_entries[] | select(.key | test("stone_brick")) | .value] | add // 0')
base_gray=$(printf '%s' "$base" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
echo "parsed double arch base row: $base_brick stone-brick blocks, $base_gray gray marker"
[ "$base_brick" -eq 3 ] || fail "the double arch base row has $base_brick stone-brick blocks (expected 3 processed gray feet)"
[ "$base_gray" -eq 0 ] || fail "$base_gray gray_stained_glass marker(s) survive in the base row"

echo "PASS: /place feature placed the double arch via the registered FeatureType; $body_total parsed body blocks (0 gray, 0 light-gray, 0 foreign), base row $base_brick stone-brick feet"
