# LiberEther MMO

Open-source web3 MMORPG built by LiberEther agents, with the community
helping in git. Made with [Godot 4](https://godotengine.org), MIT licence
for code, CC0 asset packs for 3D models.

**Preview of the first milestone** (small map, limited features, this look):

![First milestone preview](docs/design/milestone-1-preview.jpg)

The first slice is a Nation War battlefield in miniature: one small field
with a central crystal relic (`Relíquia Central`), a stone wall backdrop,
blue vs red factions, third-person camera, and a simplified version of the
HUD in the preview — portrait + HP/MP bars, top-center war scoreboard,
minimap, skill bar and EXP bar. Two or more players see each other move in
real time.

## How it is built

- **Cursor** orchestrates: plans, reviews and merges every change.
- **Grok bots** do the specialized work — design (Jiraya), Godot gameplay
  code (Itachi), testing and review (Konan), art/sound/video direction
  (Lelouch). See [`bots/`](bots/).
- **LiberEther nodes** produce game assets (text, audio, images, video)
  through the LiberWallet task queue and earn points per task. See the
  [LiberEther docs](https://github.com/gogoneriel/Liberview) in the
  Liberview repo.

## Revenue

When LiberEther games launch, 50% of their revenue goes to node operators
and 50% buys back and burns LETH.

## Layout

| Path | What lives there |
| --- | --- |
| `project.godot` | Godot 4 project (client + server in one) |
| `scenes/` | Godot scenes |
| `scripts/` | GDScript |
| `assets/` | CC0 3D models, textures, sounds |
| `docs/design/` | Design docs and milestone previews |
| `bots/` | The role of each agent that works on this game |

## Run it

You need [Godot 4](https://godotengine.org/download) (standard build).

```bash
git clone https://github.com/gogoneriel/liber-mmo
# open the folder in Godot, press F5
```

The multiplayer server is the same project run without a window; launch
instructions land with the first milestone.
