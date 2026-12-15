#!/usr/bin/env bash
# Evidence-only, fail-capable proof of the BIOME-DECORATION chain for swamp_arch.
#
# This is NOT /place feature (the previous slice proved that path). It drives
# the game's own generation route:
#   /locate biome minecraft:swamp -> /pregen start <radius> circle <x> <z>
#   -> chunk generation + decoration -> biome modifier -> placed-feature sorter
#   -> minecraft:template + the mod's data processors.
# The generated arch is located from the SAVED region files (harness only) and
# its blocks are then read and asserted with parsed `ctl blocks` replies.
#
#   MODDED (default) : generate + assert a naturally generated arch
#   CONTROL=1        : the unmodded game at the same coordinates must read 0/0/0
#   SELFTEST=1       : the control's deliberately false claim must FAIL (EXIT:1)
#
# No package bytes are touched: no version bump, no repack. Both legs run on
# byte-identical exported games at the package's own pin (0b14f8a).
set -uo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-decoration.sock}
CONTROL=${CONTROL:-0}
SELFTEST=${SELFTEST:-0}
[ "$SELFTEST" = 1 ] && CONTROL=1
EVIDENCE=${EVIDENCE:-$CLONE/ports/_shared/evidence/yungsextras-e2e}
COORDS=$EVIDENCE/decoration-arch-coords.json
PREGEN_RADIUS=${PREGEN_RADIUS:-800}
MAX_CANDIDATES=${MAX_CANDIDATES:-60}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-decoration.XXXXXX)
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

# stone-brick family counts (the template's body/leg are all this family),
# and the marker the data processor must replace.
bricks() { printf '%s' "$1" | jq '[.counts | to_entries[] | select(.key | test("stone_brick")) | .value] | add // 0'; }
total()  { printf '%s' "$1" | jq '[.counts[]] | add // 0'; }
marker() { printf '%s' "$1" | jq -r '.counts["minecraft:gray_stained_glass"] // 0'; }

say "launch $([ "$CONTROL" = 1 ] && echo unmodded-control || echo modded) game (headless, pin-matched 26.3 resources)"
if [ "$CONTROL" = 1 ]; then
    HORIZON_HOME=$SCRATCH/game "$CTL" --socket "$SOCK" launch \
        --game "$GAME" --headless --resources "$RES" --no-pause >/dev/null
else
    # --pregen is the game's own flag: it adds Horizon's /pregen command.
    HORIZON_HOME=$SCRATCH/game "$CTL" --socket "$SOCK" launch \
        --game "$GAME" --headless --resources "$RES" --no-pause --pregen >/dev/null
fi
ctl open YungsExtrasDecoration 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 5

