#!/usr/bin/env bash
# Gate probe (evidence only, 2026-11-25): is there a ctl route that can force
# biome decoration?  It launches the byte-identical exported launcher game that
# carries this unchanged package, with --pregen so Horizon's own generation
# command is in the tree, then prints the RAW replies of the three commands the
# biome-decoration leg needs:
#   /locate biome minecraft:swamp   (find a swamp)
#   /pregen status                  (is generation-in-vanilla-order available)
#   /forceload query                (is explicit chunk forcing available)
# The script makes NO assertion: a missing/refused command is a gate failure to
# be reported verbatim, not a parity verdict.  No package bytes are touched.
set -uo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-${E2E_TMP:-/tmp/opencode}/yungsextras-decoration-gate.sock}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/yungsextras-decoration-gate.XXXXXX)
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

say() { echo "GATE + $*"; }

say "launch the byte-identical exported 0b14f8a game carrying yungsextras, with --pregen"
HORIZON_HOME=$SCRATCH/game "$CTL" --socket "$SOCK" launch \
    --game "$GAME" --headless --resources "$RES" --no-pause --pregen >/dev/null
ctl open YungsExtrasDecorationGate 20261105 creative >/dev/null
ctl wait-ready 400
ctl command "difficulty peaceful" >/dev/null || true
ctl command "gamerule do_mob_spawning false" >/dev/null || true
ctl wait 5

say 'ctl command "locate biome minecraft:swamp"'
LOCATE=$(ctl command "locate biome minecraft:swamp")
echo "REPLY locate: $LOCATE"

say 'ctl command "pregen status"'
STATUS=$(ctl command "pregen status")
echo "REPLY pregen-status: $STATUS"

say 'ctl command "forceload query"'
FORCE=$(ctl command "forceload query")
echo "REPLY forceload-query: $FORCE"

say 'ctl command "help pregen"'
HELP=$(ctl command "help pregen")
echo "REPLY help-pregen: $HELP"

echo "GATE: raw replies printed above; no assertion made"
