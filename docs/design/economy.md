# Economia e progressão — contrato do dono

Owner decision, 2026-12-12: this pack enters scope by operator override while
the wallet roadmap lists no `building` item for it (same precedent as
[`tower-dungeon.md`](tower-dungeon.md) and [`castle-square.md`](castle-square.md)).
It also overrides one line of [`vision.md`](vision.md): the SLETH rules below
carry amounts and splits. They are a design contract. The game build only runs
an in-game simulated SLETH counter: no chain, no contract, no real money, and
nodes still receive points only. Work ships to `main` as pull requests merged
after the required CI check.

Source: the owner's paper sheet of 2026-12-12 and the questions answered in
chat. Nations, colors and classes stay exactly as in `vision.md`.

## 1. Level and attributes

- One global character level for the Tower, the War of Nations and the solo
  field. Level 1 start, cap 50 (owner decision, 2026-12-21). Saved characters
  above 50 are clamped to 50 on load.
- XP needed from level L to L+1: `round(50 * 1.15^(L-1))`. Level 1 = 50,
  level 10 = 176, level 20 = 712.
- Attributes: HP, MP, ATK, Crit chance, Crit damage.
- Gain per level:

| Class group | HP | MP | ATK |
| --- | --- | --- | --- |
| Warrior, Paladin | +10 | +6 | +5 |
| Assassin, Archer | +8 | +8 | +5 |
| White Mage, Black Mage | +8 | +10 | +5 (magic ATK) |

- Every class also gains +0.5 percentage points of crit chance and +5 points
  of crit damage per level.
