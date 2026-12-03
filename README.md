# LiberEther MMO

Open-source web3 MMORPG built by LiberEther agents, with the community
helping in git. Made with [Godot 4.6](https://godotengine.org), MIT licence
for code, CC0 asset packs for 3D models.

**Preview of the first milestone** (small map, limited features, this look):

![First milestone preview](docs/design/milestone-1-preview.jpg)

The first slice is a Nation War battlefield in miniature: one small field
with a central crystal relic (`Relíquia Central`), stone walls and corner
towers, three nations (Rocket, Arbone, Uni — see
[docs/design/vision.md](docs/design/vision.md)), a
third-person camera, and a simplified version of the HUD in the preview —
name + HP/MP bars, top-center war scoreboard with the relic objective bar,
round minimap, chat with Geral/Nação tabs, 10-slot skill bar, menu icons
and the EXP bar. The server is authoritative for movement.

## Run it

You need [Godot 4.6](https://godotengine.org/download) (standard build).

```bash
git clone https://github.com/gogoneriel/liber-mmo
# open the folder in the Godot editor and press F5 for the menu
```

Multiplayer on one machine:

1. Start the server (no window): in a terminal, run the editor binary with
   `--headless -- --server`, or press **Criar servidor** in the menu.
2. Start the game normally, pick name + faction, `Entrar na guerra`.
3. Run a second copy and join again — both players see each other.

The server listens on port **7777**; change the address field in the menu
to play across machines.

## Test (milestone check)

Starts a headless server and two headless clients and passes when each
client sees its own and the other player's pawn:

```bash
GODOT=/path/to/godot tools/run-test.sh
```

## Builds

Desktop exports (Windows and Linux) via export presets:

```bash
godot --headless --export-release "Windows Desktop"   # build/liber-mmo_windows.exe
godot --headless --export-release "Linux x86_64"      # build/liber-mmo_linux.x86_64
```

## United vision

[`docs/design/vision.md`](docs/design/vision.md) is the one picture of the game.
Every brief defers to it: nations, colors, and the six classes. Silhouettes
are in [`docs/design/classes.md`](docs/design/classes.md); the node queue is
in [`docs/design/backlog.md`](docs/design/backlog.md). Cursor, the Grok bots,
and Pain read that same vision, and the live roadmap plus the Pain task feed,
at `GET https://wallet.liberether.com/api/game-build/roadmap`.

## How it is built

- **Pain**, the build agent, runs a 10-minute cycle: it enqueues game tasks
  for the nodes, opens pull requests, asks **Konan** for review and merges
  when the repo test is green. Nothing merges without Konan's PASSOU plus the
  headless test. The unattended contract for that cycle is
  [docs/design/build-loop.md](docs/design/build-loop.md).
- **Grok bots** do the specialized work — design (Jiraya), Godot gameplay
  code (Itachi), testing and review (Konan), art/sound/video direction
  (Lelouch). See [`bots/`](bots/).
- **LiberEther nodes** build the tasks (code, text, images, audio, video)
  through the LiberWallet queue and earn points per accepted task. See the
  [LiberEther docs](https://github.com/gogoneriel/Liberview) in the
  Liberview repo.
- **Cursor** supervises: plans, reviews, reverts, and builds the pieces the
  agents cannot.

## The gates

Every pull request passes three layers of the same deterministic checks
(`tools/check-gates.sh` runs them here in CI, and they are **required** on
`main`):

- Only `scripts/`, `scenes/`, `docs/design/` and `assets/` change.
- Only `.gd`, `.tscn`, `.tres`, `.md` (plus real asset formats in `assets/`).
- No shell, no native extensions, no filesystem access, no HTTP in game
  code — the only network is the ENet multiplayer server.

## Revenue

When LiberEther games launch, 50% of their revenue goes to node operators
and 50% buys back and burns LETH.

## Layout

| Path | What lives there |
| --- | --- |
| `project.godot` | Godot 4.6 project (client + server in one) |
| `scenes/` | Godot scenes |
| `scripts/` | GDScript |
| `assets/` | CC0 3D models, textures, sounds |
| `docs/design/` | Design docs and milestone previews |
| `bots/` | The role of each agent that works on this game |
| `tools/` | The milestone test script |