if [ "$CONTROL" != 1 ]; then
    # ---- gate already proven: locate a swamp -------------------------------
    LOCATE=$(ctl command "locate biome minecraft:swamp")
    echo "locate biome reply: $LOCATE"
    COORD=$(printf '%s' "$LOCATE" | jq -r '.chat[0] // ""' | grep -oE '\[-?[0-9]+, -?[0-9]+, -?[0-9]+\]' | head -1)
    [ -n "$COORD" ] || fail "locate biome gave no coordinates ('$LOCATE')"
    SX=$(printf '%s' "$COORD" | tr -d '[]' | cut -d, -f1 | tr -d ' ')
    SZ=$(printf '%s' "$COORD" | tr -d '[]' | cut -d, -f3 | tr -d ' ')
    say "located swamp at x=$SX z=$SZ; generating a radius-$PREGEN_RADIUS circle through decoration"

    START=$(ctl command "pregen start $PREGEN_RADIUS circle $SX $SZ")
    echo "pregen start reply: $START"
    case "$(printf '%s' "$START" | jq -r '.chat[0] // ""')" in
        *Pregenerating*) : ;;
        *) fail "pregen start did not run ('$START')" ;;
    esac
    # Wait for the generation task to finish (game-state wait, not slot polling).
    done=0
    for _ in $(seq 1 140); do
        ST=$(ctl command "pregen status" | jq -r '.chat[0] // ""')
        case "$ST" in
            *"No pregeneration"*) done=1; break ;;
        esac
        ctl wait 100 >/dev/null
    done
    echo "pregen final status reply: $ST"
    [ "$done" = 1 ] || fail "pregeneration did not finish ('$ST')"
    ctl save >/dev/null || true

    # Find candidate chunks from the SAVED region files (harness only).
    REG=$SCRATCH/saves/YungsExtrasDecoration/dimensions/minecraft/overworld/region
    [ -d "$REG" ] || REG=$SCRATCH/game/saves/YungsExtrasDecoration/dimensions/minecraft/overworld/region
    [ -d "$REG" ] || fail "no saved overworld region dir at $SCRATCH/saves/YungsExtrasDecoration (or $SCRATCH/game/saves/...)"
    RX0=$(( (SX - PREGEN_RADIUS - 512) >> 9 )); RX1=$(( (SX + PREGEN_RADIUS + 512) >> 9 ))
    RZ0=$(( (SZ - PREGEN_RADIUS - 512) >> 9 )); RZ1=$(( (SZ + PREGEN_RADIUS + 512) >> 9 ))
    python3 "$PORT/tools/find-generated-arch.py" "$REG" minecraft:chiseled_stone_bricks \
        "$RX0" "$RZ0" "$RX1" "$RZ1" > "$SCRATCH/candidates.txt" \
        || fail "region scan failed"
    echo "candidate chunks with a chiseled-stone-brick palette entry: $(wc -l < "$SCRATCH/candidates.txt")"

    found=0
    n=0
    while read -r cx cz; do
        [ -n "${cx:-}" ] || continue
        n=$((n + 1)); [ "$n" -le "$MAX_CANDIDATES" ] || break
        tx=$((cx * 16 + 8)); tz=$((cz * 16 + 8))
        ctl tp "$tx" 120 "$tz" >/dev/null || continue
        ctl wait 20 >/dev/null
        FB=$(ctl find-block minecraft:chiseled_stone_bricks 64)
        mapfile -t P < <(printf '%s' "$FB" | jq -r '.nearest[0].pos[]?' 2>/dev/null)
        [ "${#P[@]}" -eq 3 ] || continue
        AX=${P[0]}; AY=${P[1]}; AZ=${P[2]}
        echo "candidate chunk $cx $cz -> nearest crown at $AX $AY $AZ"

        # 5-wide x 6-tall x 1-deep body, topped at the crown's y; the processed
        # leg is the three rows immediately below it (the /place feature leg's
        # measured shape, now searched for in a GENERATED chunk).
        body=$(ctl blocks $((AX - 2)) $((AY - 5)) "$AZ" $((AX + 2)) "$AY" "$AZ")
        leg=$(ctl blocks $((AX - 2)) $((AY - 8)) "$AZ" $((AX + 2)) $((AY - 6)) "$AZ")
        echo "generated arch body blocks (raw): $body"
        echo "generated arch leg blocks (raw):  $leg"
        bt=$(total "$body"); bb=$(bricks "$body"); bm=$(marker "$body")
        lt=$(total "$leg");  lb=$(bricks "$leg")
        echo "parsed body: $bt blocks, $bb stone-brick, $bm gray_stained_glass"
        echo "parsed leg:  $lt blocks, $lb stone-brick"
        if [ "$bb" -ge 8 ] && [ "$bm" -eq 0 ] && [ "$lb" -ge 3 ]; then
            found=1
            jq -n --argjson x "$AX" --argjson y "$AY" --argjson z "$AZ" \
                '{x:$x,y:$y,z:$z}' > "$COORDS"
            break
        fi
    done < "$SCRATCH/candidates.txt"
    [ "$found" = 1 ] || fail "no generated arch with >=8 body bricks, 0 markers and >=3 leg bricks in $n candidate chunks"
    say "PASS: the biome-decoration chain placed a generated arch at $AX $AY $AZ"
    echo "PASS: generated arch at $AX,$AY,$AZ: $bb body bricks (>=8), $bm markers (=0), $lb leg bricks (>=3)"
    exit 0
fi

# ---- control / selftest: read the SAME boxes on the unmodded game ----------
[ -f "$COORDS" ] || fail "no generated-arch coordinates file: $COORDS (run the modded leg first)"
AX=$(jq -r '.x' "$COORDS"); AY=$(jq -r '.y' "$COORDS"); AZ=$(jq -r '.z' "$COORDS")
say "unmodded game: read the same boxes at the generated arch ($AX $AY $AZ)"
ctl tp "$AX" 120 "$AZ" >/dev/null
ctl wait 20 >/dev/null
body=$(ctl blocks $((AX - 2)) $((AY - 5)) "$AZ" $((AX + 2)) "$AY" "$AZ")
leg=$(ctl blocks $((AX - 2)) $((AY - 8)) "$AZ" $((AX + 2)) $((AY - 6)) "$AZ")
echo "unmodded body blocks (raw): $body"
echo "unmodded leg blocks (raw):  $leg"
bt=$(total "$body"); bb=$(bricks "$body"); bm=$(marker "$body")
lt=$(total "$leg");  lb=$(bricks "$leg")
echo "parsed unmodded body: $bt blocks, $bb stone-brick, $bm gray_stained_glass"
echo "parsed unmodded leg:  $lt blocks, $lb stone-brick"

if [ "$SELFTEST" = 1 ]; then
    [ "$bb" -ge 8 ] || fail "SELFTEST: the false claim failed as required (unmodded game left $bb stone-brick body blocks, expected >=8)"
    fail "SELFTEST: the false claim held — the assertion is vacuous"
fi

[ "$bb" -eq 0 ] || fail "unmodded game left $bb stone-brick body blocks (expected 0)"
[ "$bm" -eq 0 ] || fail "unmodded game left $bm gray_stained_glass markers (expected 0)"
[ "$lb" -eq 0 ] || fail "unmodded game left $lb stone-brick leg blocks (expected 0)"
echo "PASS: unmodded game at the generated arch's coordinates: $bb body bricks, $bm markers, $lb leg bricks (all 0)"
