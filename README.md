# Cinder Vigil

<p align="center">
  <img src="docs/screenshots/01-title-screen.jpg" alt="Cinder Vigil — Title Screen by HanamiInteractive" width="100%" />
</p>

<p align="center">
  <strong>A European Dark-Gothic 2.5D Action Roguelite / Survivors experience built natively for Roblox (Luau / Rojo) by <em>HanamiInteractive</em>.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Engine-Roblox%20Studio-00A2FF?style=flat-square" alt="Roblox Studio" />
  <img src="https://img.shields.io/badge/Language-Luau%20(--!strict)-1C64F2?style=flat-square" alt="Luau Strict" />
  <img src="https://img.shields.io/badge/Scripts-94%20Modules-D93848?style=flat-square" alt="94 Modules" />
  <img src="https://img.shields.io/badge/Performance-60%20FPS%20BulkMoveTo-4CC9B0?style=flat-square" alt="60 FPS" />
  <img src="https://img.shields.io/badge/Localization-EN%20%2F%20RU-E5C07B?style=flat-square" alt="EN / RU" />
</p>

---

## Overview

**Cinder Vigil** blends Bloodborne / Dark Souls nocturnal gothic atmosphere with fast-paced horde-survival combat and deep buildcrafting. Set in the moonlit march of **Charnelwake**, players take up arms as one of **10 Wardens of the Vigil** across **4 sprawling handcrafted districts**, kindling watchfire beacons, forging **8-School Synergies** and **Weapon Ascensions**, and confronting **20 unique Level-Milestone Bosses** beneath a dynamically shifting **Blood Moon**.

The game runs on a custom **Hybrid 2.5D PBR + Micro-ASCII Workspace Renderer** locked to **60 FPS** via spatial-hash prop culling, pooled 3D actors, and `workspace:BulkMoveTo`.

---

## Screenshots

### Moonlit Gothic World & Animated Cascades
> Solid 3D PBR Watchhouse with warm mullioned lancet windows, sculpted conifers, multi-layer animated ASCII waterfalls, reactive tall grass, and a clean tactical minimap.

<p align="center">
  <img src="docs/screenshots/02-cursed-thicket-gameplay.jpg" alt="Cursed Thicket live 2.5D gameplay with Watchhouse and Moon Pool Waterfall" width="100%" />
</p>

### Blood Moon Shift & Monumental 3D Bosses
> Boss Phase II (`≤ 50% HP`), Milestone Wardens, and Cursed Altar pacts trigger a smooth atmospheric shift into a **Blood Moon** — tinting moonlight, volumetric god rays, water reflections, rising embers, and a pulsing crimson edge vignette while towering multi-part 3D Bosses storm the crossing.

<p align="center">
  <img src="docs/screenshots/03-blood-moon-3d-bosses.jpg" alt="Blood Moon Shift with towering sculpted 3D Briar Ravager and Winged Eclipse Overlord" width="100%" />
</p>

### Soulsborne Cinematic Triumph & Defeat Banners
> Full-width letterbox banners (`WARDEN FELLED`, `THE BLOOD MOON RISES`, `THE VIGIL FALLS`) paired with weathered parchment **District Lore Loading Cards** on entering each district.

<p align="center">
  <img src="docs/screenshots/04-warden-felled-banner.jpg" alt="Soulsborne Warden Felled gilded triumph banner over Reedwater stone bridge" width="100%" />
</p>

### Graphic Cartographic River Atlas (`[G]`)
> Interactive gothic map featuring continuous layered waterways & cobblestone roads, compass rose, non-overlapping landmark callouts with leader lines, live player-to-target routing, and Station fast travel.

<p align="center">
  <img src="docs/screenshots/05-river-atlas.jpg" alt="Graphic Cartographic River Atlas with fast travel and landmark callouts" width="100%" />
</p>

### 8-School Build Synergies & Gothic Level-Up Cards
> Draft weapons, relics, and Ascensions across 8 resonant schools (**Blood, Ash, Frost, Storm, Dusk, Doom, Crypt, Iron**) with reroll, skip, and banish economy.

