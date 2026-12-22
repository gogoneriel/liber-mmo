# -1500 Netheriel Tower Mobs — 3D Rigged Mesh Manifest

Canonical setting: **-1500 Netheriel** ([`vision.md`](vision.md)). Existing eight stone/Ether tower creatures in [`tower-dungeon.md`](tower-dungeon.md) stay untouched under `assets/tower/mobs/` until the later Tower integration pass.

This document tracks the 23 unique rigged PBR 3D mob and boss meshes across Floors 1–30 of the Infinity Tower (mesh + rig pass; retarget animation clips and gameplay wiring are deferred to later passes).

## Pipeline Contract

- **Concept art**: Single full-body character per image, neutral standing pose, flat neutral gray background, **no circular tabletop base**, baked weapons/props, saved under `docs/design/images/netheriel_<code>.png` (or `.jpg`). Approved per tier before spending Tripo credits.
- **3D model**: Tripo `tripo_image_to_model` (`family: hd`, `texture: true`, `pbr: true`, `face_limit: 50000`, `quad: false`), one task at a time with stable `idempotency_key`.
- **Rigging**: Tripo `tripo_rig_model` (`topology: biped` for humanoids/winged humanoids, `quadruped` for `ward_hound`, `serpentine` / `others` for floating/eldritch bosses; if Tripo rejects a non-biped boss, retain pruned PBR GLB and mark `custom_rig_pending` for Blender/Godot rigging).
- **Post-process**: Export GLB via `tripo_export_model`, decode Meshopt if present, run `tools/prune_mesh_clusters.py` to remove stray fragments, import into Godot (`--headless --import`), verify feet pivot (`Y≈0`), height (`~1.0` unit), facing (`+X`), and skeleton presence.
- **Asset destination**: `assets/tower/mobs/<code>/<PascalName>.glb` (reusing Tripo `rigged_model_id` recorded below when adding animation clips later, per `liber-mesh`).
- **Verification**: Windowed Godot tier showcase via `tools/preview_mob_tier.gd` + `.cursor/skills/liber-play/scripts/shot.sh` (`build/play.png`), `bash tools/check-gates.sh`, and `GODOT=$GODOT bash tools/run-test.sh` (`players_seen=2`).

## Roster & Tripo Asset Registry

### Tier 1 — Floors 1–5: Lower Mines

| Code | File | Role | Topology | Status | Source Model ID | Rigged Model ID | Bones | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `mine_warchief` | `assets/tower/mobs/mine_warchief/MineWarchief.glb` | Boss | `biped` | animated (8 clips + `MineWarchief_clips.tres`) | `01a296f7-2d77-7096-ae5a-ffb924b14ec4` | `01a296f8-007f-7f00-8191-2fffe7542abc` | 78 | Hulking tusked orc warlord with jagged greataxe and bone belt; combat-ready `idle`, `walk`/`run`/`strike`/`strike_b`/`war_cry`/`hit`/`death` |
| `mine_raider` | `assets/tower/mobs/mine_raider/MineRaider.glb` | Mob | `biped` | animated (7 clips + `MineRaider_clips.tres`) | `01a296fa-a9f6-7104-a912-242e878d2d21` | `01a296fb-7cb1-7464-b15a-882fa98e5488` | 78 | Armored mine orc warrior with iron battleaxe; combat-ready `idle`, `walk`/`run`/`strike`/`strike_b`/`hit`/`death` |
| `mine_goblin` | `assets/tower/mobs/mine_goblin/MineGoblin.glb` | Mob | `biped` | animated (7 clips + `MineGoblin_clips.tres`) | `01a296fd-b9ee-7f1b-adcd-f6b0510e8609` | `01a296fe-6f13-73ba-8c83-b1dfa849330f` | 78 | Wiry goblin sapper with iron pickaxe and mining harness; combat-ready `idle`, `walk`/`run`/`strike`/`strike_b`/`hit`/`death` |
| `mine_ogre` | `assets/tower/mobs/mine_ogre/MineOgre.glb` | Mob | `biped` | animated (7 clips + `MineOgre_clips.tres`) | `01a29700-6641-70c8-8f06-8f6798a64f14` | `01a29701-34ce-79a0-a984-a6a7422146cb` | 78 | Heavy cave ogre brute with spiked timber club; combat-ready `idle`, `walk`/`run`/`strike`/`strike_b`/`hit`/`death` |

