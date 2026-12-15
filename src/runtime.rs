//! What YUNG's Extras is, in one table, and what this pin can place of it.
//!
//! The mod is not a structure mod: it registers eleven Java **feature types**
//! that place one structure template at a feature's origin, and one Java
//! **placement-modifier type** (`yungsextras:rng_initializer`) that reseeds the
//! placement random before the feature runs. This pin decodes a content mod's
//! configured features from a fixed set of types and has no feature-type or
//! placement-modifier registry a mod can add to, so the catalogue below is the
//! port's record of that: which type, which templates, which config shape, and
//! whether the port ships it.
//!
//! The tests read the port tree (`data/`, `tools/carry/`) and prove that the
//! catalogue and the carried files agree, and that nothing shipped names a type
//! the pin cannot decode. They are the only code in the crate: the mod has no
//! hook to run, because a feature is placed by the worldgen, not by a hook.
//!
//! Nothing here is `mod_api`: this module is plain Rust so `cargo test` runs on
//! the host, without a staged game.

/// What a family's feature config holds.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Config {
    /// `{"location": "<template id>"}`: the template is the whole config.
    Location,
    /// `{"location": ..., "radius": n}`: the desert well's dig radius.
    LocationAndRadius,
    /// `{}`: the feature computes its own template id in code.
    Computed,
}

/// One family of pieces: the Java feature type the jar registers, the template
/// directory it draws from, and what the port does with it.
#[derive(Clone, Copy, Debug)]
pub struct Family {
    /// The registered type id, as a configured feature's `type` names it.
    pub feature_type: &'static str,
    /// The template directory under `data/yungsextras/structure/`.
    pub directory: &'static str,
    /// How many templates the jar's configured features of this type name.
    pub templates: usize,
    /// What the family's config holds.
    pub config: Config,
    /// Whether the port places it (`true`) or carries it only (`false`).
    pub shipped: bool,
}

/// Every feature type the jar registers, in the order the modules declare them.
pub const FAMILIES: [Family; 11] = [
    Family {
        feature_type: "yungsextras:desert_well",
        directory: "desert/wells",
        templates: 9,
        config: Config::LocationAndRadius,
        shipped: false,
    },
    Family {
        feature_type: "yungsextras:desert_obelisk",
        directory: "desert/obelisk",
        templates: 4,
        config: Config::Location,
        shipped: false,
    },
    Family {
        feature_type: "yungsextras:desert_giant_torch",
        directory: "desert/misc",
        templates: 1,
        config: Config::Computed,
        shipped: false,
    },
    Family {
        feature_type: "yungsextras:desert_ruins_0",
        directory: "desert/misc",
        templates: 1,
        config: Config::Computed,
        shipped: false,
    },
    Family {
        feature_type: "yungsextras:desert_chillzone",
        directory: "desert/misc",
        templates: 1,
        config: Config::Computed,
        shipped: false,
    },
    Family {
        feature_type: "yungsextras:swamp_pillar",
        directory: "swamp/pillar",
        templates: 3,
        config: Config::Location,
        shipped: true,
    },
    Family {
        feature_type: "yungsextras:swamp_ogre",
        directory: "swamp/misc",
        templates: 1,
        config: Config::Location,
        shipped: false,
    },
    Family {
        feature_type: "yungsextras:swamp_cubby",
        directory: "swamp/cubby",
        templates: 8,
        config: Config::Location,
        shipped: true,
    },
    Family {
        feature_type: "yungsextras:swamp_arch",
        directory: "swamp/arch",
        templates: 11,
        config: Config::Location,
        shipped: true,
    },
    Family {
        feature_type: "yungsextras:swamp_double_arch",
        directory: "swamp/double_arch",
        templates: 22,
        config: Config::Location,
        shipped: true,
    },
    Family {
        feature_type: "yungsextras:swamp_church",
        directory: "swamp/misc",
        templates: 1,
        config: Config::Location,
        shipped: true,
    },
];

/// The placement-modifier type the jar registers and this pin cannot name: every
/// one of the jar's 62 placed features ends its chain with it.
pub const MISSING_PLACEMENT_MODIFIER: &str = "yungsextras:rng_initializer";

/// The family a configured feature's `type` names, if the mod registers it.
#[must_use]
pub fn family(feature_type: &str) -> Option<&'static Family> {
    FAMILIES.iter().find(|f| f.feature_type == feature_type)
}

/// The families the port carries but does not place, with the type that blocks
/// each one: its own feature type cannot be registered at this pin.
#[must_use]
pub fn blocked() -> Vec<(&'static str, String)> {
    FAMILIES
        .iter()
        .filter(|f| !f.shipped)
        .map(|f| {
            (
                f.feature_type,
                format!(
                    "blocked(no FeatureType registration for {})",
                    f.feature_type
                ),
            )
        })
        .collect()
}

/// The mod's feature types are not in the pin's `minecraft:`-only set: a shipped
/// file may name `minecraft:*` (vanilla's features and placement modifiers),
/// `horizon:*` (the pin's own processors), `neoforge:add_features`, or the one
/// feature type this port itself registers ([`PILLAR_FEATURE_TYPE`]).
#[must_use]
pub fn type_is_decodable(kind: &str) -> bool {
    kind.starts_with("minecraft:")
        || kind.starts_with("horizon:")
        || kind == "neoforge:add_features"
        || kind == PILLAR_FEATURE_TYPE
        || kind == CUBBY_FEATURE_TYPE
        || kind == DOUBLE_ARCH_FEATURE_TYPE
        || kind == CHURCH_FEATURE_TYPE
}

/// The registered feature type id for the swamp pillar family, stated in the
/// flat shipped configured features and registered in `Hooks::register`.
pub const PILLAR_FEATURE_TYPE: &str = "yungsextras:swamp_pillar";

/// The registered feature type id for the swamp cubby family.
pub const CUBBY_FEATURE_TYPE: &str = "yungsextras:swamp_cubby";

/// The registered feature type id for the swamp double-arch family.
pub const DOUBLE_ARCH_FEATURE_TYPE: &str = "yungsextras:swamp_double_arch";

/// The registered feature type id for the swamp church family.
pub const CHURCH_FEATURE_TYPE: &str = "yungsextras:swamp_church";

