# YUNG's Extras for Horizon — content inventory (0.2.10)

What the delivered package `yungsextras.hmod` (0.2.10, 137,724 B, sha256
`d494c44be04d065fc1d9f9e04d7373fe7437b6a4cae453bc7d52d869247b591d`, 217 entries)
carries. Counts are the files shipped under `data/` in this tree; the upstream
jar is `YungsExtras-1.21.1-NeoForge-5.1.1.jar` (LGPL-3.0-only).

## Families (11 feature types, 62 templates)

| Family (`type`) | Templates | Configured features | Placed chains | Biome modifier | In-game status |
|---|---:|---:|---:|---|---|
| `yungsextras:swamp_arch` | 11 | 11 | 11 | `swamp_arches.json` | places + generates |
| `yungsextras:swamp_pillar` | 3 | 3 | 3 | `swamp_pillars.json` | places |
| `yungsextras:swamp_cubby` | 8 | 8 | 8 | `swamp_cubbies.json` | places |
| `yungsextras:swamp_double_arch` | 22 | 22 | 22 | `swamp_double_arches.json` | places |
| `yungsextras:swamp_church` | 1 | 1 | 1 | `swamp_church.json` | places |
| `yungsextras:swamp_ogre` | 1 | 1 | 1 | `swamp_ogre.json` | places |
| `yungsextras:desert_well` | 9 | 9 | 9 | `desert_wells.json` | places + generates |
| `yungsextras:desert_obelisk` | 4 | 4 | 4 | `desert_obelisks.json` | places |
| `yungsextras:desert_ruins_0` | 1 | 1 (type-only) | 1 | `desert_misc.json` | places |
| `yungsextras:desert_giant_torch` | 1 | 1 (type-only) | 1 | `desert_misc.json` | places |
| `yungsextras:desert_chillzone` | 1 | 1 (type-only) | 1 | `desert_misc.json` | places |
| **total** | **62** | **62** | **62** | **9** | |

## Data carried beside them

- **3 loot tables** (`desert/chillzone`, `desert/ruins`, `desert/extra_archeology`),
  byte-identical to the jar. Their block-entity assignment stays
  `blocked(FeatureContext::block_entity)` at this pin (chests and brushed
  suspicious sand carry no loot yet).
- **3 biome tags** (`has_structure/{swamp_structures,desert_decorations,vanilla_desert_well}`),
  byte-identical. Their generation path is proven in game for the swamp arch
  and the desert well; the direct command view is
  `blocked(execute-if-biome-cannot-see-native-mod-tags)`.
- **62 structure templates** (`structure/…`), byte-identical to the jar: 46
  swamp + 16 desert `.nbt` files.

## Code

- `src/lib.rs` — the one `impl mod_api::Hooks`: registers the eleven feature
  types and places their templates (the pin has no template loader inside a
  feature, so the template block tables are generated).
- `src/runtime.rs` + the generated `*_templates.rs` tables — the pure rules and
  the 49 unit tests. `tools/gen_*.py --check` proves the tables and the shipped
  JSON against the carried `.nbt`/jar originals.

## Not in the package

`tools/` (carry and generators, including the ten families' original placement
chains in `tools/carry/`), `notes.md`, `FINDINGS.md`, this file, `target/`,
`.horizon/`.
