# Castle Main Square — Peacetime Hub

Design contract for the Castle Main Square: the shared peacetime plaza that occupies the War server whenever no War round is active (`match_phase == "aguardando"`). [`vision.md`](vision.md) wins for all nation names, colors, and classes; [`classes.md`](classes.md) and [`tower-dungeon.md`](tower-dungeon.md) define the mesh and gameplay invariants.

Owner decision, 2026-12-10: this pack enters scope by operator override while the wallet roadmap lists no `building` item for it (same precedent as [`tower-dungeon.md`](tower-dungeon.md)). Work ships in three tested vertical slices to `main`.

## Fixed Invariants

- **Nations**: Rocket (`drakhar`, orange `(0.95, 0.48, 0.12)`), Arbone (`aethor`, blue `(0.25, 0.5, 1.0)`), Uni (`uni`, pink `(0.96, 0.45, 0.7)`). All three share the Castle Main Square peacefully during `"aguardando"`.
- **Classes**: Assassin, Archer, Warrior, Paladin, White Mage, Black Mage. Player meshes under `assets/characters/` stay untouched.
- **Networking & Security**: ENet multiplayer peer only. Zero `FileAccess`, `DirAccess`, `OS.execute`, or HTTP calls in `scripts/` or `scenes/` (`tools/check-gates.sh`).
- **Capsules**: Every player and NPC pawn keeps collision capsule `radius = 0.4`, `height = 1.8`.
- **Test Preservation**: Legacy `players_seen=2` and all Milestone 2 & 3 scenario rows (`combat`, `respawn`, `capture`, `match-time`, `match-tiebreak`, `match-points`, class/jump/sprint/mob/aim) stay intact and passing. Under `--autotest` without `--castle`, `"aguardando"` transitions immediately to `"em_jogo"` when both poles are present, preserving exact Milestone 2 timing.

## War <-> Peacetime Cycle

- **Peacetime (`match_phase == "aguardando"`)**:
  - World mounts the 90m × 90m Castle Main Square (`_castle_root` active, `_war_arena_root` hidden with colliders disabled).
  - The 5 Core Castle NPCs spawn (`1900000001..1900000005`). Zero mobs or training dummies spawn in the Castle.
  - Open PvP is disabled across all three nations; only paired combatants in an `active` 1v1 duel inside the East Duel Ring can deal damage or apply CC.
  - The top-center War scoreboard & Relíquia Central bar stay hidden in peacetime; only the minimap shows `Praça do Castelo`, and a compact countdown pill appears strictly while an upcoming War countdown is actively ticking.
  - Live server stays in peacetime until the peacetime timer expires (when both poles are present) or players trigger War via **Arauto da Guerra** (or stays permanently in peacetime when `--castle` is passed).
- **Transition to War (`"aguardando" -> "em_jogo"`)**:
  - Server cancels all open player trades cleanly (zero wallet mutation) and cancels all active/pending 1v1 duels with 100% Ouro escrow refund to both players.
  - Active Auction House listings and Claim Mailboxes persist in server memory across War rounds.
  - Server despawns the 5 Castle NPCs, swaps `_castle_root` -> `_war_arena_root`, snaps players to their nation spawns (`RespawnRules.spawn_point`), restores full HP/MP, and starts the War round.
- **Return to Peace (`"encerrada"` -> `_reset_round()`)**:
  - In live mode (non-autotest), `_reset_round()` returns to `"aguardando"` (Castle Main Square), swaps `_war_arena_root` -> `_castle_root`, respawns the 5 Castle NPCs, and places pawns around the Central Fountain plaza.

## 90m × 90m Castle Courtyard Layout

Bounds: `x in [-45, 45]`, `z in [-45, 45]`, perimeter stone castle walls with corner towers and warm courtyard lighting.