/// The embedded church template a configured feature's `location` names.
#[must_use]
pub fn church_template(location: &str) -> Option<&'static crate::church_templates::ChurchTemplate> {
    crate::church_templates::CHURCHES
        .iter()
        .find(|t| t.location == location)
}

/// Upstream church air-depth refusal: the four footprint corners at
/// (0,0), (0,+4z), (+12x,0), (+12x,+4z) must not be empty 4 below.
#[must_use]
pub fn church_corners_clear(corner: [i32; 3], is_empty: &mut dyn FnMut([i32; 3]) -> bool) -> bool {
    [corner]
        .into_iter()
        .chain([
            [corner[0], corner[1], corner[2] + 4],
            [corner[0] + 12, corner[1], corner[2]],
            [corner[0] + 12, corner[1], corner[2] + 4],
        ])
        .all(|c| !is_empty([c[0], c[1] - 4, c[2]]))
}

/// The embedded double-arch template a configured feature's `location` names.
#[must_use]
pub fn double_arch_template(
    location: &str,
) -> Option<&'static crate::doublearch_templates::DoubleArchTemplate> {
    crate::doublearch_templates::DOUBLE_ARCHES
        .iter()
        .find(|t| t.location == location)
}

/// Upstream double-arch air-depth refusal: only the west foot (corner) and
/// the east foot (corner + 8 east) are checked, 4 below. No south checks.
#[must_use]
pub fn double_arch_corners_clear(
    corner: [i32; 3],
    is_empty: &mut dyn FnMut([i32; 3]) -> bool,
) -> bool {
    !is_empty([corner[0], corner[1] - 4, corner[2]])
        && !is_empty([corner[0] + 8, corner[1] - 4, corner[2]])
}

/// Upstream `CANDLES` list, in draw order: a `nextInt(8)` draw picks by index.
pub const CANDLE_COLOURS: [&str; 8] = [
    "minecraft:candle",
    "minecraft:white_candle",
    "minecraft:gray_candle",
    "minecraft:light_gray_candle",
    "minecraft:brown_candle",
    "minecraft:green_candle",
    "minecraft:purple_candle",
    "minecraft:black_candle",
];

/// Upstream candle count: `nextInt(4) + 1` (draw clamped to the bounded range).
#[must_use]
pub fn candle_count(draw: i32) -> i64 {
    i64::from(draw.clamp(0, 3)) + 1
}

/// Upstream lit roll: `nextFloat() < .1`.
#[must_use]
pub fn candle_lit(draw: f32) -> bool {
    draw < 0.1
}

/// Upstream colour pick by bounded draw (clamped to the list bounds).
#[must_use]
pub fn candle_colour(index: i32) -> &'static str {
    CANDLE_COLOURS[index.clamp(0, 7) as usize]
}

/// The embedded cubby template a configured feature's `location` names.
#[must_use]
pub fn cubby_template(location: &str) -> Option<&'static crate::cubby_templates::CubbyTemplate> {
    crate::cubby_templates::CUBBIES
        .iter()
        .find(|t| t.location == location)
}

pub use crate::pillar_templates::{PillarBlock, PillarTemplate};

/// Upstream `STONE_BRICK_SELECTOR` as one cumulative draw: mossy below 0.45,
/// cracked below 0.90 (0.45 + 0.45), plain stone bricks as the default.
#[must_use]
pub fn brick_pick(draw: f32) -> &'static str {
    if draw < 0.45 {
        "minecraft:mossy_stone_bricks"
    } else if draw < 0.90 {
        "minecraft:cracked_stone_bricks"
    } else {
        "minecraft:stone_bricks"
    }
}

/// Upstream `STONE_BRICK_STAIRS_SELECTOR`: the mossy stair below a 0.6 draw.
#[must_use]
pub fn stairs_pick_mossy(draw: f32) -> bool {
    draw < 0.6
}

/// Upstream surface search: walk down while the block is empty and `y > 2`,
/// landing on the topmost non-air block.
#[must_use]
pub fn pillar_surface(origin: [i32; 3], is_empty: &mut dyn FnMut([i32; 3]) -> bool) -> [i32; 3] {
    let mut pos = origin;
    while is_empty(pos) && pos[1] > 2 {
        pos[1] -= 1;
    }
    pos
}

/// Upstream air-depth refusal: at each of the four template corners, the block
/// 4 below must not be empty (the piece can extend at most 3 down in air).
#[must_use]
pub fn pillar_corners_clear(corner: [i32; 3], is_empty: &mut dyn FnMut([i32; 3]) -> bool) -> bool {
    [corner]
        .into_iter()
        .chain([
            [corner[0], corner[1], corner[2] + 3],
            [corner[0] + 3, corner[1], corner[2]],
            [corner[0] + 3, corner[1], corner[2] + 3],
        ])
        .all(|c| !is_empty([c[0], c[1] - 4, c[2]]))
}

