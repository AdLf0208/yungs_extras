#!/usr/bin/env bash
# Evidence-only, fail-capable proof of the BIOME-DECORATION chain for the
# desert tags: #yungsextras:has_structure/desert_decorations ->
# data/yungsextras/neoforge/biome_modifier/desert_wells.json -> placed features.
#
# This is NOT /place feature. It drives the game's own generation route:
#   /locate biome minecraft:desert -> /pregen start <radius> circle <x> <z>
#   -> chunk generation + decoration -> biome modifier -> placed-feature sorter
#   -> the registered desert_well FeatureType + its processor.
# A generated well is located from the SAVED region files (harness only, by the
# wells' birch marker - no natural desert block is birch) and its census is then
# read and asserted with parsed `ctl blocks` replies.
#
#   MODDED (default) : generate + assert a naturally generated desert well
#   CONTROL=1        : the unmodded game at the same coordinates reads 0 birch
#   SELFTEST=1       : the control's deliberately false claim must FAIL (EXIT:1)
#
# No package bytes are touched: no version bump, no repack.
set -uo pipefail

CLONE=${CLONE:-$PWD}
PORT=${PORT:-$CLONE}
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-desert-decoration.sock}
CONTROL=${CONTROL:-0}
SELFTEST=${SELFTEST:-0}
[ "$SELFTEST" = 1 ] && CONTROL=1
EVIDENCE=${EVIDENCE:-$CLONE/ports/_shared/evidence/yungsextras-e2e}
COORDS=$EVIDENCE/desert-well-coords.json
PREGEN_RADIUS=${PREGEN_RADIUS:-800}
MAX_CANDIDATES=${MAX_CANDIDATES:-60}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-desert.XXXXXX)
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1
mkdir -p "$(dirname "$SOCK")" "$EVIDENCE"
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

count_of() { printf '%s' "$1" | jq -r --arg b "$2" '.counts[$b] // 0'; }
family() { printf '%s' "$1" | jq --arg re "$2" '[.counts | to_entries[] | select(.key | test($re)) | .value] | add // 0'; }

say "launch $([ "$CONTROL" = 1 ] && echo unmodded-control || echo modded) game (headless, pin-matched 26.3 resources)"
if [ "$CONTROL" = 1 ]; then
    HORIZON_HOME=$SCRATCH/game "$CTL" --socket "$SOCK" launch \
        --game "$GAME" --headless --resources "$RES" --no-pause >/dev/null
else
    # --pregen is the game's own flag: it adds Horizon's /pregen command.
    HORIZON_HOME=$SCRATCH/game "$CTL" --socket "$SOCK" launch \
        --game "$GAME" --headless --resources "$RES" --no-pause --pregen >/dev/null
fi
ctl open YungsExtrasDesertDecoration 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 5

