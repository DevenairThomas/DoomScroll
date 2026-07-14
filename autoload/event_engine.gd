extends Node


signal event_triggered(channel: String, intensity: String, payload: Dictionary)

const TICK_INTERVAL := 3.0 
var run_time := 0.0
var _immersive: NarrativeEvents
var _narrative: NarrativeEvents = null
var _tick_accum := 0.0
var _running := false
var _last_dispatch := -1000.0
var _last_type := {}    # type -> run_time of last fire

const TYPE_OF := {
	"stinger": "phone", "in_feed": "phone", "ui": "phone",
	"room": "environment", "hands": "environment",
	"ending": "ending"
}
const TYPE_GAP := {"phone": 25.0, "environment": 40.0}   # min seconds within a type
const GLOBAL_GAP := 8.0     

func _ready() -> void:
	Director.narrative_locked.connect(func(t): _fact("narrative_locked", t))
	Director.beat_advanced.connect(func(b, p): _fact("beat_advanced", {"beat":b, "post": p}))
	Director.phase_changed.connect(func(i, _n): _fact("phase_changed", i))
	Director.refreshed.connect(func(): _fact("refreshed", null))
	Director.run_concluded.connect(func(e):
		_fact("run_concluded", e)
		_running = false)
		
func reset() -> void:
	run_time = 0.0
	_tick_accum = 0.0
	_immersive = ImmersiveEvents.new(self)
	_narrative = HollowChurchEvents.new(self) # registry later
	_running = true
	
func _process(delta: float) -> void:
	if not _running:
		return
	run_time += delta
	_tick_accum += delta
	if _tick_accum >= TICK_INTERVAL:
		_tick_accum = 0.0
		if _narrative != null:
			_immersive.tick(run_time)
			_narrative.tick(run_time)
			
func _fact(fact: String, arg: Variant) -> void:
	if _running and _narrative != null:
		_narrative.on_fact(fact, arg)
		
func dispatch(channel: String, intensity: String, payload: Dictionary = {}, force := false) -> bool:
	var type: String = TYPE_OF.get(channel, "environment")
	if not (force or type == "ending"):
		if run_time - _last_dispatch < GLOBAL_GAP:
			return false
		if _last_type.has(type) and run_time - float(_last_type[type]) < float(TYPE_GAP[type]):
			return false
	_last_dispatch = run_time
	_last_type[type] = run_time
	emit_signal("event_triggered", channel, intensity, payload)
	return true
	
