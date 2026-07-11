extends Control

# Phone screen (2D Placeholder)
# Prove DRAG and TAP reach SubViewport
# Scrollable list of fake cards

const N := 14
const CARD_H := 150.0
const GAP := 12.0
const TOP := 96.0

var _list: Control
var _hud: Label
var _offset := 0.0
var _vel := 0.0
var _dragging := false
var _taps := 0
var _last_px := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_list = Control.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_list)
	for i in N:
		var card := _make_card(i)
		card.position = Vector2(20, TOP + i * (CARD_H + GAP))
		_list.add_child(card)

	_hud = Label.new()
	_hud.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	_hud.add_theme_font_size_override("font_size", 24)
	_hud.position = Vector2(20, 28)
	add_child(_hud)

func _make_card(i: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE          # let drags pass to the root
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.14, 0.17)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)

	var t := Label.new()
	t.text = "Placeholder post #%d" % (i + 1)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", Color(0.9, 0.92, 0.95))
	v.add_child(t)

	var b := Button.new()                                  # the ONLY thing that stops input
	b.text = "♡ Like"
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(func(): _taps += 1)
	v.add_child(b)
	return p

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.pressed:
			_vel = 0.0
		_last_px = event.position
	elif event is InputEventMouseMotion:
		_last_px = event.position
		if _dragging:
			_offset -= event.relative.y
			_vel = -event.relative.y / maxf(get_process_delta_time(), 0.0001)

func _process(delta: float) -> void:
	var w := size.x - 40.0
	for c in _list.get_children():
		(c as Control).size = Vector2(w, CARD_H)

	if not _dragging:
		_offset += _vel * delta
		_vel *= exp(-4.0 * delta)
		if absf(_vel) < 6.0:
			_vel = 0.0

	var max_off := maxf(0.0, TOP + N * (CARD_H + GAP) - size.y + 40.0)
	_offset = clampf(_offset, 0.0, max_off)
	_list.position.y = -_offset
	_hud.text = "taps: %d    scroll: %.0f    last px: (%.0f, %.0f)" % [_taps, _offset, _last_px.x, _last_px.y]
