class_name ImmersiveEvents
extends NarrativeEvents

const GLOBAL_COOLDOWN := 12.0
const DENSITY := [0.55, 0.45, 0.30, 0.15, 0.06] # Chance per tick that the world makes a sound

const POOL := [
	# ── outside the window ──
	{"id": "siren_passing",    "channel": "room", "intensity": "light",  "weight": 2.0, "cd": 60.0},
	{"id": "cops_nearby",      "channel": "room", "intensity": "medium", "weight": 0.7, "cd": 180.0},
	{"id": "yelling_outside",  "channel": "room", "intensity": "light",  "weight": 1.5, "cd": 90.0},
	{"id": "drunk_group",      "channel": "room", "intensity": "light",  "weight": 1.2, "cd": 120.0},
	# ── the building ──
	{"id": "upstairs_thump",   "channel": "room", "intensity": "light",  "weight": 2.5, "cd": 45.0},
	{"id": "party_next_door",  "channel": "room", "intensity": "light",  "weight": 1.0, "cd": 240.0},
	{"id": "hallway_footsteps","channel": "room", "intensity": "light",  "weight": 2.0, "cd": 75.0},
	{"id": "loud_music_bass",  "channel": "room", "intensity": "light",  "weight": 1.5, "cd": 150.0},
	# ── the phone itself ──
	{"id": "app_notification","channel": "ui",   "intensity": "light",  "weight": 1.8, "cd": 100.0},
]

const LOVED_ONE_WINDOW := Vector2(150.0, 300.0)
var _loved_one_at := -1.0

func _init(engine: Node) -> void:
	super(engine)
	_loved_one_at = randf_range(LOVED_ONE_WINDOW.x, LOVED_ONE_WINDOW.y)

func tick(run_time: float) -> void:
	if _loved_one_at > 0.0 and run_time >= _loved_one_at:
		_loved_one_at = -1.0
		fire("ui", "medium", {"id": "text_loved_one"})

	var phase: int = clampi(Director.phase_index(), 0, DENSITY.size() - 1)
	if randf() > DENSITY[phase]:
		return
	_roll(run_time)

## Weighted pick among events that are off cooldown, gated by a global spacer.
func _roll(now: float) -> void:
	if _last_fire.has("_global") and now - float(_last_fire["_global"]) < GLOBAL_COOLDOWN:
		return
	var ready: Array = []
	var total := 0.0
	for e in POOL:
		if _last_fire.has(e["id"]) and now - float(_last_fire[e["id"]]) < float(e["cd"]):
			continue
		ready.append(e)
		total += float(e["weight"])
	if ready.is_empty():
		return
	var r := randf() * total
	for e in ready:
		r -= float(e["weight"])
		if r <= 0.0:
			_last_fire["_global"] = now
			fire_cooldown(e["id"], float(e["cd"]), e["channel"], e["intensity"], {"id": e["id"]})
			return
