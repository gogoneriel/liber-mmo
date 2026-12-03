# Milestone 1 — Nation War, in miniature

Preview: [`milestone-1-preview.jpg`](milestone-1-preview.jpg) — the look we
are matching on a much smaller scale.

## Goal

A 3D desktop build (Windows and Linux) where two or more players see each
other move in real time on one small battlefield, in the style of the
preview. Small map, limited features, right look.

## The field

- One small grassy field (~100 × 100 m), enclosed by a low stone wall.
- One central glowing crystal monument — the **Relíquia Central** — as the
  only landmark and objective anchor.
- Sunny sky, no weather, no day/night cycle yet.

## Factions

Names, colors, and codes are only in [`vision.md`](vision.md).

- Three nations: **Rocket** (orange), **Arbone** (blue), and **Uni** (pink).
- The player picks a nation and a name at start (wallet login comes later).
- Nation color drives name tags and the scoreboard side.

## Character and camera

- Third-person orbit camera: hold the right mouse button to look around the whole character, the wheel zooms, and movement follows the camera. The camera does not snap behind the body.
- One character body per player (CC0 model), walk/run over the flat field.
- No combat, no skills that do anything yet — the skill bar is HUD only.

## HUD (simplified from the preview, all of it present)

- Top-left: character name, level, HP bar and MP bar (static values).
- Top-center: war scoreboard — blue faction + score, match timer, red
  faction + score.
- Top-center objective bar: Relíquia Central capture progress.
- Top-right: round minimap with player dots.
- Bottom-left: chat box with Geral/Nação tabs (sends to the room).
- Bottom-center: 10-slot skill bar (fixed icons, key hints 1–0).
- Bottom-right: menu icons (disabled placeholders).
- Very bottom: EXP bar with a percentage.

## Multiplayer

- The server is this same project run without a window; it is authoritative
  for movement.
- Server + two clients run on one PC for the check; each client sees the
  other's character move.
- Automated test: start the server and one client headless, confirm the
  player appears in the room state.

## Out of scope for milestone 1

Combat, AI, quests, inventory, leveling, wallet login, persistence, the
real capture-the-relic rules.
