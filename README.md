# 🐾 Xenocats: Emergency Frequency Bremen-4

**A 2D party-based roguelike JRPG featuring modular mecha-cat assembly (Front Mission), timed attack QTEs (Paper Mario), real-time bullet-hell dodging (Undertale), tiered mecha fusions, and narrative events (Dialogic 2).**

* **Engine:** Godot 4.7.2 (Stable)
* **Language:** GDScript (strict static typing via `typed_gdscript`)
* **Base Resolution:** `640 × 360` (Pixel-Perfect 16:9, `Nearest` texture filtering, 2D Pixel Snapping)
* **Architecture:** Data-Driven (`Resource` / `.tres`), see [ADR-001](docs/ADRs/ADR-001-Architecture-Design-Record.md) and [ADR-002](docs/ADRs/ADR-002-Progression-Fusions-and-Boss-Phases.md)

---

## 📖 Story & Setting

In orbit above the untamed planet **Xenos-Prime**, the heavy cargo transport `Bremen-04` explodes. Its wreckage rains down into a toxic industrial scrapyard sector.
The protagonist — **FELIX** (a lightweight service android cat who narrowly escaped a magnetic crusher) — awakens amid the ruins. The ship's systems are dead, but atop a cyclopean relay tower on the horizon, an emergency transmitter — **Bremen-4** — blinks into the smog.

To break the censorship barrier of the **Cyber-Trubadur** and broadcast a live rock signal into deep space, FELIX unites a gang of decommissioned robo-cats inspired by the *Town Musicians of Bremen* — **H.O.U.N.D.** (Drums), **M.U.L.E.** (Bass), and **C.O.C.K.** (Synth) — across a unified campaign culminating in a 4-phase final showdown and a 3-act rock-concert epilogue.

---

## ⚙️ Core Gameplay Mechanics

### 1. The Decommissioned Cat Squad (4vX Party Combat)
| Character | Base Chassis | Archetype | Combat Role & Signature Abilities |
| :--- | :--- | :--- | :--- |
| **FELIX** | Domestic Service Android | Agile Striker / Combo Leader | High initiative, laser claws (applies **Mark** to trigger ally combo damage), battery grenades, party speed overdrive. |
| **H.O.U.N.D.** | Security Patrol Droid | Bruiser / Armor Piercer | Sawblade jaws. Inflicts **Oil Leak (Bleed)** on enemy modules and delivers devastating armor-ignoring strikes. |
| **M.U.L.E.** | Heavy Cargo Loader | Tank / Shield Support | Caterpillar tracks and a bulldozer scoop shield. Provokes enemy attacks (**Taunt**) and deploys group overheat shields (**Shield**). |
| **C.O.C.K.** | Electronic Warfare Unit | Mage / Crowd Control / Healer | Parabolic ear antennas and a tail-mounted megaphone. Stuns enemies (**Stun**) with acoustic waves, cleanses debuffs, and repairs ally cores. |

### 2. Modular Mecha System (Front Mission 3-Part Model)
Each of the 4 cats (as well as **Elite** and **Boss** enemies) consists of **3 independent destructible parts**, each with its own HP pool, armor rating, weight/power budget, and attached skills:
* **Body (`Core`):** central reactor & power capacity. If its HP drops to `0`, the unit is knocked out (`KO`).
* **Arms (`Weapons`):** combat manipulators. At `HP == 0`, weapon skills are disabled and the cat falls back to a weak *Emergency Poke* (while bosses lose access to their heavy weapon attacks).
* **Legs (`Chassis`):** locomotion unit. At `HP == 0`, the unit's initiative drops by **70%**, and avatar movement speed inside the defensive Dodge Box is reduced by **40%**.

### 3. Hybrid Real-Time Turn-Based Combat
* **Offense (Paper Mario QTE):** executing an attack triggers a timing bar. Hitting the cyan sweet-spot grants a `×1.5` critical multiplier and bonus Harmony (`Sync Gauge`) charge.
* **Defense (Undertale Dodge Box):** during enemy turns, a real-time bullet-hell arena opens with telegraph markers and boss-specific multi-wave patterns. The defending cat's core avatar features **3 independent segmented `Area2D` colliders**:
  * **Top Segment** → projectile hits deal damage to `Arms`
  * **Center Segment** → projectile hits deal damage to `Body`
  * **Bottom Segment** → projectile hits deal damage to `Legs`

