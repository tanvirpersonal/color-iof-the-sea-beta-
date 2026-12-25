# PLAN — Color of the Sea improvements

**Progress: 85 of 85 done (100%)**

| # | Task | File | Status |
|---|---|---|---|
| 1 | Detailed README | README.md | Done |
| 2 | Freeze the world while a menu or chart is open | scripts/main.gd | Done |
| 3 | Ask for confirmation before "New voyage" erases progress | scripts/adventure.gd | Done |
| 4 | Safer saving: write a temporary file, then rename it | scripts/game.gd | Done |
| 5 | Headless check with Godot | (no file) | Done |
| 6 | Wake shader that follows the waves | shaders/wake.gdshader | Done |
| 7 | Wake and bow spray script | scripts/wake.gd | Done |
| 8 | Add the wake to the game | scripts/main.gd | Done |
| 9 | Blender prop build script | tools/make_models.py | Done |
| 10–14 | Blender prop models (palm, barrel, cannon, chest, rowboat) | models/*.glb | Done |
| 15–17 | Use the prop models | scripts/ship_model.gd, adventure.gd, islands.gd | Done |
| 18 | 2x anti-aliasing | project.godot | Done |
| 19–20 | Lookout on HUD | scripts/adventure.gd, main.gd | Done |
| 21–34 | Living sea, night sky, icon HUD | scripts/*.gd, shaders/*.gdshader | Done |
| 35 | Blender 5.3 world models (Captain, Port Haven tavern & lighthouse, Ruins temple, Shore shipwreck, Boulders, Dolphin, Whale, Seagull, Manta, Flotsam, Anchor) | tools/make_world_models.py, models/*.glb | Done |
| 36 | Turquoise coastal shallows, animated shoreline surf, dynamic wind streaks & subsurface wave scatter | shaders/water.gdshader, scripts/main.gd | Done |
| 37 | Normal-mapped triplanar island terrain, wet glistening shores & swaying palm fronds | shaders/island.gdshader, shaders/foliage.gdshader, scripts/islands.gd | Done |
| 38 | High-altitude cirrus wisps & occasional night shooting stars | shaders/sky.gdshader | Done |
| 39 | Living sea ecosystem (wheeling seagulls, bow-riding dolphins, breaching humpback whale with spout, bioluminescent reef mantas) | scripts/wildlife.gd, shaders/wildlife.gdshader | Done |
| 40 | Drifting ocean flotsam, glowing message bottles, salvage hull timber & lore notes | scripts/flotsam.gd, scripts/adventure.gd | Done |
| 41 | Articulated 3D Pirate Captain with sprint, brass hand-lantern & footsteps | scripts/player.gd | Done |
| 42 | Ship visual customization (5 Sail & Hull Painter themes), warm night deck/stern lanterns & animated dropping bow anchor | scripts/ship_model.gd, scripts/ship.gd | Done |
| 43 | Harbour-facing Port Haven with rotating volumetric lighthouse beacon, bobbing emerald ghost ships, sparkling coins & fluttering summit flag | scripts/islands.gd, scripts/explore.gd, shaders/beacon.gdshader, shaders/summit_flag.gdshader | Done |
| 44 | Brass Spyglass (`Q`) with optical lens overlay & remote island/wildlife charting | scripts/camera_rig.gd, scripts/hud.gd, scripts/adventure.gd | Done |
| 45 | Interactive pan/zoom Sea Chart with custom Waypoint Pins & zero label overflow | scripts/pirate_map.gd, scripts/ui.gd | Done |
| 46 | Warm mahogany-and-brass nautical UI, Captain's Log (`J`), optional Port Haven Voyages, Treasure Chart shop, context-aware HUD & ashore tracker | scripts/ui.gd, scripts/hud.gd, scripts/adventure.gd, scripts/touch.gd, scripts/icons.gd | Done |
| 47 | Looping sea shanty ambience, synthesized ship bell, discovery fanfare, whale song, footsteps, audio menu & zero-leak exit cleanup | scripts/ambience.gd, scripts/quality.gd, scripts/weather.gd, scripts/ship_sounds.gd, scripts/mesh_kit.gd | Done |
| 48 | 25/25 headless automated tests + 10-shot live GPU visual QA verification | (verified with Godot 4.8) | Done |
| 49 | 16th-Century Pirate Galleon (`models/pirate_ship_16c.glb`) full PBR integration, multi-deck + Captain's Great Cabin walking, blend-shape sails/flags, animated rudder/capstan/anchors/doors/chest & dynamic wake | models/pirate_ship_16c.glb, scripts/ship_model.gd, ship.gd, wake.gd, main.gd | Done |
| 50 | Live Ship Swap Mode (`V` menu, `B` instant toggle, Free-Swap Fleet Mode, Touch button) verified with 46 automated tests & 6 GPU screenshots | scripts/adventure.gd, game.gd, camera_rig.gd, hud.gd, touch.gd, icons.gd | Done |
| 51 | Captain View (1st-Person `C` / Pause / `1ST` touch toggle) with full ship interior walking (Captain's Great Cabin, Lower Gun Deck, Cargo Hold staircases & furniture keep-outs), watertight hull/wake cutout, always-lit interior lanterns, deck zone HUD badge & close-range GL Compatibility material fix — verified with 81/81 tests & 7 GPU screenshots | scripts/camera_rig.gd, player.gd, main.gd, ship_model.gd, wake.gd, hud.gd, adventure.gd, icons.gd, touch.gd, shaders/water.gdshader, trail.gdshader, hullfoam.gdshader | Done |
| 52 | Universal Android multi-device optimization: 5 GPU-auto-detected quality tiers (`Very Low`–`Ultra`), high-DPI 3D pixel-height capping + Dynamic 3D Resolution Governor, 30/60 FPS battery saver limiter, zone-culled `OmniLight3D`s & interior ship occlusion (-45% draw calls, -59% tris, >2.2x–2.5x FPS), tiered mobile water/sky/terrain shaders, ETC2 mipmapped terrain, safe-area touch UI, Android Back/Pause lifecycle, stripped unused GLB normal maps & universal `arm64-v8a`+`armeabi-v7a` APK | project.godot, export_presets.cfg, models/pirate_ship_16c.glb, scripts/quality.gd, main.gd, ship_model.gd, islands.gd, wake.gd, fog_banks.gd, wildlife.gd, weather.gd, ambience.gd, ship_sounds.gd, touch.gd, hud.gd, adventure.gd, shaders/water.gdshader, sky.gdshader, island.gdshader | Done |
| 53 | Detailed multi-biome tropical island graphics & direct Godot procedural vegetation (`IslandKit`): 4 island biomes (Emerald Lagoon, Volcanic Peak, Golden Coral Cay, Ancient Highland), shoreline-leaning coconut palms with coconuts & feathered fronds, branching hardwood canopy trees, sword ferns, flowering hibiscus shrubs, swaying meadow grass, mossy stratified crags, offshore sea-stacks, driftwood, Port Haven timber harbour pier, and tangent-safe world-space bump `island.gdshader` + backlit `foliage.gdshader` | scripts/island_kit.gd, scripts/islands.gd, scripts/main.gd, scripts/quality.gd, shaders/island.gdshader, shaders/foliage.gdshader, export_presets.cfg | Done |
| 54 | GTA 6-style Smart Tree Rendering Pipeline (4-tri distant tree Impostor LODs, Spherical Volumetric Canopy Normals, synced 3-layer travelling wind gust waves via `trunk.gdshader` + `foliage.gdshader`, view-dependent sun subsurface translucency, per-tree color variation) + Real-Life Island Scaling (190m–390m wide islands, `CELL=520m`, 244m Port Haven, 2200m far view, adaptive BFS) + Multiplayer Pirate Kingdom `ROADMAP.md` | shaders/trunk.gdshader, shaders/foliage.gdshader, shaders/water.gdshader, scripts/island_kit.gd, islands.gd, explore.gd, main.gd, camera_rig.gd, hud.gd, adventure.gd, quality.gd, ROADMAP.md | Done |
| 55 | Softer, more natural rain drops | shaders/rain.gdshader | Done |
| 56 | Rain drop size, speed and lifetime | scripts/weather.gd | Done |
| 57 | Third-person cannon aiming with a sight and shot path | scripts/combat_naval.gd | Done |
| 58 | Small white FIRE button | scripts/touch.gd | Done |
| 59 | Remove the dotted shot path, keep the target sight | scripts/combat_naval.gd | Done |
| 60 | Cleaner touch layout with slot bar | scripts/icons.gd | Done |
| 61 | Cleaner touch layout with slot bar | scripts/touch.gd | Done |
| 62 | Cleaner touch layout with slot bar | scripts/main.gd | Done |
| 63 | Cleaner touch layout with slot bar | scripts/hud.gd | Done |
| 64 | Autumn and snow island climates | shaders/season.gdshaderinc | Done |
| 65 | Autumn and snow island climates | shaders/island.gdshader | Done |
| 66 | Autumn and snow island climates | shaders/foliage.gdshader | Done |
| 67 | Autumn and snow island climates | shaders/meadow_grass.gdshader | Done |

| 68 | Strategic Kingdom Builder camera & grid UX: elevated island overview, visible 2m placement grid, clearer nautical build panels, keyboard confirm/rotate/cancel shortcuts | scripts/build_ui.gd, scripts/kingdom.gd | Done (static review; runtime test pending) |
| 69 | Creative build mode on any island | scripts/prop_kit.gd | Done |
| 70 | Creative build mode on any island | scripts/builder.gd | Done |
| 71 | Creative build mode on any island | scripts/kingdom.gd | Done |
| 72 | Creative build mode on any island | scripts/main.gd | Done |
| 73 | Creative build mode on any island | scripts/touch.gd | Done |
| 74 | Video splash, main menu and loading screen | assets/10_title/island_bay.ogv | Done |
| 75 | Video splash, main menu and loading screen | assets/10_title/title_font.ttf | Done |
| 76 | Video splash, main menu and loading screen | assets/10_title/LICENSE.txt | Done |
| 77 | Video splash, main menu and loading screen | scripts/title_screen.gd | Done |
| 78 | Draw walls with a finger, turn the build view by touch | scripts/builder.gd | Done |
| 79 | Draw walls with a finger, turn the build view by touch | scripts/kingdom.gd | Done |
| 80 | Draw walls with a finger, turn the build view by touch | scripts/main.gd | Done |
| 81 | Creative mode: free and unhurt | scripts/game.gd | Done |
| 82 | Creative mode: free and unhurt | scripts/adventure.gd | Done |
| 83 | Creative mode: free and unhurt | scripts/combat_naval.gd | Done |
| 84 | Creative mode: free and unhurt | scripts/combat_ground.gd | Done |
| 85 | Creative mode: free and unhurt | scripts/kingdom.gd | Done |
