# Gugu Penguin: HomeOS Heist

<p align="center">
  <a href="README.md"><b>English</b></a> &nbsp;|&nbsp; <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="guide/ctrl_view.jpg" alt="Gugu Penguin: HomeOS Heist 3D Dollhouse Overview" width="760">
</p>

## Overview

**Gugu Penguin: HomeOS Heist** is a 3D turn-based stealth & puzzle adventure powered by **SWI-Prolog**, **PDDL STRIPS classical planning (Pyperplan)**, and **Three.js**.

The homeowner has just stepped out for **24 turns**. You play as **Gugu**, a tiny penguin-hoodie chibi sneaking out of her cozy cedar den beneath a sunlit Japanese tatami house to rescue her favorite midnight snacks before the **HomeOS** smart-home AI—coordinating an airborne **Kumo-Cam Drone** and a ground-patrolling **Maru-Bot Roomba**—stores the snacks or wears Gugu out.

### Key Highlights
- **Native SWI-Prolog + 3D Web UI**: SWI-Prolog runs both the full Prolog knowledge base and the embedded HTTP/JSON server (`gugu_web_ui.pl`)—zero Node.js or external backend required, with all Three.js & model assets bundled locally for 100% offline play.
- **Live Multi-Agent PDDL Planning**: Kumo-Cam and Maru-Bot share **1 joint STRIPS action per turn** computed live via Pyperplan, featuring precondition validation, dynamic replanning, phase evolution, and unsolvable-plan fallback.
- **Victory**: Deliver both the **Dried Fish Pack (180g, Kitchen)** and **Crispy Potato Chips (80g, Study)** to the Den before the homeowner returns.
- **Smart Hub Shutdown**: Use a **Switch Hook** in the Hallway to permanently stop both robots, open unjammed gates, and release stored snacks. The homeowner countdown keeps running.
- **Realistic Gram Weight & Tactical Stealth**: Carrying over `150g` (such as the `180g` Dried Fish Pack) blocks climbing high shelves and squeezing through the metal HVAC duct, forcing a tense ground-floor escape using gadgets and probabilistic celadon-teacup stealth (`Hide`).
- **Kingdom Rush–Style Comic Cutscenes & Cartoon SFX**: Auto-playing 2×2 hand-drawn opening comic strip, illustrated Victory/Defeat ending cards, procedural Web Audio cartoon SFX (with mute toggle), plus a five-page visual guide with gadget instructions (`?`) and an automatic `/intro.mp4` video slot.

---

## Directory Structure

```text
game/
├── gugu_penguin.pl          # Core SWI-Prolog world KB, rules, inventory, crafting, PDDL orchestrator & CLI UI
├── gugu_web_ui.pl           # Native SWI-Prolog HTTP server, REST JSON API & full-screen 3D HUD frontend
├── diorama_3d.js            # Three.js Japanese sunlit dollhouse renderer, FBX loader, animations & camera controller
├── adversary_domain.pddl    # Pure STRIPS PDDL domain (9 cooperative actions for Drone & Roomba)
├── adversary_problem.pddl   # Default initial PDDL problem definition
├── gugu.fbx                 # Compressed 3D protagonist model (4.33 MB, 1K embedded textures)
├── three.min.js             # Local offline Three.js r128 library
├── FBXLoader.js             # Three.js FBX model loader
├── GLTFLoader.js            # Three.js GLTF/GLB optional loader
├── fflate.min.js            # Binary decompression dependency for FBXLoader
├── guide/                   # 13 real-engine 16:9 visual screenshots for the visual guide
│   ├── snack_fish.jpg       # Slide 01: Dried Fish Pack (180g)
│   ├── snack_chips.jpg      # Slide 01: Crispy Potato Chips (80g)
│   ├── hub_step1_parts.jpg  # Slide 02: Collect Paperclip & Rubber Band
│   ├── hub_step2_craft.jpg  # Slide 02: Craft Switch Hook
│   ├── hub_step3_trip.jpg   # Slide 02: Trip Hallway Smart Hub Offline
│   ├── bot_drone.jpg        # Slide 03: Kumo-Cam Drone
│   ├── bot_roomba.jpg       # Slide 03: Maru-Bot Roomba
│   └── ctrl_*.jpg           # Slide 04: Dedicated visual cards for WASD, Q/E, F/Tab, B, H/R, V/?
├── story/                   # 6 hand-drawn Kingdom Rush–style comic & ending illustrations
│   ├── intro_1.jpg..4.jpg   # Opening 2x2 progressive storybook comic panels
│   ├── end_victory.jpg      # Victory ending comic card
│   └── end_defeat.jpg       # Defeat ending comic card
├── transcript.txt           # Recorded SWI-Prolog CLI winning playthrough transcript
├── .gitignore               # Ignores runtime-generated *.soln and *_live.pddl artifacts
├── README.md                # Project documentation (English)
└── README.zh-CN.md          # Project documentation (Simplified Chinese)
```