/// The embedded pillar template a configured feature's `location` names.
#[must_use]
pub fn pillar_template(location: &str) -> Option<&'static PillarTemplate> {
    crate::pillar_templates::PILLARS
        .iter()
        .find(|t| t.location == location)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::path::{Path, PathBuf};

    /// The port root, where `data/` and `tools/carry/` live.
    fn root() -> PathBuf {
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
    }

    fn files_under(dir: &Path) -> Vec<PathBuf> {
        let mut out = Vec::new();
        let Ok(entries) = fs::read_dir(dir) else {
            return out;
        };
        for entry in entries.flatten() {
            let path = entry.path();
            if path.is_dir() {
                out.extend(files_under(&path));
            } else {
                out.push(path);
            }
        }
        out.sort();
        out
    }

    /// The values of `"key"` in `json`, in file order: a string value, a number
    /// value, or the strings of an array value.
    fn values_of<'a>(json: &'a str, key: &str) -> Vec<&'a str> {
        let needle = format!("\"{key}\"");
        let mut out = Vec::new();
        let mut rest = json;
        while let Some(at) = rest.find(&needle) {
            rest = &rest[at + needle.len()..];
            let Some(after) = rest.trim_start().strip_prefix(':') else {
                continue;
            };
            let after = after.trim_start();
            if let Some(after) = after.strip_prefix('"') {
                if let Some(end) = after.find('"') {
                    out.push(&after[..end]);
                }
            } else if let Some(after) = after.strip_prefix('[') {
                // An array of strings (`rotations`, `features`): every quoted
                // string up to the matching closing bracket.
                let mut depth = 1usize;
                let mut end = after.len();
                for (at, c) in after.char_indices() {
                    match c {
                        '[' => depth += 1,
                        ']' => {
                            depth -= 1;
                            if depth == 0 {
                                end = at;
                                break;
                            }
                        }
                        _ => {}
                    }
                }
                for part in after[..end].split('"').skip(1).step_by(2) {
                    out.push(part);
                }
            } else {
                let end = after
                    .find(|c: char| !(c.is_ascii_digit() || c == '-'))
                    .unwrap_or(after.len());
                if end > 0 {
                    out.push(&after[..end]);
                }
            }
        }
        out
    }

    fn carried(kind: &str) -> Vec<(PathBuf, String)> {
        let dir = root().join("tools/carry/worldgen").join(kind);
        files_under(&dir)
            .into_iter()
            .map(|p| {
                let text = fs::read_to_string(&p).expect("carried json reads");
                (p, text)
            })
            .collect()
    }

    fn shipped_arches() -> Vec<(PathBuf, String)> {
        let dir = root().join("data/yungsextras/worldgen/feature/swamp/arches");
        files_under(&dir)
            .into_iter()
            .map(|p| {
                let text = fs::read_to_string(&p).expect("shipped feature reads");
                (p, text)
            })
            .collect()
    }

    #[test]
    fn every_carried_feature_names_a_registered_family() {
        let features = carried("configured_feature");
        assert_eq!(features.len(), 62, "the jar's configured features");
        let mut per_family = std::collections::BTreeMap::new();
        for (path, text) in &features {
            let kind = values_of(text, "type");
            let kind = kind.first().unwrap_or_else(|| panic!("{path:?}: no type"));
            let family = family(kind)
                .unwrap_or_else(|| panic!("{path:?}: {kind} is not a registered family"));
            *per_family.entry(family.feature_type).or_insert(0) += 1;
        }
        for family in &FAMILIES {
            assert_eq!(
                per_family.get(family.feature_type).copied().unwrap_or(0),
                family.templates,
                "{} configured features",
                family.feature_type
            );
        }
    }

    #[test]
    fn every_family_has_exactly_its_templates() {
        for family in &FAMILIES {
            let dir = root()
                .join("data/yungsextras/structure")
                .join(family.directory);
            let templates = files_under(&dir)
                .into_iter()
                .filter(|p| p.extension().is_some_and(|e| e == "nbt"))
                .count();
            // Two families share `swamp/misc` and three share `desert/misc`, so a
            // directory can hold more templates than one family names; the
            // per-family count is proved by the locations in the test below.
            assert!(
                templates >= family.templates,
                "{}: {} templates under {}, expected {}",
                family.feature_type,
                templates,
                family.directory,
                family.templates
            );
        }
        let all = files_under(&root().join("data/yungsextras/structure"))
            .into_iter()
            .filter(|p| p.extension().is_some_and(|e| e == "nbt"))
            .count();
        assert_eq!(all, 62, "templates on disk");
        assert_eq!(
            FAMILIES.iter().map(|f| f.templates).sum::<usize>(),
            62,
            "templates the catalogue accounts for"
        );
    }

    #[test]
    fn every_carried_feature_names_a_carried_template() {
        let mut per_family: std::collections::BTreeMap<&str, std::collections::BTreeSet<String>> =
            std::collections::BTreeMap::new();
        for (path, text) in carried("configured_feature") {
            let kind = values_of(&text, "type");
            let family = family(kind[0]).expect("registered type");
            match family.config {
                Config::Location | Config::LocationAndRadius => {
                    let location = values_of(&text, "location");
                    let location = location
                        .first()
                        .unwrap_or_else(|| panic!("{path:?}: no location"));
                    let relative = location
                        .strip_prefix("yungsextras:")
                        .unwrap_or_else(|| panic!("{path:?}: {location} is not ours"));
                    let template = root()
                        .join("data/yungsextras/structure")
                        .join(format!("{relative}.nbt"));
                    assert!(template.is_file(), "{path:?}: missing {template:?}");
                    per_family
                        .entry(family.feature_type)
                        .or_default()
                        .insert(relative.to_owned());
                }
                Config::Computed => {
                    assert!(
                        values_of(&text, "location").is_empty(),
                        "{path:?}: a computed family names no location"
                    );
                }
            }
        }
        for family in &FAMILIES {
            let named = per_family
                .get(family.feature_type)
                .map_or(0, std::collections::BTreeSet::len);
            match family.config {
                Config::Location | Config::LocationAndRadius => assert_eq!(
                    named, family.templates,
                    "{}: templates named by its configured features",
                    family.feature_type
                ),
                Config::Computed => assert_eq!(
                    family.templates, 1,
                    "{}: a computed family places one template",
                    family.feature_type
                ),
            }
        }
    }

    #[test]
    fn every_carried_chain_ends_in_the_missing_modifier() {
        let placed = carried("placed_feature");
        assert_eq!(placed.len(), 62, "the jar's placed features");
        let carried_features: Vec<String> = carried("configured_feature")
            .into_iter()
            .map(|(path, _)| {
                path.file_stem()
                    .expect("stem")
                    .to_string_lossy()
                    .into_owned()
            })
            .collect();
        for (path, text) in &placed {
            let feature = values_of(text, "feature");
            let feature = feature
                .first()
                .unwrap_or_else(|| panic!("{path:?}: no feature"));
            let stem = feature.rsplit('/').next().expect("stem");
            assert!(
                carried_features.iter().any(|name| name == stem),
                "{path:?}: {feature} has no configured feature"
            );
            let kinds = values_of(text, "type");
            assert!(
                kinds.contains(&MISSING_PLACEMENT_MODIFIER),
                "{path:?}: the chain does not end in {MISSING_PLACEMENT_MODIFIER}"
            );
        }
    }

    #[test]
    fn shipped_arches_use_the_pins_template_feature() {
        let arches = shipped_arches();
        assert_eq!(arches.len(), 11, "shipped arch features");
        for (path, text) in &arches {
            let kind = values_of(text, "type");
            assert_eq!(
                kind.first().copied(),
                Some("minecraft:template"),
                "{path:?}"
            );
            let ours: Vec<&str> = values_of(text, "id")
                .into_iter()
                .filter(|id| id.starts_with("yungsextras:"))
                .collect();
            assert_eq!(ours.len(), 1, "{path:?}: one template id, got {ours:?}");
            let id = ours[0];
            assert!(id.starts_with("yungsextras:swamp/arch/swamp_arch_"), "{id}");
            let relative = id.strip_prefix("yungsextras:").expect("our namespace");
            assert!(
                root()
                    .join("data/yungsextras/structure")
                    .join(format!("{relative}.nbt"))
                    .is_file(),
                "{path:?}: {id} has no template"
            );
            assert_eq!(values_of(text, "rotations"), vec!["none"], "{path:?}");
            assert_eq!(
                values_of(text, "processor_type"),
                vec!["horizon:yung_pillar", "horizon:pick", "horizon:pick"],
                "{path:?}"
            );
        }
    }

    #[test]
    fn shipped_arches_keep_the_mods_placement_chain() {
        let arches = carried("placed_feature")
            .into_iter()
            .filter(|(p, _)| p.to_string_lossy().contains("swamp_arch_"))
            .filter(|(p, _)| !p.to_string_lossy().contains("double_arch"))
            .count();
        assert_eq!(arches, 11, "carried arch chains");
        let dir = root().join("data/yungsextras/worldgen/placed_feature/swamp/arches");
        let shipped = files_under(&dir);
        assert_eq!(shipped.len(), 11, "shipped arch chains");
        for path in shipped {
            let text = fs::read_to_string(&path).expect("placed feature reads");
            let kinds = values_of(&text, "type");
            assert_eq!(
                kinds,
                vec![
                    "minecraft:rarity_filter",
                    "minecraft:in_square",
                    "minecraft:heightmap",
                    "minecraft:biome",
                    "minecraft:offset"
                ],
                "{path:?}"
            );
            assert_eq!(values_of(&text, "chance"), vec!["2400"], "{path:?}");
            assert_eq!(values_of(&text, "y"), vec!["-1"], "{path:?}");
        }
    }

    #[test]
    fn shipped_modifier_lists_exactly_the_shipped_chains() {
        let path = root().join("data/yungsextras/neoforge/biome_modifier/swamp_arches.json");
        let text = fs::read_to_string(&path).expect("biome modifier reads");
        let ids = values_of(&text, "features");
        assert_eq!(ids.len(), 11, "eleven arch ids: {ids:?}");
        for id in ids {
            assert!(id.starts_with("yungsextras:swamp/arches/"), "{id}");
            let stem = id.rsplit('/').next().expect("stem");
            assert!(
                root()
                    .join("data/yungsextras/worldgen/placed_feature/swamp/arches")
                    .join(format!("{stem}.json"))
                    .is_file(),
                "{id} is not shipped"
            );
        }
        assert_eq!(
            values_of(&text, "step"),
            vec!["surface_structures"],
            "upstream's step"
        );
        assert_eq!(
            values_of(&text, "biomes"),
            vec!["#yungsextras:has_structure/swamp_structures"],
            "upstream's biome tag"
        );
    }

    #[test]
    fn no_shipped_file_names_a_type_the_pin_cannot_decode() {
        let mut checked = 0;
        let mut files = 0;
        for path in files_under(&root().join("data")) {
            if path.extension().is_none_or(|e| e != "json") {
                continue;
            }
            files += 1;
            let text = fs::read_to_string(&path).expect("json reads");
            for kind in values_of(&text, "type") {
                assert!(
                    type_is_decodable(kind),
                    "{path:?} names {kind}, which this pin cannot decode"
                );
                checked += 1;
            }
        }
        assert_eq!(files, 101, "json files under data/ (98 + 1 + 1 + 1 church)");
        assert!(checked >= 60, "only {checked} types checked");
    }

    #[test]
    fn shipped_features_use_26_3_flat_config() {
        // 26.3's configured feature is **flat**: `config` is unwrapped
        // (`horizon-port-pack/src/upgrade/features.rs`: "A configured feature in
        // 26.3's form: `config` unwrapped"), and the decoder reads the config's
        // keys at the root — `TemplateFeature::decode` reads `templates` and
        // `processors`, `FossilFeature::decode` `fossil_structures`. A file that
        // keeps the 1.21.1 wrapper loads but never decodes, and the game says so:
        // "11 placed features cannot run and will be skipped … invalid type:
        // null, expected a sequence".
        for (path, text) in shipped_arches() {
            assert!(
                !text.contains("\"config\""),
                "{path:?} keeps the pre-26.3 `config` wrapper"
            );
            assert!(
                text.contains("\"templates\""),
                "{path:?} has no `templates` at the root"
            );
        }
        let path = root().join("data/yungsextras/worldgen/placed_feature/swamp/arches");
        for (path, text) in files_under(&path).into_iter().map(|p| {
            let text = fs::read_to_string(&p).expect("placed feature reads");
            (p, text)
        }) {
            assert!(
                !text.contains("\"config\""),
                "{path:?} keeps a `config` wrapper"
            );
        }
    }

    #[test]
    fn shipped_features_wrap_the_template_in_a_weighted_entry() {
        // The pin's `WeightedList::decode` requires each entry as
        // `{"data": <payload>, "weight": n>` (`worldgen/weighted.rs:71`), and
        // `TemplateFeature::decode` reads `id`/`rotations` from that payload. A
        // bare `{"id": ...}` entry decodes as "invalid world generation field:
        // data" and the placed feature is skipped.
        for (path, text) in shipped_arches() {
            assert!(
                text.contains("\"data\": {"),
                "{path:?}: a weighted list entry needs a `data` object"
            );
            assert_eq!(values_of(&text, "weight"), vec!["1"], "{path:?}");
        }
    }

    #[test]
    fn blocked_families_name_their_missing_symbol() {
        let blocked = blocked();
        assert_eq!(
            blocked.len(),
            6,
            "six families carried only (pillar+cubby+double_arch+church shipped)"
        );
        for (feature_type, reason) in blocked {
            assert!(reason.contains(feature_type), "{reason}");
            assert!(reason.starts_with("blocked(no FeatureType"), "{reason}");
        }
        assert!(family("yungsextras:swamp_arch").is_some_and(|f| f.shipped));
        assert!(family("yungsextras:swamp_pillar").is_some_and(|f| f.shipped));
        assert!(family("yungsextras:swamp_cubby").is_some_and(|f| f.shipped));
        assert!(family("yungsextras:swamp_double_arch").is_some_and(|f| f.shipped));
        assert!(family("yungsextras:swamp_church").is_some_and(|f| f.shipped));
        assert!(!family("yungsextras:swamp_ogre").expect("ogre").shipped);
        assert!(family("minecraft:template").is_none(), "not ours");
    }

    #[test]
    fn pillar_picks_use_upstreams_cumulative_draws() {
        // SwampFeatureProcessor: mossy below .45, cracked below .90 (cumulative .45+.45).
        assert_eq!(brick_pick(0.0), "minecraft:mossy_stone_bricks");
        assert_eq!(brick_pick(0.449), "minecraft:mossy_stone_bricks");
        assert_eq!(brick_pick(0.45), "minecraft:cracked_stone_bricks");
        assert_eq!(brick_pick(0.899), "minecraft:cracked_stone_bricks");
        assert_eq!(brick_pick(0.90), "minecraft:stone_bricks");
        assert_eq!(brick_pick(0.999), "minecraft:stone_bricks");
        // Stairs selector: mossy below .6.
        assert!(stairs_pick_mossy(0.599));
        assert!(!stairs_pick_mossy(0.6));
    }

    #[test]
    fn pillar_surface_walk_and_corner_checks_follow_upstream() {
        // Air at y>=70, solid shelf top at y=76 is below origin y=80 path: empty above 76.
        let surface = pillar_surface([16, 80, 0], &mut |p| p[1] >= 77);
        assert_eq!(surface, [16, 76, 0], "walks down to topmost non-air");
        let stuck = pillar_surface([16, 3, 0], &mut |_| true);
        assert_eq!(stuck, [16, 2, 0], "stops at y=2 like upstream (y > 2)");
        // 4-corner 4-down check: refuse only when a corner cell 4 below is air.
        let corner = [14, 76, -2];
        assert!(
            pillar_corners_clear(corner, &mut |_| false),
            "all solid below"
        );
        assert!(
            !pillar_corners_clear(corner, &mut |p: [i32; 3]| p == [17, 72, 1]),
            "east+south corner 4-down air refuses"
        );
    }

    #[test]
    fn pillar_templates_match_the_shipped_nbt_census() {
        let expected = [
            (
                "yungsextras:swamp/pillar/swamp_pillar_0",
                [4, 7, 4],
                41usize,
                12usize,
                3usize,
            ),
            (
                "yungsextras:swamp/pillar/swamp_pillar_1",
                [4, 8, 4],
                45,
                12,
                4,
            ),
            (
                "yungsextras:swamp/pillar/swamp_pillar_2",
                [4, 10, 4],
                72,
                12,
                3,
            ),
        ];
        for (location, size, blocks, gray, light_gray) in expected {
            let template = pillar_template(location).unwrap_or_else(|| panic!("{location} table"));
            assert_eq!(template.size, size, "{location} size");
            assert_eq!(template.blocks.len(), blocks, "{location} block count");
            assert_eq!(
                template
                    .blocks
                    .iter()
                    .filter(|b| b.block == "minecraft:gray_stained_glass")
                    .count(),
                gray,
                "{location} gray base cells"
            );
            assert_eq!(
                template
                    .blocks
                    .iter()
                    .filter(|b| b.block == "minecraft:light_gray_stained_glass")
                    .count(),
                light_gray,
                "{location} light-gray cells"
            );
            for block in template.blocks {
                assert!(
                    block.pos[0] >= 0
                        && block.pos[1] >= 0
                        && block.pos[2] >= 0
                        && block.pos[0] < size[0]
                        && block.pos[1] < size[1]
                        && block.pos[2] < size[2],
                    "{location}: {:?} outside size {size:?}",
                    block.pos
                );
            }
        }
        assert!(pillar_template("yungsextras:swamp/pillar/nope").is_none());
        assert!(pillar_template("yungsextras:swamp/arch/swamp_arch_0").is_none());
    }

    fn shipped_pillar_features() -> Vec<(PathBuf, String)> {
        let dir = root().join("data/yungsextras/worldgen/feature/swamp/pillars");
        files_under(&dir)
            .into_iter()
            .map(|p| {
                let text = fs::read_to_string(&p).expect("pillar feature reads");
                (p, text)
            })
            .collect()
    }

    #[test]
    fn shipped_pillars_use_the_registered_feature_type_flat() {
        let pillars = shipped_pillar_features();
        assert_eq!(pillars.len(), 3, "shipped pillar features");
        let mut locations = Vec::new();
        for (path, text) in &pillars {
            assert_eq!(
                values_of(text, "type").first().copied(),
                Some(PILLAR_FEATURE_TYPE),
                "{path:?}"
            );
            assert!(
                !text.contains("\"config\""),
                "{path:?} keeps the nested 1.21.1 config wrapper; the registered type decodes flat"
            );
            let location = values_of(text, "location");
            assert_eq!(location.len(), 1, "{path:?}: one location");
            let location = location[0];
            assert!(
                location.starts_with("yungsextras:swamp/pillar/"),
                "{location}"
            );
            let relative = location.strip_prefix("yungsextras:").expect("ours");
            assert!(
                root()
                    .join("data/yungsextras/structure")
                    .join(format!("{relative}.nbt"))
                    .is_file(),
                "{path:?}: {location} has no template"
            );
            assert!(pillar_template(location).is_some(), "{location} table");
            locations.push(location.to_owned());
        }
        locations.sort();
        assert_eq!(
            locations,
            [
                "yungsextras:swamp/pillar/swamp_pillar_0",
                "yungsextras:swamp/pillar/swamp_pillar_1",
                "yungsextras:swamp/pillar/swamp_pillar_2"
            ]
        );
    }

    #[test]
    fn shipped_pillar_chains_keep_upstream_without_rng_initializer() {
        let dir = root().join("data/yungsextras/worldgen/placed_feature/swamp/pillars");
        let shipped = files_under(&dir);
        assert_eq!(shipped.len(), 3, "shipped pillar chains");
        for path in shipped {
            let text = fs::read_to_string(&path).expect("placed pillar reads");
            assert!(
                !text.contains("rng_initializer"),
                "{path:?} names the unregistrable placement modifier"
            );
            assert_eq!(
                values_of(&text, "type"),
                vec![
                    "minecraft:rarity_filter",
                    "minecraft:in_square",
                    "minecraft:heightmap",
                    "minecraft:biome"
                ],
                "{path:?}"
            );
            assert_eq!(values_of(&text, "chance"), vec!["1400"], "{path:?}");
            assert_eq!(
                values_of(&text, "heightmap"),
                vec!["WORLD_SURFACE_WG"],
                "{path:?}"
            );
        }
    }

    #[test]
    fn shipped_pillar_modifier_lists_exactly_the_shipped_chains() {
        let path = root().join("data/yungsextras/neoforge/biome_modifier/swamp_pillars.json");
        let text = fs::read_to_string(&path).expect("pillar modifier reads");
        let ids = values_of(&text, "features");
        assert_eq!(ids.len(), 3, "three pillar ids: {ids:?}");
        for id in &ids {
            assert!(id.starts_with("yungsextras:swamp/pillars/"), "{id}");
        }
        assert_eq!(values_of(&text, "step"), vec!["surface_structures"]);
        assert_eq!(
            values_of(&text, "biomes"),
            vec!["#yungsextras:has_structure/swamp_structures"]
        );
    }

    #[test]
    fn cubby_candle_rules_follow_upstream_draws() {
        // candles = nextInt(4)+1; lit = nextFloat() < .1; colour = CANDLES[nextInt(8)].
        assert_eq!(candle_count(0), 1);
        assert_eq!(candle_count(3), 4);
        assert_eq!(candle_count(-1), 1, "clamped below");
        assert_eq!(candle_count(99), 4, "clamped above");
        assert!(candle_lit(0.099));
        assert!(!candle_lit(0.1));
        assert!(!candle_lit(0.9));
        assert_eq!(CANDLE_COLOURS.len(), 8);
        assert_eq!(candle_colour(0), "minecraft:candle");
        assert_eq!(candle_colour(5), "minecraft:green_candle");
        assert_eq!(candle_colour(7), "minecraft:black_candle");
        assert_eq!(candle_colour(-3), "minecraft:candle", "clamped below");
        assert_eq!(candle_colour(42), "minecraft:black_candle", "clamped above");
    }

    #[test]
    fn cubby_templates_match_the_shipped_nbt_census() {
        // (location, size, blocks, gray, light_gray, green_candle, cobblestone)
        let expected = [
            (
                "yungsextras:swamp/cubby/swamp_cubby_0",
                [4, 6, 3],
                60usize,
                12usize,
                6usize,
                2usize,
                6usize,
            ),
            (
                "yungsextras:swamp/cubby/swamp_cubby_1",
                [4, 6, 3],
                53,
                12,
                5,
                2,
                4,
            ),
            (
                "yungsextras:swamp/cubby/swamp_cubby_2",
                [4, 6, 3],
                51,
                12,
                5,
                2,
                5,
            ),
            (
                "yungsextras:swamp/cubby/swamp_cubby_3",
                [4, 5, 3],
                45,
                12,
                7,
                2,
                5,
            ),
            (
                "yungsextras:swamp/cubby/swamp_cubby_4",
                [4, 6, 3],
                60,
                12,
                6,
                2,
                6,
            ),
            (
                "yungsextras:swamp/cubby/swamp_cubby_5",
                [4, 6, 3],
                53,
                12,
                5,
                2,
                4,
            ),
            (
                "yungsextras:swamp/cubby/swamp_cubby_6",
                [4, 6, 3],
                51,
                12,
                5,
                2,
                5,
            ),
            (
                "yungsextras:swamp/cubby/swamp_cubby_7",
                [4, 5, 3],
                45,
                12,
                7,
                2,
                5,
            ),
        ];
        for (location, size, blocks, gray, light, candle, cobble) in expected {
            let t = cubby_template(location).unwrap_or_else(|| panic!("{location} table"));
            assert_eq!(t.size, size, "{location} size");
            assert_eq!(t.blocks.len(), blocks, "{location} blocks");
            let count = |id: &str| t.blocks.iter().filter(|b| b.block == id).count();
            assert_eq!(
                count("minecraft:gray_stained_glass"),
                gray,
                "{location} gray"
            );
            assert_eq!(
                count("minecraft:light_gray_stained_glass"),
                light,
                "{location} light gray"
            );
            assert_eq!(
                count("minecraft:green_candle"),
                candle,
                "{location} candle markers"
            );
            assert_eq!(
                count("minecraft:cobblestone"),
                cobble,
                "{location} cobblestone passthrough cells"
            );
            for block in t.blocks {
                assert!(
                    block.pos[0] >= 0
                        && block.pos[1] >= 0
                        && block.pos[2] >= 0
                        && block.pos[0] < size[0]
                        && block.pos[1] < size[1]
                        && block.pos[2] < size[2],
                    "{location}: {:?} outside {size:?}",
                    block.pos
                );
            }
        }
        assert!(cubby_template("yungsextras:swamp/cubby/nope").is_none());
        assert!(cubby_template("yungsextras:swamp/pillar/swamp_pillar_0").is_none());
    }

    fn shipped_cubby_features() -> Vec<(PathBuf, String)> {
        let dir = root().join("data/yungsextras/worldgen/feature/swamp/cubbies");
        files_under(&dir)
            .into_iter()
            .map(|p| {
                let text = fs::read_to_string(&p).expect("cubby feature reads");
                (p, text)
            })
            .collect()
    }

    #[test]
    fn shipped_cubbies_use_the_registered_feature_type_flat() {
        let cubbies = shipped_cubby_features();
        assert_eq!(cubbies.len(), 8, "shipped cubby features");
        let mut locations = Vec::new();
        for (path, text) in &cubbies {
            assert_eq!(
                values_of(text, "type").first().copied(),
                Some(CUBBY_FEATURE_TYPE),
                "{path:?}"
            );
            assert!(!text.contains("\"config\""), "{path:?} nested config");
            let location = values_of(text, "location");
            assert_eq!(location.len(), 1, "{path:?}");
            let location = location[0];
            assert!(
                location.starts_with("yungsextras:swamp/cubby/"),
                "{location}"
            );
            assert!(cubby_template(location).is_some(), "{location} table");
            locations.push(location.to_owned());
        }
        locations.sort();
        assert_eq!(locations.len(), 8);
        assert_eq!(locations[0], "yungsextras:swamp/cubby/swamp_cubby_0");
        assert_eq!(locations[7], "yungsextras:swamp/cubby/swamp_cubby_7");
    }

    #[test]
    fn shipped_cubby_chains_keep_upstream_without_rng_initializer() {
        let dir = root().join("data/yungsextras/worldgen/placed_feature/swamp/cubbies");
        let shipped = files_under(&dir);
        assert_eq!(shipped.len(), 8, "shipped cubby chains");
        for path in shipped {
            let text = fs::read_to_string(&path).expect("placed cubby reads");
            assert!(!text.contains("rng_initializer"), "{path:?}");
            assert_eq!(
                values_of(&text, "type"),
                vec![
                    "minecraft:rarity_filter",
                    "minecraft:in_square",
                    "minecraft:heightmap",
                    "minecraft:biome"
                ],
                "{path:?}"
            );
            assert_eq!(values_of(&text, "chance"), vec!["2000"], "{path:?}");
        }
    }

    #[test]
    fn shipped_cubby_modifier_lists_exactly_the_shipped_chains() {
        let path = root().join("data/yungsextras/neoforge/biome_modifier/swamp_cubbies.json");
        let text = fs::read_to_string(&path).expect("cubby modifier reads");
        let ids = values_of(&text, "features");
        assert_eq!(ids.len(), 8, "eight cubby ids: {ids:?}");
        for id in &ids {
            assert!(id.starts_with("yungsextras:swamp/cubbies/"), "{id}");
        }
        assert_eq!(values_of(&text, "step"), vec!["surface_structures"]);
        assert_eq!(
            values_of(&text, "biomes"),
            vec!["#yungsextras:has_structure/swamp_structures"]
        );
    }

    #[test]
    fn double_arch_checks_are_east_west_feet_only() {
        // Upstream: checks at corner (x-4) and corner+EAST 8 (x+4), 4-down.
        // No south checks exist for this family (depth-1 templates).
        let corner = [12, 76, 0];
        assert!(
            double_arch_corners_clear(corner, &mut |_| false),
            "both feet solid below"
        );
        assert!(
            !double_arch_corners_clear(corner, &mut |p: [i32; 3]| p == [12, 72, 0]),
            "west foot 4-down air refuses"
        );
        assert!(
            !double_arch_corners_clear(corner, &mut |p: [i32; 3]| p == [20, 72, 0]),
            "east foot (+8) 4-down air refuses"
        );
        assert!(
            double_arch_corners_clear(corner, &mut |p: [i32; 3]| p == [12, 72, 3]),
            "south air does NOT refuse double-arch (no south checks)"
        );
        assert!(
            double_arch_corners_clear(corner, &mut |p: [i32; 3]| p == [15, 72, 0]),
            "interior +3 air does NOT refuse (that is the pillar square form)"
        );
    }

    #[test]
    fn double_arch_templates_match_the_shipped_nbt_census() {
        // (index, height, total blocks); every template is 9xHx1 with 3 gray feet.
        let expected: [(usize, i32, usize); 22] = [
            (0, 6, 25),
            (1, 6, 21),
            (2, 6, 19),
            (3, 6, 15),
            (4, 6, 13),
            (5, 5, 11),
            (6, 5, 13),
            (7, 5, 15),
            (8, 5, 17),
            (9, 5, 19),
            (10, 6, 21),
            (11, 6, 23),
            (12, 6, 20),
            (13, 6, 18),
            (14, 6, 15),
            (15, 6, 13),
            (16, 5, 11),
            (17, 6, 13),
            (18, 6, 15),
            (19, 6, 18),
            (20, 6, 20),
            (21, 6, 23),
        ];
        for (index, height, total) in expected {
            let location = format!("yungsextras:swamp/double_arch/swamp_double_arch_{index}");
            let t = double_arch_template(&location).unwrap_or_else(|| panic!("{location} table"));
            assert_eq!(t.size, [9, height, 1], "{location} size");
            assert_eq!(t.blocks.len(), total, "{location} blocks");
            let count = |id: &str| t.blocks.iter().filter(|b| b.block == id).count();
            assert_eq!(
                count("minecraft:gray_stained_glass"),
                3,
                "{location} gray feet"
            );
            assert_eq!(
                count("minecraft:light_gray_stained_glass"),
                0,
                "{location} light gray"
            );
            assert_eq!(
                count("minecraft:green_candle"),
                0,
                "{location} candle markers"
            );
            for block in t.blocks {
                assert!(
                    block.pos[0] >= 0
                        && block.pos[1] >= 0
                        && block.pos[2] >= 0
                        && block.pos[0] < 9
                        && block.pos[1] < height
                        && block.pos[2] < 1,
                    "{location}: {:?} outside size",
                    block.pos
                );
            }
        }
        assert!(double_arch_template("yungsextras:swamp/double_arch/nope").is_none());
        assert!(double_arch_template("yungsextras:swamp/cubby/swamp_cubby_0").is_none());
    }

    fn shipped_double_arch_features() -> Vec<(PathBuf, String)> {
        let dir = root().join("data/yungsextras/worldgen/feature/swamp/double_arches");
        files_under(&dir)
            .into_iter()
            .map(|p| {
                let text = fs::read_to_string(&p).expect("double arch feature reads");
                (p, text)
            })
            .collect()
    }

    #[test]
    fn shipped_double_arches_use_the_registered_feature_type_flat() {
        let arches = shipped_double_arch_features();
        assert_eq!(arches.len(), 22, "shipped double arch features");
        for (path, text) in &arches {
            assert_eq!(
                values_of(text, "type").first().copied(),
                Some(DOUBLE_ARCH_FEATURE_TYPE),
                "{path:?}"
            );
            assert!(!text.contains("\"config\""), "{path:?} nested config");
            let location = values_of(text, "location");
            assert_eq!(location.len(), 1, "{path:?}");
            assert!(
                location[0].starts_with("yungsextras:swamp/double_arch/"),
                "{}",
                location[0]
            );
            assert!(
                double_arch_template(location[0]).is_some(),
                "{} table",
                location[0]
            );
        }
    }

    #[test]
    fn shipped_double_arch_chains_keep_upstream_without_rng_initializer() {
        let dir = root().join("data/yungsextras/worldgen/placed_feature/swamp/double_arches");
        let shipped = files_under(&dir);
        assert_eq!(shipped.len(), 22, "shipped double arch chains");
        for path in shipped {
            let text = fs::read_to_string(&path).expect("placed double arch reads");
            assert!(!text.contains("rng_initializer"), "{path:?}");
            assert_eq!(
                values_of(&text, "type"),
                vec![
                    "minecraft:rarity_filter",
                    "minecraft:in_square",
                    "minecraft:heightmap",
                    "minecraft:biome"
                ],
                "{path:?}"
            );
            assert_eq!(values_of(&text, "chance"), vec!["2400"], "{path:?}");
        }
    }

    #[test]
    fn shipped_double_arch_modifier_lists_exactly_the_shipped_chains() {
        let path = root().join("data/yungsextras/neoforge/biome_modifier/swamp_double_arches.json");
        let text = fs::read_to_string(&path).expect("double arch modifier reads");
        let ids = values_of(&text, "features");
        assert_eq!(ids.len(), 22, "twenty-two double arch ids: {ids:?}");
        for id in &ids {
            assert!(id.starts_with("yungsextras:swamp/double_arches/"), "{id}");
        }
        assert_eq!(values_of(&text, "step"), vec!["surface_structures"]);
        assert_eq!(
            values_of(&text, "biomes"),
            vec!["#yungsextras:has_structure/swamp_structures"]
        );
    }

    #[test]
    fn church_checks_are_the_twelve_by_four_square() {
        // Upstream: checks at corner, +4 south, +12 east, +4s/+12e, all 4-down.
        let corner = [10, 76, -2];
        assert!(church_corners_clear(corner, &mut |_| false), "all solid");
        for cell in [[10, 72, -2], [10, 72, 2], [22, 72, -2], [22, 72, 2]] {
            assert!(
                !church_corners_clear(corner, &mut |p: [i32; 3]| p == cell),
                "air at {cell:?} refuses"
            );
        }
        assert!(
            church_corners_clear(corner, &mut |p: [i32; 3]| p == [13, 72, 0]),
            "interior +3 air does NOT refuse church"
        );
        assert!(
            church_corners_clear(corner, &mut |p: [i32; 3]| p == [18, 72, -2]),
            "double-arch +8 point does NOT refuse church"
        );
    }

    #[test]
    fn church_template_matches_the_shipped_nbt_census() {
        let t = church_template("yungsextras:swamp/misc/swamp_church").expect("church table");
        assert_eq!(t.size, [13, 13, 5]);
        assert_eq!(t.blocks.len(), 273);
        let count = |id: &str| t.blocks.iter().filter(|b| b.block == id).count();
        assert_eq!(count("minecraft:gray_stained_glass"), 61);
        assert_eq!(count("minecraft:light_gray_stained_glass"), 32);
        assert_eq!(count("minecraft:green_candle"), 7);
        assert_eq!(count("minecraft:cobblestone"), 14);
        assert!(
            t.blocks
                .iter()
                .filter(|b| b.block == "minecraft:gray_stained_glass")
                .all(|b| b.pos[1] == 0),
            "all gray markers sit in the base layer"
        );
        for block in t.blocks {
            assert!(
                block.pos[0] >= 0
                    && block.pos[0] < 13
                    && block.pos[1] >= 0
                    && block.pos[1] < 13
                    && block.pos[2] >= 0
                    && block.pos[2] < 5,
                "{:?} outside size",
                block.pos
            );
        }
        assert!(church_template("yungsextras:swamp/misc/nope").is_none());
        assert!(church_template("yungsextras:swamp/cubby/swamp_cubby_0").is_none());
    }

    #[test]
    fn shipped_church_uses_the_registered_feature_type_flat() {
        let path = root().join("data/yungsextras/worldgen/feature/swamp/misc/swamp_church.json");
        let text = fs::read_to_string(&path).expect("church feature reads");
        assert_eq!(
            values_of(&text, "type").first().copied(),
            Some(CHURCH_FEATURE_TYPE)
        );
        assert!(!text.contains("\"config\""), "nested config wrapper kept");
        assert_eq!(
            values_of(&text, "location"),
            vec!["yungsextras:swamp/misc/swamp_church"]
        );
    }

    #[test]
    fn shipped_church_chain_and_modifier_follow_upstream() {
        let placed =
            root().join("data/yungsextras/worldgen/placed_feature/swamp/misc/swamp_church.json");
        let text = fs::read_to_string(&placed).expect("placed church reads");
        assert!(!text.contains("rng_initializer"));
        assert_eq!(
            values_of(&text, "type"),
            vec![
                "minecraft:rarity_filter",
                "minecraft:in_square",
                "minecraft:heightmap",
                "minecraft:biome"
            ]
        );
        assert_eq!(values_of(&text, "chance"), vec!["3000"]);
        let path = root().join("data/yungsextras/neoforge/biome_modifier/swamp_church.json");
        let text = fs::read_to_string(&path).expect("church modifier reads");
        assert_eq!(
            values_of(&text, "features"),
            vec!["yungsextras:swamp/misc/swamp_church"]
        );
        assert_eq!(values_of(&text, "step"), vec!["surface_structures"]);
        assert_eq!(
            values_of(&text, "biomes"),
            vec!["#yungsextras:has_structure/swamp_structures"]
        );
    }
}
