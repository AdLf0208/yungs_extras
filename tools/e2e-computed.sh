#!/usr/bin/env bash
# Fail-capable in-game proof for the three registered Computed desert
# FeatureTypes (desert_ruins_0, desert_giant_torch, desert_chillzone).
#
#   GAME=<launcher build carrying this package> CTL=<same build's ctl> tools/e2e-computed.sh
#   GAME=$CONTROL_GAME ...                  # unmodified game: the feature ids are absent, must FAIL
#   SELFTEST=1 ...                          # the inverted ruins body-count claim must FAIL
#
# Census (gate log): fixed template ids (no rng draw upstream), sandy surface
# test + surface-level solid checks per family; ruins centred AT the surface,
# torch/chillzone on the cell above. Chest loot-table BEs are NOT asserted:
# FeatureContext::block_entity is unbacked at this pin (recorded deviation).
# /place proof only, stated as such.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-computed.sock}
SELFTEST=${SELFTEST:-0}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -f "$PORT/yungsextras.hmod" ] || { echo "missing package: $PORT/yungsextras.hmod" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-computed.XXXXXX)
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
foreign() { printf '%s' "$1" | jq --arg re "$2" '[.counts | to_entries[] | select(.key | test($re) | not) | .value] | add // 0'; }
count_of() { ctl blocks "$1" "$2" "$3" "$4" "$5" "$6" | jq -r --arg b "$7" '.counts[$b] // 0'; }

place_feature() { # id x y z label
    local reply reply_text
    reply=$(ctl command "place feature $1 $2 $3 $4")
    echo "place feature reply ($5): $reply"
    reply_text=$(printf '%s' "$reply" | jq -r '.chat[0] // ""')
    echo "place feature chat ($5): $reply_text"
    case "$reply_text" in
        *"Placed \"$1\" at $2, $3, $4"*) : ;;
        *)
            echo "rig readback on failure: surface column + check cells"
            ctl blocks "$2" 72 "$4" "$2" 82 "$4" | jq -c '.counts'
            ctl blocks "$2" 76 "$4" "$2" 76 "$4" | jq -c '.counts'
            fail "place feature $1 did not run ('$reply_text')"
            ;;
    esac
}

finish() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    say "game log diagnostic tail"
    find "$SCRATCH" -name "*.log" -type f 2>/dev/null | head -5 | while read -r f; do
        echo "== log $f"
        grep -iE "cannot be placed|feature|desert" "$f" 2>/dev/null | head -30 || true
        echo "-- tail $f"
        tail -n 40 "$f" 2>/dev/null || true
    done
    rm -rf "$SCRATCH" || true
    echo "E2E EXIT:$status"
}
trap finish EXIT

say "launch (headless, creative, pin-matched 26.3 resources)"
HORIZON_HOME=$SCRATCH/game "$CTL" --socket "$SOCK" launch \
    --game "$GAME" --headless --resources "$RES" --no-pause
ctl open YungsExtrasComputed 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "forceload add -32 -32 96 48" >/dev/null || true
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 20

# Shelf: sandstone y56..75 + sand surface layer y76 under all three origins.
# Sandstone below so the shelf itself cannot collapse under gravity. The
# clear is split: one fill over the whole rig exceeds the 32768-block limit
# and silently leaves natural terrain in place (diagnosed hosted
# 49595294651: "Too many blocks in the specified area").
clear_box 14 54 0 40 94 16
clear_box 41 54 0 66 94 16
ctl command "fill 21 56 5 59 75 11 minecraft:sandstone" >/dev/null
ctl command "fill 21 76 5 59 76 11 minecraft:sand" >/dev/null
say "rig readback (surface column at first origin)"
ctl blocks 24 72 8 24 82 8 | jq -c '.counts'
ctl blocks 22 76 6 25 76 9 | jq -c '.counts'

