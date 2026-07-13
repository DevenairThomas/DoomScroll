class_name ScreenUI
extends Control
## Everything rendered on the phone's glass: dark backdrop + the Feed, plus a tiny
## debug line (slot/aff/align) for integration testing — toggled by the 3D root
## via set_debug(). The game root owns Director.reset(); this just builds UI.

var feed: Feed
var _debug: Label

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.04, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	feed = Feed.new()
	feed.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(feed)

	_debug = Label.new()
	_debug.add_theme_font_size_override("font_size", 12)
	_debug.add_theme_color_override("font_color", Color(0.6, 0.7, 0.85, 0.85))
	_debug.position = Vector2(10, 4)
	_debug.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_debug)

func _ready() -> void:
	feed.setup("@you")

func set_debug(on: bool) -> void:
	_debug.visible = on

func _process(_d: float) -> void:
	if _debug.visible:
		_debug.text = "slot %d/%d  aff %.0f  align %.0f" % [
			Director.slot, Director.TOTAL_SLOTS, Director.affinity, Director.alignment]
