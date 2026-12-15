#!/usr/bin/env bash
# Fail-capable in-game proof for the registered swamp_church FeatureType.
#
#   GAME=<launcher build carrying this package> CTL=<same build's ctl> tools/e2e-church.sh
#   GAME=$CONTROL_GAME ...                  # unmodified game: the feature id is absent, must FAIL
#   SELFTEST=1 ...                          # the inverted (false) block count must FAIL
#
# Census (gate log): body above the base row == 212 (273 template blocks -
# 61 gray base cells); gray/light-gray markers 0; cobblestone 14; candle
# colours total 7; foreign = outside {stone-brick family, cobblestone,
# 8 candle colours}. /place proof only, stated as such.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-church.sock}
SELFTEST=${SELFTEST:-0}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -f "$PORT/yungsextras.hmod" ] || { echo "missing package: $PORT/yungsextras.hmod" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-church.XXXXXX)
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
foreign() { printf '%s' "$1" | jq '[.counts | to_entries[] | select(.key | test("stone_brick|cobblestone|candle") | not) | .value] | add // 0'; }
candles_total() { printf '%s' "$1" | jq '[.counts | to_entries[] | select(.key | test("candle")) | .value] | add // 0'; }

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
ctl open YungsExtrasChurch 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "forceload add -32 -32 48 48" >/dev/null || true
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 20

# Origin (16,80,0): surface walk to shelf top y=76; centred corner
# (16-13/2, 76, 0-5/2) = (10,76,-2); church checks at (10,72,-2),(10,72,2),
# (22,72,-2),(22,72,2) — all inside the 5-thick shelf (y 72..76).
# Footprint x 10..22, y 76..88, z -2..2.
clear_box 2 70 -10 34 96 10
ctl command "fill 8 72 -4 24 76 4 minecraft:stone" >/dev/null
reply=$(ctl command "place feature yungsextras:swamp/misc/swamp_church 16 80 0")
echo "place feature reply: $reply"
reply_text=$(printf '%s' "$reply" | jq -r '.chat[0] // ""')
echo "place feature chat: $reply_text"
case "$reply_text" in
    *'Placed "yungsextras:swamp/misc/swamp_church"'*) : ;;
    *) fail "place feature did not run ('$reply_text')" ;;
esac
ctl wait 2

body=$(ctl blocks 10 77 -2 22 88 2)
echo "church body blocks (raw): $body"
body_total=$(total "$body")
body_foreign=$(foreign "$body")
body_gray=$(printf '%s' "$body" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
body_light=$(printf '%s' "$body" | jq -r '.counts["minecraft:light_gray_stained_glass"] // 0')
body_cobble=$(printf '%s' "$body" | jq -r '.counts["minecraft:cobblestone"] // 0')
body_candles=$(candles_total "$body")
candle_ids=$(printf '%s' "$body" | jq -r '[.counts | to_entries[] | select(.key | test("candle")) | "\(.key)=\(.value)"] | join(",")')
echo "parsed church body: $body_total blocks, $body_gray gray, $body_light light-gray, cobblestone=$body_cobble, candle_colours=$body_candles ($candle_ids), foreign=$body_foreign"

if [ "$SELFTEST" = 1 ]; then
    [ "$body_total" -ne 212 ] || fail "SELFTEST: the false claim failed as required (observed $body_total church body blocks, cobblestone=$body_cobble, candles=$body_candles [$candle_ids], foreign=$body_foreign; the inverted claim expected a different count)"
    fail "SELFTEST: the false claim held (observed $body_total blocks) — the assertion is vacuous"
fi

[ "$body_total" -eq 212 ] || fail "the placed church has $body_total body blocks above its base row (expected 212 = 273 template blocks - 61 gray base cells)"
[ "$body_gray" -eq 0 ] || fail "$body_gray gray_stained_glass marker(s) survive: the pillar processor did not run"
[ "$body_light" -eq 0 ] || fail "$body_light light_gray_stained_glass marker(s) survive: the stairs processor did not run"
[ "$body_cobble" -eq 14 ] || fail "cobblestone passthrough count is $body_cobble (expected 14 from swamp_church)"
[ "$body_candles" -eq 7 ] || fail "candle-colour blocks total $body_candles (expected 7 from swamp_church, ids: $candle_ids)"
[ "$body_foreign" -eq 0 ] || fail "$body_foreign body block(s) are outside the expected set (stone-brick family, cobblestone, 8 candle colours)"

base=$(ctl blocks 10 76 -2 22 76 2)
base_brick=$(printf '%s' "$base" | jq '[.counts | to_entries[] | select(.key | test("stone_brick")) | .value] | add // 0')
base_gray=$(printf '%s' "$base" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
echo "parsed church base row: $base_brick stone-brick blocks, $base_gray gray marker"
[ "$base_brick" -eq 61 ] || fail "the church base row has $base_brick stone-brick blocks (expected 61 processed gray cells)"
[ "$base_gray" -eq 0 ] || fail "$base_gray gray_stained_glass marker(s) survive in the base row"

echo "PASS: /place feature placed the church via the registered FeatureType; $body_total parsed body blocks (0 gray, 0 light-gray, 0 foreign), cobblestone=$body_cobble, candle_colours=$body_candles [$candle_ids], base row $base_brick stone-brick blocks"
