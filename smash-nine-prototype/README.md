# Smash Nine Realms Prototype

Godot 4.7 prototype of Smash Nine Realms: a 2D platform-brawler battle royale where
eight fighters start in the corner realms, the outer realms collapse in two waves,
and the last one standing in the heart of Yggdrasil wins.

Design decisions and their reasons: `../design/DECISIONS.md`. Milestones: `../design/ROADMAP.md`.

## Controls

| Key | Action |
|---|---|
| A / D | move |
| W / Up | aim up |
| Space | jump or air jump |
| S, S | drop through a thin platform |
| Shift | hold to guard, press just before a hit to parry |
| J | basic attack (direction keys change it) |
| K / L / U | skills (U for fighters with a third skill) |
| I | ultimate (30 s cooldown) |
| Q | use the portal you are standing on |
| 1 / 2 / 3 | pick a soul card when offered |
| H | spawn/remove a training dummy |
| F3 | debug panel |
| F4 | live bot panel (the start preference is also in Options) |
| T | game speed 100 / 90 / 80 / 70 % (start screen or during a match; kept for the next start) |
| R | rematch with the same fighter and body (human results); reload title after watching bots |

Start screen: 1–5 picks Frey, Yuki, Luna, Nova or Rio; V switches the body (male/female) for Nova and Rio; B watches a bots-only match; F2 switches realms, effects and UI between the original art (default) and the plain procedural look.

Title menu: Play, Watch bots, Options and Controls. Use arrows / W-S and Enter / J,
or hover and click with the mouse. Escape returns to the title from a menu.
Character select shows portraits, main art and a short skill guide. Click a portrait
to preview it; Enter / J on a portrait or the Start match button starts the selected
fighter. Random chooses a preview, V changes the body, and 1–5 still starts at once
from title or character select. Tab also moves between buttons.

Options cycles speed through 100/90/80/70%, art style, 4/6/8 fighters (default 8),
and the bot panel at match start. Choices survive rematches and menu returns in the
current session; speed also keeps its existing saved preference. T works in menus,
matches and results; F2 switches art before a match and returns to the current menu.
Language: English or 한국어 (Options → Language; kept for the next start). The UI font is Noto Sans KR (assets/fonts/, SIL OFL 1.1), so Korean also shows in the web build.

Results show the winner, standings and three awards. Rematch replays the current
mode, fighter and body; Character select and Title return to those screens. For
legacy restart compatibility, the R shortcut after **watching bots** reloads the
clean title; use the Rematch button (mouse or Enter / J) to replay watch mode directly.
The Cards column shows the count and names; hover it to see any names shortened to fit.

## Match rules (M1)

- 8 fighters (you + 7 bots), two per corner realm. HP 0 is permanent elimination.
- Ring-out (falling or flying past the side lines) costs 20/25/30/40 HP by phase, then you respawn in the same realm with 1 s protection.
- 2:00 corner realms warn, 2:30 they collapse. 3:30 the center opens and the edge realms warn, 4:00 they collapse. Anyone caught loses 30 HP and is thrown to a safe realm.
- 6:00 sudden death: the safe band in the center shrinks. 7:00 the survivor with the most HP wins.
- Collapse and sudden death never take out the last fighter: if everyone left would fall, the healthiest keeps 1 HP. A same-frame double KO in combat is a draw.
- Souls come from damage, knock-outs and monsters. At 25/50/75 souls you pick one of three cards (5 s, then auto-pick); each pick also grows your character's base stats.
- Early phases forgive more: out-of-combat HP recovery until the edge realms fall, and bots mostly farm until provoked.
- Realm hazards: Niflheim floors are icy (you slide, knockback carries further); Muspelheim vents glow, then fire pillars launch anyone on them; Jotunheim rumbles, then a quake stuns everyone on the ground (jump to avoid it); Midgard bushes hide you (bots only notice you up close; attacking reveals you); Asgard light columns stun; Vanaheim vines grow a temporary bridge.
- Soul crystals: one floats in every playable realm. Three hits break it for 10 souls; it grows back after 25 s.

## Project layout

- `scripts/Main.gd` — match scene root (start screen, spawning, camera, input, wiring)
- `scripts/match/` — `MatchDirector` (rules and timeline), `SoulGrowth` + `SoulCards`
- `scripts/realms/` — `RealmCatalog` (realm data), `RealmLayout` (geometry), `RealmWorld` (scene nodes)
- `scripts/ui/MatchHud.gd` — HUD, card panel, start and result screens
- `scripts/ui/FrontendMenu.gd` — title, character select, options, controls and results presentation
- `scripts/EnemyAI.gd` — bots; `scripts/RealmMonster*.gd` — neutral monsters
- `characters/` — `common/PlayerBase.gd` and one folder per fighter (see `characters/README.md`)
- `tests/` — headless tests, bot soak, screenshot capture, `run_all.ps1`

## Tests

From this folder (Godot path in `../AGENTS.md`):

- Everything: `powershell -ExecutionPolicy Bypass -File tests/run_all.ps1 [-SoakRuns 3]`
- Bot soak with telemetry: `<godot> --headless --path . --fixed-fps 60 -s tests/soak_match.gd -- --seed=7 --players=8`
- Screenshots (windowed): `<godot> --path . -s tests/capture_screens.gd -- --out=../reports/screens`

Credits: `assets/THIRD_PARTY_ASSETS.md` (all art is original; the third-party prototype sprites were removed 2026-10-07).

## Web build

- Build and zip: `powershell -ExecutionPolicy Bypass -File tools/build_web.ps1` (from the repo root) → `build/web/` and `build/SmashNine-web.zip` (~14 MB, ready for an itch.io HTML5 upload or any static host). Files over 5 MiB (the engine wasm) are split into `.partN` files and joined in the browser by `tools/web_part_loader.js`, because some hosts reject big single files (`-PartMB 0` keeps them whole).
- Codex deploys to its Sites hosting: `design/tasks/CODEX-DEPLOY-01.prompt.md`, records in `reports/codex-deploy/` and `.openai/hosting.json`.
- Local check: `node tools/serve_web.js build/web 8060`, then open http://localhost:8060.
- Publish to GitHub Pages: `powershell -ExecutionPolicy Bypass -File tools/deploy_pages.ps1` (builds, then replaces the one-commit `gh-pages` branch). Site: https://gravitt.github.io/SmashNine/
- Uses the Compatibility renderer and a no-threads web template, so it needs no special server headers. Requires the Godot 4.7.stable web export templates in `%APPDATA%\Godot\export_templates\4.7.stable`.