if [ "$CONTROL" != 1 ]; then
    # ---- locate a desert and generate a radius circle through decoration ----
    LOCATE=$(ctl command "locate biome minecraft:desert")
    echo "locate biome reply: $LOCATE"
    COORD=$(printf '%s' "$LOCATE" | jq -r '.chat[0] // ""' | grep -oE '\[-?[0-9]+, -?[0-9]+, -?[0-9]+\]' | head -1)
    [ -n "$COORD" ] || fail "locate biome gave no coordinates ('$LOCATE')"
    SX=$(printf '%s' "$COORD" | tr -d '[]' | cut -d, -f1 | tr -d ' ')
    SZ=$(printf '%s' "$COORD" | tr -d '[]' | cut -d, -f3 | tr -d ' ')
    say "located desert at x=$SX z=$SZ; generating a radius-$PREGEN_RADIUS circle through decoration"

    START=$(ctl command "pregen start $PREGEN_RADIUS circle $SX $SZ")
    echo "pregen start reply: $START"
    case "$(printf '%s' "$START" | jq -r '.chat[0] // ""')" in
        *Pregenerating*) : ;;
        *) fail "pregen start did not run ('$START')" ;;
    esac
    # Wait for the generation task to finish (game-state wait, not slot polling).
    done=0
    for _ in $(seq 1 200); do
        ST=$(ctl command "pregen status" | jq -r '.chat[0] // ""')
        case "$ST" in
            *"No pregeneration"*) done=1; break ;;
        esac
        ctl wait 100 >/dev/null
    done
    echo "pregen final status reply: $ST"
    [ "$done" = 1 ] || fail "pregeneration did not finish ('$ST')"
    ctl save >/dev/null || true

    # ---- find candidate chunks from the SAVED region files (harness only) --
    REG=$SCRATCH/saves/YungsExtrasDesertDecoration/dimensions/minecraft/overworld/region
    [ -d "$REG" ] || REG=$SCRATCH/game/saves/YungsExtrasDesertDecoration/dimensions/minecraft/overworld/region
    [ -d "$REG" ] || fail "no saved overworld region dir at $SCRATCH/saves/YungsExtrasDesertDecoration (or $SCRATCH/game/saves/...)"
    RX0=$(( (SX - PREGEN_RADIUS - 512) >> 9 )); RX1=$(( (SX + PREGEN_RADIUS + 512) >> 9 ))
    RZ0=$(( (SZ - PREGEN_RADIUS - 512) >> 9 )); RZ1=$(( (SZ + PREGEN_RADIUS + 512) >> 9 ))
    python3 "$PORT/tools/find-generated-arch.py" "$REG" minecraft:birch_slab \
        "$RX0" "$RZ0" "$RX1" "$RZ1" > "$SCRATCH/candidates.txt" \
        || fail "region scan failed"
    echo "candidate chunks with a birch-slab palette entry: $(wc -l < "$SCRATCH/candidates.txt")"

    found=0
    n=0
    while read -r cx cz; do
        [ -n "${cx:-}" ] || continue
        n=$((n + 1)); [ "$n" -le "$MAX_CANDIDATES" ] || break
        tx=$((cx * 16 + 8)); tz=$((cz * 16 + 8))
        ctl tp "$tx" 120 "$tz" >/dev/null || continue
        ctl wait 20 >/dev/null
        FB=$(ctl find-block minecraft:birch_slab 64)
        mapfile -t P < <(printf '%s' "$FB" | jq -r '.nearest[0].pos[]?' 2>/dev/null)
        [ "${#P[@]}" -eq 3 ] || continue
        MX=${P[0]}; MY=${P[1]}; MZ=${P[2]}
        echo "candidate chunk $cx $cz -> nearest birch slab at $MX $MY $MZ"

        # The well templates are at most 7x11x7; the box reaches 12 below the
        # marker (a top slab sits above the 11-tall base) and 2 above it.
        box=$(ctl blocks $((MX - 8)) $((MY - 12)) $((MZ - 8)) $((MX + 8)) $((MY + 2)) $((MZ + 8)))
        echo "desert well box blocks (raw): $box"
        slab=$(count_of "$box" minecraft:birch_slab)
        fence=$(count_of "$box" minecraft:birch_fence)
        brown=$(count_of "$box" minecraft:brown_stained_glass)
        yellow=$(count_of "$box" minecraft:yellow_stained_glass)
        sus=$(count_of "$box" minecraft:suspicious_sand)
        sandst=$(family "$box" 'sandstone')
        echo "parsed well box: birch_slab=$slab birch_fence=$fence brown_glass=$brown yellow_glass=$yellow suspicious_sand=$sus sandstone_family=$sandst"
        if [ "$slab" -ge 3 ] && [ "$fence" -ge 2 ] && [ "$brown" -eq 0 ] && [ "$yellow" -eq 0 ] \
            && [ "$sus" -ge 2 ] && [ "$sandst" -ge 10 ]; then
            found=1
            jq -n --argjson x "$MX" --argjson y "$MY" --argjson z "$MZ" \
                '{x:$x,y:$y,z:$z}' > "$COORDS"
            break
        fi
    done < "$SCRATCH/candidates.txt"
    [ "$found" = 1 ] || fail "no generated desert well with the processed census in $n candidate chunk(s) - the desert tag is unproven this run"
    say "PASS: the desert-decoration chain placed a generated well at $MX $MY $MZ"
    echo "PASS: generated desert well at $MX,$MY,$MZ: birch_slab=$slab (>=3), birch_fence=$fence (>=2), brown/yellow glass $brown/$yellow (=0), suspicious_sand=$sus (>=2), sandstone family $sandst (>=10)"
    exit 0
fi

# ---- control / selftest: read the SAME box on the unmodded game ------------
[ -f "$COORDS" ] || fail "no generated-well coordinates file: $COORDS (run the modded leg first)"
MX=$(jq -r '.x' "$COORDS"); MY=$(jq -r '.y' "$COORDS"); MZ=$(jq -r '.z' "$COORDS")
say "unmodded game: read the same box at the generated well ($MX $MY $MZ)"
ctl tp "$MX" 120 "$MZ" >/dev/null
ctl wait 20 >/dev/null
box=$(ctl blocks $((MX - 8)) $((MY - 12)) $((MZ - 8)) $((MX + 8)) $((MY + 2)) $((MZ + 8)))
echo "unmodded well box blocks (raw): $box"
bt=$(printf '%s' "$box" | jq '[.counts[]] | add // 0')
slab=$(count_of "$box" minecraft:birch_slab)
fence=$(count_of "$box" minecraft:birch_fence)
sus=$(count_of "$box" minecraft:suspicious_sand)
echo "parsed unmodded box: $bt blocks, birch_slab=$slab, birch_fence=$fence, suspicious_sand=$sus"

if [ "$SELFTEST" = 1 ]; then
    [ "$slab" -ge 1 ] || fail "SELFTEST: the false claim failed as required (unmodded game left $slab birch slab blocks, expected >=1)"
    fail "SELFTEST: the false claim held (unmodded game left $slab birch slab blocks) - the assertion is vacuous"
fi

[ "$slab" -eq 0 ] || fail "unmodded game left $slab birch slab blocks (expected 0)"
[ "$fence" -eq 0 ] || fail "unmodded game left $fence birch fence blocks (expected 0)"
echo "PASS: unmodded game at the generated well's coordinates: $bt blocks read, $slab birch slabs, $fence birch fences, $sus suspicious sand (the well is mod-produced)"
