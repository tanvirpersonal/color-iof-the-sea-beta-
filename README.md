# Color of the Sea

A relaxed pirate sailing adventure made with Godot 4 (4.2 or newer). Sail, explore, find treasure. No combat.

## How to run
1. On GitHub: Code > Download ZIP, then unzip.
2. Open Godot > Import > choose `project.godot`.
3. Press F5.

## Android
1. Install the **Godot Editor 4** app on the phone.
2. Download this repo as a ZIP and unzip it.
3. In Godot, tap **Import**, choose `project.godot`, then press play.

Touch controls: left joystick to walk or steer (up / down moves the sails at the wheel), **USE**, **SAIL**, **ANCHOR**, **MAP**, **SKY** (weather), **MENU**. Drag to look, pinch to zoom.

## Keyboard controls
| Key | Action |
|---|---|
| A / D, W / S at the wheel | Steer, raise / lower sails |
| WASD away from the wheel | Walk |
| E | Use what is in front of you |
| F | Lower / furl all sails |
| X | Drop / raise anchor |
| M | Sea chart |
| Esc | Menu (save, new voyage) |
| Mouse drag / wheel | Look / zoom |
| 1 / 2 / 3 / 4 / 0 | Clear / rain / storm / fog / automatic weather |

## Graphics presets
Menu (Esc) > Graphics. Low, Medium (phone default), High (computer default) and Ultra change water detail, anti-aliasing, render scale, shadows and the amount of rain and spray. Kept in `user://graphics.cfg`.

## Things to do
- **Explore:** find islands, treasure chests, ruins, shipwrecks and drifting ghost ships.
- **Go ashore:** anchor (X) near an island, walk to the gangway on the right side and press E.
- **Walk the island:** collect gold coins and climb to the red flag on the high ground.
- **Treasure maps:** found in wrecks and ghost ships, marked with a red X on your chart.
- **Screen:** compass and wind/speed top left, little map and next place on the right, time and weather chips.
- **Compass:** red is north, white the wind, blue the current, the gold star an undiscovered place.
- **Wind and current:** the ship is fastest with the wind behind it and drifts with the current unless anchored.
- **Day and night:** a full cycle takes 7 minutes. T (or the moon button) skips six hours.
- **Port Haven:** north-east of the start. Go ashore to repair, upgrade or buy ships.
- **Storms:** lower your sails (at most half) or the hull takes damage.

Progress is saved automatically.

## Project layout
| Path | What it does |
|---|---|
| `main.tscn`, `scripts/main.gd` | Scene setup, sky, water, HUD text, station actions, input |
| `scripts/ship.gd`, `ship_model.gd` | Sailing, floating on waves, Blender pirate ship (`models/pirate_ship.glb`) + animated sails |
| `scripts/player.gd`, `camera_rig.gd` | Captain movement and follow camera |
| `scripts/ship_sounds.gd` | Water along the hull, creaking timber, sail flaps |
| `scripts/islands.gd` | Endless island world from noise, collisions, beaches |
| `scripts/adventure.gd`, `game.gd` | Treasure, voyages, port shop, chart, save data |
| `scripts/weather.gd`, `waves.gd` | Storm cycle, rain, generated sound, wave maths |
| `scripts/ui.gd`, `touch.gd` | HUD, menus, sea chart, Android touch controls |
| `shaders/` | Water, sky, sail, flag and wood |
| `assets/` | Asset library (see `assets/README.md`) |

## Saves
Progress is stored in `user://save.json`: every 10 seconds, on discoveries and trades, and when the app is closed or paused.

## Ships and upgrades
| Ship | Price | Top speed | Hull |
|---|---|---|---|
| Brigantine | free | 24 | 100 |
| Sloop | 600 | 30 | 70 |
| Galleon | 1500 | 20 | 190 |

Sails, hull and rudder can each be upgraded 3 times at Port Haven.

## Effects
`scripts/wake.gd` generates the foam and bow spray in code (`shaders/trail.gdshader`, `shaders/hullfoam.gdshader`).

## Models
- Pirate ship (`models/pirate_ship.glb`, source `tools/pirate_ship.blend`): 18th-century pirate brigantine with carvel hull, bulwark framing, rigged naval guns, skeletal pirate figurehead, stern Jolly Roger escutcheon, stepped masts, deadeyes, dolphin-striker bowsprit, and sculpted yardarms.
- Props (`palm.glb`, `barrel.glb`, `cannon.glb`, `chest.glb`, `rowboat.glb`) live in `models/`. Rebuild them with `blender -b -P tools/make_models.py`.
