#!/usr/bin/env bash
# Fail-capable in-game proof for the registered desert_well FeatureType.
#
#   GAME=<launcher build carrying this package> CTL=<same build's ctl> tools/e2e-wells.sh
#   GAME=$CONTROL_GAME ...                  # unmodified game: the feature id is absent, must FAIL
#   SELFTEST=1 ...                          # the inverted suspicious-count claim must FAIL
#
# Census (gate log): well_sm (radius 1) centred 6 below a sand surface;
# brown glass markers become sand or suspicious sand (2..4 of them), no
# yellow glass in this template. Loot BE assignment is NOT asserted: the
# pin's FeatureContext::block_entity is unbacked (recorded deviation).
# /place proof only, stated as such.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-wells.sock}
SELFTEST=${SELFTEST:-0}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -f "$PORT/yungsextras.hmod" ] || { echo "missing package: $PORT/yungsextras.hmod" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-wells.XXXXXX)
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
foreign() { printf '%s' "$1" | jq '[.counts | to_entries[] | select(.key | test("sandstone|sand|suspicious_sand|water|birch_fence|birch_slab") | not) | .value] | add // 0'; }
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
ctl open YungsExtrasWells 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "forceload add -32 -32 48 48" >/dev/null || true
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 20

# Shelf: sandstone y56..75 + sand surface layer y76 (the surface block must
# be #minecraft:sand; deep checks only need non-empty). Sandstone below so
# the shelf itself cannot collapse: a full sand shelf falls before the
# feature runs (hosted runs 49559874706..49570440842 all showed the centre
# column conversions missing from an otherwise exact footprint).
clear_box 14 54 0 34 94 16
ctl command "fill 21 56 5 27 75 11 minecraft:sandstone" >/dev/null
ctl command "fill 21 76 5 27 76 11 minecraft:sand" >/dev/null
reply=$(ctl command "place feature yungsextras:desert/wells/desert_well_sm 24 80 8")
echo "place feature reply: $reply"
reply_text=$(printf '%s' "$reply" | jq -r '.chat[0] // ""')
echo "place feature chat: $reply_text"
case "$reply_text" in
    *'Placed "yungsextras:desert/wells/desert_well_sm"'*) : ;;
    *) fail "place feature did not run ('$reply_text')" ;;
esac
ctl wait 2

# Box extends to the shelf bottom (y56) so fallen conversions still count.
body=$(ctl blocks 23 70 7 25 79 9)
echo "well footprint blocks (raw): $body"
# Suspicious count is read over a deep box (y40..79): the /place feature
# world clears below the template base in the footprint columns, so the
# centre-column converted sand/suspicious cells fall down the shaft and
# land on the terrain below the shelf (observed hosted runs
# 49559874706/49562477695/49566432238/49568569746: centre conversions
# absent at y70-71, everything else exact). In generation the deep
# checks guarantee solid terrain below, so nothing falls there.
deep_sus=$(count_of 23 40 7 25 79 9 minecraft:suspicious_sand)
echo "parsed deep-box suspicious_sand (y40..79): $deep_sus"
body_total=$(total "$body")
body_foreign=$(foreign "$body")
body_brown=$(printf '%s' "$body" | jq -r '.counts["minecraft:brown_stained_glass"] // 0')
body_yellow=$(printf '%s' "$body" | jq -r '.counts["minecraft:yellow_stained_glass"] // 0')
body_sus=$(printf '%s' "$body" | jq -r '.counts["minecraft:suspicious_sand"] // 0')
body_sand=$(printf '%s' "$body" | jq -r '.counts["minecraft:sand"] // 0')
echo "parsed well footprint: $body_total blocks, brown_glass=$body_brown, yellow_glass=$body_yellow, suspicious_sand(in-box)=$body_sus, sand=$body_sand, foreign=$body_foreign"

# 6-below origin by parsed rows: template base row (rel y0, its 4 sandstone
# cells are gravity-free markers) sits at y70 = surface 76 - 6.
base_sandstone=$(count_of 23 70 7 25 70 9 minecraft:sandstone)
top_slab=$(count_of 24 79 8 24 79 8 minecraft:birch_slab)
echo "parsed origin rows: base row (y70) sandstone=$base_sandstone; top centre (24,79,8) birch_slab=$top_slab"

if [ "$SELFTEST" = 1 ]; then
    [ "$deep_sus" -lt 2 ] && fail "SELFTEST: the false claim held (observed deep-box suspicious_sand=$deep_sus) — the assertion is vacuous"
    fail "SELFTEST: the false claim failed as required (observed deep-box suspicious_sand=$deep_sus, sand=$body_sand, brown_glass=$body_brown; the inverted claim expected <2)"
fi

[ "$body_brown" -eq 0 ] || fail "$body_brown brown_stained_glass marker(s) survive: the well processor did not run"
[ "$body_yellow" -eq 0 ] || fail "$body_yellow yellow_stained_glass marker(s) survive (well_sm template carries none; any yellow glass is foreign)"
[ "$deep_sus" -ge 2 ] || fail "only $deep_sus suspicious sand blocks in the deep box (upstream guarantees at least 2 via the ensure pass; in-box=$body_sus)"
[ "$deep_sus" -le 4 ] || fail "$deep_sus suspicious sand blocks in the deep box exceed the upstream cap of 4 (nextInt(3)+2)"
[ "$body_foreign" -eq 0 ] || fail "$body_foreign footprint block(s) are outside the well palette + shelf sand set"
[ "$base_sandstone" -ge 4 ] || fail "base row at y70 has $base_sandstone sandstone blocks (expected at least 4 template rel-y0 sandstones): the 6-below origin did not land at surface-6"
[ "$top_slab" -eq 1 ] || fail "top cell (24,79,8) is not the template birch slab (count $top_slab): template height/origin wrong"

echo "PASS: /place feature placed the desert well via the registered FeatureType; $body_total parsed footprint blocks (0 brown glass, 0 yellow glass, 0 foreign), suspicious_sand=$deep_sus (deep box; in-box=$body_sus), sand=$body_sand, 6-below origin rows verified (base y70, top y79)"
