# Color of the Sea — Multiplayer Pirate Kingdom & Naval Conquest Roadmap

A phased Godot 4.8 architecture blueprint for expanding **Color of the Sea** into a full **multiplayer pirate expedition, kingdom base-building, multi-crew naval warfare, and island conquest game** (PC + Android cross-play).

---

## Phase 1 — Real-Life Scale World, Hero Ships & GTA 6 Foliage *(Completed)*
- **Real-Life Scale Islands:** 190m–390m wide multi-biome tropical islands (`CELL = 520m`) with wide navigable naval battle straits, Port Haven capital island (244m across + timber jetty + lighthouse), and spacious buildable plateaus.
- **GTA 6-Style Foliage + Stylized Meadow Engine:** 4-triangle distant tree impostor LODs (`160×` fewer horizon triangles), spherical volumetric canopy normals, 3-layer travelling wind gust waves, near-camera leaf dissolve, pop-free `INSTANCE_ID` chunked meadow grass with live Captain boot trampling & `128×128` footpath trail texture, wildflowers, and atmospheric horizon mountain haze.
- **16th-Century Galleon + 1st-Person Captain View:** Walkable 6-level interior (Main Deck, Forecastle, Quarterdeck, Poop Deck, Captain's Great Cabin, Lower Gun Deck with 12 broadside cannons, Cargo Hold) — already structured for **5-player multi-crew roles**!
- **Universal Android Optimization:** 5 GPU-auto-detected quality tiers, dynamic 3D resolution governor, 30/60 FPS cap, and `arm64-v8a` + `armeabi-v7a` APK support.

---

## Phase 2 — Naval Cannon Combat & Personal Weapons *(Completed)*
Build and balance core combat mechanics locally before layering network sync:
1. **Working Broadside Cannons (`scripts/combat_naval.gd`):**
   - Walk up to any of the 12 Lower Gun Deck cannons (`INT_Cannon_Barrel_Port/Stbd_01..06`) and press `E` to man the cannon (`aim yaw/pitch` + `Fire`, reload timer, black-powder muzzle flash, cannonball ballistic arc, splash & wood-splinter VFX).
   - **Ship Damage & Sinking:** Hull integrity zones, water-take-on / sinking animation (tilt + settle beneath waves), emergency wooden plank hull patching from the Cargo Hold, and enemy AI pirate ships to test broadside duels.
2. **Ashore & Boarding Combat — Flintlock Rifle & Cutlass/Knife (`scripts/combat_ground.gd`):**
   - **Weapon Slots (`1` Cutlass / Knife, `2` Flintlock Rifle / Musket):**
     - **Cutlass / Knife:** Fast 1st-person & 3rd-person melee slash + block/parry with stamina.
     - **Flintlock Rifle:** Precision iron-sight / ADS aiming, high single-shot damage, realistic black-powder smoke puff & reload cadence.
   - **Player Health, Downed/Revive & Respawn:** Bandages/rum heal, ship-bed / home-island respawn.

---

## Phase 3 — Island Kingdom Base Building (`scripts/kingdom.gd`) *(Completed)*
Turn conquered islands into living pirate strongholds where a crew lives together:
1. **Claiming & Kingdom Territory:**
   - Plant a Crew Banner on an unclaimed island plateau to claim sovereignty (island name & faction flag appear on every player's Sea Chart).
2. **Modular Snap-Grid Base Construction (Resource-Driven: Timber, Stone, Iron, Gold):**
   - **Fortifications:** Timber palisade walls, stone bastion towers, coastal shore-defense cannon batteries, fortified gates.
   - **Harbour & Living Quarters:** Expandable shipyards/docks, Captain's Keep (throne/vault + kingdom treasury), crew barracks/houses, tavern, watchtower, warehouse.
   - **Shared Crew Storage & Crafting:** Shared Cargo Vault, cannonball forge, gunpowder kegs, ship repair dock.
3. **Persistence:** Deterministic island base blueprint serialization (`base_structures` array stored in server/host JSON or SQLite save).

---

## Phase 4 — 5-Player Multi-Crew Multiplayer & Island Conquest (`scripts/net.gd`)
Server-authoritative Godot 4 `ENetMultiplayerPeer` (LAN / Dedicated Server) + optional `WebSocket/WebRTC` relay for Android mobile play:
1. **5-Player Ship Crew Roles (Zero-Friction Station Handoff):**
   - **1 Captain (Helm & Orders):** Steers ship, trims sails, calls targets on Sea Chart, accepts/issues Surrender.
   - **2–3 Cannon Gunners:** Man Lower Gun Deck broadside cannons (`Port 1–6` / `Stbd 1–6`), load chain-shot/round-shot, repair hull breaches in the Cargo Hold.
   - **1–2 Fighters / Boarders:** Man crow's nest lookout, defend deck against boarding hooks, launch rowboat amphibious assaults with rifles & cutlasses.
   - *Ship-Relative Network Sync:* Players aboard a moving ship sync in **ship-local coordinates** (`_player.position` inside `ship.body`), eliminating wave-jitter desync completely on high-latency mobile connections!
2. **Ship-to-Ship PvP Raids & Sinking:**
   - Authoritative server projectile validation, synchronized hull HP / flooding / sinking, floating loot crates left behind by sunken ships.
3. **Amphibious Island Raids, Captain Duel & Surrender Conquest:**
   - Attacking crew lands on an enemy Kingdom island, breaches defenses with rifles & cutlasses, and confronts the defending crew & Captain.
   - **Two Victory / Capture Conditions:**
     1. **Captain Defeated:** Defeating the defending island's Captain (or destroying the Keep's Royal Standard while the Captain is down) immediately transfers island ownership to the attacking crew!
     2. **Captain Surrender (`Surrender` Diplomacy Action):** The defending Captain can raise the White Flag / Surrender to preserve their crew's lives & ship, ceding control (or paying tribute) and transferring the island kingdom cleanly!

---

## Recommended Next Implementation Milestone
Start with **Phase 4 (5-Player Multi-Crew Multiplayer & Island Conquest — `ENetMultiplayerPeer` networking, ship-local crew sync, and Captain Defeat / Surrender island takeover)**!
