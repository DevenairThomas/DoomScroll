class_name CommentView
extends Control
## The comment _narrative for one post, presented as ITS OWN CARD floating in the same
## bounds the feed occupies (not full-screen). Layout: ← back bar, then the original
## post at the top middle, then the comments below, with the player's pending
## comment pinned at the card's bottom and a centered Post button.
## Ways back: the ← button, a left-to-right swipe, or Left-arrow / A.
## Emits posted(post) when the player posts, closed() when leaving.

signal posted(post: PostData)
signal closed

const SLIDE_TIME := 0.16
const SWIPE_DIST := 90.0
const V_MARGIN := 16.0

var _post: PostData
var _player_handle := "@you"
var _card_w := 460.0
var _player_cd: CommentData = null
var _posted := false

var _scrim: ColorRect
var _card: PanelContainer
var _title: Label
var _post_name: Label
var _post_handle: Label
var _post_body: RichTextLabel
var _narrative: VBoxContainer
var _scroll: ScrollContainer
var _composer: PanelContainer
var _tween: Tween
var _press_pos := Vector2.ZERO
var _pressed := false

func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP   # swallow everything aimed at the feed
	_build()

func _ready() -> void:
	resized.connect(_layout)

func _build() -> void:
	_scrim = ColorRect.new()
	_scrim.color = Color(0, 0, 0, 0.55)
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scrim)

	# ── the comment card itself ──
	_card = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.10, 0.12)
	sb.set_corner_radius_all(14)
	sb.border_color = Color(1, 1, 1, 0.07)
	sb.set_border_width_all(1)
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	_card.add_theme_stylebox_override("panel", sb)
	add_child(_card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(col)

	# ── back bar ──
	var bar := HBoxContainer.new()
	bar.custom_minimum_size.y = 42
	bar.add_theme_constant_override("separation", 6)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(bar)

	var back := Button.new()
	back.text = "  ←  "
	back.flat = true
	back.focus_mode = Control.FOCUS_NONE
	back.add_theme_font_size_override("font_size", 19)
	back.add_theme_color_override("font_color", Color(0.75, 0.78, 0.86))
	back.pressed.connect(close)
	bar.add_child(back)

	_title = Label.new()
	_title.text = "Comments"
	_title.add_theme_font_size_override("font_size", 14)
	_title.add_theme_color_override("font_color", Color(0.7, 0.7, 0.76))
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_title)

	var barline := ColorRect.new()
	barline.color = Color(1, 1, 1, 0.06)
	barline.custom_minimum_size.y = 1
	barline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(barline)

	# ── scrollable: original post (top middle) then the narrative ──
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_scroll)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pad)

	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 10)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(inner)

	_post_name = Label.new()
	_post_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_post_name.add_theme_font_size_override("font_size", 16)
	_post_name.add_theme_color_override("font_color", Color(0.92, 0.92, 0.95))
	_post_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(_post_name)

	_post_handle = Label.new()
	_post_handle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_post_handle.add_theme_font_size_override("font_size", 12)
	_post_handle.add_theme_color_override("font_color", Color(0.55, 0.55, 0.6))
	_post_handle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(_post_handle)

	_post_body = RichTextLabel.new()
	_post_body.bbcode_enabled = false
	_post_body.fit_content = true
	_post_body.scroll_active = false
	_post_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_post_body.add_theme_font_size_override("normal_font_size", 15)
	_post_body.add_theme_color_override("default_color", Color(0.85, 0.85, 0.88))
	_post_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_post_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(_post_body)

	var div := ColorRect.new()
	div.color = Color(1, 1, 1, 0.06)
	div.custom_minimum_size.y = 1
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(div)

	_narrative = VBoxContainer.new()
	_narrative.add_theme_constant_override("separation", 12)
	_narrative.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_narrative.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(_narrative)

	# ── composer pinned at the card's bottom ──
	_composer = PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.075, 0.075, 0.095)
	csb.corner_radius_bottom_left = 14
	csb.corner_radius_bottom_right = 14
	csb.content_margin_left = 14
	csb.content_margin_right = 14
	csb.content_margin_top = 10
	csb.content_margin_bottom = 12
	csb.border_color = Color(1, 1, 1, 0.06)
	csb.border_width_top = 1
	_composer.add_theme_stylebox_override("panel", csb)
	col.add_child(_composer)

func _layout() -> void:
	var w := minf(_card_w, size.x - 16.0)
	_card.size = Vector2(w, size.y - 2.0 * V_MARGIN)
	_card.position = Vector2((size.x - w) * 0.5, V_MARGIN)

