# YUNG's Extras for Horizon

The swamp and desert decoration of YUNG's Extras (upstream
`yungnickyoung/YUNGs-Extras`, LGPL-3.0-only, version 1.21.1-NeoForge-5.1.1),
carried to Minecraft **26.3** on Horizon's mod API **0.2**.

The mod is eleven Java *feature types* that place one structure template at a
feature's origin, plus one Java placement-modifier type that reseeds the
placement random. This package registers all eleven feature types natively and
replays their upstream placement in Rust; the placement modifier has no
registration surface at this pin and is dropped from the shipped chains.

## What places

All eleven families, through their own registered feature types:

- **swamp** — arches (11 templates), double arches (22), pillars (3), cubbies
  (8), the church (1) and the ogre (1);
- **desert** — wells (9), obelisks (4), and the ruins, giant torch and
  chillzone (1 each).

Each placer replays the upstream rules: the surface search, the family's corner
or terrain refusals (the arches check both feet 4 blocks down, the double arch
its two feet, the church its +12/+4 square, the wells their 7-deep sand-surface
test), the template centred as upstream centres it, and the marker processing
(weighted stone bricks and stairs, random candles, the wells' suspicious sand).
Every family has a biome modifier and generates at the mod's own rarity.

## What does not

- **`yungsextras:rng_initializer`**: the mod reseeds the placement random per
  position; the pin has no placement-modifier registration, so chains use the
  game's per-feature random (placement positions and rarity unaffected).
- **Chest and suspicious-sand loot**: the 3 desert loot tables ship
  byte-identically, but assigning them needs a block-entity surface the pin does
  not back, so chests place empty and brushed suspicious sand yields nothing.

All 62 templates ship, so every piece can also be placed by hand:

```
/place template yungsextras:desert/wells/well_lg
/place template yungsextras:swamp/misc/swamp_church
```

## Licence

LGPL-3.0-only. `LICENSE` is the GNU Lesser General Public License version 3 as
the upstream jar ships it; `LICENSE-NOTICE.md` names the upstream authors, the
jar and where each file came from. The complete corresponding source of this
port is this package's own `Cargo.toml`, `src/` and `tools/`.
