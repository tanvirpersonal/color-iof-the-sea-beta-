# Color of the Sea — Asset Library

Add each generated/downloaded asset as an individual file in the matching topic folder. Do not upload a whole reference sheet as if it were a production texture.

## Folder guide

- `01_ocean_water/` — foam, wave edges, ripples, splashes, wakes, bubbles, water textures.
- `02_sky_weather/clouds/` — isolated transparent cloud PNGs and cloud sprite sheets.
- `02_sky_weather/rain_lightning/` — rain textures, lightning sprites and storm flashes.
- `02_sky_weather/fog_wind/` — sea mist, fog overlays and wind streaks.
- `03_marine_life/` — fish, dolphins, whales, sharks, turtles and seabirds.
- `04_islands_environment/` — foliage sprites, rocks, shoreline details and environmental props.
- `05_ships_pirate_props/` — flags, sails details, ropes, deck props and ship effects.
- `06_ui_hud/` — compass, map, icons, HUD and menu graphics.
- `07_particles_vfx/` — reusable transparent particle textures and effect sprite sheets.
- `08_reference_sheets/` — visual reference sheets only; not runtime assets.

## Asset rules

1. Prefer transparent PNG for isolated sprites.
2. Use sprite sheets for animation; document frame count and frame layout in the filename or a nearby README.
3. Use seamless textures for repeating shader materials.
4. Keep original source files; do not overwrite earlier assets when making revisions.
5. Use clear lowercase names, for example `cloud_cumulus_01.png`.
6. Check licensing before adding third-party assets.
7. Claude should import and integrate assets into Godot only when explicitly asked; adding files does not automatically make them active in the game.

## Incoming asset queue

- Cloud pack: first generated cloud sprite sheet is being prepared for this folder.
- Next: rain and lightning, then marine life and ocean effects.
