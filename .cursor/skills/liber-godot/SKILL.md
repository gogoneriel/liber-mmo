---
name: liber-godot
description: >-
  Run and change the LiberEther Godot 4.3 game. Use when launching the
  client, Ver o campo, Entrar na guerra, check-gates, run-test, or editing
  scripts and scenes in liber-mmo.
disable-model-invocation: true
---

# Liber Godot

Project: `/home/lendario/liber-mmo`. Binary: `godot` (4.3).

## Launch

- Solo field, no server: menu button **Ver o campo**, or `godot -- --preview`.
- **Entrar na guerra** with nothing listening stays on the menu and says the server was not found.
- Headless server: `godot --headless -- --server`.

## Before and after a change

- Before editing gameplay code: `bash tools/check-gates.sh`.
- After gameplay code: `bash tools/run-test.sh` must still print `players_seen=2`.

## Rules

- No `FileAccess`, `DirAccess`, `OS.execute`, or HTTP nodes in `scripts/` or `scenes/`. The only network is the ENet peer.
- Pawn collision capsule stays radius 0.4 and height 1.8.
- Open a pull request. Do not merge it from this laptop.
