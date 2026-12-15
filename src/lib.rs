//! YUNG's Extras — the one `impl Hooks` at the crate root.
//!
//! The swamp arch family is placed by the world generation from data
//! (`data/yungsextras/worldgen/`, `data/yungsextras/neoforge/biome_modifier/`).
//! The swamp pillar, cubby, double-arch and church families additionally
//! register native feature types (`yungsextras:swamp_pillar`,
//! `yungsextras:swamp_cubby`, `yungsextras:swamp_double_arch`,
//! `yungsextras:swamp_church`): their placer replays the upstream swamp
//! features — surface walk, per-family air-depth corner refusals, centred
//! template, then `SwampFeatureProcessor` (including the candle branch for
//! cubbies and church) — over the embedded template tables
//! (`src/*_templates.rs`, generated from the shipped `.nbt` files by the
//! `tools/gen_*.py` scripts), because `FeatureContext` has no template loader.
//! Nothing registers a block, an item or an entity.
//!
//! `src/runtime.rs` is the port's catalogue and pure swamp rules; this file
//! is only the registration and the world-facing placer.
pub mod church_templates;
pub mod cubby_templates;
pub mod doublearch_templates;
pub mod pillar_templates;
pub mod runtime;

use mod_api::{
    BlockKey, BlockUpdateFlags, DatapackField, DatapackFieldKind, DatapackValue, FeatureContext,
    FeatureError, FeatureType, Hooks, Registrar, RegistrationContext,
};
use std::collections::HashMap;

#[derive(Default)]
struct Mod;

/// The swamp placer shared by the pillar and cubby feature types: stateless
/// apart from the block keys resolved at registration. Deterministic for a
/// given seed, origin, config and draws.
struct PillarPlacer {
    keys: HashMap<&'static str, BlockKey>,
}

const PILLAR_OUTPUTS: &[&str] = &[
    "minecraft:stone_bricks",
    "minecraft:mossy_stone_bricks",
    "minecraft:cracked_stone_bricks",
    "minecraft:stone_brick_stairs",
    "minecraft:mossy_stone_brick_stairs",
];

const FACINGS: [&str; 4] = ["north", "south", "west", "east"];

impl PillarPlacer {
    fn state(
        &self,
        context: &mut dyn FeatureContext,
        block: &str,
        props: &[(&str, &str)],
    ) -> Option<mod_api::BlockState> {
        let key = *self.keys.get(block)?;
        if props.is_empty() {
            Some(context.state(key))
        } else {
            Some(context.state_with(key, props))
        }
    }

    fn set(
        &self,
        context: &mut dyn FeatureContext,
        pos: [i32; 3],
        block: &str,
        props: &[(&str, &str)],
    ) -> bool {
        let Some(state) = self.state(context, block, props) else {
            return false;
        };
        let flags = BlockUpdateFlags::NEIGHBORS | BlockUpdateFlags::CLIENTS;
        context.set_block(pos, state, flags)
    }

    /// Upstream fill-down predicate, as the context can answer it: air, or a
    /// liquid block (water/lava by metadata name). Replaceable non-fluid
    /// blocks (tall grass and the like) are the recorded residue.
    fn fillable(&self, context: &mut dyn FeatureContext, pos: [i32; 3]) -> bool {
        let Some(state) = context.block(pos) else {
            return false;
        };
        if context.is_air(state) {
            return true;
        }
        context
            .metadata()
            .name(state.block())
            .is_ok_and(|name| name == "minecraft:water" || name == "minecraft:lava")
    }
}

