# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

NEH School: a first-person puzzle/investigation ARG game in **Godot 4.7** (GDScript), plus a companion Node/Electron **hub** (`hub/`) that serves a fake browser ("Cú Đêm"), fake websites and a phone-pairing channel. All docs, README and in-game text are in Vietnamese. Read [docs/SESSION_HANDOFF.md](docs/SESSION_HANDOFF.md) before continuing work; [README.md](README.md) has the controls and a file map.

Constraints from the handoff doc:
- Direction is **investigation only**: no ghosts, supernatural, gore or deaths (the horror direction was removed; history before commit `7bcef53`).
- The user is rewriting the story: do not invent new plot, chats or posts unless asked. `data/social_posts.json` and `data/soichi_posts.json` are intentionally empty.
- User prefers replies in Vietnamese, short, results stated directly. For UI changes, capture a screenshot and look at it before reporting done. Prefer CC0 external assets over synthesized audio (licenses tracked in [ASSETS.md](ASSETS.md)).

## Commands

```sh
godot --path .                      # run game (main scene: scenes/main_menu.tscn)
cd hub && npm ci && npm start       # hub: browser + web stack (npm run web = web only, port 5173)
tools/package_build.sh linux|windows  # release builds must go through this (see docs/EXPORT.md)
```

Tests are headless Godot scripts in `tools/validate_*.gd` (56 of them) plus Node tests in `hub/test/`. Run a single one by name:

```sh
godot --headless --path . --script tools/validate_hunter.gd
godot --headless --path . --fixed-fps 60 --script tools/validate_progression.gd   # some need --fixed-fps 60
godot --path . --script tools/validate_phone.gd --resolution 1600x900             # phone UI needs a display
node hub/test/webs.js ; node hub/test/game_link.js
```

`validate_runtime.gd` is known red (see handoff). Screenshots come from `tools/capture_*.gd` (need a display) and are written to `docs/*.png`.

## Architecture

- **Autoload** `GameShell` (`scripts/game_shell.gd`); chapter order lives in `scripts/game_progress.gd` (six chapters: prologue at home → Night 0 school → dream sequences → wake-up → Day 1 town → Night 1 hunt). Scenes in `scenes/`, scripts in `scripts/` (subfolders per area: `home/`, `town/`, `dream/`, `meadow/`, `chess/`, `caro/`, `city_backdrop/`).
- **School map is generated, not hand-edited.** Edit architecture in `tools/build_map.gd`, then run `tools/bake_night_navigation.gd` (and `bake_hunt_navigation.gd` for Night 1). `scenes/school.tscn` is the source; the playable `scenes/school_runtime.tscn` is an optimized build derived from it ([docs/PERFORMANCE.md](docs/PERFORMANCE.md)). Don't hand-edit the runtime scene.
- **Night 1 guard AI is two-tier:** `hunt_director.gd` (A: omniscient, only hints at areas) drives `guard_hunter.gd` (B: knows only what it sees/hears). The four-person team, jail and rescue logic is in `hunt_team.gd` / `teammate_bot.gd`.
- **Night 0** is a scripted chain across `school_progression.gd`, `restroom_scene.gd`, `guard_prologue.gd`, `school_escape.gd`, `tunnel_escape.gd`; evidence is defined in `data/evidence.json` and surfaced via `case_journal.gd` (J key).
- **Dream chapters** (`scripts/dream/`, `scripts/meadow/`) are puzzle sequences orchestrated by `dream_world.gd` (`STAGES`) and `land_fold.gd` (a box-world with gravity that rotates toward the nearest face). Their shaders are shared; changing the grass shader means updating both `land_fold.gd` and `dream_meadow.gd`.
- **Game ↔ hub link:** `scripts/arg_bridge.gd` finds the hub via `~/.config/neh-school/hub.json` and talks WebSocket `/game` (127.0.0.1, token required). Messages: game sends `state` / `install_gaaglu` / `store_reply` / `baboc_post` / `baboc_reply` / `baboc_friend` / `chat_in`; hub sends `door_bang`, `phone`, `phone_input`, `contact`, and `store_catalog` / `store_buy` / `store_checkout` / `store_equip` / `store_orders` for NEH School Store (`hub/web/store.js` ↔ `scripts/online/store_link.gd`; bought items arrive by an in-game courier, `store_delivery.gd`), and `baboc_posted` / `baboc_chat` / `baboc_friend_request` / `chat_load` / `chat_send` for Baboc (`hub/web/baboc.js`: a social site with friends, messages, minigames and reels whose pages talk live over WebSocket `/baboc`). Protocol details in [hub/README.md](hub/README.md). Fake sites and domains are in `hub/web/` (`sites.js` is Gaaglu search).
- Everything in-world (people, places, orgs, sites) is fictional ([docs/ARG_WORLD.md](docs/ARG_WORLD.md)); the fake registry portal must never store or log player input.
- Gotcha: if Electron fails with `reading 'whenReady'`, run `unset ELECTRON_RUN_AS_NODE`.
