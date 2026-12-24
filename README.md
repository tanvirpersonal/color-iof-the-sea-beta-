# Color of the Sea

A relaxed pirate sailing adventure made with Godot 4 (4.2 or newer). Sail, explore, chart islands, spot sea life, and find treasure. No combat.

## Pirate Kingdom Builder
On a claimed wild island, open the Kingdom menu and choose a blueprint. Build Mode uses a high strategic island overview (no captain/player avatar), a visible 2m snap grid, green/red placement preview, 45° rotation, resource costs, and confirm/cancel controls. Drag to pan, pinch or mouse wheel to zoom, tap the ground to move the placement marker, **R** rotates, **Space/Enter** confirms, and **Esc/B** cancels. The build palette includes walls, gates, towers, coastal cannons, crew houses, the Captain's Keep, docks, and the shared vault.

## Cannon mode
At the wheel, press **P** (or **CANNON**) to take a gun on the side you are looking at. Drag to aim, **Space** or **FIRE** shoots, **O** (or **SIDE**) crosses to the other broadside. The ship still steers and sets sail while you man the gun. **P** (or **HELM**) returns to the wheel.

## How to run
1. On GitHub: Code > Download ZIP, then unzip.
2. Open Godot > Import > choose `project.godot`.
3. Press F5.

## Android
1. Install the **Godot Editor 4** app on the phone.
2. Download this repo as a ZIP and unzip it.
3. In Godot, tap **Import**, choose `project.godot`, then press play.

Touch controls: left joystick to walk or steer (up / down trims sails at the wheel), **USE**, **SAIL**, **ANCHOR** (switches to **LANTERN** ashore), **1ST** (Captain 1st-person view), **SPYGLASS**, **SWAP SHIP**, **MAP**, **SKY** (weather), **TIME**, **MENU**. Drag to look, pinch to zoom.

## Keyboard controls
| Key | Action |
|---|---|
| A / D, W / S at the wheel | Steer, raise / lower sails |
| WASD away from the wheel | Walk all ship decks & interiors (Main Deck, Forecastle, Quarterdeck, Poop Deck, Captain's Great Cabin, Lower Gun Deck, Cargo Hold) or islands (`Shift` to sprint ashore) |
| C | Toggle **Captain View (1st-Person)** — steer behind the wheel or walk through every deck & interior room (`Esc` releases cursor for menus) |
| E | Use station / interact (helm, sails, anchor, brass bell, cabin map table & chest) / haul salvage / go ashore |
| V / B | **Swap Ship Mode** menu (`V`) / instant live ship model swap (`B`) |
| Q | Raise / lower Brass Spyglass (charts distant islands & wildlife) |
| L | Toggle Captain's brass hand-lantern (auto-lights at dusk/night) |
| F | Lower / furl all sails |
| X | Drop / weigh anchor |
| M | Interactive Sea Chart (drag pan, wheel zoom, click to pin course, right-click to clear, `R` recenter) |
| J | Captain's Log (voyage stats, ancient relics, message-in-a-bottle stories) |
| T | Skip six hours |
| Esc | Pause Menu (Log, Chart, Save, Graphics, Audio & Music, New voyage) |
| Mouse drag / wheel | Look / zoom |
| 1 / 2 / 3 / 4 / 0 | Clear / rain / storm / fog / automatic weather |

## Graphics, Android optimization & audio settings
Menu (`Esc` / Android Back button) > **Graphics & Android Performance**:
- **5 Hardware-Matched Presets:** **Very Low** (2–4 GB budget phones, 480p 3D cap), **Low** (mid-range phones, 576p 3D cap), **Medium** (flagship phones & integrated GPUs, 720p 3D cap), **High**, and **Ultra** — automatically detected from the device's GPU & CPU cores on first launch.
- **Dynamic 3D Resolution Governor:** smoothly scales internal 3D resolution to hold smooth FPS while keeping 2D UI & text crisp at native screen resolution.
- **Frame Rate Limit:** **30 FPS (Battery Saver)**, **60 FPS**, or **Uncapped**, plus an on-screen **FPS & Draw Stats Overlay** (`F3` or 3-finger tap).
- **Audio & Music:** Mute, Master volume, and Sea Shanty volume. Stored separately in `user://graphics.cfg` so starting a new voyage keeps your preferences.

## Things to do
- **Captain View — 1st-Person (`C` or `1ST` touch button / Pause Menu):** step directly into the captain's eyes! Steer behind the carved oak helm wheel, press `E` to leave the wheel, and roam freely across every level of the 16th-Century Galleon: Main Weather Deck, Forecastle (with interactive brass ship's bell & capstan), Quarterdeck, Poop Deck, **Captain's Great Cabin** (auto-opening double doors, interactive Nautical Map Table & Captain's Treasure Chest), **Lower Gun Deck** (via the central companionway staircase, lined with broadside cannons and warmly lit lanterns), and the watertight **Cargo Hold** (via the hold ladder, stacked with oak rum barrels and cargo crates), plus 1st-person island exploration ashore.
- **Explore an endless sea:** discover tropical islands, treasure camps, overgrown ancient sea-temples, beached shipwrecks, and bobbing emerald-lit ghost ships.
- **Brass Spyglass (`Q`):** peer across the horizon to identify and chart uncharted islands, ghost ships, humpback whales, and dolphin pods from up to 1.5 km away.
- **Living ocean:** watch seagulls wheel overhead, dolphins leap along your bow wave, humpback whales breach with tall mist spouts, and bioluminescent manta rays glide through turquoise coastal shallows.
- **Drifting flotsam & message bottles:** sail beside floating crates and glowing message bottles to recover gold, salvage hull-repair timber, treasure maps, and sea-lore notes.
- **Interactive Sea Chart (`M`):** pan and zoom across your antique parchment chart and click anywhere to drop a crimson Waypoint Pin that guides your compass and minimap.
- **Go ashore:** drop anchor (`X`) near an island and press `E` to row ashore. Sprint (`Shift`), collect gleaming gold coins, climb to the fluttering crimson summit flag, and light your brass hand-lantern (`L`) after sunset.
- **Port Haven:** north-east of the start — guided by a red-and-white coastal lighthouse with a rotating golden beacon. Visit the Harbour Master to repair your hull, upgrade Sails/Hull/Rudder, buy ships (Brigantine, Sloop, Galleon), customize Sail & Hull Painter themes (Weathered Ivory, Crimson Corsair, Royal Admiral, Emerald Reef, Midnight Phantom), buy treasure charts, or take optional relaxed Harbour Voyages.
- **Storms & navigation:** compass shows red North, white wind pip, blue ocean current pip, and your gold star / crimson waypoint bearing. Keep sails at half or below during heavy storms to protect your hull.

