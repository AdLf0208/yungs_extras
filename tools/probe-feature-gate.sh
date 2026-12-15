#!/usr/bin/env bash
# Gate probe (evidence only, 2026-11-25): can a feature placement be exercised
# in game on the launcher build that carries this unchanged package? Prints the
# raw `ctl command` reply and the raw `ctl blocks` answer for the swamp arch;
# makes no assertion, so a red here is a gate failure, not a parity verdict.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-gate.sock}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-gate.XXXXXX)
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1
mkdir -p "$(dirname "$SOCK")"
rm -f "$SOCK"
cd "$SCRATCH"

ctl() { "$CTL" --socket "$SOCK" "$@"; }
finish() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    rm -rf "$SCRATCH" || true
    echo "E2E EXIT:$status"
}
trap finish EXIT

echo "+ gate: launch the launcher build that carries yungsextras"
HORIZON_HOME=$SCRATCH/game "$CTL" --socket "$SOCK" launch \
    --game "$GAME" --headless --resources "$RES" --no-pause
ctl open YungsExtrasGate 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "forceload add -32 -32 48 48" >/dev/null || true
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 20

# Exactly the rig the parity leg will use: a shelf at y=76 with four air
# blocks above it (y 77..80), then `/place feature` at (16,80,0).
ctl command "fill 12 76 -2 20 76 2 minecraft:stone" >/dev/null
echo "+ gate: ctl command \"place feature yungsextras:swamp/arches/swamp_arch_0 16 80 0\""
ctl command "place feature yungsextras:swamp/arches/swamp_arch_0 16 80 0"
ctl wait 2
echo "+ gate: ctl blocks 14 80 0 18 85 0 (the arch body)"
ctl blocks 14 80 0 18 85 0
echo "+ gate: ctl blocks 14 77 0 18 79 0 (the filled-down leg)"
ctl blocks 14 77 0 18 79 0
echo "GATE: /place feature and ctl blocks are live on this game"
