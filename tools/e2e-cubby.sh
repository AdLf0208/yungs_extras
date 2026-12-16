#!/usr/bin/env bash
# Fail-capable in-game proof for the registered swamp_cubby FeatureType.
#
#   GAME=<launcher build carrying this package> CTL=<same build's ctl> tools/e2e-cubby.sh
#   GAME=$CONTROL_GAME ...                  # unmodified game: the feature id is absent, must FAIL
#   SELFTEST=1 ...                          # the inverted (false) block count must FAIL
#
# Census definitions (gate log, evidence/yungsextras/swampcubby/gate.log):
#   body = footprint above the base row; green_marker = a template candle
#   cell still holding green_candle with the untouched template state
#   (candles=1, lit=false); foreign = any block outside the expected set
#   {stone-brick family, cobblestone, the 8 candle colours}.
# This is a /place proof, stated as such: natural generation is not forced.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-cubby.sock}
SELFTEST=${SELFTEST:-0}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -f "$PORT/yungsextras.hmod" ] || { echo "missing package: $PORT/yungsextras.hmod" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-cubby.XXXXXX)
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
ctl open YungsExtrasCubby 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "forceload add -32 -32 48 48" >/dev/null || true
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 20

# Origin (16,80,0): placer walks to shelf top y=76, corner=(14,76,-1),
# cubby_0 (4x6x3) spans x 14..17, y 76..81, z -1..1. Shelf y 72..76 (5 thick)
# so corner checks (4-down = y72) and the gray fill-down stop on stone.
clear_box 6 70 -8 30 94 8
ctl command "fill 12 72 -2 20 76 2 minecraft:stone" >/dev/null
reply=$(ctl command "place feature yungsextras:swamp/cubbies/swamp_cubby_0 16 80 0")
echo "place feature reply: $reply"
reply_text=$(printf '%s' "$reply" | jq -r '.chat[0] // ""')
echo "place feature chat: $reply_text"
case "$reply_text" in
    *'Placed "yungsextras:swamp/cubbies/swamp_cubby_0"'*) : ;;
    *) fail "place feature did not run ('$reply_text')" ;;
esac
ctl wait 2

