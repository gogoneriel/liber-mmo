# Torre Infinita — open shared climb

Contract for the Infinity Tower: eight original creature meshes, a stone
arena dress, and an **open shared** multi-floor climb (not private dungeon
rooms). [`vision.md`](vision.md) wins for nations, colors and classes;
[`classes.md`](classes.md) is the mesh pipeline precedent; [`social.md`](social.md)
covers open entry and optional parties. This file is the tower contract.

Owner decision, 2026-12-08: this pack enters scope by operator override while
the wallet feed lists no building item for it — the same override pattern as
milestone 3. The backlog records the switch. Work ships to `main` as pull
requests merged after the required CI check.

## What changes, what never changes

Replaces: the tower enemies stop being the six class meshes. Every tower
body, trio and boss, becomes one of the eight creatures below. The six class
meshes stay player-only, untouched under `assets/characters/`.

Open shared rules (owner, 2026-12-11):

- Two Tower processes: **PvE on UDP 7778** and **PvP on UDP 7779**
  (`--server --tower --tower-pvp --port=7779`); soft cap ~40 each. Solo
  entry allowed; parties are optional and formable inside. All climbers on
  a server share the same world and see each other on the same floor. The
  player picks PvE or PvP in the Main Menu and at the Castle's Guardião da
  Torre; the HUD shows the mode badge.
- Floors are separate zones in that process (Y isolation). Ascend is
  personal: walking the portal moves that player to floor N+1 without
  wiping others still on N.
- A floor fields **8 trash + boss** (milestone twin-boss floors keep their
  extra elite). Trash and boss respawn in **120 s**. Boss death opens a
  **floor-wide portal for 120 s**; expiry does not kick climbers.
- Aggro on proximity (`MobData.SIGHT_RANGE`) or damage. Vanish / Fade /
  Predator clear aggro immediately. No PvP on the PvE server (every nation
  fights as one side). Player death respawns at that floor’s entrance.
  Ranking stays personal best floor; PvP entries carry a `[PvP]` badge.
- Kill EXP/gold/drops: party members who hit that mob and stand within 40 m.
  Each eligible member gets the full kill EXP. Gold is split equally. ETH
  pieces go to one random eligible member. A solo climber with no party is
  eligible when they hit and are within 40 m. The War of Nations field stays
  last-hit.
- Clear EXP/gold: damagers and their party members on that floor.
- Trade is open on every floor. On the PvP server, different nations may
  trade only when both stand in that floor's Safe Zone. Same-nation trade
  is open in combat. The War of Nations still blocks trade.
- Tower level and EXP are per player (server tables, saved to the character
  slot), not one pool for the whole room.

PvP server rules (owner, 2026-12-13):

- Rocket, Arbone and Uni are mutually hostile; same-nation players are
  allies and can heal and buff each other. Parties are same-nation only.
- **Safe Zone**: a 9 m radius around the Alquimista, on every floor (each
  floor has its own Alquimista). Nobody inside deals or takes PvP damage
  (attacker or victim inside = no hit), and mobs do not aggro players
  standing in it. Floor entrances and respawns sit inside it.
- Mobs and floor clears give **2x EXP** on PvP (floor 1: kill 16, clear 32; higher floors keep the +25% per floor on top); PvE
  stays 1x.
- Dying to a player costs **1% of that player’s total cumulative XP** (can
  lose a level, never below level 1). **50% of the loss goes to the
  killer.** Dying to a mob or a hazard also costs **1% of total cumulative
  XP**; the mob gains nothing. The same mob-death loss applies on the PvE
  Tower and in hunting zones. The victim respawns at the current floor’s
  entrance, invulnerable for a moment.

Never changes:

- `MobAI` core states (wander, chase, windup, return). Creatures differ by
  stats and tower posts.
- Gameplay capsules: radius 0.4, height 1.8. Milestone-2 `tools/run-test.sh`
  rows stay named `combat`, `respawn`, `capture`, `match-time`,
  `match-tiebreak`, `match-points`.
- vision.md names, colors and classes.

## Roster

Eight biped creatures, Ether-dungeon originals in weathered stone, dark
metal and crystal glow. One distinct silhouette each; accents teal, gold or
purple, never the nation colors. Mesh ids follow the class pattern
(`tripo_<code>`).