### 4. Visual Feedback, Shaders & VFX
* **Modular `Marker2D` Sockets:** `ArmsJoint` and `LegsJoint` coordinate points anchored directly onto the Body sprite, enabling dynamic alignment and modular visual swaps.
* **Custom 2D Shaders & Multi-Layer Parallax:** per-biome parallax horizons (`BiomeBackground`), additive glow emitters, hit-flash, pulsing target outlines, optional CRT post-processing, and 4th-wall frequency glitch shaders.
* **Combat Juice:** hitstop frames, directional recoil, screen shake, floating damage/heal numbers, and low-HP smoke/spark emitters.

### 5. Tiered Fusions ("Bremen Pyramid") & 4-Phase Final Boss
Successful QTE crits, Mark combos, and flawless dodges fill the **Harmony Bar (`Sync Gauge`)**, unlocking selectable multi-turn fusion tiers:
* **Tier 1 (`50%` Sync) — Robo-CatDog** (`FELIX + H.O.U.N.D.`): agile combo unit dealing Blue + Red affinity damage.
* **Tier 2 (`75%` Sync) — Robo-CatDogDonkey** (`+ M.U.L.E.`): heavy armored form (`+60%` armor) dealing Blue + Red + Yellow affinity damage.
* **Tier 3 (`100%` Sync) — Robo-Mega-Pyramid** (`Full Quartet`): full debuff immunity, all-4-color spectral damage, and ultimate AoE/single-target attacks.
* **Final Boss — Cyber-Trubadur (`boss_censor`):** 4 color-gated phases (`Blue → Red → Yellow → Purple`) requiring matching heroes/fusion tiers, emergency squad revival support, and a synchronized 4-beat **Ensemble Finisher QTE**, followed by the 3-act **Epilogue** (Robbers' Cabin, Polyphonic Victory Rock Concert & Rolling Credits, Post-Run Stats) and **New Game+** unlock.

### 6. Roguelike Map (StS DAG) & Vagabond Camp (Hub)
* **Prologue (7 floors, Blue Relay):** solo FELIX faces the **Sleeping Satellite (`boss_satellite`)** before Cyber-Trubadur ejects him to the scrapyard to meet H.O.U.N.D.
* **Campaign Sectors:**
  1. *Sector 1 — Scrapyard Mill (Yellow Biome, 15 floors)* — Boss: **Three-Headed Press (`boss_press`)** → rescues **M.U.L.E.**
  2. *Sector 2 — Outlaw Hub (Purple Biome, 15 floors)* — Boss: **Atamansha (`boss_atamansha`)** → rescues **C.O.C.K.**
  3. *Sector 3 — Bremen-4 Spire (Blue Biome, 7 floors)* — Final Boss: **Cyber-Trubadur (`boss_censor`)** → **Epilogue & NG+**.
* Node types: `COMBAT`, `ELITE`, `WORKSHOP (Garage)`, `EVENT (Dialogic 2 Transmission)`, `BOSS`.
* In the **Vagabond Camp (Hub)**, players spend `Titanium Scrap` on shuttle modules, `AI Cores` on cat neural perks, switch **Emergency Music Tapes** (`tape_hardbass`, `tape_blues`, `tape_synth`, `tape_bremen_triumph`), and toggle unlocked **New Game+** cycles.

---

## 🗂 Repository Structure

```text
res://
├── assets/               # Pixel-art sprites, portraits, shaders, audio tapes/sfx, fonts, photos & .ogv cutscenes
├── addons/dialogic/      # Dialogic 2 plugin (dev reference)
├── data/
│   ├── dialogues/        # Narrative event & boss timelines (.dtl)
│   └── resources/        # Data-Driven resources (.tres): parts/, skills/, enemies/, music_tapes/, tutorials/, ui/
├── docs/
│   ├── ADRs/             # ADR-001 & ADR-002 architectural records
│   ├── story/            # Synopsis and lore
│   └── tickets/          # Milestone task tracking
├── src/
│   ├── core/             # EventBus, SaveManager, AudioManager, SceneManager, BiomeBackground, ShaderLibrary
│   ├── models/           # Strictly-typed models & resources (PartData, CatMechInstance, EnemyInstance, StoryProgressionData...)
│   ├── combat/           # CombatArena, CombatFSM, QTEController, CombatFusionController, FinalBossController, DodgeArena
│   ├── map/              # Deterministic DAG generator (MapGenerator) and MapScene
│   ├── garage/           # Part repair and modular assembly screen (GarageScene)
│   ├── event/            # Narrative events powered by Dialogic 2 timelines + EventBus (EventScene)
│   ├── epilogue/         # 3-act Epilogue (Robbers' Cabin, Rock Concert, Post-Credits Victory Stats)
│   ├── ui/               # PauseMenu, SettingsPanel, TutorialOverlay, CrtOverlay, HarmonyVuMeter, SegmentedHpBar
│   └── hub/              # Vagabond Camp meta-progression screen (HubScene)
└── tools/
    ├── generate_assets.py    # Procedural pixel-art & WAV audio generator
    ├── export_resources.gd   # Exports catalog definitions to .tres files
    ├── build_ui_theme.gd     # Builds unified pixel UI theme (bremen_theme.tres)
    ├── web_shell.html        # Custom PWA + one-click fullscreen/landscape Web export shell
    └── verify_all_systems.gd # Automated headless test suite (res://tools/verify_scene.tscn)
```

---

## 🎮 Controls

* **Mouse / Touch:** select map nodes, skills, target specific enemy parts, interact with Garage/Hub menus, or use the on-screen touch D-Pad in `DodgeArena`.
* **Gamepad:** full navigation across Hub, Map (`D-Pad` / `LB` / `RB` / `Right Stick` / `Y`), Garage (`LB` / `RB`), Combat, QTE (`A`), Dodge Box (`Left Stick` / `D-Pad`), and Pause (`Start` / `Back`).
* **`Space` / `Enter` / `Z` (or `STRIKE!` button):** lock in timing on the attack QTE bar.
* **`WASD` / `Arrow Keys`:** move the 3-segmented cat core inside `DodgeArena` during enemy attacks.
* **`Esc` (or Joypad `Start`):** open the Pause Menu during battle, map, and garage.
* **`F11` (or Web Fullscreen button):** toggle fullscreen mode (with automatic landscape lock on supported mobile browsers).

---

## 🚀 Running & Testing

### Launch the Game
```powershell
& "E:\godot\Godot_v4.7.2-stable_win64.exe" --path "E:\xenocats\xenocats"
```

### Open in Godot 4.7.2 Editor
```powershell
& "E:\godot\Godot_v4.7.2-stable_win64.exe" -e --path "E:\xenocats\xenocats"
```

### Run Automated Verification Suite (Headless CI)
```powershell
& "E:\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "E:\xenocats\xenocats" "res://tools/verify_scene.tscn"
```

---

## 🛠️ CI/CD & GitHub Releases

The project includes an automated GitHub Actions CI/CD pipeline:

### 1. Continuous Integration (CI) — `.github/workflows/ci.yml`
* Triggered automatically on every `push` and `pull_request` targeting `main`.
* Caches the headless Godot 4.7.2 binary for fast execution.
* Imports assets and runs the automated test verification suite (`res://tools/verify_scene.tscn`).

### 2. Multi-Platform Build & Release — `.github/workflows/release.yml`
* **Automated Release via Git Tag:**
  ```bash
  git tag v1.0.0
  git push origin v1.0.0
  ```
* **Manual Trigger via GitHub Actions UI (`workflow_dispatch`):**
  Enables one-click release builds directly from the GitHub Actions tab with customizable tag name, draft, or pre-release flags.
* **Target Export Platforms:**
  * **Windows Desktop (`x86_64`):** `Xenocats-Windows-x86_64.zip` (standalone executable with embedded `.pck`)
  * **Linux (`x86_64`):** `Xenocats-Linux-x86_64.zip` (standalone executable with execute permissions)
  * **Web (`HTML5/Wasm + PWA`):** `Xenocats-Web.zip` + automatic deployment to **GitHub Pages** (requires GitHub Pages enabled in repo Settings with Source: *GitHub Actions*; on Free accounts, GitHub Pages requires a public repository)
* **Automated Release Notes:** GitHub automatically generates release changelogs from commits and pull requests.

