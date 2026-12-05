---
name: liber-play
description: >-
  Play the LiberEther field after a game change and report what was on
  screen. Use after every change to scripts, scenes, or the HUD in
  liber-mmo, before saying the task is done, and when the user says play,
  test the game, or /liber-play.
disable-model-invocation: true
---

# Liber play

A change the player can see or do is not done until this play passes. Play only the path the task touched, read the picture, then quit. Do not tour the field.

`players_seen=2` is the liber-godot gate. It does not count as this play.

## Which play

- Screen, HUD, camera, mesh, or menu: one windowed preview.
- Combat, relic, match, or respawn, and the screen did not change: the matching row already in `tools/run-test.sh`. Do not add a row. Milestone 2 names stay `combat`, `respawn`, `capture`, `match-time`, `match-tiebreak`, and `match-points`.
- Both: preview first, then that row.

## Preview

```bash
GODOT="$HOME/.local/bin/godot46/Godot_v4.6.3-stable_linux.x86_64"
"$GODOT" --display-driver x11 --resolution 1600x900 --position 40,40 \
  --path /home/lendario/liber-mmo -- --preview
```

Start it in the background. `--display-driver x11` keeps the window on the display the shot reads. Write the pid to `build/play.pid` so the shot ignores any other LiberEther window. Drive only the keys and clicks this task needs. When `xdotool` is missing, `libXtst` can press and move the pointer on that window.

```bash
bash .cursor/skills/liber-play/scripts/shot.sh
```

That writes `build/play.png`. Read that image. If it is the menu or a blank frame, wait and shoot once more. Quit the preview when the shot is done. Leave any other LiberEther window alone.

## Report

Before saying the task is done, print one line:

```
play: ok path=<what you did> saw=<what was on screen>
```

On a miss, print `play: fail` with the same two fields, fix the cause, and play that path again. Do not say done on a fail or a skipped play.
