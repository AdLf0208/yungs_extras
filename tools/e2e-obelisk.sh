#!/usr/bin/env bash
# Fail-capable in-game proof for the registered desert_obelisk FeatureType.
#
#   GAME=<launcher build carrying this package> CTL=<same build's ctl> tools/e2e-obelisk.sh
#   GAME=$CONTROL_GAME ...                  # unmodified game: the feature id is absent, must FAIL
#   SELFTEST=1 ...                          # the inverted body-count claim must FAIL
#
# Census (gate log): obelisk template [4,11,4] centred on the cell above a
# sand surface (corner = surface + (-2,+1,-2)); 16 base-row blocks at the
# base row and 40 above it; palette is smooth/cut sandstone only, no
# processor markers exist in this family. /place proof only, stated as such.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-obelisk.sock}
SELFTEST=${SELFTEST:-0}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -f "$PORT/yungsextras.hmod" ] || { echo "missing package: $PORT/yungsextras.hmod" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-obelisk.XXXXXX)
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
foreign() { printf '%s' "$1" | jq '[.counts | to_entries[] | select(.key | test("smooth_sandstone|cut_sandstone") | not) | .value] | add // 0'; }
count_of() { ctl blocks "$1" "$2" "$3" "$4" "$5" "$6" | jq -r --arg b "$7" '.counts[$b] // 0'; }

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
ctl open YungsExtrasObelisk 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "forceload add -32 -32 48 48" >/dev/null || true
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 20

# Shelf: sandstone y56..75 + sand surface layer y76 (the surface block must
# be #minecraft:sand; the solid checks read surface-row cells). Sandstone
# below so the shelf itself cannot collapse under gravity.
clear_box 14 54 0 34 94 16
ctl command "fill 21 56 5 27 75 11 minecraft:sandstone" >/dev/null
ctl command "fill 21 76 5 27 76 11 minecraft:sand" >/dev/null
reply=$(ctl command "place feature yungsextras:desert/obelisks/desert_obelisk 24 80 8")
echo "place feature reply: $reply"
reply_text=$(printf '%s' "$reply" | jq -r '.chat[0] // ""')
echo "place feature chat: $reply_text"
case "$reply_text" in
    *'Placed "yungsextras:desert/obelisks/desert_obelisk"'*) : ;;
    *) fail "place feature did not run ('$reply_text')" ;;
esac
ctl wait 2

# Corner (22,77,6): footprint x22..25 z6..9, base row y77, body y78..87.
body=$(ctl blocks 22 78 6 25 87 9)
echo "obelisk body blocks (raw): $body"
body_total=$(total "$body")
body_foreign=$(foreign "$body")
body_gray=$(printf '%s' "$body" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
body_light=$(printf '%s' "$body" | jq -r '.counts["minecraft:light_gray_stained_glass"] // 0')
echo "parsed obelisk body: $body_total blocks, gray_glass=$body_gray, light_gray_glass=$body_light, foreign=$body_foreign"

base_row=$(ctl blocks 22 77 6 25 77 9)
echo "obelisk base row (raw): $base_row"
base_total=$(total "$base_row")
base_foreign=$(foreign "$base_row")
echo "parsed obelisk base row (y77): $base_total blocks, foreign=$base_foreign"

if [ "$SELFTEST" = 1 ]; then
    [ "$body_total" -eq 40 ] && fail "SELFTEST: the false claim held (observed body=$body_total) — the assertion is vacuous"
    fail "SELFTEST: the false claim failed as required (observed body=$body_total, base=$base_total; the inverted claim expected body != 40)"
fi

[ "$body_total" -eq 40 ] || fail "body above base row has $body_total blocks (expected exactly 40 = 56 template - 16 base): the obelisk placer did not run to the full template height"
[ "$base_total" -eq 16 ] || fail "base row at y77 has $base_total blocks (expected exactly 16): the above-surface origin did not land at surface+1"
[ "$body_gray" -eq 0 ] || fail "$body_gray gray_stained_glass marker(s) survive in the body"
[ "$body_light" -eq 0 ] || fail "$body_light light_gray_stained_glass marker(s) survive in the body"
[ "$body_foreign" -eq 0 ] || fail "$body_foreign body block(s) are outside the obelisk palette"
[ "$base_foreign" -eq 0 ] || fail "$base_foreign base-row block(s) are outside the obelisk palette"

echo "PASS: desert_obelisk placed (body=$body_total, base=$base_total, gray=$body_gray, light_gray=$body_light, foreign=$body_foreign)"
