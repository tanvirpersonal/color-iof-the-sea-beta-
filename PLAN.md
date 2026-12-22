# PLAN — Color of the Sea improvements

Branch: `main` (all changes are merged).

**Progress: 34 of 34 done (100%)**

| # | Task | File | Status |
|---|---|---|---|
| 1 | Detailed README | README.md | Done |
| 2 | Freeze the world while a menu or chart is open (race timer, storm damage, sailing) | scripts/main.gd | Done |
| 3 | Ask for confirmation before "New voyage" erases progress | scripts/adventure.gd | Done |
| 4 | Safer saving: write a temporary file, then rename it | scripts/game.gd | Done |
| 5 | Headless check with Godot 4.3 | (no file) | Done: pause, resume and save-load passed |
| 6 | Wake shader that follows the waves | shaders/wake.gdshader | Done |
| 7 | Wake and bow spray script | scripts/wake.gd | Done |
| 8 | Add the wake to the game | scripts/main.gd | Done |
| 9 | Blender build script | tools/make_models.py | Done |
| 10 | Blender model | models/palm.glb | Done |
| 11 | Blender model | models/barrel.glb | Done |
| 12 | Blender model | models/cannon.glb | Done |
| 13 | Blender model | models/chest.glb | Done |
| 14 | Blender model | models/rowboat.glb | Done |
| 15 | Use the new models | scripts/ship_model.gd | Done |
| 16 | Use the new models | scripts/adventure.gd | Done |
| 17 | Use the new models | scripts/islands.gd | Done |
| 18 | 2x anti-aliasing | project.godot | Done |
| 19 | Turn missions off, add the lookout | scripts/adventure.gd | Done |
| 20 | Show the lookout on the HUD | scripts/main.gd | Done |
| 21 | Living sea, night sky, icon HUD | scripts/nature.gd | Done |
| 22 | Living sea, night sky, icon HUD | scripts/icons.gd | Done |
| 23 | Living sea, night sky, icon HUD | scripts/hud.gd | Done |
| 24 | Living sea, night sky, icon HUD | shaders/sky.gdshader | Done |
| 25 | Living sea, night sky, icon HUD | shaders/water.gdshader | Done |
| 26 | Living sea, night sky, icon HUD | scripts/weather.gd | Done |
| 27 | Living sea, night sky, icon HUD | scripts/ship.gd | Done |
| 28 | Living sea, night sky, icon HUD | scripts/wake.gd | Done |
| 29 | Living sea, night sky, icon HUD | scripts/ui.gd | Done |
| 30 | Living sea, night sky, icon HUD | scripts/touch.gd | Done |
| 31 | Living sea, night sky, icon HUD | scripts/game.gd | Done |
| 32 | Living sea, night sky, icon HUD | scripts/adventure.gd | Done |
| 33 | Living sea, night sky, icon HUD | scripts/main.gd | Done |
| 34 | Living sea, night sky, icon HUD | README.md | Done |

## Ideas not started (need your go-ahead)
- Replace the placeholder CI workflow with a real Godot check (token needs Workflows permission).

## How to resume
On `main`, find the first Pending row and continue from there.