func open(p: PostData, player_handle: String, width: float) -> void:
	_post = p
	_player_handle = player_handle
	_card_w = width
	_posted = false
	_title.text = "Comments"

	_post_name.text = p.display_name if p.display_name != "" else p.handle.replace("[handle]", player_handle)
	_post_handle.text = p.handle.replace("[handle]", player_handle)
	_post_body.text = p.resolved_body(player_handle)

	for c in _narrative.get_children():
		c.queue_free()
	var npcs: Array = Director.comments_for(p)
	if npcs.is_empty():
		var none := Label.new()
		none.text = "No comments yet."
		none.add_theme_font_size_override("font_size", 12)
		none.add_theme_color_override("font_color", Color(0.45, 0.45, 0.5))
		none.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_narrative.add_child(none)
	for c in npcs:
		var cd := c as CommentData
		if cd != null:
			_narrative.add_child(_comment_row(cd, false))

	_player_cd = Director.player_comment_for(p)
	_build_composer()

	visible = true
	_layout()
	if _tween: _tween.kill()
	_scrim.modulate.a = 0.0
	_card.position.x = size.x
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_scrim, "modulate:a", 1.0, SLIDE_TIME)
	_tween.tween_property(_card, "position:x", (size.x - minf(_card_w, size.x - 16.0)) * 0.5, SLIDE_TIME) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

func close() -> void:
	if not visible:
		return
	if _tween: _tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_scrim, "modulate:a", 0.0, SLIDE_TIME)
	_tween.tween_property(_card, "position:x", size.x, SLIDE_TIME) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	_tween.chain().tween_callback(_finish_close)

func _finish_close() -> void:
	visible = false
	emit_signal("closed")

# ── back inputs: Left-arrow / A, and a left-to-right swipe ──
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_LEFT or event.keycode == KEY_A:
			accept_event()
			close()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed = true
			_press_pos = event.position
		elif _pressed:
			_pressed = false
			_check_swipe(event.position)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_pressed = true
			_press_pos = event.position
		elif _pressed:
			_pressed = false
			_check_swipe(event.position)

func _check_swipe(release_pos: Vector2) -> void:
	var d := release_pos - _press_pos
	if d.x > SWIPE_DIST and absf(d.x) > 1.5 * absf(d.y):
		close()

# ── rows ──
func _comment_row(cd: CommentData, is_player: bool) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var handle := cd.handle.replace("[handle]", _player_handle)
	var disp := cd.display_name if cd.display_name != "" else handle
	var who := Label.new()
	who.text = (("%s · %s" % [disp, handle]) if disp != handle else handle) + ("  · you" if is_player else "")
	who.add_theme_font_size_override("font_size", 11)
	who.add_theme_color_override("font_color", Color(0.75, 0.8, 0.95) if is_player else Color(0.5, 0.5, 0.56))
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(who)

	var txt := RichTextLabel.new()
	txt.bbcode_enabled = false
	txt.fit_content = true
	txt.scroll_active = false
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.text = cd.resolved_text(_player_handle)
	txt.add_theme_font_size_override("normal_font_size", 13)
	txt.add_theme_color_override("default_color", Color(0.8, 0.8, 0.85) if is_player else Color(0.72, 0.72, 0.76))
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(txt)
	return v

# ── composer: pending comment with Post centered at its bottom ──
func _build_composer() -> void:
	for c in _composer.get_children():
		c.queue_free()
	if _player_cd == null or _posted:
		_composer.visible = false
		return
	_composer.visible = true

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_composer.add_child(v)

	var cap := Label.new()
	cap.text = "Comment as %s" % _player_handle
	cap.add_theme_font_size_override("font_size", 11)
	cap.add_theme_color_override("font_color", Color(0.5, 0.5, 0.56))
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(cap)

	var txt := RichTextLabel.new()
	txt.bbcode_enabled = false
	txt.fit_content = true
	txt.scroll_active = false
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.text = _player_cd.resolved_text(_player_handle)
	txt.add_theme_font_size_override("normal_font_size", 13)
	txt.add_theme_color_override("default_color", Color(0.85, 0.85, 0.9))
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(txt)

	var postb := Button.new()
	postb.text = "   Post   "
	postb.focus_mode = Control.FOCUS_NONE
	postb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER   # bottom-middle
	postb.add_theme_font_size_override("font_size", 14)
	postb.add_theme_color_override("font_color", Color(0.82, 0.87, 0.97))
	postb.pressed.connect(_on_post)
	v.add_child(postb)

func _on_post() -> void:
	if _posted or _player_cd == null:
		return
	_posted = true
	emit_signal("posted", _post)
	_narrative.add_child(_comment_row(_player_cd, true))
	_composer.visible = false
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)   # show your comment