Progress saves automatically to `user://save.json` (atomic temp-file write; backward compatible with older saves).

## Project layout
| Path | What it does |
|---|---|
| `main.tscn`, `scripts/main.gd` | Scene setup, sky, water uniforms, HUD/camera/wildlife/flotsam wiring, input |
| `scripts/ship.gd`, `ship_model.gd` | Sailing, wave floating, Blender pirate ship, ship themes, night lanterns, dropping anchor |
| `scripts/player.gd`, `camera_rig.gd` | Articulated 3D Pirate Captain with hand-lantern & sprint; follow camera, spyglass zoom & shake |
| `scripts/wildlife.gd`, `flotsam.gd` | Seagulls, bow-riding dolphins, breaching whales, reef mantas, drifting salvage & bottles |
| `scripts/islands.gd`, `island_kit.gd`, `explore.gd` | 4-biome sculpted tropical islands, direct Godot procedural coconut palms, branching canopy trees, hibiscus shrubs, grass tufts, mossy boulders, sea-stacks, Port Haven timber pier & landmarks |
| `scripts/adventure.gd`, `game.gd` | Spyglass discovery, waypoints, Port Haven harbour/painter/voyages, Captain's Log, save data |
| `scripts/pirate_map.gd`, `hud.gd`, `ui.gd`, `touch.gd`, `icons.gd` | Interactive parchment chart, nautical HUD, spyglass lens, mahogany-and-brass menus, touch UI |
| `scripts/weather.gd`, `waves.gd`, `nature.gd` | Dynamic weather, thunder, Gerstner waves, wind/current/day-night clock |
| `scripts/ambience.gd`, `ship_sounds.gd` | Looping sea shanty, gulls, ocean waves, synthesized bell, fanfare, whale song, footsteps |
| `shaders/` | Turquoise shallow water + shoreline surf, normal-mapped islands, sky/cirrus/shooting stars, sails, flags, wildlife, lighthouse beacon |
| `tools/` | Blender 5.3 generators (`make_ship.py`, `make_models.py`, `make_world_models.py`) and asset generator (`make_assets.py`) |

## Ships, Ship Swap Mode & upgrades
- **Swap Ship Mode (`V` menu, `B` instant swap, or Pause / Port Haven):** switch live on the water between the hero **16th-Century Pirate Galleon** (`models/pirate_ship_16c.glb`, with carved golden dragon figurehead, multi-tier walkable decks, auto-opening Captain's Great Cabin, blend-shape furling/gusting sails, waving flags, spinning capstan, twin bow anchors, and stern lantern sockets) and the **Classic Pirate Brigantine** (`models/pirate_ship.glb`). Free-Swap Fleet Mode also lets you switch between Brigantine, Sloop, and Galleon handling classes anywhere at sea.

| Ship | Price | Top speed | Hull |
|---|---|---|---|
| Brigantine | free | 24 | 100 |
| Sloop | 600 | 30 | 70 |
| Galleon | 1500 | 20 | 190 |

Sails, hull, and rudder can each be upgraded 3 times at Port Haven, and 5 visual Sail & Hull Painter themes can be unlocked and equipped anytime.

## Rebuilding 3D models
Rebuild the props and world models with Blender 5.x from the repo root:
```bash
blender -b --factory-startup --python-exit-code 1 -P tools/make_models.py
blender -b --factory-startup --python-exit-code 1 -P tools/make_world_models.py
```
