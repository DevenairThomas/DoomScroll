extends Control
## ============================================================================
## CHUNK 5 — SCROLL FEEL (flat 2D)
## ----------------------------------------------------------------------------
## A live feed you can actually scroll: drag, flick, wheel, touch. Real posts
## stream in from the Director as you near the bottom. The Feed node's tuning
## knobs are in the Inspector (select "Feed" in the scene tree) — friction,
## fling_scale, wheel_impulse, overscroll_resist, spring_stiffness, snap_strength.
## The HUD shows slot/cards/scroll/velocity/fps so you can feel what you're tuning.
## ============================================================================

@onready var _feed: Feed = $Feed
var _hud: Label
var _refreshes := 0

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	move_child(bg, 0)   # behind the Feed

	# a faint "screen" behind the column for a touch of phone feel
	var screen := ColorRect.new()
	screen.color = Color(0.06, 0.06, 0.08)
	screen.anchor_top = 0.0
	screen.anchor_bottom = 1.0
	screen.anchor_left = 0.5
	screen.anchor_right = 0.5
	screen.offset_left = -258
	screen.offset_right = 258
	screen.offset_top = 28
	screen.offset_bottom = -28
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen)
	move_child(screen, 1)

	_hud = Label.new()
	_hud.add_theme_color_override("font_color", Color(0.6, 0.7, 0.85))
	_hud.add_theme_font_size_override("font_size", 13)
	_hud.position = Vector2(12, 6)
	add_child(_hud)

	Director.reset(3)
	Director.refreshed.connect(func(): _refreshes += 1)
	_feed.setup("@you")

func _process(_d: float) -> void:
	var s: Dictionary = _feed.debug_state()
	_hud.text = "slot %d/%d  cards %d  aff %.0f  refresh %d  focus %s" % [
		Director.slot, Director.TOTAL_SLOTS, int(s["cards"]),
		Director.affinity, _refreshes, str(s["focus"]),
	]