impl FeatureType for PillarPlacer {
    fn place(
        &self,
        context: &mut dyn FeatureContext,
        origin: [i32; 3],
    ) -> Result<bool, FeatureError> {
        let Some(DatapackValue::Text(location)) = context.config().get("location").cloned() else {
            return Ok(false);
        };
        // One placer shape for all four families: normalise any table set to
        // (size, [(pos, block, props)], check_form) and run the identical
        // replay. Pillar/cubby check four corners (+3 square), double-arch
        // only its two feet (+8 east), church its +12/+4 square.
        #[derive(Clone, Copy)]
        enum CheckForm {
            Square,
            EastWest,
            Church,
        }
        type View<'a> = (
            [i32; 3],
            Vec<([i32; 3], &'a str, &'a [(&'a str, &'a str)])>,
            CheckForm,
        );
        let view: View;
        if let Some(template) = runtime::pillar_template(&location) {
            view = (
                template.size,
                template
                    .blocks
                    .iter()
                    .map(|b| (b.pos, b.block, b.props))
                    .collect(),
                CheckForm::Square,
            );
        } else if let Some(template) = runtime::cubby_template(&location) {
            view = (
                template.size,
                template
                    .blocks
                    .iter()
                    .map(|b| (b.pos, b.block, b.props))
                    .collect(),
                CheckForm::Square,
            );
        } else if let Some(template) = runtime::double_arch_template(&location) {
            view = (
                template.size,
                template
                    .blocks
                    .iter()
                    .map(|b| (b.pos, b.block, b.props))
                    .collect(),
                CheckForm::EastWest,
            );
        } else if let Some(template) = runtime::church_template(&location) {
            view = (
                template.size,
                template
                    .blocks
                    .iter()
                    .map(|b| (b.pos, b.block, b.props))
                    .collect(),
                CheckForm::Church,
            );
        } else {
            return Ok(false);
        }
        let (size, blocks, checks) = &view;
        let size = *size;
        let checks = *checks;
        let is_empty = |context: &mut dyn FeatureContext, pos: [i32; 3]| {
            context.block(pos).is_some_and(|s| context.is_air(s))
        };
        let surface = runtime::pillar_surface(origin, &mut |pos| is_empty(context, pos));
        let corner = [
            surface[0] - size[0] / 2,
            surface[1],
            surface[2] - size[2] / 2,
        ];
        let clear = match checks {
            CheckForm::EastWest => {
                runtime::double_arch_corners_clear(corner, &mut |pos| is_empty(context, pos))
            }
            CheckForm::Church => {
                runtime::church_corners_clear(corner, &mut |pos| is_empty(context, pos))
            }
            CheckForm::Square => {
                runtime::pillar_corners_clear(corner, &mut |pos| is_empty(context, pos))
            }
        };
        if !clear {
            return Ok(false);
        }
        let at = |rel: [i32; 3]| [corner[0] + rel[0], corner[1] + rel[1], corner[2] + rel[2]];
        // Phase 1: place the template as authored (Rotation/Mirror NONE).
        // Blocks no processor branch touches (cobblestone, walls, chiseled
        // brick, campfire) stay exactly as placed here: passthrough.
        let mut placed = false;
        for &(pos, block, props) in blocks {
            placed |= self.set(context, at(pos), block, props);
        }
        // Phase 2: SwampFeatureProcessor, in upstream order.
        for &(rel, _, _) in blocks
            .iter()
            .filter(|&&(_, b, _)| b == "minecraft:gray_stained_glass")
        {
            let pos = at(rel);
            let pick = runtime::brick_pick(context.random().next_float());
            placed |= self.set(context, pos, pick, &[]);
            let mut below = [pos[0], pos[1] - 1, pos[2]];
            while self.fillable(context, below) {
                let fill_pick = runtime::brick_pick(context.random().next_float());
                placed |= self.set(context, below, fill_pick, &[]);
                below[1] -= 1;
            }
        }
        for &(rel, _, _) in blocks
            .iter()
            .filter(|&&(_, b, _)| b == "minecraft:light_gray_stained_glass")
        {
            let mossy = runtime::stairs_pick_mossy(context.random().next_float());
            let facing = FACINGS[(context.random().next_int_bound(4).max(0) as usize) % 4];
            let id = if mossy {
                "minecraft:mossy_stone_brick_stairs"
            } else {
                "minecraft:stone_brick_stairs"
            };
            let props: [(&str, &str); 4] = [
                ("facing", facing),
                ("half", "bottom"),
                ("shape", "straight"),
                ("waterlogged", "false"),
            ];
            placed |= self.set(context, at(rel), id, &props);
        }
        for &(rel, _, _) in blocks
            .iter()
            .filter(|&&(_, b, _)| b == "minecraft:stone_bricks")
        {
            let pick = runtime::brick_pick(context.random().next_float());
            placed |= self.set(context, at(rel), pick, &[]);
        }
        for &(rel, _, props) in blocks
            .iter()
            .filter(|&&(_, b, _)| b == "minecraft:stone_brick_stairs")
        {
            let id = if runtime::stairs_pick_mossy(context.random().next_float()) {
                "minecraft:mossy_stone_brick_stairs"
            } else {
                "minecraft:stone_brick_stairs"
            };
            placed |= self.set(context, at(rel), id, props);
        }
        // Candle branch (cubbies only; pillar templates carry none): upstream
        // draw order per candle is count, lit, colour.
        for &(rel, _, _) in blocks
            .iter()
            .filter(|&&(_, b, _)| b == "minecraft:green_candle")
        {
            let candles = runtime::candle_count(context.random().next_int_bound(4));
            let lit = runtime::candle_lit(context.random().next_float());
            let colour = runtime::candle_colour(context.random().next_int_bound(8));
            let candles_text = match candles {
                1 => "1",
                2 => "2",
                3 => "3",
                _ => "4",
            };
            let props: [(&str, &str); 3] = [
                ("candles", candles_text),
                ("lit", if lit { "true" } else { "false" }),
                ("waterlogged", "false"),
            ];
            placed |= self.set(context, at(rel), colour, &props);
        }
        Ok(placed)
    }
}

#[mod_api::horizon_mod]
impl Hooks for Mod {
    fn register(&self, registrar: &mut dyn Registrar, _context: &RegistrationContext) {
        let mut keys: HashMap<&'static str, BlockKey> = HashMap::new();
        for id in PILLAR_OUTPUTS {
            keys.insert(id, registrar.block_key(id));
        }
        for id in runtime::CANDLE_COLOURS {
            keys.insert(id, registrar.block_key(id));
        }
        for template in pillar_templates::PILLARS {
            for block in template.blocks {
                keys.entry(block.block)
                    .or_insert_with(|| registrar.block_key(block.block));
            }
        }
        for template in cubby_templates::CUBBIES {
            for block in template.blocks {
                keys.entry(block.block)
                    .or_insert_with(|| registrar.block_key(block.block));
            }
        }
        for template in doublearch_templates::DOUBLE_ARCHES {
            for block in template.blocks {
                keys.entry(block.block)
                    .or_insert_with(|| registrar.block_key(block.block));
            }
        }
        for template in church_templates::CHURCHES {
            for block in template.blocks {
                keys.entry(block.block)
                    .or_insert_with(|| registrar.block_key(block.block));
            }
        }
        let location_field = || {
            vec![DatapackField::required(
                "location",
                DatapackFieldKind::Identifier,
            )]
        };
        registrar.register_feature_type(
            "swamp_pillar",
            location_field(),
            PillarPlacer { keys: keys.clone() },
        );
        registrar.register_feature_type(
            "swamp_cubby",
            location_field(),
            PillarPlacer { keys: keys.clone() },
        );
        registrar.register_feature_type(
            "swamp_double_arch",
            location_field(),
            PillarPlacer { keys: keys.clone() },
        );
        registrar.register_feature_type("swamp_church", location_field(), PillarPlacer { keys });
    }
}