---

## Environment Setup

### Prerequisites
1. **SWI-Prolog** (v9.0+ recommended; tested on SWI-Prolog `11.0.1`)
   - Download from [swi-prolog.org](https://www.swi-prolog.org/Download.html) (Windows / macOS / Linux).
   - Verify installation:
     ```bash
     swipl --version
     ```
2. **Python 3.8+** and **Pyperplan** (STRIPS PDDL planner)
   - Install Pyperplan via `pip`:
     ```bash
     pip install pyperplan
     ```
   - Verify installation:
     ```bash
     pyperplan --help
     ```
   - *Cross-platform auto-detection*: `gugu_penguin.pl` resolves all file paths relative to itself via `prolog_load_context(directory, Dir)` and automatically locates `pyperplan`, `pyperplan.exe`, `python3 -m pyperplan`, or `python -m pyperplan`. If Pyperplan is unavailable, HomeOS gracefully falls back to a local heuristic patrol mode.

---

## How to Run

On Windows, run `start_game.bat` to open SWI-Prolog and launch the 3D game. Run the following command from the project directory to start manually.

```bash
swipl -s gugu_penguin.pl
```

Enter the following at the SWI-Prolog prompt.

```prolog
?- start.
```

The browser and SWI-Prolog control the same game. If the browser does not open automatically, open the address printed by SWI-Prolog. Enter `start.` again to restart the same game. Enter `halt.` to exit.

Common Prolog commands include `n.`, `s.`, `e.`, `w.`, `up.`, `down.`, `take(Item).`, `drop(Item).`, `deliver.`, `craft(Gadget).`, `use(Gadget).`, `hide.`, `rest.`, `inv.`, `look.`, and `help.`. Use `debug_on.` to see the HomeOS planning details each turn.

### Follow the Render game from a terminal

Open the Render game at https://penguinfight.onrender.com/ and run the following command in PowerShell from the project folder. This mode uses Python 3.

```powershell
.\start_game.bat render
```

The terminal displays changes to the shared online game. Press Ctrl+C to leave watch mode and enter commands such as `look.` or `up.`. Enter `watch.` to resume watching, or `quit.` to exit. Refresh the Render tab after sending a terminal action to see the updated state there. Everyone using the same Render game shares its progress.


### Run the Web server on a specific port

Use `start_web(8088).` at the SWI-Prolog prompt to select a port manually. Use `stop_web.` to stop the server.

```bash
swipl -q -s gugu_penguin.pl -g "start_web(8080), thread_get_message(_)."
```

> To add an opening video, place an `intro.mp4` file in the project directory.

---

## Gameplay & Mechanics

### 3-Layer House Topology (9 Zones)
| Layer | Rooms | Key Features |
| :--- | :--- | :--- |
| **High** | `study_shelf`, `sofa_top`, `counter_top` | Safe from Maru-Bot; requires carry weight `≤ 150g` to climb up; `rest` recovers `+3` Stamina. |
| **Floor** | `study_floor`, `living_floor`, `kitchen_floor`, `hallway`, `tatami_floor` | Connected via Smart Gates **G1** (`living ↔ tatami`, starts open) & **G2** (`living ↔ kitchen`, starts closed), plus a player-only **Metal HVAC Duct** (`tatami ↔ kitchen`, `≤ 150g`). `rest` recovers `+2` Stamina. |
| **Nest** | `gugu_den` | Safe home base beneath Tatami Floor; deliver snacks here (`+3` Stamina on entry, `+6` on `rest`). |

### Realistic Weight System & Crafting Recipes
- **Max Carry Limit**: `300g` &nbsp;|&nbsp; **Climb & Metal Duct Limit**: `150g` (marked at `50%` on the Carry bar).
- **Heavy Movement Penalty**: Carrying `> 150g` costs `2` Stamina per step and lowers `Hide` stealth odds (`P = clamp(0.88 - 0.002 × Weight - 0.003 × Alert, 0.25, 0.90)`).
- **Conservation of Mass**: Every crafted gadget weighs the exact sum of its materials and costs `0` AI turns (`-1` Stamina). After successful use, its materials return to their original pickup locations.

| Item / Gadget | Weight | Category | Location / Recipe & Effect |
| :--- | :---: | :---: | :--- |
| **Dried Fish Pack** (`dried_fish`) | `180g` | Supply | Kitchen Floor — exceeds `150g` climb/duct limit. |
| **Crispy Potato Chips** (`potato_chips`) | `80g` | Supply | Study Floor — munching a chip on pickup restores `+3` net Stamina. |
| **Bent Paperclip** (`paperclip`) | `10g` | Material | Tatami Floor |
| **Soft Cotton Tuft** (`cotton_tuft`) | `10g` | Material | Sofa Top |
| **Elastic Rubber Band** (`rubber_band`) | `5g` | Material | Hallway |
| **Shiny Foil Wrapper** (`foil_scrap`) | `5g` | Material | Kitchen Counter |
| **Flash Decoy Marble** (`flash_decoy`) | `10g` | Gadget | `foil_scrap + rubber_band` — blinds Kumo-Cam for 2 turns and resets Alert to 0. |
| **Breaker Switch Hook** (`switch_hook`) | `15g` | Gadget | `paperclip + rubber_band` — trips **Hallway Smart Hub** offline, or manually toggles an adjacent unjammed gate. |
| **Wheel & Gate Jammer** (`wheel_jammer`) | `20g` | Gadget | `cotton_tuft + paperclip` — stuns nearby Maru-Bot for 2 turns, or permanently wedges a smart gate in its current position. |

### Controls (Web UI)
- **Keyboard** executes immediately; **Mouse** uses a **1-click preview, 2-click confirm** safety guard to prevent misclicks.
- `W A S D`: Move North / West / South / East &nbsp;|&nbsp; `Q / E`: Climb Up / Descend
- `F`: Take selected item or Deliver snacks in Den &nbsp;|&nbsp; `Tab`: Cycle multiple items in the same room
- `B`: Open Pouch & Quick Craft drawer &nbsp;|&nbsp; `H`: Celadon Teacup Stealth Hide &nbsp;|&nbsp; `R` / `Space`: Rest
- `V`: Toggle Camera View (Room Follow ↔ Full-House Overview) &nbsp;|&nbsp; `?`: Reopen the visual guide

---

## AI Planning Architecture (Prolog × PDDL STRIPS)

HomeOS uses a [STRIPS planning domain](adversary_domain.pddl). At the start, Pyperplan plans a Drone survey. Kumo-Cam can fly and scan its destination in the same turn. It reports visible Gugu or eligible snacks based on what it finds there. The planner receives those reports rather than actual hidden locations.

Once a target is reported, Maru-Bot acts next and alternates with Kumo-Cam. It prioritizes Gugu's last reported position, then the closest reachable reported snack. On its turn, Kumo-Cam clears a blocked route for Maru-Bot or checks Gugu's last reported location. Either robot can invalidate a stale report by checking that room. With no valid reports, Maru-Bot waits while Kumo-Cam searches.

Alert starts at 0. The first Drone sighting adds 10 Alert and later sightings add 15. Every sighting costs 4 Stamina. A new collision costs 4 Stamina unless Gugu took robot damage in the previous two turns. A successful Hide prevents detection. When Pyperplan is unavailable or has no solution, HomeOS uses local routes and can coordinate opening an unjammed gate.

Maru-Bot stores collected snacks. Any successful use of a crafted gadget releases all stored snacks in Maru-Bot's room. They cannot be vacuumed again for the next five player turns and must be rediscovered by Kumo-Cam after protection. The game ends if Gugu runs out of Stamina or time, or if a stored snack has no remaining means of recovery.

Click **HomeOS PDDL Planner Live Inspector** at the bottom of the Web UI (collapsed by default) to inspect the live phase, goal, validation trace, and remaining PDDL action queue in real time.

---

## Credits & Asset References

- **3D Protagonist Model (`gugu.fbx`)**: Chibi penguin-hoodie character model ("咕咕嘎嘎") sourced from **Aigei.com (爱给网)** — https://www.aigei.com/. Embedded textures were downscaled from `4096×4096` to `1024×1024` (reducing size from 28.47 MB to 4.33 MB) for smooth offline browser loading.
- **Three.js & Loaders (`three.min.js`, `FBXLoader.js`, `GLTFLoader.js`)**: Three.js 3D WebGL library (MIT License) — https://threejs.org/.
- **fflate (`fflate.min.js`)**: Fast JavaScript compression/decompression library used by `FBXLoader` (MIT License) — https://github.com/101arrowz/fflate.
- **Pyperplan**: Lightweight STRIPS PDDL planner (GPL-3.0 License) — Alkhazraji et al. (2020), *Pyperplan*, https://github.com/aibasel/pyperplan.
- **SWI-Prolog**: Logic programming runtime & built-in HTTP server libraries (BSD-2-Clause License) — https://www.swi-prolog.org/.
- **Visual Guide & Story Illustrations (`guide/*.jpg`, `story/*.jpg`)**: `guide/*.jpg` thumbnails were captured directly from the live Three.js diorama; `story/*.jpg` comic cutscenes and ending illustrations were custom-created for this project in a hand-inked storybook style referencing the Gugu character sheet.
