---
name: liber-mesh
description: >-
  Make or move a LiberEther class mesh. Use when generating a hero image,
  sending it to Tripo, retargeting idle, walk, run, strike, hit, or death,
  or grafting those clips onto a class in liber-mmo.
disable-model-invocation: true
---

# Liber mesh

Read [liber-godot](../liber-godot/SKILL.md) before a gameplay edit. Read the Tripo Studio skill before a Tripo call. This file is only the game's path.

## New look

One full-body hero of that one class, the same way `docs/design/images/warrior_hero.jpg` was made. Never the lineup sheet: the generator fuses a sheet into one model. Show the image and stop. After a yes, Tripo image-to-model, PBR, about 50k faces, then a biped rig, then the motions below.

## Motions on a shipped mesh

Do not generate a new hero and do not rebuild the body. Reuse the rigged Tripo asset. Import the shipped GLB only when that asset is gone. Retarget the missing clips only.

Motions, from Tripo presets: `idle`, `walk`, `run`, `strike`, `hit`, `death`. Text-to-motion only when the catalogue has no match. Download the standalone retarget clips. Do not use Tripo's baked GLB. Then `tools/graft_animations.py`, `tools/prune_mesh_clusters.py`, and `tools/fix_idle_pose.py` when idle is new. Root motion stays stripped. One Tripo task at a time.

## Gates

Show a new hero before any Tripo call that spends on it. Show the finished mesh in the solo field before it replaces a file under `assets/characters/`. Follow liber-play for that shot, and again after the pawn plays the new clips. Print `play: ok` only after the picture shows the strike.