| Code | PT name | es-AR name | Echoes | Accent |
| --- | --- | --- | --- | --- |
| `crypt_brute` | Bruto de Sepulcro | Bruto del Sepulcro | warrior | teal |
| `obsidian_stalker` | Espreitador de Obsidiana | Acechador de Obsidiana | assassin | teal |
| `ether_fletcher` | Arqueiro do Ether | Arquero del Ether | archer | teal/gold |
| `ash_acolyte` | Acólito Cinéreo | Acólito Ceniciento | black mage | purple |
| `seal_warden` | Guardião do Selo | Guardián del Sello | paladin | gold |
| `lumen_monk` | Monge Luminar | Monje Luminar | white mage | gold |
| `floor_warden` | Vulto do Andar | Vulto del Piso | elite boss, melee | gold |
| `tower_eye` | Olho da Torre | Ojo de la Torre | elite boss, caster | gold |

## Floors

A floor fields eight regular enemies plus one boss (or twin elites on
milestone floors). Kill EXP and clear EXP still follow `TowerData` (doubled
on the PvP server through `TowerData.xp_multiplier`); level
cost rises the same way. Creature class echoes stay one-for-one with the
roster above. The boss is the elite of its role at `BOSS_VISUAL` 1.5x with
boss multipliers: `floor_warden` for melee boss classes, `tower_eye` for
ranged. Hand-crafted layouts live in `TowerFloors.spec`.

A creature keeps its class code underneath: HP, strike, skills and MobAI
read the class. Only the mesh, the overhead name (no class line) and the
tower card's foe line change. Names live in `Locale` for all five
languages; "Ether" stays untranslated, as in the tower lines.

## Creature stats

Pass 1 ships every stat at the existing values, so the tower changes how it
looks, not how it plays. The one per-creature row is the visual scale,
`TowerData.CREATURE_SCALE` (1.0 to 1.2 on top of the 2.2 m body, then the
boss 1.5x). `MobData` stays the war training contract. Everything a pawn
reads stays on capsules; only the visual body scales. Per-creature sight,
speed or strike rows are a later pass with their own tests.

Creature clips: the strike is the vendor `slash` cut to its real swing
(`tools/creature_clips.py --trim`), and the hips keep their height but not
their travel, so the death fall lies on the ground.

## Mesh pipeline (the classes.md path, unchanged)

