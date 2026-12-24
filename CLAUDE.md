# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

**Load the Truck** (the final title, the user, December 24, 2026) is a browser game: a first-person wireframe 3D warehouse, facing only the
four cardinal directions, where the player carries a pile of uniform boxes into a truck until it is full and
then closes the doors. Odin compiled to `js_wasm32`. Started December 8, 2026. `DESIGN.md` separates the
user's decisions from provisional choices; record any new rule there with the date.

## Layout

- `game/`: all rules and state (grid, stacks, movement, pick/place, doors, sound queue). No JS, no
  `core:os`. `game_test.odin` is `#+build !js` and includes a scripted player that loads the whole truck with
  real commands.
- `src/web/main.odin` (`#+build js`): the 3D wireframe renderer (camera, near-plane clipping, back-face
  culling, painter's order by cell) and input routing; imports `ltt:game` through `-collection:ltt=.`.
- `web/index.html`: the canvas shim (`poly`, `line`, m5x7 bitmap text, Web Audio sounds in `SOUNDS`, ordered
  like `game.Sound`), key, pointer and gamepad input mapped to `game.Command`, footer back links, and a
  "Send feedback" link that stays hidden while `LL_KEY` is empty (no LootLocker game yet; the user's call).
- `web/lootlocker.js`: the shared kit, copied unchanged from the vault (`Tech/lootlocker/`).
- `tools/make_shots.sh`: screenshots and cover from the real build, played by `tools/shot.html`.

## Build and run

```bash
tools/test.sh
tools/build.sh      # --size for shipping
python3 -m http.server -d build/web 8063
```

The browser pane throttles frames between tool calls; `memory.exports.qa_advance(secs)` steps the game and
draws, and `memory.exports.qa_last_box()` sets up a truck one box from full with the player at the dock.

## External resources

- **Vault:** `/home/yermom/git/bok-of-splorr/splorr` (read `Home.md` first for the standing rules, then
  `Tech/Odin wasm recipe.md`, `Tech/Release standard.md`, `Gotchas.md`). This game's note is
  `Games/Load the Truck.md`.

## Release and safety rules (from the vault's `Home.md`)

- Never `git push` or ship unless the user says so ("push" means `git push`; "ship" means itch.io).
- GitHub Pages: the repo is public (https://github.com/playdeezgames/load-the-truck) and Pages serves `main`
  `/docs` at https://playdeezgames.github.io/load-the-truck/ (since December 8, 2026). To update it, run
  `tools/pages.sh`, commit `docs/`, and push only when the user says push.
- itch.io: no page yet; first release booked for January 1, 2027 (Coxswain 74). `tools/ship.sh` (TARGET `thegrumpygamedev/load-the-truck:html`)
  and the `shippit.sh` wrapper push only with `--push`, only on the user's "ship", after `ship_today` in
  Coxswain. `ITCH_DESCRIPTION.md`, `assets/cover.png` and `devlog/20270101/` were
  approved by the user December 24, 2026.