# --- ruins_0: centred AT the surface (corner (22,76,6), footprint y76..80) ---
place_feature yungsextras:desert/misc/desert_ruins_0 24 80 8 ruins
ctl wait 2
ruins_body=$(ctl blocks 22 77 6 25 80 9)
echo "ruins body blocks (raw): $ruins_body"
ruins_body_total=$(total "$ruins_body")
ruins_foreign=$(foreign "$ruins_body" "cut_sandstone|smooth_sandstone|smooth_sandstone_stairs|chest")
ruins_gray=$(printf '%s' "$ruins_body" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
ruins_light=$(printf '%s' "$ruins_body" | jq -r '.counts["minecraft:light_gray_stained_glass"] // 0')
ruins_chests_base=$(count_of 22 76 6 25 76 9 minecraft:chest)
echo "parsed ruins body: $ruins_body_total blocks, gray_glass=$ruins_gray, light_gray_glass=$ruins_light, foreign=$ruins_foreign, base chests=$ruins_chests_base"

if [ "$SELFTEST" = 1 ]; then
    [ "$ruins_body_total" -eq 12 ] && fail "SELFTEST: the false claim held (observed ruins body=$ruins_body_total) — the assertion is vacuous"
    fail "SELFTEST: the false claim failed as required (observed ruins body=$ruins_body_total; the inverted claim expected body != 12)"
fi

[ "$ruins_body_total" -eq 12 ] || fail "ruins body above base row has $ruins_body_total blocks (expected exactly 12 = 14 template - 2 base)"
[ "$ruins_chests_base" -eq 2 ] || fail "ruins base row at y76 has $ruins_chests_base chests (expected exactly 2 template base blocks at surface level)"
[ "$ruins_gray" -eq 0 ] || fail "$ruins_gray gray_stained_glass marker(s) survive in ruins body"
[ "$ruins_light" -eq 0 ] || fail "$ruins_light light_gray_stained_glass marker(s) survive in ruins body"
[ "$ruins_foreign" -eq 0 ] || fail "$ruins_foreign ruins body block(s) are outside the ruins palette"

# --- giant_torch: centred above the surface (corner (38,77,6), y77..83) ---
place_feature yungsextras:desert/misc/desert_giant_torch 40 80 8 torch
ctl wait 2
torch_body=$(ctl blocks 38 78 6 41 83 9)
echo "torch body blocks (raw): $torch_body"
torch_base=$(ctl blocks 38 77 6 41 77 9)
echo "torch base row (raw): $torch_base"
torch_body_total=$(total "$torch_body")
torch_base_total=$(total "$torch_base")
torch_foreign=$(foreign "$torch_body" "cut_sandstone|sandstone_wall|birch_trapdoor|campfire")
torch_gray=$(printf '%s' "$torch_body" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
torch_light=$(printf '%s' "$torch_body" | jq -r '.counts["minecraft:light_gray_stained_glass"] // 0')
echo "parsed torch body: $torch_body_total blocks, base=$torch_base_total, gray_glass=$torch_gray, light_gray_glass=$torch_light, foreign=$torch_foreign"

[ "$torch_body_total" -eq 32 ] || fail "torch body above base row has $torch_body_total blocks (expected exactly 32 = 36 template - 4 base)"
[ "$torch_base_total" -eq 4 ] || fail "torch base row at y77 has $torch_base_total blocks (expected exactly 4): the above-surface origin did not land"
[ "$torch_gray" -eq 0 ] || fail "$torch_gray gray_stained_glass marker(s) survive in torch body"
[ "$torch_light" -eq 0 ] || fail "$torch_light light_gray_stained_glass marker(s) survive in torch body"
[ "$torch_foreign" -eq 0 ] || fail "$torch_foreign torch body block(s) are outside the torch palette"

# --- chillzone: centred above the surface (corner (55,77,6), y77..80) ---
place_feature yungsextras:desert/misc/desert_chillzone 56 80 8 chillzone
ctl wait 2
chill_body=$(ctl blocks 55 78 6 57 80 9)
echo "chillzone body blocks (raw): $chill_body"
chill_base=$(ctl blocks 55 77 6 57 77 9)
echo "chillzone base row (raw): $chill_base"
chill_body_total=$(total "$chill_body")
chill_base_total=$(total "$chill_base")
chill_foreign=$(foreign "$chill_body" "birch_fence|birch_stairs|birch_slab|oak_trapdoor|red_carpet|white_carpet|jungle_trapdoor|chest")
chill_gray=$(printf '%s' "$chill_body" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
chill_light=$(printf '%s' "$chill_body" | jq -r '.counts["minecraft:light_gray_stained_glass"] // 0')
chill_chest=$(count_of 55 77 6 57 77 9 minecraft:chest)
echo "parsed chillzone body: $chill_body_total blocks, base=$chill_base_total, gray_glass=$chill_gray, light_gray_glass=$chill_light, foreign=$chill_foreign, chest=$chill_chest"

[ "$chill_body_total" -eq 15 ] || fail "chillzone body above base row has $chill_body_total blocks (expected exactly 15 = 19 template - 4 base)"
[ "$chill_base_total" -eq 4 ] || fail "chillzone base row at y77 has $chill_base_total blocks (expected exactly 4)"
[ "$chill_chest" -eq 1 ] || fail "chillzone base row has $chill_chest chests (expected exactly 1)"
[ "$chill_gray" -eq 0 ] || fail "$chill_gray gray_stained_glass marker(s) survive in chillzone body"
[ "$chill_light" -eq 0 ] || fail "$chill_light light_gray_stained_glass marker(s) survive in chillzone body"
[ "$chill_foreign" -eq 0 ] || fail "$chill_foreign chillzone body block(s) are outside the chillzone palette"

echo "PASS: computed desert placed (ruins body=$ruins_body_total chests=$ruins_chests_base, torch body=$torch_body_total base=$torch_base_total, chillzone body=$chill_body_total base=$chill_base_total chest=$chill_chest; markers 0, foreign 0)"
