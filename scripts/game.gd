class_name Game
extends RefCounted
# Player progress: saved to user://save.json (backward compatible with earlier saves)

const PATH := "user://save.json"
const CREATIVE := true  # everything free and nothing gets hurt; there is no survival mode for now
const SHIPS := {
	"brig": {"name": "Brigantine", "price": 0, "speed": 24.0, "turn": 0.6, "hull": 100.0, "roll": 1.0, "size": 1.0},
	"sloop": {"name": "Sloop (fast, nimble, fragile)", "price": 600, "speed": 30.0, "turn": 0.9, "hull": 70.0, "roll": 1.45, "size": 0.8},
	"galleon": {"name": "Galleon (steady, tough, slow)", "price": 1500, "speed": 20.0, "turn": 0.42, "hull": 190.0, "roll": 0.5, "size": 1.25}}
const UPGRADES := {"sails": "Better sails (+10% speed)", "hull": "Stronger hull (+30 strength)", "rudder": "Better rudder (+15% turning)"}
const DEFAULTS := {
	"gold": 0, "ship": "brig", "ship_model": "galleon_16c", "swap_mode": true,
	"owned": ["brig"], "theme": "ivory", "themes_owned": ["ivory"],
	"upgrades": {"sails": 0, "hull": 0, "rudder": 0},
	"found": {}, "looted": {}, "relics": [], "maps": [], "coins": {}, "summits": {}, "trail": [],
	"mission": {}, "flotsam": {}, "notes": [], "wildlife": {}, "waypoint": [],
	"stats": {"distance": 0.0, "voyages": 0, "bottles": 0, "ships_sunk": 0, "raiders_defeated": 0, "islands_claimed": 0, "structures_built": 0},
	"resources": {"wood": 60, "stone": 40, "iron": 20},
	"kingdoms": {},
	"planks": 8, "bandages": 3, "ammo_rifle": 18, "weapon": 0, "player_hp": 100.0,
	"hp": 100.0, "pos": [0.0, 0.0], "heading": 0.0, "sail": 0.0, "anchored": false, "weather": -1.0, "clock": 0.72}

var data: Dictionary = DEFAULTS.duplicate(true)

func load_game() -> bool:
	if not FileAccess.file_exists(PATH):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary:
		return false
	data = DEFAULTS.duplicate(true)
	data.merge(parsed, true)
	# Ensure nested dicts keep any newly added keys from DEFAULTS
	for nested in ["upgrades", "stats", "resources"]:
		var base: Dictionary = DEFAULTS[nested].duplicate(true)
		if data.get(nested) is Dictionary:
			base.merge(data[nested], true)
		data[nested] = base
	return true

func save_game() -> void:
	# Write beside the old save first, so a closed app cannot leave half a file
	var file := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	if not file:
		return
	file.store_string(JSON.stringify(data))
	file.close()
	DirAccess.rename_absolute(PATH + ".tmp", PATH)

func erase() -> void:
	DirAccess.remove_absolute(PATH)
	data = DEFAULTS.duplicate(true)

func level(upgrade: String) -> int:
	return int(data.upgrades.get(upgrade, 0))

func upgrade_price(upgrade: String) -> int:
	return 0 if CREATIVE else 200 * (level(upgrade) + 1)

func max_hull() -> float:
	return SHIPS[data.ship].hull + 30.0 * level("hull")

func spend(amount: int) -> bool:
	if CREATIVE:
		return true
	if int(data.gold) < amount:
		return false
	data.gold = int(data.gold) - amount
	return true

# Full access: every ship and colour owned, supplies and health always full
func refill() -> void:
	data.gold = 999999
	data.owned = SHIPS.keys()
	data.themes_owned = ShipModel.THEMES.keys()
	data.hp = max_hull()
	data.player_hp = 100.0
	data.planks = 99
	data.bandages = 99
	data.ammo_rifle = 99

func earn(amount: int) -> void:
	data.gold = int(data.gold) + amount

static func key_text(key: Vector2i) -> String:
	return "%d,%d" % [key.x, key.y]

static func text_key(text: String) -> Vector2i:
	var parts := text.split(",")
	return Vector2i(int(parts[0]), int(parts[1]))
