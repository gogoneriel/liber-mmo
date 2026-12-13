# Friends, Parties, Chat Messenger, and Voice

Owner override, 2026-12-11: this pack enters scope while the wallet roadmap lists no `building` item, the same precedent as the castle square. [`vision.md`](vision.md) wins for nation names, colors, and classes. Guilds stay single-nation. War score, damage, and spawns do not change.

## Friends & Block List

Any nation. A request is mutual and waits while the other character is offline. Identity is the guild key `account:char_id` (synced as `social_key` on live players). The name must match exactly one character on the server roster (`friend_unknown`, `friend_ambiguous`). You cannot add yourself.

Caps, per character: 50 friends, 10 incoming requests, 10 outgoing requests, 50 blocked players. Remove drops both sides at once. Blocking removes mutual friendship and clears pending requests on both sides; blocked players cannot send whispers, friend requests, party invites, guild invites, trade requests, or duel challenges, and their chat lines are filtered out for the blocker. State is saved in `user://server_friends.cfg` and shared by the war server and the single shared Infinity Tower process.

Online presence (`user://server_presence.cfg`) refreshes on join, leave, and every 10 s with zone metadata (`castle`, `war`, `tower`). Cross-port snapshots poll every 2 s and push `sync_social_rpc` only when a peer's snapshot hash changes.

### LiberWallet friends bridge

LiberWallet mutual friends are account-level. The launcher receives a signed HMAC claim (`LIBER_WALLET_FRIENDS`, same `v1.` wire format as the LiberPass ticket) from `POST /api/game/mmo-ticket` and passes it into the game. The client sends the claim on `register`. The game server verifies it with `LIBER_MMO_AUTH_SECRET` (no `HTTPClient` in `scripts/`).

When a claimed friend wallet already has one or more MMO roster characters, those characters appear in **Social → Friends** with a LiberWallet badge and an auto-mutual `origin: wallet` link (no in-game request). If they have no character yet, they stay off the list until one exists; the next login/sync seeds them. In-game Add/Remove still works for `origin: game` friends. LiberWallet rows show Remove greyed with a tooltip to manage friendship in LiberWallet. Optional `blocks` in the same claim seed the block list the same way chat/whisper filters already use blocks.

## Messenger chat & voice notes

Bottom-left chat keeps MenuTheme chrome and the tabs `Geral | Nação | Guilda | Grupo | DM`, but messages render as bubbles (hybrid messenger look). DM keeps a thread target; unread counts show on tabs.

**Voice notes** (async): hold the mic control in **DM** or **Grupo** to record up to **15 s**. Clips are session-only (memory + ENet payload, not persisted). Geral / Nação / Guilda do not accept voice notes.

Whisper (`/w Name message`) and `/r` keep working across Castle, War, and Tower unless blocked.

## Parties

A party may mix Rocket, Arbone, and Uni. Maximum 6. The inviter becomes leader of a new party when alone. The leader invites, kicks, promotes another member to leader, or disbands the entire party (two-click confirm in the modal). Leave promotes the oldest remaining member; the last leave disbands the party. Friendship is not required.

In Castle peacetime (`aguardando`) and Tower, clickable MMO party frames display Leader crown (`★`), Nation color stripe, Class, live HP + MP bars (matched by `social_key`), downed/offline/zone pills, left-click target locking for heals/buffs, and right-click context menu. During War (`em_jogo` and `encerrada`) frames hide while party chat (`/p`) stays available; damage, score, and spawns remain nation versus nation.

**Infinity Tower is one shared open world** on UDP **7778** (soft cap ~40). Anyone may enter solo; a party is optional. Climbers form or join parties inside the Tower (invite / kick / leave work there). From Castle peacetime, **Entrar na Torre** joins the shared process; a party leader may still mark the group ready so mates get a **Torre pronta** toast. Every climber joins the same Tower and sees others on the same floor. There are no private room ports. Per-character client cache sections in `user://social_client.cfg` prevent party state from leaking across alts.

## Voice: party, friends, proximity, nation radio

Live voice is **relayed by the game server over the existing ENet connection**. Godot's standard build ships no native WebRTC and `tools/check-gates.sh` bans GDExtensions, so there is no peer-to-peer path and no STUN/TURN server to run. Audio rides its own transfer channels (voice frames on channel 2, unreliable; notes on channel 3, reliable) so it cannot stall gameplay traffic. Cost is server bandwidth only: about 65 kbps per active speaker, and silence sends nothing.

- **Codec** (`scripts/voice_codec.gd`): pure-GDScript IMA-ADPCM, 16 kHz mono, 20 ms frames of 163 bytes. Every frame carries its own predictor, so a lost packet never corrupts the next one.
- **Mic chain** (`scripts/voice_dsp.gd`): rumble high-pass, adaptive noise gate (also the voice detector, so silence is not sent), automatic gain, soft limiter. Sensitivity and input device are in Config (**O**).
- **Playback** (`scripts/voice_jitter.gd`, `scripts/voice_peer.gd`): per-speaker adaptive jitter buffer with loss concealment. Speakers glow green on their name tag and in the voice card.
- **Rooms** (`VoiceCallRules.recipients`, decided by the server): party (joined members), 1:1 friend call (both must be mutual friends and online), **proximity** (25 m, distance-attenuated 3D audio; in War only your own nation hears you) and **nation radio** (War only, your nation). Hold **V** to talk, hold **Z** for nation radio. Open mic is off by default.
- **Calls**: ring a friend from the **Call** button on the Friends tab; the other side gets an Accept / Decline toast. Non-friends, blocked players, busy players and offline targets are rejected without ringing. Party voice is joined from **Social (F) -> Party** and works in War like `/p`.
- **Across maps**: a 1:1 call follows the two friends across Castle, War, and the Tower. Leaving a map holds the call for 20 seconds instead of hanging up. Audio for that pair is relayed between the Castle/War process and the Tower process for as long as the call stays up. Proximity, nation radio, and party voice stay on the map the speaker is standing in.
- **Safety**: blocks silence both directions; per-player mute, mute-self and deafen in the voice card; per-sender token-bucket rate limit and a 200-byte frame cap on the server.
- **Voice notes**: hold the chat mic in **DM** or **Grupo**, up to 15 s, friends-only for DM, one per 1.5 s, session-only. The bubble shows a waveform and a play link.

## Smart Right-Click Player Menu & Live Toasts

- **6 px Right-Click vs Drag**: Holding and dragging right-click `>= 6 px` captures the cursor and orbits the camera smoothly as before. A quick right-click release (`< 6 px`) on another player pawn locks that target and opens `PlayerContextMenu` at the cursor. Right-clicking the Target Frame or any Party Frame row opens the same menu.
- **Full Context Menu (`PlayerMenuRules`)**: Header shows Nation stripe, Name, `[GuildTag]`, Class, and Online/Zone pill. Actions include Send DM, Friend (Add/Accept/Cancel/Remove), Party (Invite/Promote/Kick), Trade, 1v1 Duel, Inspect, Guild Invite, and Block/Unblock. Unavailable actions stay visible, greyed out, with a reason tooltip.
- **Live Toasts & HUD Badge**: `SocialToastUI` displays non-blocking bottom-right Accept/Decline cards for incoming Friend Requests, Party Invites, and Party Tower Ready above the bottom-right menu bar (clear of TradeUI/DuelUI invite cards). **Social (F)** sits in the bottom-right HUD menu bar with a live gold badge count of pending requests and invites.
