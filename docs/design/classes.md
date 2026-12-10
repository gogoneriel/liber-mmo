# Classes

Six classes. Names come from [vision.md](vision.md). Milestone 3 adds the
class menu and the 30-skill kits; the numbers live in
[milestone-3.md](milestone-3.md), which is the contract for both. All six
classes have their own meshes, generated from single-character hero art
(never the full design sheets, which the generator turns into one fused
model of the whole sheet): paladin
(`docs/design/images/paladin_hero.jpg`), warrior
(`docs/design/images/warrior_hero.jpg`, regenerated from a fresh
full-figure hero image after the first crop came out 395x1024 and the
generator faithfully made a slim model), assassin
(`docs/design/images/assassin_hero.jpg`), archer
(`docs/design/images/archer_hero.jpg`), white mage
(`docs/design/images/white_mage_hero.jpg`) and black mage
(`docs/design/images/black_mage_hero.jpg`), ids `tripo_paladin`,
`tripo_warrior`, `tripo_assassin`, `tripo_archer`, `tripo_white_mage` and
`tripo_black_mage`. Every class also ships an opposite-gender body so all
12 class × gender combinations have dedicated rigged, helmet-split GLB
meshes and `*_clips.tres` animation libraries resolved by
`scripts/class_bodies.gd`:
`docs/design/images/paladin_hero_female.jpg` (`Paladin_female.glb`),
`docs/design/images/warrior_hero_female.jpg` (`Warrior_female.glb`),
`docs/design/images/assassin_hero_male.jpg` (`Assassin_male.glb`),
`docs/design/images/archer_hero_male.jpg` (`Archer_male.glb`),
`docs/design/images/white_mage_hero_male.jpg` (`WhiteMage_male.glb`), and
`docs/design/images/black_mage_hero_female.jpg` (`BlackMage_female.glb`).
All twelve are empty-handed bodies generated from fresh
hero art (each approved first), and every weapon is a separate rigid model
hung on hand or forearm bones by `scripts/class_gear.gd`: the warrior's
greatsword in both hands, the paladin's longsword with the kite shield
strapped on the left forearm, one crystal dagger reverse-gripped in each
of the assassin's hands (blade out of the pinky side, resting low at her
sides like the hero art), the bow on the archer's left hand, and one staff
per mage. The
blades never bend or shrink with the rig, the shield stays strapped through
every clip, and each class clip is class-specific: a two-handed cut, a
one-handed cut behind a shield, a reverse-grip stab then slash (one hit
per press; the right arm comes from the Tripo `box_02` preset and the left
from `box_03`, with the feet planted on the idle stance),
a bow draw and release, and a one-handed staff jab that doubles as the
cast pose for every skill. The white mage's
radiant staff and the black mage's shadow staff read clearly apart: the
radiant staff is a light orb caged in a golden ring, the shadow staff a
purple orb caged in dark thorns.

The mesh pipeline, per class: single-character hero art → image-to-model
(PBR, 50k faces) → biped rig → `idle`/`walk` retargets. The vendor's
animation bake and its exported GLBs are corrupt (destroyed rotation
floats, broken root motion), so `tools/graft_animations.py` grafts the
clean standalone retarget clips onto the vendor's rigged model GLB
(decoded from meshopt first), and `tools/prune_mesh_clusters.py` drops
any stray floating fragments (clusters whose bounds touch the body are kept,
so held weapons segmented by crystal spacers survive).
`tools/fix_cloth_weights.py` takes cloth off the arm bones and gives thigh
vertices back to the leg where the resting fingers touched them, so a
raised hand never drags a strip of coat with it. The vendor's idle
retarget barely leaves the rig's A-pose rest and its sway cycle is 15.3 s
long, so `tools/fix_idle_pose.py` re-anchors the arm chain onto the walk
clip's neutral hang, amplifies the arm and torso sway, and compresses the
idle cycle 3x (15.3 s -> 5.1 s), rewriting the idle accessor bytes in
place. Godot 4.3 drops the animation library when it opens a scene
imported by 4.6, so each mesh also ships a `*_clips.tres` saved by 4.3;
the pawn attaches that library when the imported player has no clips.
The Tripo rigs face +X. The pawn yaws those meshes −90° so the visual
front matches the knight and the travel heading (+Z); the capsule yaw
is unchanged. The exported models pivot at the feet and stand exactly 1 unit
tall, so the pawn scales them past the capsule to a 2.2 m visual body:
the gameplay capsule stays 1.8 m for every class (ranges, hitboxes and
scenarios read capsules, never mesh size), and the overhead tags ride
the per-mesh height.

Nation color stays on the shield when the class has one, and on the name tag
for every class. The paladin's kite shield is a separate rigid model, but
it stays in the crimson-and-gold class colors, so the nation color still
rides on the name tag for every class. Accepted skill casts play the
caster's strike clip on every screen, so a mage at range reads as casting
and an archer's skill shot reads as a shot. Each Paladin skill and each
Warrior skill plays the clip of its own name; the Golpe stays the strike;
the other classes stay on the strike. The HUD shows skill cooldowns, a target frame,
status badges with timers, and floating HP/MP numbers for hits you deal and
take; honor ranks are still not on screen.

| Class | Code | Silhouette | Scenario |
| --- | --- | --- | --- |
| Paladin | `paladin` | one-handed sword and shield | `class-paladin` |
| Warrior | `warrior` | two-handed weapon, no shield | `class-warrior` |
| Assassin | `assassin` | dagger, no shield | `class-assassin` |
| Archer | `archer` | bow, no shield | `class-archer` |
| White Mage | `white_mage` | staff | `class-white-mage` |
| Black Mage | `black_mage` | staff, distinct from White Mage | `class-black-mage` |

## Scenarios

Each `class-*` scenario runs one headless client with `--class=`: the
client holds `W` until its pawn moved ≥ 2 m from the spawn, checks the class
and weapon of its own pawn, prints one pass line, and exits 0. Budget 20 s.
Failure prints `selftest: fail {scenario}` and exits 1. The pass lines are
the contract; a placeholder weapon on the knight does not change a
`mesh=pending` line.

| Scenario | Pass line |
| --- | --- |
| `class-paladin` | `selftest: class ok class=paladin mesh=tripo_paladin weapon=crystal_longsword shield=kite_shield` |
| `class-warrior` | `selftest: class ok class=warrior mesh=tripo_warrior weapon=crystal_greatsword silhouette=two-handed` |
| `class-assassin` | `selftest: class ok class=assassin mesh=tripo_assassin weapon=crystal_daggers silhouette=dagger` |
| `class-archer` | `selftest: class ok class=archer mesh=tripo_archer weapon=crystal_bow silhouette=bow` |
| `class-white-mage` | `selftest: class ok class=white_mage mesh=tripo_white_mage weapon=radiant_staff silhouette=staff` |
| `class-black-mage` | `selftest: class ok class=black_mage mesh=tripo_black_mage weapon=shadow_staff silhouette=staff` |

The own-mesh checks (all six classes) read the mesh and weapon identity the
pawn built its body from. Every class's weapon is a rigid gear node
(`scripts/class_gear.gd`), hung on a bone at build time: the shield in the
paladin pass line names the strapped shield model and the assassin's
`crystal_daggers` hang on both hands. The black mage staff must read
as distinct from the white mage staff once both files exist.

## Milestone 3 reality

- The menu has six class buttons; `--class=` picks the code for headless
  clients; invalid or missing defaults to `paladin`.
- Class is locked per connection and orthogonal to nation (Uni included).
- The scenario pass lines above stay exactly as written even after the
  menu exists; they were the contract before the harness and remain it.
