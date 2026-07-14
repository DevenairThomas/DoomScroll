class_name NarrativeEvents
extends RefCounted

var _engine: Node          # the EventEngine autoload
var _once := {}            # key -> true          (fired-once guards)
var _last_fire := {}       # key -> run_time of last fire (cooldown guards)

func _init(engine: Node) -> void:
	_engine = engine

## Override: react to a Director fact. `arg` shape per fact:
##   narrative_locked  -> narrative name (String)
##   beat_advanced  -> {"beat": int, "post": PostData}
##   phase_changed  -> phase index (int)
##   refreshed      -> null
##   run_concluded  -> ending (String)
func on_fact(_fact: String, _arg: Variant) -> void:
	pass

## Override: ambient pressure, called every few seconds while the run lives.
func tick(_run_time: float) -> void:
	pass

# ── firing helpers ───────────────────────────────────────────────────────────
func fire(channel: String, intensity: String, payload: Dictionary = {}) -> void:
	_engine.dispatch(channel, intensity, payload)

## Fires at most once per run for this key. Returns whether it fired.
func fire_once(key: String, channel: String, intensity: String, payload: Dictionary = {}) -> bool:
	if _once.has(key):
		return false
	_once[key] = true
	fire(channel, intensity, payload)
	return true

## Fires only if `seconds` have passed since this key last fired.
func fire_cooldown(key: String, seconds: float, channel: String, intensity: String, payload: Dictionary = {}) -> bool:
	var now: float = _engine.run_time
	if _last_fire.has(key) and now - float(_last_fire[key]) < seconds:
		return false
	_last_fire[key] = now
	fire(channel, intensity, payload)
	return true