<p align="center">
  <img src="docs/screenshots/06-levelup-synergies.jpg" alt="Gothic Level-Up card draft with 8-School Synergy tracker" width="100%" />
</p>

---

## Key Features

### Combat, Buildcrafting & Bosses
- **10 Playable Wardens** — Each hero has bespoke sculpted 3D PBR class weaponry (`HeroModel3D`), tailored base stats, active **Dash (`Shift`)** & **3-Hit LMB Combo Slash** cooldowns, and distinct starting arsenals:
  - *Cassian* (Saw-Cleaver / Cinder Whip), *Celeste* (Astrolabe Staff), *Aurelia* (Sun-Reliquary Crozier), *Corvin* (Twin Stilettos), *Veyla* (Glacial Halberd), *Mordecai* (Caged Thurible), *Brand* (4-Flanged Mace & Kite Shield), *Soren* (Brazier-Flail), *Lord Dracul* (Bat-Wing Greatsaber), and *Eclipse Seraph* (Storm Scepter & Feather-Blade Wings).
- **8 Schools, Weapon Ascensions & Vows** — Data-driven combat event bus (`CombatEventBus`) powering status effects (`Bleed`, `Burn`, `Chill`, `Freeze`, `Shock`, `Doom`, `Plague`), relic synergies, and Weapon Fusions.
- **20 Unique Level-Milestone Bosses + 4 District Lords** — Distinct named bosses spawn automatically at **Levels 10, 25, 35, 40, and 50** (plus scaling Apex Echoes every +15 levels in Endless Mode), rendered as articulated towering 3D PBR sculptures (`BossModels3D`) across 4 distinct boss archetypes (`Briar Warden`, `Archivist Inquisitor`, `Ossuary Sovereign`, `Eclipse Overlord`).
- **World Points of Interest** — Hold-to-kindle Watchfire Beacons, Wandering Merchant caravans, Cursed Altars with high-risk Blood Contracts, and the Watchhouse Bell Warden encounter.

### Atmosphere, Environments & Graphics
- **4 Handcrafted Gothic Districts** (expanded bounds, unique 3D prop sets, custom Atlas floor plans):
  1. `[01] Cursed Thicket` (`580×580`) — Reedwater River, 5 elevated 3D Gothic bridges (`BridgeRegistry`), Moon Pool & Dam waterfalls, Watchhouse Plaza, and 4 outer districts.
  2. `[02] Forgotten Scriptorium` (`700×340`) — Vaulted marble colonnades, crimson nave carpet, suspended brass chandeliers, stained-glass lancets, and mahogany bookcases.
  3. `[03] Ossuary Catacombs` (`550×550`) — Bone-vault alcoves, glowing cyan ley-lines, limestone sarcophagi, subterranean aqueduct waterfalls, and crimson purge hazards.
  4. `[04] Chapel of Ash` (`570×570`) — Shattered obsidian cathedral arches, mourning angel monoliths, molten lava fissures, charred pews, and the Blood-Moon Sanctuary.
- **Dynamic Blood Moon Shift (`AtmosphereController`)** — Smooth runtime transitions across `Lighting`, `Atmosphere`, `ColorCorrectionEffect`, `BloomEffect`, volumetric moonbeams (God Rays), water reflections, river mist, and ember emitters, with live **`Low / Medium / High`** quality switching.
- **Reliable Bridge Physics & Smart Mob Steering** — `BridgeRegistry` + `TerrainCollision` enforce `Bridge Override > Water Block`, rail-sliding Dash safety, unstuck guards, and bridge-waypoint steering for 100+ ground mobs (`EnemySteering`).