### Tier 2 — Floors 6–10: Elven Containment Ward

| Code | File | Role | Topology | Status | Source Model ID | Rigged Model ID | Bones | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `ward_treant` | `assets/tower/mobs/ward_treant/WardTreant.glb` | Boss | `biped` | animated (5 clips + `WardTreant_clips.tres`) | `01a29709-f509-7ddf-a5f5-6b41671ed713` | `01a2970a-91f4-74a8-aee2-b24c77604f30` | 78 | Ancient gnarled moss-crowned tree guardian |
| `ward_blade` | `assets/tower/mobs/ward_blade/WardBlade.glb` | Mob | `biped` | animated (5 clips + `WardBlade_clips.tres`) | `01a2970c-9b97-7bc9-8225-b46717d09162` | `01a2970e-4a59-732e-a6d5-208373e7578e` | 78 | Silver-and-emerald armored elven warden knight with glowing rune greatsword |
| `ward_sentinel` | `assets/tower/mobs/ward_sentinel/WardSentinel.glb` | Mob | `biped` | animated (5 clips + `WardSentinel_clips.tres`) | `01a29710-6665-797c-8557-4af426f83c85` | `01a29710-be71-7012-856c-cc998460065d` | 78 | Light-armored elven sword scout |
| `ward_archer` | `assets/tower/mobs/ward_archer/WardArcher.glb` | Mob | `biped` | animated (5 clips + `WardArcher_clips.tres`) | `01a29712-55a0-78f2-8795-51828ce10b6c` | `01a29712-e259-748e-a9ca-0edf616f7feb` | 78 | Elven ward archer with recurve bow and quiver |
| `ward_hound` | `assets/tower/mobs/ward_hound/WardHound.glb` | Mob | `quadruped` | animated (3 clips + `WardHound_clips.tres`) | `01a29715-66e0-79ed-b295-d21585412fa7` | `01a29716-ffcb-7dc5-a83a-b91c6e0ce889` | 32 | Slate-blue fey phase hound |

### Tier 3 — Floors 11–15: Construct Forges

| Code | File | Role | Topology | Status | Source Model ID | Rigged Model ID | Bones | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `forge_colossus` | `assets/tower/mobs/forge_colossus/ForgeColossus.glb` | Boss | `biped` | animated (5 clips + `ForgeColossus_clips.tres`) | `01a2971f-d50e-75b1-8d75-f05609f7a492` | `01a29720-fe23-72a5-a7e3-86bf25ad4856` | 78 | Gilded bronze plate golem with glowing Mythallar chest core |
| `forge_stitched` | `assets/tower/mobs/forge_stitched/ForgeStitched.glb` | Mob | `biped` | animated (5 clips + `ForgeStitched_clips.tres`) | `01a29722-af11-7026-9f85-ae57ab7649cf` | `01a29723-6b99-71bd-92d4-951d4b7ef5ec` | 78 | Stitched alchemical flesh construct with iron staples |
| `forge_artificer` | `assets/tower/mobs/forge_artificer/ForgeArtificer.glb` | Mob | `biped` | animated (5 clips + `ForgeArtificer_clips.tres`) | `01a29735-fa17-7610-b93b-2b1ecb677c20` | `01a29736-47ec-745c-9820-99d016ef7a9c` | 78 | Robed -1500 Netherese artificer with brass arcane tools |
| `forge_clay_golem` | `assets/tower/mobs/forge_clay_golem/ForgeClayGolem.glb` | Mob | `biped` | animated (5 clips + `ForgeClayGolem_clips.tres`) | `01a29738-4d1c-7e67-a0e6-9587f417c017` | `01a29738-dc55-7798-ad06-d9d59e1e7d58` | 78 | Broad carved terracotta rune golem |

