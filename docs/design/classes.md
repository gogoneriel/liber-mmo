# Classes

Six classes. Names come from [vision.md](vision.md). This pass adds no mesh and no class menu. Paladin is the KayKit knight already in the game. The other five stay `mesh=pending` until a CC0 file is chosen.

Nation color stays on the shield when the class has one, and on the name tag for every class. No damage numbers, cooldowns, or honor ranks.

| Class | Code | Silhouette | Scenario |
| --- | --- | --- | --- |
| Paladin | `paladin` | one-handed sword and shield | `class-paladin` |
| Warrior | `warrior` | two-handed weapon, no shield | `class-warrior` |
| Assassin | `assassin` | dagger, no shield | `class-assassin` |
| Archer | `archer` | bow, no shield | `class-archer` |
| White Mage | `white_mage` | staff | `class-white-mage` |
| Black Mage | `black_mage` | staff, distinct from White Mage | `class-black-mage` |

## Scenarios

These rows are not in `tools/run-test.sh`. A later pass wires `--class=` and then each one may be added. Until then they are specs only. They do not replace `combat`, `respawn`, `capture`, `match-time`, `match-tiebreak`, or `match-points`.

A scenario spawns one pawn and passes on one line. Budget 20 s. Failure prints `selftest: fail {scenario}` and exits 1.

| Scenario | Pass line |
| --- | --- |
| `class-paladin` | `selftest: class ok class=paladin weapon=1H_Sword shield=Badge_Shield` |
| `class-warrior` | `selftest: class ok class=warrior silhouette=two-handed mesh=pending` |
| `class-assassin` | `selftest: class ok class=assassin silhouette=dagger mesh=pending` |
| `class-archer` | `selftest: class ok class=archer silhouette=bow mesh=pending` |
| `class-white-mage` | `selftest: class ok class=white_mage silhouette=staff mesh=pending` |
| `class-black-mage` | `selftest: class ok class=black_mage silhouette=staff mesh=pending` |

Paladin's weapon check is the meshes already on `assets/characters/kaykit/Knight.glb`: `1H_Sword` and `Badge_Shield` visible, the other swords and shields hidden. The black mage staff must read as distinct from the white mage staff once both files exist.
