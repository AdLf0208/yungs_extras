# yungsextras — port notes

Ported from **YUNG's Extras `1.21.1-NeoForge-5.1.1`** (`yungnickyoung/YUNGs-Extras`,
branch `1.21.1`, commit `ebc3bc669e8e23ddde99fa7c663ffc92078ffbd8`, `gradle.properties`
`version=5.1.1`) for Minecraft **26.3** on Horizon's mod API **0.2** — SDK
**`0b14f8acfd97fa2c750e42795249dcc981178ca4`** (`package_format` 6, `content_api`
"0.2"), horizon-mixins **`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`**.

**Class + tier:** `content` / `data` (`ports/ledger.csv` row `yungsextras`, mirroring
`horizon/docs/modpacks/atm10-mods.csv`). The tier's approach per `modpacks.md` is
**carry-over** ("Worldgen JSON: features, structures, template pools, processors,
structure NBT, biome additions … carried into the `worldgen/` bundle"), with the one
piece of code the tier allows: the family whose placement a *vanilla feature type* can
express, expressed as data.

**Licence: LGPL-3.0-only → rank 1 (copyleft, publishable under the same licence with
the complete corresponding source).** Read from the jar, twice:
`META-INF/neoforge.mods.toml` says `license="LGPLv3"`, and the jar ships the GNU Lesser
General Public License version 3 as `LICENSE_YungsExtras` (7,817 B) — reproduced as
`LICENSE` byte for byte. Rank 1 is **not** a publishing bar: the entry would publish
under LGPL-3.0-only with this directory as its source. **Local-only until the
maintainer approves publishing** (ARCHITECTURE.md §8). No separate asset licence:
the repository has one `LICENSE` (the LGPL-3.0 text, 7,652 B) and no
`ASSETS_LICENSE`-style file, and the jar ships only `LICENSE_YungsExtras` — so the
templates and loot this package carries are the mod's own LGPL data.

Provenance of the jar (evidence): `ports/_shared/licence-cache/YungsExtras-1.21.1-NeoForge-5.1.1.jar`,
**198,183 B**, SHA-256 `0cd26474e514f5dc3114aaf5ec7e049bcd285f0c5db191bb45223193f35df70d`.

## The placement question (the headline, answered first)

> **Does the pin expose a way for a mod to register its own feature type — or to place
> a template structure from a feature?**

**A. A mod-defined feature type: NO.** There is no feature-type registration anywhere in
the SDK. Searched, all of them read:

| File | What it exposes |
|---|---|
| `api-source/crates/horizon-mod-vocab/src/world/mod.rs` | the world module list: no `feature` module at all; `structure_type`, `structure_template`, `biome_modifier`, `datapack_registry*` only |
| `.../world/structure_type.rs:58` | `pub trait StructureType` — a **structure** type (vanilla `StructureType`): `find_generation_point`, `load_piece`, `after_place` |
| `.../parts/structures.rs:19` | `Registrar::register_structure_type` — the only worldgen registration the API has; `StructuresRegistrar` has `add_structure_type` and nothing else |
| `.../world/structure_template.rs:36` | `StructureTemplateSnapshot` — plain data (size + blocks), **no loader** |
| `.../host/world_edit.rs:95` | `ServerHost::structure_template(id, at, rotation, mirror) -> Option<StructureTemplateSnapshot>` — reads a template on the **server**; a worldgen worker context has no host |
| `.../world/biome_modifier.rs:105` | `AddFeatures { features: Vec<String>, step }` — names placed-feature **ids**; the modification is data (`neoforge:add_features`-shaped), not a registration |
| `surface.json` | 749 hooks / 215 traits; no `FeatureType`, no `PlacementModifierType`, no `register_feature` |

`grep -rn "FeatureType\|register_feature\|configured_feature\|placed_feature\|ConfiguredFeature\|PlacedFeature"`
over the whole of `api-source/crates/**/*.rs` returns **zero** matches, and
`grep -rn "PlacementModifier\|placement_modifier"` likewise. The pin's worldgen decodes
a content mod's features from a **fixed** set of types —
`crates/horizon-world/src/worldgen/feature_graph.rs:315`
(`FeatureDefinition::decode`: `minecraft:no_op`, `minecraft:template`, `minecraft:fossil`,
`minecraft:freeze_top_layer`, …) — so a mod's own type (`yungsextras:swamp_arch`,
`yungsextras:desert_well`, …) can be named by a file but never decoded, and
`yungsextras:rng_initializer` can never be one of the placement modifiers
(`crates/horizon-world/src/worldgen/placement.rs:136-263` lists every one it reads).

**B. Placing a template from a feature: YES** — but only through **vanilla's**
`minecraft:template` configured feature, which the pin decodes:

- `crates/horizon-world/src/worldgen/feature_graph.rs:317`
  `"minecraft:template" => super::structure::features::TemplateFeature::decode(...)`
- `crates/horizon-world/src/worldgen/structure/features.rs:36-108`
  `TemplateFeature`: a **weighted list** of `{"id": "<ns:path>", "rotations": [...]}`
  plus an optional `processors` holder (a registry name, `{"processors": [...]}`, or a
  bare list), samples one template and one rotation, and **centres** it on the origin
  (`origin - rotated(size/2)` on X then Z, exactly the mod's
  `createTemplateFromCenter`); it places with flags 3 where the mod uses 2.
- Templates are reachable by id without any structure or pool: a content mod's
  `data/<ns>/structure/**.nbt` is overlaid as `worldgen/structure/<ns>/<path>.nbt`
  (`crates/horizon-client/src/mod_content.rs:2533-2543`), and `/place template <ns>:<path>`
  reads it (`crates/horizon-client/src/game/commands/place.rs:38-60`).

So the honest answer is **"no feature type, yes vanilla template placement"**, and the
port takes the matching branch: **one family, implemented** — the swamp arch — through
`minecraft:template` + a data processor list, with the jar's own files carried
byte-identically beside it; the other ten families carry their templates and record
`blocked(...)` for their placement. The brief's stop condition is honoured literally:
**no shipped file names a type the port did not register**, and the runtime test
`no_shipped_file_names_a_type_the_pin_cannot_decode` machine-checks that over every
JSON under `data/`.

### What the pin would have tolerated (and why that is not the gate)

