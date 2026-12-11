# Friends and parties

Owner override, 2026-12-11: this pack enters scope while the wallet roadmap lists no `building` item, the same precedent as the castle square. [`vision.md`](vision.md) wins for nation names, colors, and classes. Guilds stay single-nation. War score, damage, and spawns do not change.

## Friends

Any nation. A request is mutual and waits while the other character is offline. Identity is the guild key `account:char_id`. The name must match exactly one character on the server roster (`friend_unknown`, `friend_ambiguous`). You cannot add yourself.

Caps, per character: 50 friends, 10 incoming requests, 10 outgoing requests. Remove drops both sides at once. The list is saved in `user://server_friends.cfg` and shared by the war server and the twelve tower processes.

Online means present on any local Liber process (`user://server_presence.cfg`, refreshed on join, leave, and about every 15 s). Whisper (`/w Name message`) is delivered only between friends. A friend on this server receives it at once. A friend on another local port receives it from a short inbox the other process drains.

## Parties

A party may mix Rocket, Arbone, and Uni. Maximum 6. The inviter becomes leader of a new party when they were alone. Only the leader invites and kicks. Leave promotes the oldest remaining member. The last leave disbands the party. A new invite replaces any other pending party invite for that character. Friendship is not required.

In the castle (`aguardando`) and in the tower the party is one group: frames, party chat (`/p`), and one shared tower room. In war (`em_jogo` and `encerrada`) they stay enemies. Frames hide. Damage, score, and spawns stay nation versus nation. Party chat still works.

The leader presses **Entrar na Torre** during peacetime. The war server reserves the lowest free tower port (7778–7789) on the party record. Members get a chat line and **Entrar na Sala**. That room then accepts only party members. Anyone else is rejected with `tower_party_reserved`, and the menu auto-scan skips that port the same way it skips a full room. A party member who is not the leader does not open a new room. The reservation clears when that room is empty or the party disbands.

Perfect Party stays the existing six-distinct-classes check. Reserving the room is what makes those classes the party’s.

Solo players and the Sala picker are unchanged for anyone who is not in a party.
