# GM tester race — owner override

Owner decision, 2026-12-30: this pack enters scope while the wallet roadmap
lists no `building` item for it (same precedent as [`economy.md`](economy.md)).
[`vision.md`](vision.md) wins for nation names, colors, and classes. No token
amounts and no revenue share. The prize is one GM seat.

## Clock

Pinned UTC instants:

- Wait ends and the 100 days start: `2027-01-06T17:00:00Z`
- The 100 days end: `2027-04-16T17:00:00Z`

The landing clock at game.liberether.com shows the 7-day wait, then the
100-day season, then `00` with the result. Closed beta stays playable during
the wait. Characters are not wiped.

## Score

At season start the GM panel snapshots every character. Rank is progress
gained after that snapshot: level, quests completed, peak gold, tower floor,
and bug reports filed in the window. One best character per account. GM
grants do not count. Gold uses peak gold so shop spending does not drop rank.

Weights: level 100, quest 15, tower floor 8, 1 point per 50 peak gold gained,
valid bug report 25.

## GM seat

When the 100 days end, the top 3 freeze as finalists. A published SHA-256
seed (`freeze_ts|name1|name2|name3`) draws 1 of those 3. The owner confirms
in the GM panel and receives a one-time limited GM token. That login can
handle bug tickets and notices. The owner token in `gm.env` stays owner-only.