- **Center `(0, 0, 0)` — Central Fountain Plaza**: Ornate Ether Fountain centerpiece (`radius = 3.6m` collider). Player peacetime spawn ring at radius `9m` around `(0, 0, 0)`.
- **North `(0, 0, -34)` — Keep Terrace**: Grand Keep Gatehouse facade at `(0, 0, -42)` flanked by **Arauto da Guerra** `(-6, 1.5, -32)` and **Guardião da Torre** `(+6, 1.5, -32)`.
- **West `(-30, 0, 0)` — Market Row**: Covered stalls at `(-36, 0, -8)` and `(-36, 0, +8)` housing **Alquimista** `(-31, 1.5, -8)` and **Leiloeiro** `(-31, 1.5, +8)`.
- **East `(+28, 0, 0)` — Courtyard Duel Ring**: Marked circular sandy arena ring centered at `Vector3(28.0, 0.0, 0.0)` with `radius = 14.0m` bounded by ornamental duel pillars/rails, with **Mestre da Arena** `(11.5, 1.5, -8.5)` at the entrance.
- **South `(0, 0, +42)` — South Castle Gate**: Monumental stone gatehouse archway flanked by 3D sculpted heraldic banner stands for Rocket (orange), Arbone (blue), and Uni (pink).

## 5 Core NPCs

| ID | Code | PT-BR Name | Role | Position |
| --- | --- | --- | --- | --- |
| `1900000001` | `alquimista` | Alquimista | Existing 3-tab Potions / ETH Relic Quest / Refine modal (`shop_ui.gd`) | `(-31, 1.5, -8)` |
| `1900000002` | `leiloeiro` | Leiloeiro | Timed Auction House (Browse, Sell w/ 5% fee, Claim Mailbox) | `(-31, 1.5, +8)` |
| `1900000003` | `mestre_arena` | Mestre da Arena | 1v1 Duel rules, live duel status & session win/loss leaderboard | `(12, 1.5, -9)` |
| `1900000004` | `arauto_guerra` | Arauto da Guerra | War status, peacetime countdown & ready-up vote | `(-6, 1.5, -32)` |
| `1900000005` | `guardiao_torre` | Guardião da Torre | Torre Infinita leaderboard & quick launch/info | `(+6, 1.5, -32)` |

## Tripo 3D Asset Roster (`liber-mesh` pipeline)

All hero concept images live under `docs/design/images/` and require explicit operator approval before any Tripo generation task starts. Tasks run strictly one at a time.

### Environment Landmarks & Architecture (`assets/castle/environment/`)
- `castle_fountain` (`docs/design/images/castle_fountain.jpg`): Central Ether Fountain centerpiece (static PBR, ~50k faces).
- `castle_keep_gate` (`docs/design/images/castle_keep_gate.jpg`): North Keep Gatehouse archway (static PBR, ~50k faces).
- `castle_market_stall` (`docs/design/images/castle_market_stall.jpg`): West Market Row merchant stall (static PBR, ~50k faces).
- `castle_duel_pillar` (`docs/design/images/castle_duel_pillar.jpg`): East Duel Ring boundary pillar & brazier (static PBR, ~50k faces).
- `castle_flag_rocket` (`docs/design/images/castle_flag_rocket.jpg`): Sculpted 3D medieval banner stand with orange Rocket flame/rocket crest (static PBR).
- `castle_flag_arbone` (`docs/design/images/castle_flag_arbone.jpg`): Sculpted 3D medieval banner stand with blue Arbone sacred tree/crown crest (static PBR).
- `castle_flag_uni` (`docs/design/images/castle_flag_uni.jpg`): Sculpted 3D medieval banner stand with pink Uni unicorn/starburst crest (static PBR).
- `castle_watchtower` (`docs/design/images/castle_watchtower.jpg`): Corner medieval stone castle watchtower with battlements (static PBR).
- `castle_wall_segment` (`docs/design/images/castle_wall_segment.jpg`): Modular crenellated fortress curtain wall segment (static PBR).
- `castle_south_gate` (`docs/design/images/castle_south_gate.jpg`): Monumental South Castle Gatehouse archway (static PBR).
- `castle_lamp_brazier` (`docs/design/images/castle_lamp_brazier.jpg`): Carved stone courtyard lamp pillar / brazier stand (static PBR).
- `castle_bench_planter` (`docs/design/images/castle_bench_planter.jpg`): Stone planter with greenery and timber courtyard bench (static PBR).
- `castle_market_crates` (`docs/design/images/castle_market_crates.jpg`): Banded merchant crates, barrels, and grain sacks cluster (static PBR).