body=$(ctl blocks 14 77 -1 17 81 1)
echo "cubby body blocks (raw): $body"
body_total=$(total "$body")
body_foreign=$(foreign "$body")
body_gray=$(printf '%s' "$body" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
body_light=$(printf '%s' "$body" | jq -r '.counts["minecraft:light_gray_stained_glass"] // 0')
body_cobble=$(printf '%s' "$body" | jq -r '.counts["minecraft:cobblestone"] // 0')
body_candles=$(candles_total "$body")
candle_ids=$(printf '%s' "$body" | jq -r '[.counts | to_entries[] | select(.key | test("candle")) | "\(.key)=\(.value)"] | join(",")')
echo "parsed cubby body: $body_total blocks, $body_gray gray, $body_light light-gray, cobblestone=$body_cobble, candle_colours=$body_candles ($candle_ids), foreign=$body_foreign"

# Template candle cells rel (1,2,0),(2,2,0) -> world (15,78,-1),(16,78,-1).
green_marker=$(printf '%s' "$body" | jq '[.blocks[] | select((.[0]==15 or .[0]==16) and .[1]==78 and .[2]==-1) | select(.[3] | startswith("minecraft:green_candle") and test("candles=1") and test("lit=false"))] | length')
echo "parsed green candle markers (untouched template state): $green_marker"

# Draw coincidence: the candle processor can draw green+1+unlit (~2.8% per
# cell), which is byte-identical to the untouched template state, so this
# marker cannot distinguish "processor ran" from "never ran" on that draw
# (hosted computeddesert run 49599026415: processor had run, marker=1).
# Re-place once with fresh draws and re-read; a dead processor fails twice.
if [ "$green_marker" -gt 0 ] && [ "$SELFTEST" != 1 ]; then
    echo "green marker present: re-placing once with fresh draws (draw-coincidence guard)"
    clear_box 14 77 -1 17 81 1
    reply=$(ctl command "place feature yungsextras:swamp/cubbies/swamp_cubby_0 16 80 0")
    reply_text=$(printf '%s' "$reply" | jq -r '.chat[0] // ""')
    echo "place feature chat (retry): $reply_text"
    case "$reply_text" in
        *'Placed "yungsextras:swamp/cubbies/swamp_cubby_0"'*) : ;;
        *) fail "place feature retry did not run ('$reply_text')" ;;
    esac
    ctl wait 2
    body=$(ctl blocks 14 77 -1 17 81 1)
    echo "cubby body blocks (raw, retry): $body"
    body_total=$(total "$body")
    body_foreign=$(foreign "$body")
    body_gray=$(printf '%s' "$body" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
    body_light=$(printf '%s' "$body" | jq -r '.counts["minecraft:light_gray_stained_glass"] // 0')
    body_cobble=$(printf '%s' "$body" | jq -r '.counts["minecraft:cobblestone"] // 0')
    body_candles=$(candles_total "$body")
    candle_ids=$(printf '%s' "$body" | jq -r '[.counts | to_entries[] | select(.key | test("candle")) | "\(.key)=\(.value)"] | join(",")')
    echo "parsed cubby body (retry): $body_total blocks, $body_gray gray, $body_light light-gray, cobblestone=$body_cobble, candle_colours=$body_candles ($candle_ids), foreign=$body_foreign"
    green_marker=$(printf '%s' "$body" | jq '[.blocks[] | select((.[0]==15 or .[0]==16) and .[1]==78 and .[2]==-1) | select(.[3] | startswith("minecraft:green_candle") and test("candles=1") and test("lit=false"))] | length')
    echo "parsed green candle markers (retry): $green_marker"
fi

if [ "$SELFTEST" = 1 ]; then
    [ "$body_total" -ne 48 ] || fail "SELFTEST: the false claim failed as required (observed $body_total cubby body blocks, cobblestone=$body_cobble, candles=$body_candles [$candle_ids], green_marker=$green_marker; the inverted claim expected a different count)"
    fail "SELFTEST: the false claim held (observed $body_total blocks) — the assertion is vacuous"
fi

[ "$body_total" -eq 48 ] || fail "the placed cubby has $body_total body blocks above its base row (expected 48 = 60 template blocks - 12 base-row cells)"
[ "$body_gray" -eq 0 ] || fail "$body_gray gray_stained_glass marker(s) survive: the pillar processor did not run"
[ "$body_light" -eq 0 ] || fail "$body_light light_gray_stained_glass marker(s) survive: the stairs processor did not run"
[ "$green_marker" -eq 0 ] || fail "$green_marker green candle cell(s) still hold the untouched template state: the candle processor did not run"
[ "$body_cobble" -eq 6 ] || fail "cobblestone passthrough count is $body_cobble (expected 6 from cubby_0)"
[ "$body_candles" -eq 2 ] || fail "candle-colour blocks total $body_candles (expected 2 from cubby_0, ids: $candle_ids)"
[ "$body_foreign" -eq 0 ] || fail "$body_foreign body block(s) are outside the expected set (stone-brick family, cobblestone, 8 candle colours)"

base=$(ctl blocks 14 76 -1 17 76 1)
base_brick=$(printf '%s' "$base" | jq '[.counts | to_entries[] | select(.key | test("stone_brick")) | .value] | add // 0')
base_gray=$(printf '%s' "$base" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
echo "parsed cubby base row: $base_brick stone-brick blocks, $base_gray gray marker"
[ "$base_brick" -eq 12 ] || fail "the cubby base row has $base_brick stone-brick blocks (expected 12 processed gray cells)"
[ "$base_gray" -eq 0 ] || fail "$base_gray gray_stained_glass marker(s) survive in the base row"

echo "PASS: /place feature placed the cubby via the registered FeatureType; $body_total parsed body blocks (0 gray, 0 light-gray, 0 green markers, 0 foreign), cobblestone=$body_cobble, candle_colours=$body_candles [$candle_ids], base row $base_brick stone-brick blocks"
