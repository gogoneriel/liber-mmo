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
| `mine_warchief` | `assets/tower/mobs/mine_warchief/MineWarchief.glb` | Boss | `biped` | rigged | `01a296f7-2d77-7096-ae5a-ffb924b14ec4` | `01a296f8-007f-7f00-8191-2fffe7542abc` | 78 | Hulking tusked orc warlord with jagged greataxe and bone belt |
| `mine_raider` | `assets/tower/mobs/mine_raider/MineRaider.glb` | Mob | `biped` | rigged | `01a296fa-a9f6-7104-a912-242e878d2d21` | `01a296fb-7cb1-7464-b15a-882fa98e5488` | 78 | Armored mine orc warrior with iron battleaxe |
| `mine_goblin` | `assets/tower/mobs/mine_goblin/MineGoblin.glb` | Mob | `biped` | rigged | `01a296fd-b9ee-7f1b-adcd-f6b0510e8609` | `01a296fe-6f13-73ba-8c83-b1dfa849330f` | 78 | Wiry goblin sapper with iron pickaxe and mining harness |
| `mine_ogre` | `assets/tower/mobs/mine_ogre/MineOgre.glb` | Mob | `biped` | rigged | `01a29700-6641-70c8-8f06-8f6798a64f14` | `01a29701-34ce-79a0-a984-a6a7422146cb` | 78 | Heavy cave ogre brute with spiked timber club |

### Tier 2 — Floors 6–10: Elven Containment Ward

| Code | File | Role | Topology | Status | Source Model ID | Rigged Model ID | Bones | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `ward_treant` | `assets/tower/mobs/ward_treant/WardTreant.glb` | Boss | `biped` | rigged | `01a29709-f509-7ddf-a5f5-6b41671ed713` | `01a2970a-91f4-74a8-aee2-b24c77604f30` | 78 | Ancient gnarled moss-crowned tree guardian |
| `ward_blade` | `assets/tower/mobs/ward_blade/WardBlade.glb` | Mob | `biped` | rigged | `01a2970c-9b97-7bc9-8225-b46717d09162` | `01a2970e-4a59-732e-a6d5-208373e7578e` | 78 | Silver-and-emerald armored elven warden knight with glowing rune greatsword |
| `ward_sentinel` | `assets/tower/mobs/ward_sentinel/WardSentinel.glb` | Mob | `biped` | rigged | `01a29710-6665-797c-8557-4af426f83c85` | `01a29710-be71-7012-856c-cc998460065d` | 78 | Light-armored elven sword scout |
| `ward_archer` | `assets/tower/mobs/ward_archer/WardArcher.glb` | Mob | `biped` | rigged | `01a29712-55a0-78f2-8795-51828ce10b6c` | `01a29712-e259-748e-a9ca-0edf616f7feb` | 78 | Elven ward archer with recurve bow and quiver |
| `ward_hound` | `assets/tower/mobs/ward_hound/WardHound.glb` | Mob | `quadruped` | rigged | `01a29715-66e0-79ed-b295-d21585412fa7` | `01a29716-ffcb-7dc5-a83a-b91c6e0ce889` | 32 | Slate-blue fey phase hound |

### Tier 3 — Floors 11–15: Construct Forges

| Code | File | Role | Topology | Status | Source Model ID | Rigged Model ID | Bones | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `forge_colossus` | `assets/tower/mobs/forge_colossus/ForgeColossus.glb` | Boss | `biped` | pending | — | — | — | Gilded bronze plate golem with glowing Mythallar chest core |
| `forge_stitched` | `assets/tower/mobs/forge_stitched/ForgeStitched.glb` | Mob | `biped` | pending | — | — | — | Stitched alchemical flesh construct with iron staples |
| `forge_artificer` | `assets/tower/mobs/forge_artificer/ForgeArtificer.glb` | Mob | `biped` | pending | — | — | — | Robed -1500 Netherese artificer with brass arcane tools |
| `forge_clay_golem` | `assets/tower/mobs/forge_clay_golem/ForgeClayGolem.glb` | Mob | `biped` | pending | — | — | — | Broad carved terracotta rune golem |

### Tier 4 — Floors 16–20: Underdark Breach

| Code | File | Role | Topology | Status | Source Model ID | Rigged Model ID | Bones | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `breach_maw` | `assets/tower/mobs/breach_maw/BreachMaw.glb` | Boss | `others` | pending | — | — | — | Four-armed floating toothed-maw ether parasite with armored tail |
| `breach_flayer` | `assets/tower/mobs/breach_flayer/BreachFlayer.glb` | Mob | `biped` | pending | — | — | — | Violet-robed psionic tentacle-faced deep-mage |
| `breach_hulk` | `assets/tower/mobs/breach_hulk/BreachHulk.glb` | Mob | `biped` | pending | — | — | — | Armored subterranean beetle-brute with mandibles and clawed forearms |

### Tier 5 — Floors 21–25: Scroll Vaults

| Code | File | Role | Topology | Status | Source Model ID | Rigged Model ID | Bones | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `vault_maw_colossus` | `assets/tower/mobs/vault_maw_colossus/VaultMawColossus.glb` | Boss | `biped` | pending | — | — | — | Colossal faceless granite sentinel with toothed belly-maw and rune warhammer |
| `vault_hammerer` | `assets/tower/mobs/vault_hammerer/VaultHammerer.glb` | Mob | `biped` | pending | — | — | — | Pale-stone vault guard with stone sledgehammer |
| `vault_automaton` | `assets/tower/mobs/vault_automaton/VaultAutomaton.glb` | Mob | `biped` | pending | — | — | — | Stocky articulated basalt shield-construct |

### Tier 6 — Floors 26–30: Mythallar Sanctum

| Code | File | Role | Topology | Status | Source Model ID | Rigged Model ID | Bones | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `sanctum_horror` | `assets/tower/mobs/sanctum_horror/SanctumHorror.glb` | Boss | `serpentine` | pending | — | — | — | Colossal spined multi-limbed horned ether-worm horror |
| `sanctum_arcanist` | `assets/tower/mobs/sanctum_arcanist/SanctumArcanist.glb` | Mob | `biped` | pending | — | — | — | Purple-and-gold Netherese high arcanist with unfurled golden Ether Scroll |
| `sanctum_fiend` | `assets/tower/mobs/sanctum_fiend/SanctumFiend.glb` | Mob | `biped` | pending | — | — | — | Horned bat-winged obsidian ether fiend |
| `sanctum_shade` | `assets/tower/mobs/sanctum_shade/SanctumShade.glb` | Mob | `biped` | pending | — | — | — | Hooded pale-cyan spectral ether wraith |
