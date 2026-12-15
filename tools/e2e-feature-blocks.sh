#!/usr/bin/env bash
# Gap 1 — fail-capable in-game assertion: read back the *blocks* a placed
# arch feature wrote, not merely the command's `ok:true`.
#
#   GAME=<launcher build carrying this package> CTL=<same build's ctl> tools/e2e-feature-blocks.sh
#   GAME=$CONTROL_GAME ...                  # unmodified game: the feature id is absent, must FAIL
#   COUNTERFACTUAL=1 ...                    # a vanilla template must leave no stone-brick leg
#   SELFTEST=1 ...                          # the inverted (false) claim must FAIL
#
# Package bytes are NOT changed by this leg: it is a harness-only addition for
# the evidence-only slice. The gate probe (tools/probe-feature-gate.sh) proved
# first that `/place feature` and `ctl blocks` are live on this game.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
CONTROL_GAME=${CONTROL_GAME:-}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-feature.sock}
COUNTERFACTUAL=${COUNTERFACTUAL:-0}
SELFTEST=${SELFTEST:-0}
if [ "$SELFTEST" = 1 ]; then COUNTERFACTUAL=1; fi

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -f "$PORT/yungsextras.hmod" ] || { echo "missing package: $PORT/yungsextras.hmod" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-feature.XXXXXX)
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
shelf() { ctl command "fill 12 76 -2 20 76 2 minecraft:stone" >/dev/null; }
total() { printf '%s' "$1" | jq '[.counts[]] | add // 0'; }
not_family() { printf '%s' "$1" | jq '[.counts | to_entries[] | select(.key | test("stone_brick") | not) | .value] | add // 0'; }
family() { printf '%s' "$1" | jq '[.counts | to_entries[] | select(.key | test("stone_brick")) | .value] | add // 0'; }

finish() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    rm -rf "$SCRATCH" || true
    echo "E2E EXIT:$status"
}
trap finish EXIT

launch() {
    HORIZON_HOME=$SCRATCH/game "$CTL" --socket "$SOCK" launch \
        --game "$1" --headless --resources "$RES" --no-pause
}

say "launch (headless, creative, pin-matched 26.3 resources)"
launch "$GAME"
ctl open YungsExtrasFeatureBlocks 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "forceload add -32 -32 48 48" >/dev/null || true
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 20

# A stone shelf at y=76, four air blocks above it; the feature is centred on
# (16,80,0), so its 5x6x1 body occupies x 14..18, y 80..85, z 0 and its two
# processed legs fill y 77..79.
clear_box 6 74 -8 30 94 8
shelf
reply=$(ctl command "place feature yungsextras:swamp/arches/swamp_arch_0 16 80 0")
echo "place feature reply: $reply"
# `ctl` replies JSON: the chat text contains *escaped* quotes, so match the
# parsed string, not the raw line (the first version of this leg failed green
# for exactly that reason — recorded in notes.md).
reply_text=$(printf '%s' "$reply" | jq -r '.chat[0] // ""')
echo "place feature chat: $reply_text"
case "$reply_text" in
    *'Placed "yungsextras:swamp/arches/swamp_arch_0"'*) : ;;
    *) fail "place feature did not run ('$reply_text')" ;;
esac
# `/place feature` writes on the next server tick; same-tick reads are empty.
ctl wait 2

body=$(ctl blocks 14 80 0 18 85 0)
echo "arch body blocks (raw): $body"
leg=$(ctl blocks 14 77 0 18 79 0)
echo "arch leg blocks (raw): $leg"

body_total=$(total "$body")
body_other=$(not_family "$body")
body_marker=$(printf '%s' "$body" | jq -r '.counts["minecraft:gray_stained_glass"] // 0')
[ "$body_total" -ge 8 ] || fail "the placed arch has only $body_total body blocks (expected the 8..15-block template)"
[ "$body_marker" -eq 0 ] || fail "$body_marker gray_stained_glass marker(s) survive in the body: the pillar processor did not run"
[ "$body_other" -eq 0 ] || fail "$body_other body block(s) are not stone-brick family: the pick processors did not run"
top=$(printf '%s' "$body" | jq -r '.blocks[] | select(.[0]==16 and .[1]==85 and .[2]==0) | .[3]')
case "$top" in
    *stone_brick*) : ;;
    *) fail "the arch's top-centre block at 16,85,0 is '$top', not a processed stone brick" ;;
esac

leg_total=$(total "$leg")
leg_other=$(not_family "$leg")
[ "$leg_total" -ge 3 ] || fail "the processor filled only $leg_total leg blocks (expected >=3 down to the shelf)"
[ "$leg_other" -eq 0 ] || fail "$leg_other leg block(s) are not stone-brick family: the fill-down did not run"
echo "parsed arch body: $body_total blocks, $body_other non-brick, $body_marker marker, top='$top'"
echo "parsed arch leg:  $leg_total blocks, $leg_other non-brick"

if [ "$COUNTERFACTUAL" = 1 ]; then
    say "counterfactual: a vanilla template at the arch's origin leaves no stone-brick leg"
    clear_box 6 74 -8 30 94 8
    shelf
    ctl command "place template minecraft:fossil/skull_1 14 80 0" >/dev/null
    ctl wait 2
    vanilla_leg=$(ctl blocks 14 77 0 18 79 0)
    echo "vanilla template leg blocks (raw): $vanilla_leg"
    vanilla_brick=$(family "$vanilla_leg")
    if [ "$SELFTEST" = 1 ]; then
        [ "$vanilla_brick" -gt 0 ] || fail "SELFTEST: the false claim failed as required (a vanilla template left $vanilla_brick stone-brick blocks in the leg)"
        fail "SELFTEST: the false claim held — the assertion is vacuous"
    fi
    [ "$vanilla_brick" -eq 0 ] || fail "a vanilla template filled the leg with $vanilla_brick stone-brick blocks: the assertion is vacuous"
    echo "counterfactual: the vanilla template left $vanilla_brick stone-brick blocks under it"
fi

extra="the counterfactual leg was not run in this invocation"
if [ "$COUNTERFACTUAL" = 1 ] && [ "$SELFTEST" != 1 ]; then
    extra="the vanilla counterfactual left $vanilla_brick stone-brick blocks in the leg"
fi
echo "PASS: /place feature placed the arch; $body_total parsed body blocks (0 markers, 0 foreign), $leg_total parsed leg blocks; $extra"
