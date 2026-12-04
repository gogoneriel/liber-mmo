# Classes

Six classes. Names come from [vision.md](vision.md). Milestone 3 adds the
class menu and the 30-skill kits; the numbers live in
[milestone-3.md](milestone-3.md), which is the contract for both. The five
classes without a chosen CC0 file stay `mesh=pending`: they use the KayKit
knight with weapon variants (Warrior shows `2H_Sword`, the others keep
`1H_Sword` without a shield; Paladin keeps `Badge_Shield`).

Nation color stays on the shield when the class has one, and on the name tag
for every class. The HUD shows skill cooldowns, a target frame, status badges
with timers, and floating HP/MP numbers for hits you deal and take; honor
ranks are still not on screen.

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
| `class-paladin` | `selftest: class ok class=paladin weapon=1H_Sword shield=Badge_Shield` |
| `class-warrior` | `selftest: class ok class=warrior silhouette=two-handed mesh=pending` |
| `class-assassin` | `selftest: class ok class=assassin silhouette=dagger mesh=pending` |
| `class-archer` | `selftest: class ok class=archer silhouette=bow mesh=pending` |
| `class-white-mage` | `selftest: class ok class=white_mage silhouette=staff mesh=pending` |
| `class-black-mage` | `selftest: class ok class=black_mage silhouette=staff mesh=pending` |

Paladin's weapon check is the meshes already on
`assets/characters/kaykit/Knight.glb`: `1H_Sword` and `Badge_Shield`
visible, the other swords and shields hidden. The black mage staff must read
as distinct from the white mage staff once both files exist.

## Milestone 3 reality

- The menu has six class buttons; `--class=` picks the code for headless
  clients; invalid or missing defaults to `paladin`.
- Class is locked per connection and orthogonal to nation (Uni included).
- The scenario pass lines above stay exactly as written even after the
  menu exists; they were the contract before the harness and remain it.
