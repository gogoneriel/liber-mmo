# Classes

Six classes. Names come from [vision.md](vision.md). Milestone 3 adds the
class menu and the 30-skill kits; the numbers live in
[milestone-3.md](milestone-3.md), which is the contract for both. Paladin
(`assets/characters/paladin/Paladin.glb`) and warrior
(`assets/characters/warrior/Warrior.glb`) have their own meshes, ids
`tripo_paladin` and `tripo_warrior`, generated from single-character hero
art (`docs/design/images/paladin_hero.jpg`,
`docs/design/images/warrior_hero58.jpg`) — never from the full design
sheets, which the generator turns into one fused model of the whole sheet
(main figure, turnaround minis, prop close-ups). Each mesh is a fused body
(weapons included in the one skinned mesh), so neither has toggleable
gear nodes. The classes without a chosen mesh stay `mesh=pending`: they
use the KayKit knight with weapon variants (the others keep `1H_Sword`
without a shield).

The mesh pipeline, per class: single-character hero art → image-to-model
(PBR, 50k faces) → biped rig → `idle`/`walk` retargets. The vendor's
animation bake and its exported GLBs are corrupt (destroyed rotation
floats, broken root motion), so `tools/graft_animations.py` grafts the
clean standalone retarget clips onto the vendor's rigged model GLB
(decoded from meshopt first), and `tools/prune_mesh_clusters.py` drops
any stray floating fragments. The vendor's idle retarget barely leaves
the rig's A-pose rest and its sway cycle is 15.3 s long, so
`tools/fix_idle_pose.py` re-anchors the arm chain onto the walk clip's
neutral hang, amplifies the arm and torso sway, and compresses the idle
cycle 2.5x (15.3 s -> 6.1 s), rewriting the idle accessor bytes in
place. The exported models pivot at the feet and
stand exactly 1 unit tall, so the pawn scales them past the capsule to
a 2.2 m visual body: the gameplay capsule stays 1.8 m for every class
(ranges, hitboxes and scenarios read capsules, never mesh size), and
the overhead tags ride the per-mesh height.

Nation color stays on the shield when the class has one, and on the name tag
for every class. On the fused own meshes the shield is not a separate
surface, so the nation color rides on the name tag until a mesh with a
separated shield replaces it. The HUD shows skill cooldowns, a target frame,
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
| `class-assassin` | `selftest: class ok class=assassin silhouette=dagger mesh=pending` |
| `class-archer` | `selftest: class ok class=archer silhouette=bow mesh=pending` |
| `class-white-mage` | `selftest: class ok class=white_mage silhouette=staff mesh=pending` |
| `class-black-mage` | `selftest: class ok class=black_mage silhouette=staff mesh=pending` |

Paladin's and warrior's checks read the mesh and weapon identity the pawn
built its body from (`mesh=tripo_paladin` / `weapon=crystal_longsword` and
`mesh=tripo_warrior` / `weapon=crystal_greatsword`). Both meshes are fused
(one skinned body, weapons included), so there are no gear nodes to check
on the KayKit glb; the shield in the paladin pass line is an identity
string. The black mage staff must read as distinct from the white mage
staff once both files exist.

## Milestone 3 reality

- The menu has six class buttons; `--class=` picks the code for headless
  clients; invalid or missing defaults to `paladin`.
- Class is locked per connection and orthogonal to nation (Uni included).
- The scenario pass lines above stay exactly as written even after the
  menu exists; they were the contract before the harness and remain it.