Approved single-character image → Tripo image-to-model (PBR, ~50k faces) →
prune stray clusters → biped rig → Tripo preset motions `idle`, `walk`,
`run`, `strike`, `hit`, `death` → standalone retarget clips (never the
vendor's baked GLB) → `tools/graft_animations.py` →
`tools/prune_mesh_clusters.py` → `tools/fix_idle_pose.py` when idle is new
→ `*_clips.tres`. Root motion stays stripped. The Tripo rigs face +X; the
pawn yaws −90°. The models pivot at the feet and stand 1 unit tall; the
pawn scales them by `CREATURE_SCALE`. Never a lineup sheet: the generator
fuses a sheet into one model.

Assets land under `assets/tower/mobs/<code>/`: the mesh glb, the clips
tres, and the color, ORM and normal textures. `assets/characters/` is
never touched.

## Arena

A tower-mode-only stone hall, assembled in Godot from the set pieces below
around the existing tower floor coordinates — player spawn, camp posts and
boss post unchanged. Pass 1 pieces carry no collision: they are visual
dress, so no gameplay rule moves. No ceiling mesh; the tower visit darkens
the sky and adds fog in tower mode only. The war field, the menu and the
multiplayer match stay untouched.

Pieces under `assets/tower/environment/`:

| File base | Piece |
| --- | --- |
| `tower_env_floor` | octagonal rune floor slab |
| `tower_env_wall` | broken cloister wall segment |
| `tower_env_pillar` | rune pillar |
| `tower_env_stairs` | ascending stairs with door arch, the boss-post backdrop |
| `tower_env_altar` | central altar |
| `tower_env_brazier` | stone brazier with a golden flame |
| `tower_env_statue` | collapsed knight statue with rubble |

`tower_env_key.jpg` is key art only: reference and card material, never
modeled.

The field's ground, wall and plinth colliders keep their sizes. A stone
dais the size of the plinth collider carries the altar, and both the ground
and dais use the tiled flagstone PBR maps (`tower_ground_albedo.jpg`,
`tower_ground_normal.png`, `tower_ground_roughness.jpg`) with world
triplanar mapping. Above and through the cloister arches, a 360°
equirectangular panorama (`tower_sky_panorama.jpg`) renders the rising
gothic galleries and teal/gold Ether mist of the infinite tower shaft. The
stairs' foot meets the boss post and their arch passes through a doorway in
the west wall. `World.TOWER_PIECE_TURN` turns each modeled front onto +Z,
and slabs fit by their walking surface, under the raised rim.

## Gates

- Show the image and stop. No Tripo call that spends credits before the
  corresponding image is approved in this repo.
- Show the finished mesh in the solo field before it lands under
  `assets/tower/`. Follow liber-play for the shot, and again after the
  pawn plays the new clips. Print `play: ok` only after the picture shows
  the strike.
- `tools/check-gates.sh` before gameplay edits; `tools/run-test.sh` still
  prints `players_seen=2` with units green.
- One Tripo task at a time. Fifteen generations in the pack — eight
  creatures and seven environment pieces — plus rig and retarget processing
  per creature.
- One pull request per production step, merged after the required CI
  check.

## Production order

1. `crypt_brute` first: the pipeline proof, end to end.
2. The rest of the roster, elites last.
3. Environment pieces, then arena assembly.
4. Integration: trio swap, boss by role, visual scale, locale names, TowerCard
   line — one PR, with `test_tower_data.gd` updated in the same PR.

## Prompt pack

The owner generates these in ChatGPT and saves them under
`docs/design/images/`. One image per prompt, one character per image, tall
portrait if the tool allows, whole body head to toe with margin. The neutral
gray background is required: these are modeling references, not scenes.
Never ask for a lineup sheet.

### Creatures

#### `docs/design/images/tower_crypt_brute.jpg` — Bruto de Sepulcro

```
Hulking dungeon brute golem for a dark fantasy video game, full-body single-character concept art for 3D modeling: standing centered facing the camera in a neutral pose, arms relaxed at its sides, entire body visible head to toe. Body of stacked mortared stone slabs bound with rusted iron bands, moss in the cracks, thick teal crystal veins glowing through the chest and forearms, small heavy helmeted head with no visible eyes. It rests a colossal stone maul with a teal crystal core in its head on one shoulder. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, highly detailed, no text, no watermark, no other characters, no scenery.
```

#### `docs/design/images/tower_obsidian_stalker.jpg` — Espreitador de Obsidiana

```
Lean dungeon stalker creature for a dark fantasy video game, full-body single-character concept art for 3D modeling: standing in a low hunched pose facing the camera, entire body visible head to toe. Body of jagged obsidian shards and thin dark sinew, a single glowing teal seam running down the chest, long blade-like shard forearms instead of hands, sharp shoulder spikes, narrow featureless face with two faint glowing teal eyes. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, highly detailed, no text, no watermark, no other characters, no scenery.
```

#### `docs/design/images/tower_ether_fletcher.jpg` — Arqueiro do Ether

```
Gaunt stone archer statue brought to life, for a dark fantasy video game, full-body single-character concept art for 3D modeling: standing centered facing the camera holding a carved stone bow at its side, entire body visible head to toe. Cracked gray marble body with repaired seams of golden kintsugi-like mortar, teal light glowing through a face crack and hollow eyes, a stone quiver of crystal arrows on its back, tattered stone-carved cloth at the waist. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, highly detailed, no text, no watermark, no other characters, no scenery.
```

#### `docs/design/images/tower_ash_acolyte.jpg` — Acólito Cinéreo

```
Tall hooded ash acolyte for a dark fantasy video game, full-body single-character concept art for 3D modeling: standing centered facing the camera in a neutral pose, entire body visible head to toe. Layered ash-gray robes fused to cracked stone skin, hollow hood with a small purple flame flickering inside instead of a face, one hand raising a swinging iron censer lantern on a chain with purple embers drifting from it, ash stains on the robe hem. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, highly detailed, no text, no watermark, no other characters, no scenery.
```

#### `docs/design/images/tower_seal_warden.jpg` — Guardião do Selo

```
Massive dungeon warden golem for a dark fantasy video game, full-body single-character concept art for 3D modeling: standing centered facing the camera behind an enormous kite-shaped stone shield carved with a golden sun seal, entire body visible head to toe. Broad body of chiseled granite blocks joined with glowing golden mortar seams, stubby legs, one hand resting on the shield rim, the other holding a short heavy warhammer with a gold-cored head. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, highly detailed, no text, no watermark, no other characters, no scenery.
```

#### `docs/design/images/tower_lumen_monk.jpg` — Monge Luminar

```
Slender stone monk statue brought to life, for a dark fantasy video game, full-body single-character concept art for 3D modeling: standing centered facing the camera in a serene prayer pose, entire body visible head to toe. Cracked pale stone robe carved like sculpted drapery, eyes closed, a plain golden halo ring floating behind the head, both hands holding a tall lantern staff whose warm golden orb is caged in a simple golden ring, golden light spilling over the stone. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, highly detailed, no text, no watermark, no other characters, no scenery.
```

#### `docs/design/images/tower_floor_warden.jpg` — Vulto do Andar

```
Colossal armored tower guardian knight for a dark fantasy video game, full-body single-character concept art for 3D modeling: standing centered facing the camera in a neutral pose, entire body visible head to toe. Weathered gilded plate armor with a towering crowned helm and a tattered gold-trimmed cape, golden rune light in the visor slit, both hands resting a huge two-handed greatsword point-down in front of it, the blade scored by a golden energy core. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, highly detailed, no text, no watermark, no other characters, no scenery.
```

#### `docs/design/images/tower_tower_eye.jpg` — Olho da Torre

```
Towering hooded oracle of an infinite stone tower, for a dark fantasy video game, full-body single-character concept art for 3D modeling: standing centered facing the camera, entire body visible head to toe. Heavy stone robe carved like a fluted column, a single huge glowing golden eye floating inside the empty hood, thin rings of golden script orbiting its shoulders, both hands on a long staff topped with a golden orb caged in a ring of miniature stone arches. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, highly detailed, no text, no watermark, no other characters, no scenery.
```

### Environment

#### `docs/design/images/tower_env_key.jpg` — key art, never modeled

```
Epic fantasy digital painting, wide establishing shot of the interior of an infinite vertical stone tower: a vast circular dungeon chamber of weathered gray stone arches and pillars stretching up into mist, a massive pillar of golden swirling energy descending from far above, god rays through the arches, a broad curved stone path winding upward around the outer wall, cracked flagstones, cold blue depths below, warm golden light above, dramatic contrast, no characters, no text, no watermark.
```

#### `docs/design/images/tower_env_floor.jpg` — rune floor slab

```
Octagonal dungeon floor slab for a dark fantasy video game, single-object concept art for 3D modeling: a large flat weathered gray stone floor with carved circular rune grooves and thin golden inlays, cracked flagstone texture, slight edge bevel, shown at a three-quarter angle from above. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, the object centered and fully visible, highly detailed, no text, no watermark, no characters, no scenery.
```

#### `docs/design/images/tower_env_wall.jpg` — broken cloister wall segment

```
Broken dungeon cloister wall segment for a dark fantasy video game, single-object concept art for 3D modeling: a curved section of weathered gray stone wall about twice as tall as wide with one tall arched opening, crumbling top edge, carved bands, moss patches, shown straight-on from the front. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, the object centered and fully visible, highly detailed, no text, no watermark, no characters, no scenery.
```

#### `docs/design/images/tower_env_pillar.jpg` — rune pillar

```
Tall dungeon rune pillar for a dark fantasy video game, single-object concept art for 3D modeling: a fluted gray stone column twice human height with carved runes glowing faint gold around a band near the top, a cracked square base and a broken-cornered capital, shown straight-on from the front. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, the object centered and fully visible, highly detailed, no text, no watermark, no characters, no scenery.
```

#### `docs/design/images/tower_env_stairs.jpg` — ascending stairs with door arch

```
Dungeon exit staircase for a dark fantasy video game, single-object concept art for 3D modeling: a broad flight of weathered gray stone steps rising toward a carved stone door arch with a faint golden glow deep inside it, flanked by low stone balustrades with a broken section, shown at a three-quarter front angle. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, the object centered and fully visible, highly detailed, no text, no watermark, no characters, no scenery.
```

#### `docs/design/images/tower_env_altar.jpg` — central altar

```
Dungeon altar for a dark fantasy video game, single-object concept art for 3D modeling: a square weathered gray stone plinth about waist height with a stepped top, carved rune grooves glowing faint gold around its rim, cracked corners, shown at a three-quarter angle. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, the object centered and fully visible, highly detailed, no text, no watermark, no characters, no scenery.
```

#### `docs/design/images/tower_env_brazier.jpg` — stone brazier

```
Stone dungeon brazier for a dark fantasy video game, single-object concept art for 3D modeling: a weathered gray stone pedestal bowl on a short carved column, filled with a small controlled golden flame with tiny embers, soot stains on the rim, shown straight-on from the front. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, the object centered and fully visible, highly detailed, no text, no watermark, no characters, no scenery.
```

#### `docs/design/images/tower_env_statue.jpg` — collapsed knight statue

```
Collapsed stone knight statue for a dark fantasy video game, single-object concept art for 3D modeling: a fallen weathered gray stone knight in plate armor, broken at the waist, its shield and gauntlet lying in rubble chunks beside it, moss and cracks across the carving, shown at a three-quarter angle. Weathered realistic materials, soft studio lighting, plain flat neutral gray background, the object centered and fully visible, highly detailed, no text, no watermark, no characters, no scenery.
```