- Level 1 ATK is 25 (today's Golpe). Golpe and skill damage scale by
  `ATK / 25`.
- All XP sources feed the same level: tower kills and clears, daily quest.

## 1b. Skill unlocks and evolutions (owner decision, 2026-12-21)

- Skills open by level, by bar key. The Golpe (key 1) and the first class
  skill (key 2) are open at level 1.

| Key | 1 | 2 | 3 | 4 | 5 | 6 | 7 (ultimate) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Skill opens | 1 | 1 | 5 | 12 | 22 | 34 | 50 |
| Evolution opens | - | 8 | 16 | 26 | 36 | 44 | 50 |

- Evolutions are picked in game (Hero sheet, key C), one branch per skill.
  A pick stays.
- A respec clears every pick. It runs only in the peacetime Castle (or the
  solo preview) and costs 100 gold, a system spend (section 6).
- The main menu only previews skills. Name, nation, class and appearance are
  fixed when the character is created; only Hide Helmet can change later.

## 2. Infinity Tower

- Mob HP, MP and ATK: `base * (1 + 0.25 * (floor - 1))`. This replaces the old
  `x floor`. The solo (x1.5) and party multipliers and the boss x2 stay.
- Kill XP, clear XP and gold use the same `1 + 0.25 * (floor - 1)` factor.
  It keeps going above floor 20.
- Ethereum piece drop chance on trash is cumulative with steps
  1, 1, 2, 2, 3, 3, ... percent per floor, capped at 100%:
  floors 1..8 = 1, 2, 4, 6, 9, 12, 16, 20; floors 9..13 = 25, 30, 36, 42, 49;
  floors 14..18 = 56, 64, 72, 81, 90; floor 19 and above = 100.
- Bosses roll double the trash chance, capped at 100%.

## 3. Daily quest

- Free, once per server day (the day turns at 00:00 Brasilia time, 03:00 UTC).
- Takes 10 ETH pieces, gives one +0 Ethereum.
- Gives XP equal to 10% of the cost of the current level.
- Gives a 2 h real-time buff, +50% XP. Claiming again refreshes the timer; it
  never stacks. The deadline is saved with the character.
- The paid forge (10 pieces + 20 gold, no limit) stays unchanged.

## 4. Ethereum refining

| Target | +1..+4 | +5 | +6 | +7 | +8 | +9 | +10..+20 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Success | 100% | 80% | 50% | 20% | 10% | 5% | 1% |

- +1 to +4 cannot fail.
- From +5 on, a failure destroys the item. With SLETH protection on, the item
  stays at the same level.
- At +5 the Ethereum is an NFT (a flag on the item). An item can hold SLETH from
  its first protected attempt, which is the one from +4 to +5. At +7 it becomes
  elemental: **Fire**, **Water**, **Air**, or **Earth** (legacy saved elements
  migrate automatically: Ice → Water, Lightning → Air, Ether → Earth).
- Equipped bonus: **+1% HP, MP, ATK and DEF per refine level** (+20% at +20),
  replacing the old +10%/level and flat elemental damage bonuses.
- Floor/dungeon weakness remains **+25%** when attacking with the counter
  element (**Water > Fire > Air > Earth > Water**).
- Elemental proc chance equals the refine level (+7 = 7%, +20 = 20%):
  - **Attack proc:** rolls on basic attacks and damaging skills (area skills
    roll once per cast on the first target hit). Deals **+50% of the hit** as
    bonus magic damage (Fireball, Water wave, converging Earth waves, Air
    tornado) and leaves a **2 s elemental mark**.
  - **Paraelemental combos (3 s, half on bosses, then 8 s combo immunity):**
    hitting a marked target within 2 s with a different, non-opposite element
    from another player consumes the mark: **Air + Water = Ice** (freeze),
    **Water + Earth = Ooze** (root + 50% slow), **Earth + Fire = Magma** (heavy
    burn DoT), **Fire + Air = Ash** (blind + cannot cast). Opposite pairs
    (Fire + Water, Air + Earth) do nothing extra.
  - **Heal / buff proc:** when healing or buffing a target who dealt or took
    damage in the last 10 s, rolls the same refine% chance for a **5 s buff**
    (Fire = +1%/refine damage, Water = +1%/refine max HP and heals that delta,
    Earth = +1%/refine DEF, Air = +1.5%/refine faster skill cooldowns and
    movement speed — 30% at +20). When an attack proc triggers, it also
    activates this 5 s self-buff on the attacker; heal/buff procs never trigger
    an attack proc.

## 5. SLETH protection (real Arbitrum sLETH + SlethStakingV3)

- A protected attempt from +5 up to +20 costs **1 real sLETH** on Arbitrum One
  via `LiberEtherItems` (`0x8741852dFf698DDc8F6f497c7AEF22193C95AC5A`, owner
  Treasury Safe `0x0d42323A9552A2eF4B3BFDA798136D14B4d34343`,
  `wallet.liberether.com/dashboard/game-items`).
- Failure: 80% stays inside the NFT (`storedSleth`), 20% transfers directly to
  `SlethStakingV3` (`0xf6D7Af30878C20761132348C72ec978f3F02Bf3D`) and streams to
  stakers on `sync()`.
- Success: 80% transfers directly to `SlethStakingV3`, 20% stays inside the NFT.
- Melting the NFT burns it onchain and returns the whole `storedSleth` to the
  owner's wallet; the fractional remainder (< 1 sLETH) goes to `SlethStakingV3`.
- The old 60-gold in-game SLETH stand-in purchase is retired. Off-chain relics
  can be refined +0..+5 in-game; upon reaching +5 the server queues a mint grant
  so the player mints the +5 NFT in LiberWallet and locks it back into the game
  via signed `walletNfts` claims.

## 6. Gold sink and castle box

- Every gold spend at an NPC or system (potions, refining, rerolls, shop) is
  split: 80% destroyed, 20% to one global castle box. Player trades, duel
  wagers and auction proceeds are not taxed.
- When a War round ends, the box pays the winning nation's citizens who were
  in the battle. Weight per citizen: `max(1, 1 + kills - deaths)`. The box
  resets to zero.
- The box lives on the War server. The Tower is a separate process, so a spend
  there destroys the whole amount until the two servers share state.
- A draw, or a winning nation with nobody in the battle, keeps the box for the
  next round. The guild creation fee counts as a system spend.

## 7. Ultimate cost

- The ultimate of every class (the sixth class skill, key 7) spends 1 ETH Shard
  from the character's bag on each cast, on top of its MP cost and cooldown.
- A cast that cannot pay is refused before anything is spent: no MP, no
  cooldown, and a hint in chat. Clones and mobs never pay.
- Ultimates: Blade Storm, Unbreakable, Shadow Clones, Predator, Sanctuary and
  Meteor.
