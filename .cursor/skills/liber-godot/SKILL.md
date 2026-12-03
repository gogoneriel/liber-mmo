---
name: liber-godot
description: >-
  Run and change the LiberEther Godot 4.6 game. Use when launching the
  client, Ver o campo, Entrar na guerra, check-gates, run-test, or editing
  scripts and scenes in liber-mmo.
disable-model-invocation: true
---

# Liber Godot

Project: `/home/lendario/liber-mmo`. Binary: the Godot 4.6 standard build.
On the Linux machine: `~/.local/bin/godot46/Godot_v4.6.3-stable_linux.x86_64`.
On Windows: the installed Godot 4.6 binary. CI runs 4.6.3. Set it once:

```bash
GODOT="$HOME/.local/bin/godot46/Godot_v4.6.3-stable_linux.x86_64"  # Linux
```

## Launch

- Solo field, no server: menu button **Ver o campo**, or `$GODOT -- --preview`.
- **Entrar na guerra** with nothing listening stays on the menu and says the server was not found.
- Headless server: `$GODOT --headless -- --server`.

## Before and after a change

- Before editing gameplay code: `bash tools/check-gates.sh`.
- After gameplay code: `GODOT=$GODOT bash tools/run-test.sh` must still print `players_seen=2`.

## Rules

- No `FileAccess`, `DirAccess`, `OS.execute`, or HTTP nodes in `scripts/` or `scenes/`. The only network is the ENet peer.
- Pawn collision capsule stays radius 0.4 and height 1.8.
- Open a pull request. Merge it after the required CI check passes, when the owner asked for the change on `main`.