### Tier 4 — Floors 16–20: Underdark Breach

| Code | File | Role | Topology | Status | Source Model ID | Rigged Model ID | Bones | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `breach_maw` | `assets/tower/mobs/breach_maw/BreachMaw.glb` | Boss | `others` | animated (5 procedural clips + `BreachMaw_clips.tres`) | `01a29740-9690-75e7-8df1-1de68f89a17c` | `01a29742-945f-79ba-a2fc-9595e2ce414a` | 45 | Four-armed floating toothed-maw ether parasite with armored tail |
| `breach_flayer` | `assets/tower/mobs/breach_flayer/BreachFlayer.glb` | Mob | `biped` | animated (5 clips + `BreachFlayer_clips.tres`) | `01a29744-19b8-7037-b395-01ab1d9d3fd4` | `01a29744-de0b-7928-98a5-e302195a5c86` | 78 | Violet-robed psionic tentacle-faced deep-mage |
| `breach_hulk` | `assets/tower/mobs/breach_hulk/BreachHulk.glb` | Mob | `biped` | animated (5 clips + `BreachHulk_clips.tres`) | `01a29747-2fbd-7acf-b76c-df68b8bd3f66` | `01a29747-cc29-7901-b68c-e62687277b07` | 78 | Armored subterranean beetle-brute with mandibles and clawed forearms |

### Tier 5 — Floors 21–25: Scroll Vaults

| Code | File | Role | Topology | Status | Source Model ID | Rigged Model ID | Bones | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `vault_maw_colossus` | `assets/tower/mobs/vault_maw_colossus/VaultMawColossus.glb` | Boss | `biped` | animated (5 clips + `VaultMawColossus_clips.tres`) | `01a29751-afb8-73ed-8451-879871c2272d` | `01a29752-c19f-7b1a-a566-a2d7133e1181` | 78 | Colossal faceless granite sentinel with toothed belly-maw and rune warhammer |
| `vault_hammerer` | `assets/tower/mobs/vault_hammerer/VaultHammerer.glb` | Mob | `biped` | animated (5 clips + `VaultHammerer_clips.tres`) | `01a29754-bb3a-76a8-b2d1-bac1013e0dd6` | `01a29755-7255-74df-80a9-0c254603da73` | 78 | Pale-stone vault guard with stone sledgehammer |
| `vault_automaton` | `assets/tower/mobs/vault_automaton/VaultAutomaton.glb` | Mob | `biped` | animated (5 clips + `VaultAutomaton_clips.tres`) | `01a29757-d89f-7e7d-b0ab-a81122e726c7` | `01a2975c-02e6-7ea4-92b8-5b9fecbb2fc0` | 78 | Stocky articulated basalt shield-construct |

### Tier 6 — Floors 26–30: Mythallar Sanctum

| Code | File | Role | Topology | Status | Source Model ID | Rigged Model ID | Bones | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `sanctum_horror` | `assets/tower/mobs/sanctum_horror/SanctumHorror.glb` | Boss | `serpentine` | animated (5 procedural clips + `SanctumHorror_clips.tres`) | `01a29763-5c76-7e44-b270-975c14f2ea0f` | `01a29764-7779-75ec-89dc-cfff3f0adde2` | 74 | Colossal spined multi-limbed horned ether-worm horror |
| `sanctum_arcanist` | `assets/tower/mobs/sanctum_arcanist/SanctumArcanist.glb` | Mob | `biped` | animated (5 clips + `SanctumArcanist_clips.tres`) | `01a29766-49b0-7a5f-b30b-c7a061ee269e` | `01a29767-3208-7d31-8a6c-45a7d849de54` | 78 | Purple-and-gold Netherese high arcanist with unfurled golden Ether Scroll |
| `sanctum_fiend` | `assets/tower/mobs/sanctum_fiend/SanctumFiend.glb` | Mob | `biped` | animated (5 clips + `SanctumFiend_clips.tres`) | `01a29769-00cd-7012-a607-d67a52213561` | `01a29769-db4a-7f41-ab74-610c20b700af` | 78 | Horned bat-winged obsidian ether fiend |
| `sanctum_shade` | `assets/tower/mobs/sanctum_shade/SanctumShade.glb` | Mob | `biped` | animated (5 clips + `SanctumShade_clips.tres`) | `01a2976c-0ff5-7a3b-8668-3c33d99aeba9` | `01a2976c-b734-7603-af61-89abe825b786` | 78 | Hooded pale-cyan spectral ether wraith |

