#!/usr/bin/env bash
# Entry harness for YUNG's Extras.
#
#   GAME=<launcher build carrying this package> CTL=<same build's ctl> \
#   CONTROL_GAME=<unmodified game> tools/e2e.sh     # must PASS (exit 0)
#   SELFTEST=1 ...                                  # the inverted claims must FAIL
#
# The registered FeatureType families were proven by the standing hosted runs
# recorded in notes.md (full green 49617777954 on these 0.2.9 bytes, package
# sha256 fb37d4f0...). This entry adds the families with no generation
# assertion yet - the three carried biome tags:
#   1. every shipped-data generator agrees with its output (--check);
#   2. the tag gate leg (tools/e2e-tags.sh): the vanilla-tag differential
#      resolves; the mod's tags are measured and either asserted in full or
#      recorded blocked (the pin's command tag view cannot see native-mod tags);
#   3. the biome-decoration chain (tools/e2e-decoration.sh) - the tag's real
#      consumer - generates a swamp arch through the biome modifier;
#   4. the same boxes on the unmodified game read zero (the control);
#   5. the desert-tag chain (tools/e2e-desert-decoration.sh): a pregenerated
#      desert generates a desert well through
#      #yungsextras:has_structure/desert_decorations, and a giant torch from
#      the same tag's second consumer (desert_misc.json);
#   6. the same well and torch boxes on the unmodified game read no birch
#      marker and no campfire.
# SELFTEST=1 runs the tag gate's inverted claim and the desert control's
# inverted claim; both must fail (this script exits non-zero by design, which
# the workflow's inverted leg requires).
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/yungsextras
SELFTEST=${SELFTEST:-0}

finish() {
    local status=$?
    echo "E2E EXIT:$status"
}
trap finish EXIT

if [ "$SELFTEST" = 1 ]; then
    echo "+ SELFTEST: the inverted tag claim must fail"
    set +e
    bash "$PORT/tools/e2e-tags.sh"
    tag_rc=$?
    set -e
    [ "$tag_rc" -ne 0 ] || { echo "SELFTEST: the tag inverted claim PASSED (exit 0) - the assertion is not fail-capable" >&2; exit 1; }
    echo "SELFTEST TAG_GATE EXIT:$tag_rc (failed as required)"

    echo "+ SELFTEST: the inverted arch chasm claim must fail"
    set +e
    bash "$PORT/tools/e2e-arch.sh"
    arch_rc=$?
    set -e
    [ "$arch_rc" -ne 0 ] || { echo "SELFTEST: the arch inverted claim PASSED (exit 0) - the assertion is not fail-capable" >&2; exit 1; }
    echo "SELFTEST ARCH EXIT:$arch_rc (failed as required)"

    echo "+ SELFTEST: the inverted desert-well control claim must fail"
    COORDS_FILE=$CLONE/ports/_shared/evidence/yungsextras-e2e/desert-well-coords.json
    TORCH_COORDS_FILE=$CLONE/ports/_shared/evidence/yungsextras-e2e/desert-torch-coords.json
    if [ ! -f "$COORDS_FILE" ] || [ ! -f "$TORCH_COORDS_FILE" ]; then
        echo "+ no well/torch coordinates from this job yet: running the modded desert leg once"
        bash "$PORT/tools/e2e-desert-decoration.sh"
    fi
    set +e
    GAME="${CONTROL_GAME:?CONTROL_GAME is required for the desert control leg}" \
        CONTROL=1 SELFTEST=1 bash "$PORT/tools/e2e-desert-decoration.sh"
    des_rc=$?
    set -e
    [ "$des_rc" -ne 0 ] || { echo "SELFTEST: the desert control inverted claim PASSED (exit 0) - the assertion is not fail-capable" >&2; exit 1; }
    echo "SELFTEST DESERT_CONTROL EXIT:$des_rc (failed as required)"
    exit 1
fi

echo "+ generators --check (every shipped-data generator)"
for g in gen_arch gen_pillar gen_cubby gen_doublearch gen_church gen_ogre gen_wells gen_obelisk gen_computed; do
    [ -f "$PORT/tools/$g.py" ] || { echo "missing generator $g.py" >&2; exit 1; }
    python3 "$PORT/tools/$g.py" --check
done
echo "GENERATORS EXIT:0"

echo "+ tag gate leg (direct command view of the three carried biome tags)"
bash "$PORT/tools/e2e-tags.sh"
echo "TAG_GATE EXIT:0"

echo "+ biome-decoration chain (the tags' generation path, modded game)"
bash "$PORT/tools/e2e-decoration.sh"
echo "DECORATION EXIT:0"

echo "+ biome-decoration control (unmodified game at the generated arch)"
GAME="${CONTROL_GAME:?CONTROL_GAME is required for the decoration control leg}" \
    CONTROL=1 bash "$PORT/tools/e2e-decoration.sh"
echo "DECORATION_CONTROL EXIT:0"

echo "+ desert-tag generation proof (modded game)"
bash "$PORT/tools/e2e-desert-decoration.sh"
echo "DESERT_DECORATION EXIT:0"

echo "+ desert-tag generation control (unmodified game at the generated well)"
GAME="${CONTROL_GAME:?CONTROL_GAME is required for the desert control leg}" \
    CONTROL=1 bash "$PORT/tools/e2e-desert-decoration.sh"
echo "DESERT_DECORATION_CONTROL EXIT:0"

echo "+ swamp arch FeatureType leg (the registered type, its marker processing and the 4-down foot checks)"
bash "$PORT/tools/e2e-arch.sh"
echo "ARCH EXIT:0"

echo "PASS: generators green; the tag gate is documented; the biome-decoration chain placed a generated arch (the swamp tag is live at this pin) and the unmodified control reads none; a pregenerated desert placed a generated well and giant torch (the desert tag is live for two of its three modifiers) and the unmodified control reads no birch marker and no campfire; the registered swamp_arch FeatureType placed its template with the processor run and refused over air below its feet"