At this pin a *dangling* feature type is **not** fatal: an undecodable placed feature is
skipped and listed — `generator_decoration.rs:380` (`unsupported()`), `:524-533`
(`stats.unsupported`, `stats.skipped.insert(..)`), surfaced by
`Generator::unsupported_features()` ("Placed features of this dimension's biomes that
decoration skips because their algorithm or bindings are not implemented") — and a biome
modifier naming an unknown placed feature is skipped with a warning
(`mod_content_biomes.rs`, test `biome_modifiers_refuse_unknown_names`: *"unknown placed
feature … another mod's ids … are common in real mods, and the mods still load"*).
That is stricter than NeoForge, where an unknown configured-feature type fails the data
pack. The port does **not** rely on the leniency: shipping 62 dead chains would mean 62
permanent "unsupported" lines and a set that looks loaded but places nothing.

## Inventory (from the jar; the scope's evidence)

297 entries, **62 templates**, 62 configured features, 62 placed features, 0 template
pools, 0 structure definitions.

| Family (`type`) | templates | dir | config | placement |
|---|---:|---|---|---|
| `yungsextras:swamp_arch` | 11 | `swamp/arch` | `location` | **shipped** |
| `yungsextras:swamp_double_arch` | 22 | `swamp/double_arch` | `location` | blocked |
| `yungsextras:swamp_cubby` | 8 | `swamp/cubby` | `location` | blocked |
| `yungsextras:swamp_pillar` | 3 | `swamp/pillar` | `location` | blocked |
| `yungsextras:swamp_church` | 1 | `swamp/misc` | `location` | blocked |
| `yungsextras:swamp_ogre` | 1 | `swamp/misc` | `location` | blocked |
| `yungsextras:desert_well` | 9 | `desert/wells` | `location`, `radius` | blocked |
| `yungsextras:desert_obelisk` | 4 | `desert/obelisk` | `location` | blocked |
| `yungsextras:desert_ruins_0` | 1 | `desert/misc` | none (id in code) | blocked |
| `yungsextras:desert_giant_torch` | 1 | `desert/misc` | none (id in code) | blocked |
| `yungsextras:desert_chillzone` | 1 | `desert/misc` | none (id in code) | blocked |

Templates are 5×6×1 (arch) up to 13×13×5 (church), 8..273 blocks, and use **47 distinct
vanilla blocks only** — no mod dependency, nothing 1.21-only. The marker blocks the
mod's processors read ship inside them: `gray_stained_glass` (arch's leg, double arch,
cubby, pillar, church/ogre), `light_gray_stained_glass` (stairs), `green_candle`,
`brown_stained_glass`/`yellow_stained_glass` (the wells' suspicious sand), plus 3 chests
naming `yungsextras:desert/chillzone` (×1) and `yungsextras:desert/ruins` (×2), and 8
campfire block entities.

Other data: 3 loot tables (`desert/chillzone`, `desert/ruins` used by the templates;
`desert/extra_archeology` used by `DesertWellProcessor` for the wishing wells' yellow
markers), 3 biome tags (`has_structure/{swamp_structures,desert_decorations,vanilla_desert_well}`),
6 biome-modifier files (the same 3 in `neoforge/` and `forge/`, the second a datagen
leftover), and one placement-modifier type, `yungsextras:rng_initializer`, which every
placed chain ends with.

## Upstream reading (analysis aid only; no Java was translated)

Read at `ebc3bc66…` (`Common/`): `module/FeatureModule.java`,
`module/PlacementModifierTypeModule.java`, `world/feature/AbstractNbtFeature.java`,
`world/feature/swamp/{AbstractSwampFeature,SwampArchFeature}.java`,
`world/feature/desert/DesertWellFeature.java`, `world/placement/RngInitializerPlacement.java`,
`world/processor/{SwampFeatureProcessor,DesertWellProcessor}.java`. Findings
([`FINDINGS.md`](FINDINGS.md)): the arch's placement is surface search → two 4-down
terrain checks → centre-place with `Rotation.NONE` → `SwampFeatureProcessor` (leg
replace + fill-down, weighted stone bricks, weighted stairs, candle randomisation); the
desert well adds a 7-deep × 4-corner terrain test, a `SAND` requirement, a `radius` used
only by those checks, and places **6 blocks below** the surface. That last one is why the
well is not expressible as a template feature: no vanilla placement modifier reads a
block and moves the origin.

## What ships

```
horizon-mod.toml                               the only manifest: id, version 0.2.0, api 0.2,
                                               side both, registries, [native] SDK pins,
                                               license = "LGPL-3.0-only"
Cargo.toml                                     one crate, horizon-mod-api from .horizon/sdk/
yungsextras.hmod                               delivered 99-entry SDK package
data/yungsextras/structure/**                  62 templates, byte-identical
data/yungsextras/loot_table/desert/*.json      3 loot tables, byte-identical
data/yungsextras/tags/worldgen/biome/has_structure/*.json  3 tags, byte-identical
data/yungsextras/worldgen/feature/swamp/arches/*.json       11 REWRITTEN (minecraft:template)
data/yungsextras/worldgen/placed_feature/swamp/arches/*.json 11 REWRITTEN (offset for the ground)
data/yungsextras/neoforge/biome_modifier/swamp_arches.json  1 REWRITTEN (the 11 shipped ids)
src/lib.rs                                     the one impl mod_api::Hooks (empty by design)
src/runtime.rs                                 the catalogue + 9 tests (the only code)
tools/carry.py                                 199 files from the jar; `--check`
tools/gen_worldgen.py                          the 23 rewritten files; `--check`
tools/e2e.sh                                   the in-game leg (claimed 2026-11-18)
tools/carry/**                                 130 carried files the package does not ship
LICENSE, LICENSE-NOTICE.md, README.md          inside the package
FINDINGS.md, notes.md                          the record
.gitignore                                     /target, /.horizon, /Cargo.lock
```

The jar's worldgen for the ten carried families — 51 configured features, the 62 placed
chains, and the 6 biome-modifier files — sits in `tools/carry/worldgen/` and
`tools/carry/{neoforge,forge}/biome_modifier/`, byte-identical, **not packed**: their
`type` is a `yungsextras:` feature type or `yungsextras:rng_initializer`, exactly what
the stop condition forbids shipping. `tools/carry.py --check` proves all 199.

## The swamp arch family, rewritten

`tools/gen_worldgen.py` derives the 23 shipped files from the carried originals, so the
shipped form is reproducible and auditable, and `--check` fails on a hand edit.

1. **`type`**: `yungsextras:swamp_arch` → `minecraft:template` (the surface from **B**
   above). **26.3's configured feature is flat**: `config` is unwrapped — the campaign's
   carry writes it that way (`crates/horizon-port-pack/src/upgrade/features.rs`, *"A
   configured feature in 26.3's form: `config` unwrapped"*) and the decoder reads the
   config's keys at the root (`TemplateFeature::decode` takes `templates` and
   `processors`). The mod's `config.location` becomes a root `templates` entry, and each
   entry is a **weighted-list** entry
   `{"data": {"id": <location>, "rotations": ["none"]}, "weight": 1}`
   (`worldgen/weighted.rs:71` requires `data` and `weight`; `TemplateFeature` reads `id`
   and `rotations` from that payload). One template, one rotation, as the mod places with
   `new StructurePlaceSettings()` (`Rotation.NONE`, `Mirror.NONE`). Both shapes were
   **measured wrong first** in game — see "Defects the in-game leg caught" below.
2. **root-level `processors`**: the mod's `SwampFeatureProcessor`, as data —
   - `horizon:yung_pillar` on `minecraft:gray_stained_glass`: the leg block becomes
     the weighted stone brick and the column under it is filled to the ground through
     air and fluids (`pillars.rs:685-747`, YUNG's own pillar processor);
   - `horizon:pick` on `minecraft:stone_bricks`: mossy `below 0.45`, cracked
     `below 0.90`, `default` plain — YUNG's `BlockStateRandomizer` draws one
     `nextFloat` against cumulative bounds, which is what `horizon:pick` does;
   - `horizon:pick` on `minecraft:stone_brick_stairs`: mossy `below 0.6`, `default`
     plain, `keep_properties: true` (facing/half/shape/waterlogged survive, as
     `Block.withPropertiesOf` does upstream).
   The arch templates carry no `light_gray_stained_glass` and no `green_candle`, so
   those two parts of the processor (random stair facing, candle colour/count/lit) have
   nothing to act on in this family.
3. **the chain**: `rarity_filter 2400`, `in_square`, `heightmap WORLD_SURFACE_WG`,
   `biome` are carried unchanged; `yungsextras:rng_initializer` is dropped (it cannot
   be named) and replaced by `minecraft:offset {x:0, y:-1, z:0}`. The heightmap
   modifier leaves the origin on the **first free** height; the mod centres its template
   on the **topmost non-air** block. The offset is what reproduces the mod's origin —
   without it every arch would sit one block high.

## Deviations (not defects)

1. **No `yungsextras:rng_initializer`.** The mod reseeds the placement random from the
   placed position (`RngInitializerPlacement`) "to maximize variability". The pin has no
   placement-modifier registration, so the chain uses the game's per-feature random.
   Effect: two arches placed in the same chunk/step index draw the same block variants
   instead of position-mixed ones. Placement positions and rarity are unaffected.
2. **The mod's two 4-down terrain checks are not expressible.** They read the blocks at
   two offsets from the origin and refuse the placement; no placement modifier reads a
   block at an offset. Effect: where the mod would refuse an arch standing over a drop,
   the port places it and `horizon:yung_pillar` runs the leg down to the ground — a long
   leg over a chasm instead of no arch. Rare (1 in 2400 per chunk, swamp only) and the
   leg is the mod's own block choice.
3. **flags 3 instead of 2** for the template's block writes: the pin's `TemplateFeature`
   places with neighbour updates where `StructureTemplate.placeInWorld(…, 2)` does not.
   During chunk generation both write the proto-chunk; no observable difference is known,
   and none was tested in game (gap 1 below).
4. **Ten families carry, do not place** — their feature types cannot be registered. Each
   family's own placement logic (a dig radius, a 6-block-deep origin, a coastline test,
   a multi-template chillzone) is also beyond `minecraft:template` even if the type
   existed.
5. **`forge/` biome-modifier copies are not shipped.** They are the Forge sibling of the
   `neoforge/` files (identical content, `forge:add_features`), dead on NeoForge and
   read by this pin as well; the port ships one rewritten modifier instead.

## Upstream defects fixed

**None found in the shipped family.** Checked, because the artefact invites it:
`SwampArchFeature`'s corner offset (`-2,0,0` for a 5-wide template) matches its data; the
three id-in-code desert features
(`ChillzoneDesertFeature.java:20`, `DesertGiantTorchFeature.java:20`,
`DesertSmallRuinsFeature.java:20`) name templates that all exist in the jar; the swamp
processor's marker blocks (`gray`/`light_gray`/`green_candle`) all occur in the templates
that carry them; every `location` in the 59 configured features that have one resolves to
a shipped `.nbt`. The `forge/`+`neoforge/` duplicate pair is datagen, not a bug (and at
this pin the double add is deduplicated: *"a feature already in the step is not added
twice"*, `docs/mods.md:463`).

## Tests

`src/runtime.rs` — the catalogue (`FAMILIES`, `MISSING_PLACEMENT_MODIFIER`,
`family()`, `blocked()`, `type_is_decodable()`) and **11 tests** that read the port tree
and prove the deliverable, not the code:

| Test | Proves |
|---|---|
| `every_carried_feature_names_a_registered_family` | 62 configured features, every `type` is one of the 11, and each family's count |
| `every_family_has_exactly_its_templates` | every family's directory holds its templates; 62 on disk and 62 accounted for |
| `every_carried_feature_names_a_carried_template` | all 59 `location`s resolve to a shipped `.nbt`; the 3 computed families name none; per-family template counts |
| `every_carried_chain_ends_in_the_missing_modifier` | 62 placed features, each naming a carried configured feature and each ending in `yungsextras:rng_initializer` |
| `shipped_arches_use_the_pins_template_feature` | 11 shipped features are `minecraft:template`, one `yungsextras:` template each, `rotations ["none"]`, the three processors in order |
| `shipped_arches_keep_the_mods_placement_chain` | the 5 shipped modifiers in order, `chance 2400`, `y -1` |
| `shipped_modifier_lists_exactly_the_shipped_chains` | 11 ids, each a shipped placed feature, `step surface_structures`, the mod's biome tag |
| `no_shipped_file_names_a_type_the_pin_cannot_decode` | every `"type"` in all 29 JSON files under `data/` is `minecraft:`/`horizon:`/`neoforge:add_features` — the stop condition, machine-checked |
| `shipped_features_use_26_3_flat_config` | 26.3's flat shape: no `config` wrapper, `templates` at the root (the first in-game defect, pinned) |
| `shipped_features_wrap_the_template_in_a_weighted_entry` | each `templates` entry is `{"data": {…}, "weight": 1}` (the second in-game defect, pinned) |
| `blocked_families_name_their_missing_symbol` | 10 families report `blocked(no FeatureType registration for …)` |

The suite was watched red first, twice over: the compile-time-invisible defects showed up
as assertion failures on the first run (`one template` 13 ids because the processor states
are ids too; `chance` empty because it is a number; `features` empty because it is an
array) until the JSON scanner was fixed; and the two shape defects the in-game leg found
were each pinned by a test written **before** the fix, watched red, then made green. `cargo test` runs on the host:
`src/runtime.rs` is plain Rust with no `mod_api` types, and `src/lib.rs` is the empty
`impl Hooks` the format needs (this port has no hook to implement — worldgen places the
features, not a callback).

## Verification

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-port

Every compile ran inside a `ports/tools/build-slot.sh` lease with `BUILD_LOCAL=1` (the
27 MB `.horizon/sdk` in the port makes the automatic forward pointless), `CARGO_INCREMENTAL=0`,
`TMPDIR=$PWD/target/tmp`, no `--target-dir`. Logs:
`ports/_shared/evidence/yungsextras/`.

| Step | Command | Result | Evidence |
|---|---|---|---|
| carry | `python3 tools/carry.py` | 199 files from the jar (198,183 B, sha256 `0cd26474…`) | — |
| carry check | `python3 tools/carry.py --check` | **199/199 byte-identical** (`carry=130`, `data=68`, `license=1`) | this run |
| worldgen regenerate | `python3 tools/gen_worldgen.py` → `--check` | **23/23 match** (11 arches) | this run |
| format | `cargo fmt --check` (**not** `--all`) | exit 0 | `sdk-fmt.log` |
| lints | `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** | `sdk-clippy.log` |
| tests | `cargo test --offline` | **11 passed; 0 failed** (0 doc-tests) | `sdk-test.log` |
| package | `rm -f Cargo.lock && cargo horizon-mod build` | `SDK 0b14f8a (build 0b14f8ac…ca4) in ./.horizon/sdk` / `Built ./target/horizon-mod/yungsextras.hmod` | `sdk-build.log` |
| second build | the same, again | `cmp` identical, same sha256 | `sdk-build-second.log`, `sdk-sha256.log` |
| registry check | `cargo horizon-mod check yungsextras.hmod` | **EXIT 0** (verbatim below) | `sdk-check.log` |
| fits | `cargo horizon-mod fits yungsextras.hmod --build nightly` | `0b14f8a  made for`, **EXIT 0** | `sdk-fits.log` |
| runtime untouched | `unzip -p yungsextras.hmod src/runtime.rs \| sha256sum` | `1a3c7359…c3fb44` = `src/runtime.rs` | `sdk-sha256.log` |
| clean-target re-run | `rm -rf target` then `cargo test --offline` | **11 passed**, 0 failed, from scratch (`wall 0:37.28`) | `sdk-test-final-clean-target.log` |
| in game, modded | `launcher-game.sh run yungsextras` | `PASS: …` + `E2E EXIT:0` | `yungsextras-e2e/e2e-launcher.log` |
| in game, control | `GAME=$CONTROL_GAME … bash tools/e2e.sh` | `FAIL: … placed nothing` + `E2E EXIT:1` | `yungsextras-e2e/e2e-launcher-control.log` |
| in game, selftest | `SELFTEST=1 …` | `FAIL: SELFTEST: the false claim failed as required` + `E2E EXIT:1` | `yungsextras-e2e/e2e-launcher-selftest.log` |
| e2e gate | `check-e2e-logs.py yungsextras-e2e --strict` | `logs=3 ok=3 missing-exit=0 bad-exit=0`, exit 0 | this run |

```
$ cargo horizon-mod check yungsextras.hmod
yungsextras 0.2.0 (native-mod, format native-1/0b14f8acfd97fa2c750e42795249dcc981178ca4/e59da9094f0c2fdda6c627fe9eff22dec6a906f0, for 26.3)
  70404 bytes, SHA-256 28da290a7bff9efe572e46dc89394b8f178f027842f29a0f29ebdc9160f83b5f, unsigned
  native source: unsandboxed; not executed by the registry check. Compile and test against the exact pinned Horizon and Mixins revisions before review.

$ cargo horizon-mod fits yungsextras.hmod --build nightly
YUNG's Extras:
0b14f8a  made for
```

### Package

`yungsextras.hmod` — **70,404 B**, SHA-256
`28da290a7bff9efe572e46dc89394b8f178f027842f29a0f29ebdc9160f83b5f`, **99 entries**:
`horizon-mod.toml`, `Cargo.toml`, `LICENSE` (7,817 B, the LGPL-3.0 text the jar ships),
`LICENSE-NOTICE.md`, `README.md`, `src/lib.rs`, `src/runtime.rs`, `uses.json`, **91
`data/` files** (62 templates + 3 loot + 3 tags + 11 features + 11 placed features + 1
biome modifier). Built **twice with identical bytes** — and the same bytes are what the
launcher compiled into the game the e2e ran against (`native-0b14f8a-28c4599a63dd`).
No `Cargo.lock`, no `tools/`, no `.horizon/`.

### In game — measured 2026-11-18 (launcher `0.2.78`, Nightly `0b14f8a`)

`ports/tools/launcher-game.sh run yungsextras` compiled this package into a game at the
SDK pin and ran `tools/e2e.sh` in a build slot. Three legs, all through
`ports/tools/build-slot.sh` (logs in `ports/_shared/evidence/yungsextras-e2e/`):

| Leg | Command | Result |
|---|---|---|
| modded | `launcher-game.sh run yungsextras` | `PASS: 62/62 templates read; the swamp arch feature places with its marker replaced and its leg filled to the ground; a carried desert well places by hand and its feature id places nothing` + `E2E EXIT:0` |
| control | `GAME=$CONTROL_GAME build-slot.sh run … bash ports/yungsextras/tools/e2e.sh` | `FAIL: yungsextras:desert/misc/chillzone placed nothing: the template did not read` + `E2E EXIT:1` |
| selftest | `SELFTEST=1 …` (the false claim) | `FAIL: SELFTEST: the false claim failed as required (a vanilla template left '')` + `E2E EXIT:1` |

`python3 ports/tools/check-e2e-logs.py yungsextras-e2e --strict` → `logs=3 ok=3
missing-exit=0 bad-exit=0`, exit 0.

What the run **measured**, verbatim from the log:

```
62/62 templates placed at least one block
arch body: minecraft:chiseled_stone_bricks,minecraft:cracked_stone_bricks,minecraft:mossy_stone_brick_stairs,minecraft:mossy_stone_bricks,minecraft:stone_brick_slab,minecraft:stone_brick_stairs,minecraft:stone_bricks
leg column (y 77..79): minecraft:cracked_stone_bricks,minecraft:mossy_stone_bricks
well_lg by hand: 251 blocks; its feature: 0 blocks
feature reply: {"chat":["Can't find element 'yungsextras:desert/wells/desert_well_sm' in registry 'minecraft:worldgen/feature'","...rt_well_sm 0 95 0<--[HERE]"],"ok":true}
no yungsextras worldgen error in the log
```

- All **62 carried templates** are readable by the game's own template reader and place
  (`/place template yungsextras:<path>`), so the whole content set is delivered, not just
  the shipped family.
- The **swamp arch places through its shipped descriptor**: `/place feature
  yungsextras:swamp/arches/swamp_arch_0` runs the same configured-feature path the biome
  modifier feeds at generation, the arch body carries the weighted brick/stairs picks,
  **no `gray_stained_glass` marker survives**, and the leg is stone bricks down through
  the air gap to the shelf — the pillar processor ran.
- The **ten carried families are carried but not placed**: `well_lg` places 251 blocks by
  hand and the matching feature id answers *"Can't find element … in registry
  'minecraft:worldgen/feature'"* and places nothing. That is the `blocked(no FeatureType
  registration …)` record, measured rather than argued.

What it **cannot** prove, stated exactly:

- **A generated (biome-placed) arch.** Its chain is `rarity_filter 2400` in swamp biomes,
  so a short run does not meet one; `/place feature` runs the same descriptor and the
  same processors, but the biome modifier → feature-sorter → decoration path is not
  exercised by this run. The biome modifier's own shape is checked statically
  (`shipped_modifier_lists_exactly_the_shipped_chains`, and the 26.3 biome-modifier
  reader's rules in `mod_content_biomes.rs`).
- **That a mod-defined feature type exists.** It does not: the arches are data naming
  *vanilla's* `minecraft:template`. Nothing here tests a `yungsextras:` feature type.
- **The `y`-offset and centring against upstream's own output.** The arch lands on the
  floor by construction (`heightmap` → `offset y:-1` → the template's base row replaces
  the top solid block); there is no NeoForge 1.21.1 oracle on this box to diff against.

## Defects the in-game leg caught (both were mine, both fixed)

The first two runs of this e2e were red, and both failures were in the shipped data, not
in the harness — preserved as evidence
(`ports/_shared/evidence/yungsextras-e2e/game-log-run1-feature-config-nesting.log`):

1. **`config` was not unwrapped.** The first generator wrote the 1.21.1 shape
   `{"type":"minecraft:template","config":{"templates":[…]}}`. The game said, for all 11
   arches: `Horizon: 11 placed features cannot run and will be skipped` /
   `yungsextras:swamp/arches/swamp_arch_0: invalid type: null, expected a sequence at line
   1 column 4` (the decoder read `templates` at the root, got null). Fixed by emitting
   26.3's flat form; pinned by the test `shipped_features_use_26_3_flat_config`.
2. **The template list was not a weighted list.** With the flat form the game said
   `invalid world generation field: data`: `WeightedList::decode` requires every entry as
   `{"data": <payload>, "weight": n}`. Fixed by wrapping the template payload; pinned by
   `shipped_features_wrap_the_template_in_a_weighted_entry`.

A third red run was the **harness**: the counterfactual leg cleared from `y=78` while the
leg fills down to `y=77`, so it read the arch's own leg and the `SELFTEST` "false claim"
held. Cleared from `y=74`; the selftest now fails at the intended assertion. It is
recorded here because a selftest that passes for the wrong reason is the exact failure
this gate exists to prevent.

## Evidence-only parity slice — the placed arch's blocks (2026-11-25)

**Skills:** superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review,rust-port

**Route (manifest checked first).** `horizon-mod.toml` is a **native mod** pinned to
`horizon = 0b14f8ac…` / mixins `e59da909…`; the wave pin is `0a875da…` and the current
`ports/tools/launcher-game.sh` has `SDK_PIN=0a875da…`, so its `check_pins` refuses this
manifest (exit 5). The pin is **not** changed: the leg uses that tool's previously exported
launcher game (`~/.cache/horizon-e2e/0b14f8a/yungsextras/`), whose embedded
`horizon-native-mods/yungsextras/horizon-mod.toml` is byte-identical to this tree's
(sha256 `884bf76e…c73a`), with the pin-matched Nightly resources through
`RES`/`HORIZON_RES` (`…/versions/nightly-2026-11-18-0b14f8a/.local/horizon-client/26.3`,
which has `block-tags.json`; the default prepared root does not). Both build and game
legs run through `ports/tools/build-slot.sh` as foreground, blocking leases. No fresh
native build was attempted, so the SDK-runtime outage does not apply to this leg.

**Gate before coding.** The static command root is
`horizon/crates/horizon-client/src/game/commands/place.rs:82-104` (`placeFeature`);
the live probe `tools/probe-feature-gate.sh` on the launcher game answered verbatim
`{"chat":["Placed \"yungsextras:swamp/arches/swamp_arch_0\" at 16, 80, 0"],"ok":true}`
and `ctl blocks` read back 15 body / 6 leg blocks — `/place feature` and the parsed
block read are both exercisable in game. Evidence: `e2e-feature-gate.log`.

**Red, then green, then counterfactual** — `tools/e2e-feature-blocks.sh`, all logs in
`ports/_shared/evidence/yungsextras-e2e/`:

| Leg | Verbatim verdict | `EXIT:` |
|---|---|---|
| `e2e-feature-blocks-control.log` (unmodified game) | `FAIL: place feature did not run ('Can't find element 'yungsextras:swamp/arches/swamp_arch_0' in registry 'minecraft:worldgen/feature'')` | 1 |
| `e2e-feature-blocks.log` (modded) | `parsed arch body: 15 blocks, 0 non-brick, 0 marker, top='minecraft:chiseled_stone_bricks'` / `parsed arch leg:  6 blocks, 0 non-brick` / `PASS: /place feature placed the arch; 15 parsed body blocks (0 markers, 0 foreign), 6 parsed leg blocks; the counterfactual leg was not run in this invocation` | 0 |
| `e2e-feature-blocks-counterfactual.log` (vanilla skull template) | `vanilla template leg blocks (raw): {"blocks":[],"counts":{},"from":[14,77,0],"to":[18,79,0]}` / `counterfactual: the vanilla template left 0 stone-brick blocks under it` | 0 |
| `e2e-feature-blocks-selftest.log` (inverted false claim) | `FAIL: SELFTEST: the false claim failed as required (a vanilla template left 0 stone-brick blocks in the leg)` | 1 |

The assertion can fail in three independent ways: the feature id is absent (control),
the body contains a marker or a foreign block, or the filled-down leg disappears
(vanilla counterfactual). Both raw `ctl blocks` replies are kept in the green log.

Two harness defects were found and fixed while writing this leg: the `ctl command`
reply's chat text contains **escaped** quotes (`Placed \"…\"`), so the first green run
failed on a literal string match; and the first PASS line claimed the counterfactual
had run in an invocation where it had not. Both were corrected before the legs above
were re-run.

**Package unchanged (evidence-only).** `yungsextras.hmod` is still **70,404 B**, sha256
`28da290a7bff9efe572e46dc89394b8f178f027842f29a0f29ebdc9160f83b5f`, **99 entries**;
manifest and `Cargo.toml` still say `0.2.0`. No repack, no version bump, no
`[[versions]]` record, no registry/PR call. `verify-sdk-package.py yungsextras` →
`1/1 package(s) verified`; `check-e2e-logs.py yungsextras-e2e --strict` →
`logs=8 ok=8 missing-exit=0 bad-exit=0`.

**Second-build `fits` is unavailable this slice, not green.** The inherited
`sdk-fits.log` has the one line at the package's own pin (`0b14f8a  made for`,
`FITS_EXIT:0`). A fresh `cargo horizon-mod fits yungsextras.hmod --build
0a875da91dbb0fdcb7ba8c42c11341aa229af51a` was attempted inside a slot and exited **2**:
`error: game build 0a875da… has no signed SDK (release sdk-0a875da…): … status code 404`
(`sdk-fits-other.log`) — the GitHub outage in `var/autopilot/SDK-OUTAGE.md`. The package
bytes are unchanged, so this does not weaken the inherited gate; it is recorded rather
than silently omitted.

### Coverage table (jar family → in-game coverage)

| Family (jar `type`) | Coverage |
|---|---|
| `yungsextras:swamp_arch` (11 templates) | **tested** — `e2e-feature-blocks` gate/parsed blocks: 15 body blocks, 0 `gray_stained_glass`, 0 non-brick, 6 filled leg blocks; control/counterfactual/selftest red. **The biome-decoration path is now tested too** (2026-11-25 slice below): `/pregen` generated a real arch at `-1127,67,-487` (12 body bricks, 0 markers, 6 leg bricks) through biome modifier → feature sorter → decoration, with the unmodded game at 0/0/0 and the inverted selftest red. |
| `yungsextras:swamp_double_arch` (22) | `blocked(no FeatureType registration for yungsextras:swamp_double_arch)` |
| `yungsextras:swamp_cubby` (8) | `blocked(no FeatureType registration for yungsextras:swamp_cubby)` |
| `yungsextras:swamp_pillar` (3) | `blocked(no FeatureType registration for yungsextras:swamp_pillar)` |
| `yungsextras:swamp_church` (1) | `blocked(no FeatureType registration for yungsextras:swamp_church)` |
| `yungsextras:swamp_ogre` (1) | `blocked(no FeatureType registration for yungsextras:swamp_ogre)` |
| `yungsextras:desert_well` (9) | `blocked(no FeatureType registration for yungsextras:desert_well)` — its `well_lg` template places 251 blocks by hand (`e2e-launcher.log`), its feature id places none |
| `yungsextras:desert_obelisk` (4) | `blocked(no FeatureType registration for yungsextras:desert_obelisk)` |
| `yungsextras:desert_ruins_0` (1) | `blocked(no FeatureType registration for yungsextras:desert_ruins_0)` |
| `yungsextras:desert_giant_torch` (1) | `blocked(no FeatureType registration for yungsextras:desert_giant_torch)` |
| `yungsextras:desert_chillzone` (1) | `blocked(no FeatureType registration for yungsextras:desert_chillzone)` |
| 62 carried `.nbt` templates | **tested** — all 62 `/place template`d with ≥1 block (`e2e-launcher.log`) |
| 3 desert loot tables, 3 biome tags | carried byte-identically; no in-game loot/tag assertion yet (not a feature family) |

## Gaps

1. **RESOLVED 2026-11-25 (evidence-only slice below).** The biome decoration path is now
   proven in game: `/pregen start 800 circle <located swamp>` generated a real arch that
   was found in the saved region files and read back with `ctl blocks` (12 body bricks,
   0 markers, 6 leg bricks), with the unmodded game at 0/0/0 and an inverted selftest
   `EXIT:1`. The earlier `/place feature` proof remains as the direct-feature leg.
2. **Six families place nowhere (updated 2026-12-15).** `swamp_pillar`,
   `swamp_cubby`, `swamp_double_arch` and `swamp_church` now place through
   registered `FeatureType`s (see the slices below); the other six templates
   are `/place template`-able and a hand-placed `well_lg` is measured at 251
   blocks, but nothing generates them. Recorded as
   `blocked(no FeatureType registration for yungsextras:<family>)` in
   `blocked()` and in these notes; for ogre the resume condition is the same
   placer shape gated per family, for the desert families their own
   radius/sand/depth/computed-id semantics. `rng_initializer` still has no
   placement-modifier registration at the pin and is dropped from shipped
   chains.
3. **No `rng_initializer`, no offset-block terrain checks** (deviations 1 and 2).
4. **The wells' markers stay glass.** Their `brown`/`yellow_stained_glass` markers are
   replaced by `DesertWellProcessor` (suspicious sand + the mod's archaeology table); a
   `/place template` of a well leaves them as glass. The loot tables ship so a future
   slice can express the processor.
5. **No diagnostics.** The SDK exports no logger and a native mod may not add a crate;
   this port has nothing to log.
6. **`side = both`** because the content and the worldgen it feeds belong to the server,
   and an integrated server belongs to the client installation.

## Traps new to this port

1. **A 26.3 configured feature is flat, and a template list is a weighted list.** Both
   bit in game before they bit anywhere else. `{"type":…,"config":{…}}` loads and never
   decodes (*"invalid type: null, expected a sequence"* — `TemplateFeature` reads
   `templates` at the root), and a bare `{"id":…}` entry decodes as *"invalid world
   generation field: data"* (`WeightedList::decode` wants `{"data":…,"weight":n}`). The
   campaign's own carry documents the first rule (`horizon-port-pack/src/upgrade/
   features.rs`), which is where to look before writing a configured feature by hand.
2. **26.3 renamed the folder.** `worldgen/configured_feature/` is the 26.2 name;
   `WORLDGEN_BUNDLES` (`mod_content.rs:1899-1909`) reads `worldgen/feature/` first and
   keeps `configured_feature` as an alias. The port writes `feature/` so the tree says
   what 26.3 calls it; a carry that copies the jar's path still loads through the alias.
3. **A dangling feature type is not fatal here — measured.** The first red run printed
   `Horizon: 11 placed features cannot run and will be skipped` and one line per arch, and
   the world still loaded. So a green game proves nothing about a dangling type; the gate
   has to be static (`no_shipped_file_names_a_type_the_pin_cannot_decode`) **and** the
   in-game leg has to assert the feature *places*, not merely that the game starts.
4. **`/place template` and `/place feature` write on the next server tick.** A `ctl
   blocks` read in the same tick sees the empty box (measured: "Loaded template … at 0,
   95, 0" and zero blocks). The e2e waits one tick after each placement; the first version
   did not and reported 62 failures that were all the harness.
5. **`heightmap` is one block above the mod's origin.** `getFirstAvailable` is the first
   **free** height; the mod centres on the **topmost non-air** block. A naive
   `minecraft:template` carry floats every piece by one; `minecraft:offset y:-1` fixes it.
6. **A template is not a structure.** `data/<ns>/structure/**.nbt` needs no structure
   definition, no set and no pool — the content root moves it into the worldgen overlay
   and `/place template <ns>:<path>` reads it (measured: all 62 place in a launcher build).
   That is the only player-facing surface left when the feature type is missing, and it is
   worth carrying the whole set for.
7. **YUNG's markers ship inside the templates.** A "just place the template" family
   leaves `gray_stained_glass` legs and `green_candle` placeholders in the world.
   `horizon:yung_pillar` + `horizon:pick` are the exact data processors for them, and
   `horizon:pick`'s `below` bounds are cumulative in list order — the same draw as
   YUNG's `BlockStateRandomizer`, so the weights transfer verbatim (0.45/0.45, 0.6).
8. **A counterfactual must clear the whole column it reads.** The leg fills down to
   `y=77`; a clear that starts at `y=78` leaves the previous arch's leg in place, and the
   `SELFTEST` "false claim" held for the wrong reason. Clear below the deepest block the
   previous placement wrote (here `y=74`).
9. **`BUILD_LOCAL=1` on every step.** The SDK tree inside the port is 27 MB; the slot
   runner's automatic forward would sync it to the far box for a build that takes
   seconds locally (the same finding as `bellsandwhistles` and `chisel`). The SDK was
   copied from `ports/bellsandwhistles/.horizon` (same pin, gitignored), so no step
   needed the network.
10. **The packer packs `horizon-mod.toml`, `assets/`, `data/`, `Cargo.toml`, `src/`, the
    root `LICENSE`/`LICENSE-NOTICE.md`/`README.md` and `uses.json`, and nothing else.**
    `tools/` is tolerated and ignored, so the unshippable worldgen lives under
    `tools/carry/`; a new top-level `carry/` would be refused as an unexpected package
    path (the `bellsandwhistles` trap 1, same shape).
11. **The launcher leg is not a build-slot e2e.** `build-slot.sh e2e` runs the retired
    `tools/horizon.py build`; use `launcher-game.sh run <mod>`, or the two-step
    `eval "$(launcher-game.sh env <mod>)"` + `build-slot.sh run --step e2e -- bash
    ports/<mod>/tools/e2e.sh` for the control leg (the script's `GAME` must be overridden
    *after* the `eval`, because `env` prints the modded path).

## Changelog (0.2.0)

> **0.2.0 — first publication, as an SDK `.hmod`.** There is no earlier submission of
> this port to supersede. Horizon's mod-API merge (launcher ≥ 0.2.70) retired `.hnmod`,
> so the port ships as one flat package (mod API `0.2`) built against SDK `0b14f8a` /
> mixins `e59da90` for 26.3, under **LGPL-3.0-only** with the complete corresponding
> source (this directory) and the licence text inside the package.
>
> It carries YUNG's Extras' **62 structure templates** and their desert loot tables and
> biome tags, and it **places the swamp arch family** — 11 ruined stone-brick arches in
> swamp biomes at the mod's rarity, with the mod's own marker processing (the gray-glass
> leg becomes weighted mossy/cracked stone bricks and runs down to the ground; stone
> bricks and stairs take the mod's 45/45/10 and 60/40 weights). It places them through
> vanilla's `minecraft:template` feature, because this pin has **no way for a mod to
> register a feature type**: `yungsextras:swamp_arch` and the mod's
> `yungsextras:rng_initializer` placement modifier cannot be named at 26.3.
>
> **The other ten families are carried, not placed**: the desert wells, obelisks, ruins,
> giant torch and chillzone, and the swamp double arches, pillars, cubbies, church and
> ogre. Their templates are in the package and every one can be placed by hand with
> `/place template yungsextras:<path>`; nothing generates them. Their placement is
> recorded as `blocked(no FeatureType registration for yungsextras:<family>)`, and the
> mod's own placement chains are kept byte-identical in the port's `tools/carry/` for the
> slice that resumes them.
>
> Known deviations from upstream: the arches' placement chain drops
> `yungsextras:rng_initializer` (adds `minecraft:offset y:-1` to keep the arch on the
> ground), the mod's two block-offset terrain checks cannot be expressed, and the ten
> carried families generate nowhere.
>
> **Verified in game** (launcher `0.2.78`, Nightly `0b14f8a`, 2026-11-18): all **62**
> templates read and place by hand; `/place feature yungsextras:swamp/arches/swamp_arch_0`
> places the arch with **no `gray_stained_glass` marker left** and its leg filled down to
> the ground through a four-block air gap; the carried families' feature ids are refused by
> the registry (`Can't find element … in registry 'minecraft:worldgen/feature'`) while
> their templates place 251 blocks by hand. `PASS` + `E2E EXIT:0`; the same command on the
> unmodified game fails at the first template (`E2E EXIT:1`), and `SELFTEST=1` fails at the
> false claim (`E2E EXIT:1`). The biome-placed arch is not asserted (rarity 2400 — see
> Gaps). Two packaging-shape defects in this port were found by that run and fixed before
> publication (see "Defects the in-game leg caught").

## Evidence-only slice — the biome-decoration chain (2026-11-25)

**Skills:** superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (loaded; no Rust change in this evidence-only slice)

**Route (manifest checked first).** `horizon-mod.toml` is a **native mod** pinned to
`horizon = 0b14f8acfd97fa2c750e42795249dcc981178ca4` / mixins `e59da909…`, while the
wave pin is `0a875da91dbb…` and `launcher-game.sh` has `SDK_PIN=0a875da…`; its
`check_pins` refuses this manifest (exit 5). **The pin is not changed.** This leg uses
the byte-identical exported launcher game at
`~/.cache/horizon-e2e/0b14f8a/yungsextras/` (its `native-mods.json` names
`yungsextras 0.2.0`, horizon `0b14f8ac…`, mixins `e59da909…`) and the unmodded
control game at `~/.cache/horizon-e2e/0b14f8a/control/`, both with the pin-matched
Nightly `2026-11-18-0b14f8a` 26.3 root (`RES`/`HORIZON_RES`, which has
`block-tags.json`). No fresh native build was attempted, so the SDK-runtime outage
does not apply. Every leg ran through `ports/tools/build-slot.sh` as a foreground,
blocking lease; `BUILD_LOCAL=1` per step.

**Gate before coding.** `tools/probe-decoration-gate.sh` launched the exported game
with `--pregen` and printed the raw replies (`e2e-decoration-gate.log`, `EXIT:0`):

```
REPLY locate: {"chat":["The nearest minecraft:swamp is at [-746, 71, -608] (979 blocks away)"],"ok":true}
REPLY pregen-status: {"chat":["No pregeneration is running"],"ok":true}
REPLY forceload-query: {"chat":["No force loaded chunks were found in minecraft:overworld"],"ok":true}
REPLY help-pregen: {"chat":["/pregen start <radius> [square|circle]","/pregen pause","/pregen continue","/pregen cancel","/pregen status"],"ok":true}
```

So a forcing route **exists**: `/locate biome minecraft:swamp` + `/pregen start`
(generation in vanilla's decoration order). No `blocked(no-decoration-force-command)`.

**Red, green, differential, selftest** — `tools/e2e-decoration.sh` with
`tools/find-generated-arch.py` (harness-only: it scans the SAVED region files for a
chunk whose palette contains the distinctive crown `chiseled_stone_bricks`; every
assertion is made in game with parsed `ctl blocks`). All logs in
`ports/_shared/evidence/yungsextras-e2e/`:

| Leg | Verbatim verdict / measurement | `EXIT:` |
|---|---|---|
| modded (`e2e-decoration.log`) | `PASS: generated arch at -1127,67,-487: 12 body bricks (>=8), 0 markers (=0), 6 leg bricks (>=3)` | 0 |
| unmodded control (`e2e-decoration-control.log`) | `PASS: unmodded game at the generated arch's coordinates: 0 body bricks, 0 markers, 0 leg bricks (all 0)` | 0 |
| inverted selftest (`e2e-decoration-selftest.log`) | `FAIL: SELFTEST: the false claim failed as required (unmodded game left 0 stone-brick body blocks, expected >=8)` | 1 |

The modded leg first located a swamp (`[-753, 63, -605]`), then
`Pregenerating 7845 chunks of minecraft:overworld: a circle of radius 800 around -753 -605`;
the biome modifier added the 11 arch chains to a `surface_structures` step; 6 candidate
chunks had a chiseled-stone-brick palette entry and the second one
(`-1127,67,-487`) satisfied all three parsed assertions. Its raw body reply carried
`minecraft:chiseled_stone_bricks ×1`, mossy/cracked/plain bricks and slabs/stairs, **no**
`gray_stained_glass`; the raw leg reply carried six filled stone-brick-family blocks.
The unmodded game at the *same* coordinates read only water (5 body, 15 leg), i.e. 0
for each asserted family — so the assertion can fail in three independent ways
(feature not in the biome, marker survives, or leg not filled down).

One harness defect was found and fixed while writing this leg: the first control
invocation omitted `CONTROL=1`, so it re-ran the modded-style generation on the
unmodded game and correctly failed (`FAIL: no generated arch with >=8 body bricks, 0
markers and >=3 leg bricks in 3 candidate chunks`, `EXIT:1`). Re-run with the flag it
answered the intended differential above. The earlier `ctl blocks` shape (5×6×1 body
topped by the crown, three-row leg) is reused verbatim from the `/place feature` leg.

**Package unchanged (evidence-only).** `yungsextras.hmod` is still **70,404 B**, SHA-256
`28da290a7bff9efe572e46dc89394b8f178f027842f29a0f29ebdc9160f83b5f`, **99 entries**;
manifest and `Cargo.toml` still say `0.2.0`. No repack, no version bump, no
`[[versions]]` record, no registry/PR call. `verify-sdk-package.py yungsextras` →
`1/1 package(s) verified`; `check-e2e-logs.py yungsextras-e2e --strict` →
`logs=12 ok=12 missing-exit=0 bad-exit=0`, exit 0.

**`fits` at the other build is unavailable this slice, as before.** The inherited
`sdk-fits.log` has the one line at the package's own pin (`0b14f8a  made for`,
`FITS_EXIT:0`); a fresh `cargo horizon-mod fits … --build 0a875da…` was already
measured exit 2 (`… has no signed SDK … 404`, `sdk-fits-other.log`, GitHub outage in
`var/autopilot/SDK-OUTAGE.md`). The bytes are unchanged, so the inherited gate stands.

**What it still cannot prove:** the generated arch's *exact position and variant draw*
against a NeoForge 1.21.1 oracle (none on this box), and the ten carried families (still
`blocked(no FeatureType registration …)`). The `rng_initializer` deviation and the two
omitted terrain checks are unchanged.

## Recut slice — 0b14f8a to 7ec3f5b, version 0.2.1 (2026-12-15)

**Skills:** superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review,rust-port

Recut-only slice (oldest-untouched queue repopulation): no behaviour change, no scope
growth. Evidence in `ports/_shared/evidence/yungsextras/repin-7ec3f5b/` (gate log
written before any leg ran) plus canonical copies in
`ports/_shared/evidence/yungsextras-e2e/` named `*-7ec3f5b-recut*.log`.

**Queue and placement.** `build-slot.sh status` first: 5/5 local slots running, 9-17
waiting, no yungsextras orphan lease to adopt. Tier R: compile steps forwarded first
with `BUILD_LOCAL` unset and bare PATH (`cargo horizon-mod`); launcher forwarded
attempt logged (`EXIT:127`, relative-path class), then scoped-local proof legs with
`HORIZON_LAUNCHER_OVERRIDE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite/ports/_shared/bin/launcher-pinbuilt-7ec3f5b/horizon-launcher`
(override line in `launcher-build.log`; game `native-7ec3f5b-583e67d29f25`,
yungsextras 0.2.1, left_out=[]).

**Repin audit first (logged before any edit, `repin-audit.log` EXIT:0).** Crosses two
retired pins 0b14f8a -> 11cd443 (not built) -> 7ec3f5b46c2cd06bff377e8080bffef3e7edff19.
Section census: hooks 749->819->854, traits 215->231->244, handles 1765->1930->2031,
functions 63->68->70, types 1647->1834->1934, behaviours 2->3->3, macros/parts/
capabilities unchanged; **0 removals in every section on both hops**. All 7 frozen
`uses.json` entries present-identical (same hash) at all three pins
(`capability:registries`, `handle:Config::new`, `macro:horizon_mod`, `trait:Hooks`,
`type:Config`, `type:Config.kind`, `type:ConfigKind`); none changed or absent.
Enumerated breaking subset touched: **none** — no uses hits for `entity_inside`,
`living_breathe` [air,max], `server_list_ping` address v2,
`Block.scaffolding_collision`/`attachment_direction`, `GeneralEntityCategory`
variants, `SceneBlock.light`, `SpecialModelPart.item_transform`, PoseOp Rotate, or
Datapack List/Object. Indirect exposure only: `type:Block` and `handle:Block::new`
hashes identical at all pins; `SceneBlock`/`SpecialModelPart` type hashes identical
(additive `with_light`/`with_item_transform` handles unused). Newly present at
7ec3f5b and absent at both retired pins: `trait:FeatureType` and
`handle:Registrar::register_feature_type` — untouched by the frozen uses and out of
recut scope (see Next slice). Verdict: **runtime carry-over, no glue adaptation**.
Registry main verified via GitLab API (project 89912220): ours
(`owners=["AdLf0208"]`), kind native-mod, only version 0.2.0
(sha256 28da290a...b5f, matches frozen bytes); bump target 0.2.1 unused; no open MR.

**Manifest flip (recorded).** `horizon-mod.toml` sha256
884bf76e...c73a -> ee7c4c3e...cb61: version 0.2.0->0.2.1, `[native] horizon`
0b14f8ac... -> 7ec3f5b46c... (mixins unchanged e59da909...). `Cargo.toml` version
0.2.0->0.2.1. Stale `.horizon/sdk` restaged from `ports/_shared/sdk/7ec3f5b/` via
`repin-port.sh --bump patch --apply`. `src/lib.rs` (01b1c50e...) and `src/runtime.rs`
(1a3c7359...) byte-identical before and after; `verify-sdk-package.py` confirms the
packed runtime is byte-identical to the tree.

**Package before/after.** Before: 0.2.0, 70,404 B, sha256
`28da290a7bff9efe572e46dc89394b8f178f027842f29a0f29ebdc9160f83b5f`, 99 entries.
After: **0.2.1, 70,404 B, sha256
`27d5287576f9675f1905ee568e23a9f8a9007403a969102241164b7d9ff0eb01`, 99 entries**,
rebuilt byte-identical x2 forwarded (same sha256 both builds; no Cargo.lock packed).

**Ladder (forwarded first, bare PATH).** Unit 11 passed, 0 failed (`sdk-test.log`);
clippy 0 warnings; `cargo fmt -- --check` clean; build x2 byte-identical; check
`yungsextras 0.2.1 (native-mod, format native-1/7ec3f5b.../e59da90..., for 26.3)`
70404 bytes EXIT:0; fits full-hash `7ec3f5b  made for` EXIT:0;
`verify-sdk-package.py yungsextras` 1/1 verified EXIT:0. No scoped-local compile step
was needed.

**Full existing scenario re-proven on the new bytes** (legs stated in
`gate-recut.log` before running; every leg first attempt, no flakes, assertions
never weakened; `--headless`, so no visual claim):

| Leg | Parsed evidence | EXIT |
|---|---|---|
| `e2e.sh` default | 62/62 templates placed; arch body chiseled/cracked/mossy/slab/stairs stone-brick family, 0 gray_stained_glass; leg y77..79 cracked+mossy; `well_lg by hand: 251 blocks; its feature: 0 blocks`; feature reply `Can't find element 'yungsextras:desert/wells/desert_well_sm' in registry 'minecraft:worldgen/feature'`; no worldgen error in log | 0 |
| `e2e.sh` control (unmodded) | `FAIL: yungsextras:desert/misc/chillzone placed nothing: the template did not read` | 1 |
| `e2e.sh` SELFTEST=1 | `FAIL: SELFTEST: the false claim failed as required (a vanilla template left '')` | 1 |
| `e2e.sh` COUNTERFACTUAL=1 | vanilla fossil/skull_1 left '' under arch origin (0 stone-brick leg) | 0 |
| `e2e-feature-blocks.sh` default | reply parsed `Placed "yungsextras:swamp/arches/swamp_arch_0" at 16, 80, 0`; body 15 blocks, 0 non-brick, 0 marker, top chiseled_stone_bricks; leg 6 blocks, 0 non-brick | 0 |
| `e2e-feature-blocks.sh` COUNTERFACTUAL=1 | vanilla leg raw blocks [] (0 stone-brick) | 0 |
| `e2e-feature-blocks.sh` SELFTEST=1 | `FAIL: SELFTEST: the false claim failed as required (a vanilla template left 0 stone-brick blocks in the leg)` | 1 |
| `e2e-feature-blocks.sh` control | `FAIL: place feature did not run ('Can't find element 'yungsextras:swamp/arches/swamp_arch_0' in registry 'minecraft:worldgen/feature'')` | 1 |
| `e2e-decoration.sh` default | locate swamp [-748,66,-610]; pregen 7845 chunks radius 800; 6 candidate chunks, first two rejected by parsed counts (1 body brick / 0 leg bricks), third at -1127,67,-487: 12 body bricks, 0 markers, 6 leg bricks via ctl find-block crown deltas | 0 |
| `e2e-decoration.sh` CONTROL=1 | unmodded at -1127,67,-487: body 5 blocks 0 stone-brick, leg 15 blocks 0 stone-brick (0/0/0) | 0 |
| `e2e-decoration.sh` SELFTEST=1 | `FAIL: SELFTEST: the false claim failed as required (unmodded game left 0 stone-brick body blocks, expected >=8)` | 1 |

Coverage rows are unchanged in behaviour and now re-proven at 7ec3f5b: swamp_arch
(tested, /place feature + biome decoration), 62 templates (tested), ten carried
families (blocked, template places by hand / feature id refused), 3 loot tables and
3 biome tags (carried byte-identically, no in-game loot/tag assertion — unchanged).

**Deviations:** none added. Existing deviations stand (no rng_initializer, no
offset-block terrain checks, flags 3, ten families carried not placed, forge/
biome-modifier copies not shipped). No upstream defect found in this slice.

### Changelog (0.2.1)

> **0.2.1 — recut at Horizon 7ec3f5b (launcher 0.2.109 pin-built proof legs), no
> behaviour change.** Rebuilt byte-identical twice from the unchanged sources
> (src/runtime.rs and src/lib.rs untouched) with the `[native] horizon` pin flipped
> from 0b14f8a to 7ec3f5b46c2cd06bff377e8080bffef3e7edff19 and version bumped
> 0.2.0 to 0.2.1. The full existing in-game scenario was re-proven on the new
> bytes: 62/62 templates place, the swamp arch feature places with no
> gray_stained_glass marker and a filled leg, a generated arch was found through
> the biome-decoration chain at -1127,67,-487 (12 body bricks, 0 markers,
> 6 leg bricks), and every control/selftest counterfactual fails as required.
> Package 70,404 B, sha256
> 27d5287576f9675f1905ee568e23a9f8a9007403a969102241164b7d9ff0eb01.

## Next slice

Re-check the ten blocked families now that `trait:FeatureType` +
`Registrar::register_feature_type` exist at 7ec3f5b (absent at 0b14f8a/11cd443).
Gap line: notes Gaps 2 (ten families place nowhere,
`blocked(no FeatureType registration for yungsextras:<family>)`). Start with one
Location-config family (swamp_pillar, 3 templates in swamp/pillar, or swamp_cubby):
gate whether a FeatureType registration can decode its carried configured/placed
JSON and place its template with its processor semantics, and whether any
placement-modifier registration exists for `yungsextras:rng_initializer` (none
found in the audit grep). Assertion: `/place feature` for the chosen family
places parsed blocks with 0 surviving marker and 0 foreign blocks, the unmodded
control refuses the id (`Can't find element ... in registry
'minecraft:worldgen/feature'` or the placement-modifier equivalent), and
`SELFTEST=1` inverts the parsed count and must FAIL EXIT:1. Fits the data tier
with a code half only if FeatureType registration is required — state that in the
brief; do not grow scope beyond the one gated family.

## FeatureType gate slice — swamp_pillar registers and places (2026-12-15)

**Skills:** superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review,rust-port

Gate-first evidence: `ports/_shared/evidence/yungsextras/featuretypegate/gate.log`
(written before any code edit; queue 5/5 local + 15 waiting, no orphan lease;
ledger content/data, Tier R forwarded compiles / Tier L proof legs). TDD red
forwarded first (`sdk-test-red.log` EXIT:101, 17 errors naming the missing pillar
API), then green: **17 unit tests passed** (11 baseline intact + 6 new: pick
boundaries, surface/corner rules, template census vs .nbt counts, flat shipped
JSON, chain without rng_initializer, modifier listing).

**Family table (carried census).** All families: nested 1.21.1 configured
`{type, config:{location[,radius]}}`, placed chain `[rarity_filter, in_square,
heightmap, biome, rng_initializer]`. swamp_arch 11 (2400, shipped earlier via
minecraft:template); **swamp_pillar 3 (1400) — gated and landed here**;
swamp_cubby 8 (2000, same surface logic + candle processor — next); swamp_double_
arch 22 (2400), swamp_church 1 (3000, 13x13x5), swamp_ogre 1 (3000) — Location,
own surface logic, stay blocked; desert_well 9+radius (1200, sand test + 6-below +
loot processor), desert_obelisk 4 (700), desert_ruins_0/giant_torch/chillzone
1-each Computed (1000/700/1000) — stay blocked rows with those exact blockers.

**Surface cites.** `trait FeatureType::place(&self, context, origin)` and
`FeatureContext` (config/state/state_with/is_air/block/block_in_tag/
ensure_can_write/set_block NEIGHBORS|CLIENTS only/height/random; dimension and
biome unbacked None, block_entity unbacked false) —
`ports/_shared/sdk/7ec3f5b/crates/horizon-mod-vocab/src/world/feature_type.rs`.
`Registrar::register_feature_type(name, Vec<DatapackField>, ty)` —
`.../src/parts/features.rs`; decode removes `type` and decodes the flat rest
against the schema (`decode_feature_config`), so shipped JSON is flat with a
required Identifier `location`. Pin handler + Pillar test example:
`crates/horizon-client/src/game/modding/native_feature_types.rs` (+ tests.rs).
**No template loader exists on FeatureContext** — substituted by generated
const tables (`tools/gen_pillar.py`, `--check` 8/8). Placement-modifier
registration for `rng_initializer`: **absent** (zero grep hits in vocab/api;
pin `placement.rs` is a fixed engine enum) — dropped from shipped chains, the
accepted arch deviation. Upstream pillar logic read this slice from the public
repo (clone deleted after): walk down air while y>2, 4-corner 4-down refusal,
centred template, then SwampFeatureProcessor (cumulative .45/.90 brick pick,
.6 stairs pick, light-gray random facing, gray fill-down).

**What landed (one family only).** `Hooks::register` resolves block keys and
registers `yungsextras:swamp_pillar`; `PillarPlacer` replays the upstream rules
over `src/pillar_templates.rs` (3 templates, 41/45/72 blocks from the shipped
.nbt palette/blocks). Shipped data: 3 flat configured + 3 placed (rarity 1400,
no rng_initializer) + `swamp_pillars.json` biome modifier (surface_structures,
swamp tag). `blocked()` now returns 9. Deviations: rng_initializer dropped;
fill-down replaceable = air/water/lava (non-fluid replaceables excluded);
campfire block entities (pillar_2 only, empty) place as block state only
(context block_entity unbacked); flags NEIGHBORS|CLIENTS instead of upstream 2.

**In game on 0.2.2 bytes (released launcher 0.2.110 primary, EXIT:0, no
override line; forwarded attempt EXIT:127 logged).** `/place feature
yungsextras:swamp/pillars/swamp_pillar_0 16 80 0` parsed: body **29 blocks,
0 gray, 0 light-gray, 0 foreign**, base row **12 stone-brick, 0 gray** —
PASS EXIT:0 (`e2e-pillar.log`). Unmodded control parsed refusal
`Can't find element 'yungsextras:swamp/pillars/swamp_pillar_0' in registry
'minecraft:worldgen/feature'` — FAIL EXIT:1. SELFTEST FAIL EXIT:1 naming
observed 29. Recut legs same bytes: `e2e.sh` PASS (62/62, well 251/0);
feature-blocks PASS (arch 15 body, 0 non-brick, 0 marker, leg 6);
decoration PASS at **-1227,74,-850: 12 body bricks, 0 markers, 8 leg bricks**
(draw shift from the added pillar features; previous run was 12/0/6 at
-1127,67,-487). This is a /place proof for pillar; natural pillar generation
is not claimed (placer runs in generation by the same decode path, unforced).

**Package.** 0.2.1 (70,404 B, 27d52875...) -> **0.2.2, 79,782 B, sha256
`3d5c9d54da3e0c310057aaada63eddd1c873dade83989f25d5b795cb59f5c21d`, 107 entries**,
built byte-identical x2 forwarded. Ladder: unit 17, clippy 0, fmt clean
(one scoped-local fmt write after a logged forwarded --check failure;
generated tables carry `#[rustfmt::skip]`), check/fits full-7ec3f5b EXIT:0,
verify-sdk-package 1/1 EXIT:0. Version 0.2.2 verified unused via registry API
(GitLab main lists only 0.2.0; 0.2.1 published per publisher #2245).

### Changelog (0.2.2)

> **0.2.2 — swamp_pillar places through a registered FeatureType.** The pin now
> exposes FeatureType registration, so the port registers
> yungsextras:swamp_pillar and ships the family's 3 flat configured features,
> placed chains (rarity 1400) and a biome modifier. The placer replays the
> upstream surface walk, four-corner air-depth refusal, centred template and
> marker processing over generated template tables. Verified in game:
> /place feature parsed 29 body blocks with 0 gray markers, 0 light-gray
> markers and 0 foreign blocks, base row 12 stone-brick blocks; unmodded
> control refuses the id; the arch and 62-template legs stay green. The
> other nine families remain carried-only. Package 79,782 B, sha256
> 3d5c9d54da3e0c310057aaada63eddd1c873dade83989f25d5b795cb59f5c21d.

## Next slice

Gate swamp_cubby (8 templates, chance 2000, corner offset -2,0,-1) on the same
placer: add the candle processor branch (8-colour list,
candles=nextInt(4)+1, lit=nextFloat<.1) and cobblestone passthrough, shipped
flat configured/placed under swamp/cubbies, modifier listing 8. Gap line: notes
Gaps 2 (nine families place nowhere; cubby is the same-shape next family).
Assertion: `/place feature yungsextras:swamp/cubbies/swamp_cubby_0` parsed
blocks with 0 gray, 0 light-gray, 0 green_candle, 0 foreign (cobblestone and
candle colours are the expected family set, named per colour), unmodded
control parsed refusal exact, `SELFTEST=1` FAIL EXIT:1 naming observed counts;
pillar/arch/decoration legs green same run. Stay one family.

## Swamp cubby slice — candle branch on the same placer (2026-12-15)

**Skills:** superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review,rust-port

Gate-first evidence: `ports/_shared/evidence/yungsextras/swampcubby/gate.log`
(queue 5/5 + 15 waiting, no orphan lease; ledger content/data, Tier R compiles /
Tier L proof legs). TDD red forwarded first (`sdk-test-red.log` EXIT:101), then
green: **22 unit tests passed** (17 baseline intact + 5 new: candle count/lit/
colour incl clamp edges, cubby template census vs .nbt, flat shipped JSON,
chain rarity 2000 without rng_initializer, modifier of 8).

**Gate cites.** Upstream `SwampCubbyFeature.java:29-50` (surface walk, corner
offset -2,0,-1 at :34, four-corner 4-down refusals, centred template);
`SwampFeatureProcessor.java` candle branch :56-63 (count `nextInt(4)+1` :57,
lit `nextFloat()<.1` :58, colour via `getRandomCandle` :78-80), colour list
:75-76 exactly `[CANDLE, WHITE_CANDLE, GRAY_CANDLE, LIGHT_GRAY_CANDLE,
BROWN_CANDLE, GREEN_CANDLE, PURPLE_CANDLE, BLACK_CANDLE]`; processor loops
touch only gray/light_gray/bricks/stairs/green_candle — **cobblestone has no
branch (passthrough)**. Landed placer cited in gate log (`PillarPlacer` shape
reused; second registration `swamp_cubby`, same flat-JSON/decode form).
Per-part pin surfaces: candle ids via `Registrar::block_key`,
`candles`/`lit`/`waterlogged` via `state_with`, draws via `RandomSource`,
tables generated from shipped cubby .nbt (8 templates, 45-60 blocks, entities
0, no campfire/wall). Nothing absent blocks cubby.

**Landed (one family).** Generalized placer: pillar/cubby table views, candle
branch after stairs in upstream draw order (count, lit, colour). Shipped: 8
flat configured + 8 placed (rarity 2000, no rng_initializer) + `swamp_cubbies.
json` modifier. `blocked()` now 8 (double_arch/church/ogre + 5 desert).

**In game on 0.2.3 bytes (released launcher 0.2.110 primary EXIT:0, no override;
forwarded EXIT:127 logged; game `native-7ec3f5b-fefcdcecd700`).** Census
definitions in gate log. `/place feature yungsextras:swamp/cubbies/swamp_cubby_0`
PASS EXIT:0: parsed body **48 blocks, 0 gray, 0 light-gray, cobblestone=6,
candle_colours=2 (minecraft:brown_candle=1, minecraft:purple_candle=1),
foreign=0**, green markers (untouched template state at the 2 candle cells)
**0**, base row **12 stone-brick, 0 gray**. Control FAIL EXIT:1 parsed
`Can't find element 'yungsextras:swamp/cubbies/swamp_cubby_0' in registry
'minecraft:worldgen/feature'`. SELFTEST FAIL EXIT:1 naming observed census
(48 body, cobblestone 6, candles 2 [candle+white that run], green_marker 0).
Same bytes: pillar PASS (29 body, 0 gray, 0 foreign, base 12); arch PASS
(15 body, 0 non-brick, 0 marker, leg 6); decoration PASS at -1127,67,-487
(**12 body bricks, 0 markers, 6 leg bricks**). /place proof for cubby stated
honestly; natural generation not claimed.

**Package.** 0.2.2 (79,782 B, 3d5c9d54...) -> **0.2.3, 88,869 B, sha256
`3c70220651db5f35c1042012043c9c33b5e9dc59d8f021567fcf5ad88adb241a`, 125
entries**, byte-identical x2 forwarded. Ladder: unit 22, clippy 0, fmt clean
(one scoped-local write after logged forwarded failure), generators
(gen_cubby 18/18, gen_pillar 8/8, gen_worldgen 23/23, carry 199/199),
check/fits full-7ec3f5b EXIT:0, verify 1/1 EXIT:0. 0.2.3 verified unused
via registry API.

### Changelog (0.2.3)

> **0.2.3 — swamp_cubby places through a registered FeatureType.** The cubby
> family (8 templates) now ships flat configured features, placed chains
> (rarity 2000) and a biome modifier, placed by the same swamp placer as the
> pillars with the upstream candle branch: each green candle marker becomes a
> random colour from the 8-candle list with 1-4 candles and a 10 percent lit
> roll, and cobblestone passes through untouched. Verified in game:
> /place feature parsed 48 body blocks with 0 gray markers, 0 light-gray
> markers, 0 untouched green candle markers and 0 foreign blocks,
> cobblestone 6, candle colours brown and purple drawn, base row 12
> stone-brick blocks; unmodded control refuses the id; pillar, arch and
> decoration legs stay green. The other eight families remain carried-only.
> Package 88,869 B, sha256
> 3c70220651db5f35c1042012043c9c33b5e9dc59d8f021567fcf5ad88adb241a.

## Next slice

Gate swamp_double_arch (22 templates, chance 2400) on the same placer: read
`SwampDoubleArchFeature.java` surface/corner rules first (its template is
wider; corner checks and centred offset differ from pillar/cubby), then a
one-family subset only if the placer shape covers it without new pin surface.
Gap line: notes Gaps 2 (eight families place nowhere; double_arch is the
largest Location family). Assertion: `/place feature
yungsextras:swamp/double_arches/swamp_double_arch_0` parsed blocks with
0 gray / 0 light-gray / 0 foreign over its census box (gate-derived),
unmodded control parsed refusal exact, `SELFTEST=1` FAIL EXIT:1 naming
observed; cubby/pillar/arch/decoration legs green same run. If its surface
logic needs a missing primitive, close as blocked(symbol) with the cite.

## Swamp double-arch slice — east-west feet checks on the same placer (2026-12-15)

**Skills:** superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review,rust-port

Gate-first evidence: `ports/_shared/evidence/yungsextras/swampdoublearch/gate.log`.
TDD red forwarded (`sdk-test-red.log` EXIT:101) then green: **27 unit tests**
(22 baseline + 5 new incl the east-west discriminator: south/interior air does
NOT refuse double-arch).

**Gate cites.** `SwampDoubleArchFeature.java` (cat -n this slice): surface walk
:29-31; corner offset -4,0,0 :34; checks only west foot :37-38 and east foot
(EAST 8) :40-41 at 4-down; centred template :44 (size/2 = -4 for the 9-wide
templates, matching :34). Census: all 22 templates 9x5|6x1, gray x3 feet at
y0, no light_gray/candle/cobble/BE; rarity 2400 re-derived from carried JSON.
Placer coverage: identical shape except corner checks — landed square checks
(+3/+3) would test interior columns, so the one delta is
`double_arch_corners_clear` (feet at +0/+8 only), selected per family in the
placer. Processor branches all already present (slab/chiseled passthrough).

**Placement correction honoured.** The orchestrator terminated the scoped-local
launcher waiter (EXIT:143, no lease held) and directed forwarded re-issue; all
proof legs below ran **forwarded** via `build-slot.sh e2e` with far-side
ensure-export (`EXPORT_BUILD_EXIT:0` on the first leg). Canonical logs are
trimmed at the remote lease-release line (the local wrapper's post-release
syntax-error tail is kept in the raw `*-forwarded.txt` files and is not part
of any leg). One named flake: the first forwarded cubby attempt drew
green+1+unlit at a candle cell (green_marker=1 by the gate census definition)
on identical bytes; the identical-bytes rerun PASSed (brown+candle drawn).

**In game on 0.2.4 bytes (forwarded, released launcher far-side).**
`/place feature yungsextras:swamp/double_arches/swamp_double_arch_0` PASS:
parsed body **22 blocks, 0 gray, 0 light-gray, 0 foreign**, base row **3
stone-brick feet, 0 gray**. Control FAIL parsed `Can't find element
'yungsextras:swamp/double_arches/swamp_double_arch_0' in registry
'minecraft:worldgen/feature'`. SELFTEST FAIL naming observed 22/0/0.
Same bytes: cubby PASS (48 body, cobblestone 6, candles 2 [brown+candle],
markers 0, foreign 0, base 12); pillar PASS (29/0/0, base 12); arch PASS
(15 body, 0 non-brick, 0 marker, leg 6); decoration PASS at -1127,67,-487
(12 body, 0 markers, 6 leg). /place proof stated honestly.

**Package.** 0.2.3 (88,869 B, 3c702206...) -> **0.2.4, 108,059 B, sha256
`311490b54318b401e75698d2c5051d743d648ec729ac2887b30cc272a2b2d769`, 171
entries**, byte-identical x2 forwarded. Ladder: unit 27, clippy 0, fmt clean,
generators (doublearch 46/46, cubby 18/18, pillar 8/8), check/fits EXIT:0,
verify 1/1. 0.2.4 verified unused via registry API. `blocked()` now 7.

### Changelog (0.2.4)

> **0.2.4 — swamp_double_arch places through a registered FeatureType.** The
> double-arch family (22 templates, rarity 2400) ships flat configured
> features, placed chains and a biome modifier. The placer replays the
> upstream surface walk, its two east-west foot checks 4 blocks down, the
> centred template and the swamp marker processing. Verified in game:
> /place feature parsed 22 body blocks with 0 gray markers, 0 light-gray
> markers and 0 foreign blocks over 3 processed feet; unmodded control
> refuses the id; cubby, pillar, arch and decoration legs stay green. The
> other seven families remain carried-only. Package 108,059 B, sha256
> 311490b54318b401e75698d2c5051d743d648ec729ac2887b30cc272a2b2d769.

## Next slice

Gate swamp_church (1 template 13x13x5, 273 blocks, chance 3000) the same way:
read `SwampChurchFeature.java` first (surface/corner rules and template size
vs the placer square checks; its corner checks may need the +12 east form).
Gap line: notes Gaps 2 (seven families place nowhere; church is the last
large Location swamp family). Assertion: `/place feature
yungsextras:swamp/misc/swamp_church` parsed 0 gray / 0 light-gray / 0 foreign
over its gate census box with exact body/base counts, unmodded control parsed
refusal exact, `SELFTEST=1` FAIL EXIT:1 naming observed; double-arch/cubby/
pillar/arch/decoration legs green same run — else blocked(symbol) with cite.

## Swamp church slice — +12/+4 corner checks on the same placer (2026-12-15)

**Skills:** superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review,rust-port

Gate-first evidence: `ports/_shared/evidence/yungsextras/swampchurch/gate.log`
(queue 5/5 + 1 waiting, no orphan lease; content/data, Tier R compiles / Tier L
proof legs; GH-hosted route not used this slice — forwarded leased legs per
brief, stated in gate log). TDD red forwarded (`sdk-test-red.log` EXIT:101),
then green: **31 unit tests** (27 baseline + 4 new incl the +12/+4 discriminator
tests: +3 interior and +8 double-arch points do NOT refuse church).

**Gate cites.** `SwampChurchFeature.java`: walk :30-32; corner offset -6,0,-2
:35; four checks (0,0),(0,+4z),(+12x,0),(+12x,+4z) at 4-down :38-48; centred
:51 (13/2=6, 5/2=2 matches). Census: single template [13,13,5], 273 blocks,
gray 61 (all y0), light_gray 32, cobblestone 14, green_candle 7, entities 0,
no BE/loot nbt in blocks. Rarity 3000 re-derived. Placer delta: third check
form `church_corners_clear` (+12/+4 square), dispatched per family; all
processor branches already landed (candle branch covers church candles).

**Placement.** All proof legs **forwarded** via `build-slot.sh e2e` (far-side
ensure-export `EXPORT_BUILD_EXIT:0`, released launcher far-side; no scoped-local
leg, no override). Canonical logs trimmed at remote lease release (raw
`*-forwarded.txt` kept). No cubby-style flake this slice (church census has no
green-marker assertion; drawn green quoted as expected candle output).

**In game on 0.2.5 bytes.** `/place feature yungsextras:swamp/misc/swamp_church`
PASS: body **212 blocks, 0 gray, 0 light-gray, cobblestone=14,
candle_colours=7 (brown=2,candle=2,green=1,purple=1,white=1), foreign=0**;
base row **61 stone-brick, 0 gray**. Control FAIL parsed `Can't find element
'yungsextras:swamp/misc/swamp_church' in registry 'minecraft:worldgen/feature'`.
SELFTEST FAIL naming observed 212/14/7. Same bytes: double-arch PASS (22/0/0,
base 3); cubby PASS (48, cobble 6, candles 2, markers 0); pillar PASS (29/0/0);
arch PASS (15/0/0, leg 6); decoration PASS at -1127,67,-487 (12/0/6). /place
proof stated honestly; no natural-generation claim; no screenshots (headless).

**Package.** 0.2.4 (108,059 B, 311490b5...) -> **0.2.5, 111,647 B, sha256
`f086e853335a5d29281dce50fde350711dd03f965a38c4dbbf0fcb9d51ad9dae`, 175
entries**, byte-identical x2 forwarded. Ladder: unit 31, clippy 0, fmt clean,
generators (church 4/4, doublearch 46/46, cubby 18/18, pillar 8/8, worldgen
23/23, carry 199/199), check/fits EXIT:0, verify 1/1. 0.2.5 verified unused
via registry API. `blocked()` now 6.

**Build artefacts deleted after e2e (owner ruling 2026-12-15):** listed in the
slice report (`var/migration/slice-yungsextras-swampchurch.md`).

### Changelog (0.2.5)

> **0.2.5 — swamp_church places through a registered FeatureType.** The church
> (1 template 13x13x5, rarity 3000) ships a flat configured feature, placed
> chain and biome modifier. The placer replays the upstream surface walk, its
> four +12/+4 corner checks 4 blocks down, the centred template and the swamp
> marker processing including random candles. Verified in game: /place feature
> parsed 212 body blocks with 0 gray markers, 0 light-gray markers and 0
> foreign blocks, cobblestone 14, candle colours 7 drawn, base row 61
> stone-brick blocks; unmodded control refuses the id; double-arch, cubby,
> pillar, arch and decoration legs stay green. The other six families remain
> carried-only. Package 111,647 B, sha256
> f086e853335a5d29281dce50fde350711dd03f965a38c4dbbf0fcb9d51ad9dae.

## Next slice

Gate swamp_ogre (1 template, chance 3000) the same way: read
`SwampOgreFeature.java` first (walk/corner/checks form and template size vs
the three landed check forms). Gap line: notes Gaps 2 (six families place
nowhere; ogre is the last Location swamp family). Assertion: `/place feature
yungsextras:swamp/misc/swamp_ogre` parsed 0 gray / 0 light-gray / 0 foreign
over its gate census box with exact body/base counts, unmodded control parsed
refusal exact, `SELFTEST=1` FAIL EXIT:1 naming observed; church/double-arch/
cubby/pillar/arch/decoration legs green same run — else blocked(symbol) cite.