## Prompt pack (owner-generated concepts)

The owner generates these and saves each one under the path in its heading, as JPEG or PNG. One image per prompt and one character per image, tall portrait (3:4) when the tool allows. The whole body stays in frame with margin. The plain gray background and the bare feet on empty ground matter: these are modeling references, and a tabletop base or floor disc fuses into the mesh. Never ask for a lineup sheet. Every weapon or prop must touch the body or a hand; anything floating is cut by `tools/prune_mesh_clusters.py`.

Every prompt ends with the same closing line:

```
Centered facing the camera in a neutral A-pose, entire body visible head to toe with margin, standing directly on empty ground with no circular base, no pedestal and no disc under the feet. Weathered realistic materials, soft even studio lighting, plain flat neutral medium-gray background, highly detailed, no text, no watermark, no other characters, no scenery.
```

### Tier 3 — Construct Forges

#### `docs/design/images/netheriel_forge_artificer.jpg` — Forge Artificer (redraw)

```
Full-body single-character concept art for 3D modeling of a Netherese Artificer for a dark fantasy video game: middle-aged human arcane engineer with short grey hair and a trimmed beard, long layered dark slate-blue and brown robes with brass trim, a leather tool apron and belt hung with small brass instruments, brass goggles pushed up on the forehead. His right hand grips a short brass rod held downward and clear of his leg, with a small glowing amber crystal fixed firmly into the rod's tip; the crystal touches the rod, nothing floats. Left arm relaxed slightly away from the torso, leather boots.
```

#### `docs/design/images/netheriel_forge_clay_golem.jpg` — Forge Clay Golem

```
Full-body single-character concept art for 3D modeling of a Terracotta Rune Golem for a dark fantasy video game: broad stocky humanoid golem of fired reddish-brown terracotta clay with smooth rounded limbs, carved spiral and circle rune engravings across the chest, shoulders and thighs, a small round faceless head with two shallow eye hollows, thick arms hanging slightly away from the torso, heavy column legs and flat feet, small cracks and chipped edges.
```

### Tier 4 — Underdark Breach

#### `docs/design/images/netheriel_breach_maw.jpg` — Breach Maw (boss)

The creature floats, so for this one replace "standing directly on empty ground" in the closing line with "hovering just above empty ground".

```
Full-body single-creature concept art for 3D modeling of a Breach Maw ether parasite boss for a dark fantasy video game: a large floating aberration with a bulbous ridged violet-grey body, one huge vertical toothed mouth splitting the front of the body, four long spindly clawed arms spread out to the sides, and a thick segmented armored tail curling down beneath it with its tip just above the ground. Faint purple glow inside the mouth, no eyes, slick chitin and wet hide.
```

#### `docs/design/images/netheriel_breach_flayer.jpg` — Breach Flayer

```
Full-body single-character concept art for 3D modeling of a Breach Flayer psionic deep-mage for a dark fantasy video game: tall gaunt humanoid with smooth pale lavender skin, a bulbous hairless head and a cluster of four short tentacles hanging from the lower face, small blank white eyes, high-collared layered dark violet robes with silver trim, long thin fingers, arms relaxed slightly away from the body, soft boots.
```

#### `docs/design/images/netheriel_breach_hulk.jpg` — Breach Hulk