### Seamless Courtyard PBR Surface Pack (`assets/castle/textures/`)
- `castle_plaza_cobble` (`albedo`, `normal`, `roughness`): Sunlit warm limestone cobblestone plaza floor.
- `castle_avenue_flagstone` (`albedo`, `normal`, `roughness`): Darker trimmed flagstone cross-avenues, central dais, and Keep terrace.
- `castle_wall_masonry` (`albedo`, `normal`, `roughness`): Weathered medieval ashlar stone blocks for architectural trim & backing.
- `castle_arena_sand` (`albedo`, `normal`, `roughness`): Packed golden-ochre arena sand for the East Duel Ring.

### Bespoke NPC Models (`assets/castle/npcs/`)
- `castle_npc_leiloeiro` (`docs/design/images/castle_npc_leiloeiro.jpg`): Guild Auctioneer (rigged biped + `idle` clip).
- `castle_npc_mestre_arena` (`docs/design/images/castle_npc_mestre_arena.jpg`): Veteran Arena Master (rigged biped + `idle` clip).
- `castle_npc_arauto_guerra` (`docs/design/images/castle_npc_arauto_guerra.jpg`): Imperial War Herald (rigged biped + `idle` clip).
- `castle_npc_guardiao_torre` (`docs/design/images/castle_npc_guardiao_torre.jpg`): Arcane Tower Guardian (rigged biped + `idle` clip).
- (`Alquimista` reuses its existing in-world NPC presentation for continuity with Torre Infinita.)

## Interaction & Gameplay Contracts

### Interaction UX
- Walk within `3.2m` of any Castle NPC and press `E` (or left-click the NPC) to open its modal (`Game.ui_modal_open = true` hides 3D nameplates).
- Left-click any player in peacetime to lock them in the Target Frame and display a compact **Player Context Bar**: `Trocar`, `Duelo 1x1`, and `Inspecionar`. Right-drag camera orbit and WASD stay untouched.

### Phase 2 — 1v1 PvP Duels (`DuelRules`)
- Consensual invite with optional Ouro wager (`0..GOLD_CAP`). On accept, server escrows `wager` from both wallets, snaps both duelists to opposite sides of the East Duel Ring (`center = (28, 0, 0)`, `radius = 14m`), runs a `3.0s` countdown, and enables combat strictly between the two duelists.
- Full class skills, cooldowns, and potions work normally.
- Non-lethal resolution: a lethal hit clamps victim HP to `1.0`, ends the duel, awards `2 * wager` Ouro to the winner, restores full HP/MP and clears debuffs for both, displays a winner banner, and updates the Arena Master leaderboard.
- Leaving the Duel Ring starts a `5.0s` ring-out grace timer before forfeit. Disconnect forfeits to the opponent. War start cancels all duels with 100% escrow refund.

### Phase 3 — 2-Step Trade (`TradeRules`) & Timed Auction House (`AuctionRules`)
- **Trade**: Supports Ouro, Spare ETH Relics, Potions (6 tiers), ETH Shards, and SLETH Safeguards. Modifying either offer automatically unlocks both sides' Lock/Confirm flags. Server validates caps (`GOLD_CAP`, `POTION_CAP`, `EthRelicRules.MAX_SPARES`) and swaps wallets atomically only when both lock and both confirm.
- **Auction House**: Server-authoritative timed auctions (durations e.g. 5m / 15m / 30m) with a non-refundable **5% Ouro listing fee** (`max(1, ceil(base_price * 0.05))`), bidding with immediate outbid refund to the Claim Mailbox, instant buyout, and 1-click mailbox claiming via **Leiloeiro**.