### Progression, Cosmetics & Presentation
- **30 Multi-Tier Cosmetic Skins (`SkinRegistry`, `HeroVisualController`, `SkinWardrobeUI`)** — 5 rarity tiers (`Common` → `Ascended`) with structural headgear/cloak/back-accessory swaps, custom Dash VFX trails, weapon VFX tints, idle auras, and an interactive **Live Preview Wardrobe** (`Walk / Dash / Strike`).
- **Reliquary System & Urn Ash Loop (`ReliquaryService`, `ReliquarySpinnerUI`, `UrnProgressService`)** — Server-authoritative 3-phase ritual spinner, `×5` interactive seal reveal, pity counter, relic dust crafting, `PolicyService` compliance, and free **Urn Ash** keys earned directly through gameplay & Daily Watch Trials.
- **Bilingual `EN / RU` UI & HanamiInteractive Title Screen** — Live `ViewportFrame` 3D intro with silver weapons plunging into moonlit rippling water (`TitleScreenUI`), full desktop + mobile touch controls, and responsive `UIScale` layout.

---

## Architecture

The codebase consists of **94 strict Luau modules (`--!strict`, `--!optimize 2`)** organized cleanly for [Rojo](https://rojo.space/):

```text
cinder-vigil/
├── default.project.json                  # Rojo project mapping
├── docs/
│   └── screenshots/                      # Curated in-game showcase captures
└── src/
    ├── ReplicatedStorage/
    │   ├── MicroAscii/                   # Low-level EditableImage / BitmapFont micro-ASCII renderer
    │   └── Shared/
    │       ├── GameConfig.luau           # 10 Heroes, 4 Districts, 20 Milestone Bosses, VigilWorld geometry
    │       ├── WeaponConfig.luau         # Weapons, passives & Ascension tables
    │       ├── BiomePalettes.luau        # District color & lighting palettes
    │       ├── IconRegistry.luau         # Centralized custom icon asset registry
    │       ├── Combat/                   # SpatialGrid, DamageResolver, StatusEffectManager, 8 School Behaviors
    │       ├── Config/                   # AtmospherePalettes, SkinRegistry, ReliquaryConfig, VowRegistry, LocaleRegistry
    │       └── Systems/                  # BridgeRegistry, TerrainCollision, EnemySteering, WorldPOIDirector, LootTableDirector
    ├── ServerScriptService/
    │   ├── GameServer.server.luau        # Remote router, rate limiter & player lifecycle
    │   ├── SimulationEngine.luau         # Authoritative 20Hz simulation, SpatialGrid combat & boss director
    │   ├── DataManager.luau              # DataStore profiles, meta-upgrades & equipped skins
    │   ├── ReliquaryService.luau         # Server-authoritative gacha, pity & duplicate dust conversion
    │   ├── UrnProgressService.luau       # Free Urn Ash key charge & Daily Watch Trials
    │   └── PolicyManager.luau            # Roblox PolicyService & Monetization/Receipt handling
    └── StarterPlayer/StarterPlayerScripts/
        ├── ClientMain.client.luau        # Client bootstrap, input prediction & Remote event wiring
        ├── AsciiWorldRenderer.luau       # Master 2.5D actor sync, camera tracking & VFX dispatch
        ├── HudController.luau            # Combat HUD, Vigil Hall lobby, Graphic Atlas [G] & Minimap
        ├── Client/Systems/               # AtmosphereController, EnvironmentProps, HeroVisualController, WaterfallSystem
        ├── Render/                       # RenderEngine, TerrainGenerator, HeroModel3D, BossModels3D, GothicProps3D, StageLandmarks3D, POILandmarks3D, Pickups3D, VFXController
        └── UI/                           # TitleScreenUI, DistrictLoreCardUI, BossAndDefeatBannerUI, LevelUpCardUI, SkinWardrobeUI, ReliquarySpinnerUI, WorldPOIModalsUI
```

---

## Building with Rojo

1. Install [Rojo](https://rojo.space/docs/installation/) (`7.x+`).
2. Build a `.rbxl` place file or live-sync into Roblox Studio:
   ```bash
   rojo build default.project.json -o cinder-vigil.rbxl
   # or live sync with the Rojo Studio plugin:
   rojo serve default.project.json
   ```
3. Ensure `ReplicatedStorage.Remotes` contains `GameEvent` (`RemoteEvent`), `StateSync` (`RemoteEvent`), and `PlayerInput` (`UnreliableRemoteEvent`) — declared automatically in `default.project.json`.

---

## Credits

Developed by **HanamiInteractive** (`© 2026 HanamiInteractive. All Rights Reserved.`).