```
Full-body single-character concept art for 3D modeling of a Breach Hulk tunneling brute for a dark fantasy video game: hulking upright beetle-like humanoid with thick rust-brown chitin plates over the back, shoulders and limbs, a broad flat head with two large curved mandibles and a row of small dark eyes, massive forearms ending in three long digging claws held slightly away from the torso, short heavy legs with clawed feet.
```

### Tier 5 — Scroll Vaults

#### `docs/design/images/netheriel_vault_maw_colossus.jpg` — Vault Maw Colossus (boss)

```
Full-body single-character concept art for 3D modeling of a Vault Maw Colossus boss for a dark fantasy video game: colossal hunched granite giant with a smooth faceless head, a wide jagged toothed mouth set into its belly, cracked dark-grey stone skin with faint golden rune lines, a ragged stone-cloth loin wrap, and a huge rune-carved stone warhammer gripped in its right hand with the head resting on the ground beside its foot. Left arm hanging slightly away from the torso.
```

#### `docs/design/images/netheriel_vault_hammerer.jpg` — Vault Hammerer

```
Full-body single-character concept art for 3D modeling of a Vault Hammerer guard for a dark fantasy video game: tall muscular humanoid carved from pale grey stone with a plain smooth head, chiselled muscle forms and fine cracks, a simple stone belt, holding a long stone sledgehammer downward in the right hand with its head near the ground, left arm relaxed slightly away from the torso, flat stone feet.
```

#### `docs/design/images/netheriel_vault_automaton.jpg` — Vault Automaton

```
Full-body single-character concept art for 3D modeling of a Vault Automaton shield construct for a dark fantasy video game: stocky articulated humanoid of dark basalt plates joined by visible ball joints at the shoulders, elbows, knees and hips, a squat helmet-like head with a single narrow glowing gold slit, a thick rectangular basalt tower shield strapped to its left forearm, right fist relaxed slightly away from the torso, broad flat feet.
```

### Tier 6 — Mythallar Sanctum

#### `docs/design/images/netheriel_sanctum_horror.jpg` — Sanctum Horror (boss)

Shown in a three-quarter side view so the whole length of the body reads; for this one replace "Centered facing the camera in a neutral A-pose" in the closing line with "Shown in a three-quarter side view, coiled on the ground".

```
Full-body single-creature concept art for 3D modeling of a Sanctum Horror ether-worm boss for a dark fantasy video game: a colossal segmented worm-like aberration with a raised front body, a wide horned head with a mouth full of curved fangs, rows of long spines down its back, six spindly clawed legs along the front half of the body, and a long tapering tail coiled on the ground. Dark plum chitin with faint violet glow between the plates.
```

#### `docs/design/images/netheriel_sanctum_arcanist.jpg` — Sanctum Arcanist

```
Full-body single-character concept art for 3D modeling of a Netherese High Arcanist for a dark fantasy video game: tall pale elderly human mage with long white hair, layered deep purple and gold robes with a high collar and gold embroidery, holding a long unrolled golden scroll in both hands in front of the waist, the scroll's ends hanging down and touching the robe, glowing faint gold script on the scroll, soft slippers.
```

#### `docs/design/images/netheriel_sanctum_fiend.jpg` — Sanctum Fiend

```
Full-body single-character concept art for 3D modeling of a Sanctum Fiend for a dark fantasy video game: lean muscular humanoid fiend with glossy obsidian-black skin, two curved horns, small glowing violet eyes, large bat-like wings folded half-open behind the shoulders and attached to the back, long clawed fingers, arms relaxed slightly away from the torso, digitigrade legs with clawed feet, a thin tail touching the ground.
```

#### `docs/design/images/netheriel_sanctum_shade.jpg` — Sanctum Shade

```
Full-body single-character concept art for 3D modeling of a Sanctum Shade spectral wraith for a dark fantasy video game: tall gaunt hooded humanoid ghost of pale translucent cyan light, a deep hood hiding the face except two faint white eyes, long tattered robe whose hem reaches all the way down to the ground, thin clawed hands relaxed slightly away from the body.
```
