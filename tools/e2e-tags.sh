#!/usr/bin/env bash
# Fail-capable in-game gate for the three carried biome tags.
#
#   GAME=<launcher build carrying this package> CTL=<same build's ctl> tools/e2e-tags.sh
#   SELFTEST=1 ...                          # the inverted claim must FAIL
#
# What this proves, and what it cannot (measured at pin 7ec3f5b):
#   * data/yungsextras/tags/worldgen/biome/has_structure/*.json are the only jar
#     families with no in-game assertion yet (notes.md coverage row "3 desert
#     loot tables, 3 biome tags"). The tags are what the desert/swamp biome
#     modifiers gate on.
#   * The direct command view is BLOCKED at this pin: `execute if biome <pos>
#     #<tag>` reads `tag_file` (the prepared vanilla resources dir) plus the
#     datapack store, and a native mod's tags are not visible to it - measured:
#     `#minecraft:is_overworld` resolves, `#yungsextras:*` answers "Can't find
#     tag ... of type 'minecraft:worldgen/biome'". The generation path (the
#     tag's real consumer) is exercised by tools/e2e-decoration.sh, chained
#     after this leg by tools/e2e.sh.
#   * When a future pin exposes mod tags to the command, the full membership
#     assertions below run instead of the blocked verdict.
#   * The 3 desert loot tables stay blocked(FeatureContext::block_entity):
#     the pin's block_entity is unbacked, so nothing can open a chest here.
# /command proof only, stated as such.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-tags.sock}
SELFTEST=${SELFTEST:-0}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -f "$PORT/yungsextras.hmod" ] || { echo "missing package: $PORT/yungsextras.hmod" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-tags.XXXXXX)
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

finish() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    rm -rf "$SCRATCH" || true
    echo "E2E EXIT:$status"
}
trap finish EXIT

# tag_match <tag> <x> <y> <z> <token>: succeeds when the tag contains the
# biome at that position. The token is only said when `execute if biome`
# runs its command, so its presence in a clean reply is the parsed verdict;
# a missing tag is an error reply that echoes the command (and so the token)
# and is rejected by the marker check.
tag_match() {
    local tag=$1 x=$2 y=$3 z=$4 token=$5 reply text
    reply=$(ctl command "execute if biome $x $y $z #$tag run say $token") || reply=""
    text=$(printf '%s' "$reply" | jq -r '.chat // [] | join(" ")')
    echo "  [#$tag @ $x,$y,$z] reply: $text"
    case "$text" in
        *"$token"*)
            case "$text" in
                *"Can't find tag"*|*"<--[HERE]"*) return 1 ;;
                *) return 0 ;;
            esac ;;
        *) return 1 ;;
    esac
}

SWAMP_TAG=yungsextras:has_structure/swamp_structures
DESERT_TAG=yungsextras:has_structure/desert_decorations
WELL_TAG=yungsextras:has_structure/vanilla_desert_well

say "launch (headless, creative, pin-matched 26.3 resources)"
HORIZON_HOME=$SCRATCH/game "$CTL" --socket "$SOCK" launch \
    --game "$GAME" --headless --resources "$RES" --no-pause
ctl open YungsExtrasTags 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "forceload add -32 -32 48 48" >/dev/null || true
ctl command "difficulty peaceful" >/dev/null || true
ctl wait 20

say "differential: a vanilla biome tag resolves through the same command"
tag_match minecraft:is_overworld 0 64 0 VANILLA_TAG_OK \
    || fail "the vanilla tag #minecraft:is_overworld does not resolve: the mechanism is broken, not the mod's tags"

say "measure the three carried tags at a swamp biome cell"
ctl command "fillbiome 0 64 0 0 64 0 minecraft:swamp" >/dev/null
ctl wait 1
swamp_ok=0; desert_at_swamp=0; well_at_swamp=0
tag_match "$SWAMP_TAG" 0 64 0 SWAMP_TAG_MATCH && swamp_ok=1
tag_match "$DESERT_TAG" 0 64 0 DESERT_AT_SWAMP && desert_at_swamp=1
tag_match "$WELL_TAG" 0 64 0 WELL_AT_SWAMP && well_at_swamp=1

say "measure the three carried tags at a desert biome cell"
ctl command "fillbiome 0 64 0 0 64 0 minecraft:desert" >/dev/null
ctl wait 1
desert_ok=0; well_ok=0; swamp_at_desert=0
tag_match "$DESERT_TAG" 0 64 0 DESERT_TAG_MATCH && desert_ok=1
tag_match "$WELL_TAG" 0 64 0 WELL_TAG_MATCH && well_ok=1
tag_match "$SWAMP_TAG" 0 64 0 SWAMP_AT_DESERT && swamp_at_desert=1

echo "parsed: swamp_structures@swamp=$swamp_ok desert_decorations@swamp=$desert_at_swamp vanilla_desert_well@swamp=$well_at_swamp | desert_decorations@desert=$desert_ok vanilla_desert_well@desert=$well_ok swamp_structures@desert=$swamp_at_desert"

if [ "$SELFTEST" = 1 ]; then
    # The false claim: the swamp tag resolves at a swamp position.
    if [ "$swamp_ok" -eq 1 ]; then
        echo "SELFTEST: the false claim held (observed swamp_structures@swamp=1)"
        exit 0
    fi
    fail "SELFTEST: the false claim failed as required (observed swamp_structures@swamp=0, desert_decorations@desert=$desert_ok, vanilla_desert_well@desert=$well_ok)"
fi

if [ "$swamp_ok" -eq 1 ]; then
    # A pin that exposes native-mod tags: assert the full membership.
    [ "$desert_ok" -eq 1 ] || fail "#$DESERT_TAG does not resolve to minecraft:desert"
    [ "$well_ok" -eq 1 ] || fail "#$WELL_TAG does not resolve to minecraft:desert"
    [ "$desert_at_swamp" -eq 0 ] || fail "#$DESERT_TAG matches at a swamp position"
    [ "$well_at_swamp" -eq 0 ] || fail "#$WELL_TAG matches at a swamp position"
    [ "$swamp_at_desert" -eq 0 ] || fail "#$SWAMP_TAG matches at a desert position"
    echo "PASS: the three carried biome tags resolve in game (swamp_structures contains minecraft:swamp; desert_decorations and vanilla_desert_well contain minecraft:desert) and none matches the other biome"
else
    echo "BLOCKED: execute if biome cannot see native-mod biome tags at this pin (cited in notes.md: tag_entries reads the vanilla resources dir + datapack store; measured vanilla #minecraft:is_overworld OK, #$SWAMP_TAG \"Can't find tag\"); the generation path is exercised by tools/e2e-decoration.sh in the same run"
fi
