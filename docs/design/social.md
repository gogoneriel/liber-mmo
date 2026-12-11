# Friends, Parties, and Player Interaction UX

Owner override, 2026-12-11: this pack enters scope while the wallet roadmap lists no `building` item, the same precedent as the castle square. [`vision.md`](vision.md) wins for nation names, colors, and classes. Guilds stay single-nation. War score, damage, and spawns do not change.

## Friends & Block List

Any nation. A request is mutual and waits while the other character is offline. Identity is the guild key `account:char_id` (synced as `social_key` on live players). The name must match exactly one character on the server roster (`friend_unknown`, `friend_ambiguous`). You cannot add yourself.

Caps, per character: 50 friends, 10 incoming requests, 10 outgoing requests, 50 blocked players. Remove drops both sides at once. Blocking removes mutual friendship and clears pending requests on both sides; blocked players cannot send whispers, friend requests, party invites, guild invites, trade requests, or duel challenges, and their chat lines are filtered out for the blocker. State is saved in `user://server_friends.cfg` and shared by the war server and the twelve tower processes.

Online presence (`user://server_presence.cfg`) refreshes on join, leave, and every 10 s with zone metadata (`castle`, `war`, `tower`, `room`). Cross-port snapshots poll every 2 s and push `sync_social_rpc` only when a peer's snapshot hash changes.

## Open Direct Messages & Chat

Whisper (`/w Name message`) works for any online player across Castle, War, and Tower unless either side has blocked the other. Offline status and block checks run before echoing back to the sender. `/r message` replies to the last whisper partner. A dedicated **DM** chat tab sits beside `Geral | Nação | Guilda | Grupo`, and incoming DMs play a subtle UI cue.

## Parties

A party may mix Rocket, Arbone, and Uni. Maximum 6. The inviter becomes leader of a new party when alone. The leader invites, kicks, promotes another member to leader, or disbands the entire party (two-click confirm in the modal, releasing any reserved Tower room). Leave promotes the oldest remaining member; the last leave disbands the party. Friendship is not required.

In Castle peacetime (`aguardando`) and Tower, clickable MMO party frames display Leader crown (`★`), Nation color stripe, Class, live HP + MP bars (matched by `social_key`), downed/offline/zone pills, left-click target locking for heals/buffs, and right-click context menu. During War (`em_jogo` and `encerrada`) frames hide while party chat (`/p`) stays available; damage, score, and spawns remain nation versus nation.

The leader presses **Entrar na Torre** during peacetime. The war server reserves the lowest free tower port (7778–7789) on the party record. Members receive a chat notice, a live **Sala da Torre pronta** toast card, and **Entrar na Sala**. That room accepts only party members (`tower_party_reserved` for strangers, skipped by menu auto-scan). Per-character client cache sections in `user://social_client.cfg` prevent party state from leaking across alts.

## Smart Right-Click Player Menu & Live Toasts

- **6 px Right-Click vs Drag**: Holding and dragging right-click `>= 6 px` captures the cursor and orbits the camera smoothly as before. A quick right-click release (`< 6 px`) on another player pawn locks that target and opens `PlayerContextMenu` at the cursor. Right-clicking the Target Frame or any Party Frame row opens the same menu.
- **Full Context Menu (`PlayerMenuRules`)**: Header shows Nation stripe, Name, `[GuildTag]`, Class, and Online/Zone pill. Actions include Send DM, Friend (Add/Accept/Cancel/Remove), Party (Invite/Promote/Kick), Trade, 1v1 Duel, Inspect, Guild Invite, and Block/Unblock. Unavailable actions stay visible, greyed out, with a reason tooltip.
- **Live Toasts & HUD Badge**: `SocialToastUI` displays non-blocking bottom-right Accept/Decline cards for incoming Friend Requests, Party Invites, and Party Tower Room Ready above the bottom-right menu bar (clear of TradeUI/DuelUI invite cards). **Social (F)** sits in the bottom-right HUD menu bar with a live gold badge count of pending requests and invites.
