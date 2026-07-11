class_name PostCard
extends PanelContainer
## A single feed card, built entirely in script (no .tscn dependency). bind(post)
## (re)populates it; the feed measures it via its container minimum size. Emits
## interacted(post, kind) for one-shot engagements and comment_pressed(post) when
## the player opens the comment view.

signal interacted(post: PostData, kind: String)
signal comment_pressed(post: PostData)
signal retracted(post: PostData, kind: String)

const PAD := 14.0
const GAP := 8.0
const HEADER_H := 44.0
const BAR_H := 40.0
const AVATAR := 36.0

var post: PostData
var card_width := 480.0

var _name_lbl: Label
var _handle_lbl: Label
var _body: RichTextLabel
var _bar: HBoxContainer
var _root: VBoxContainer
var _player_handle := "@you"

# interaction state (one-shot semantics; prevents farming authored effects)
var _buttons := {}                 # kind -> Button
var _chosen := ""                  # "" | "like" | "dislike"  (mutually exclusive)
var _reported := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS   # let drags reach the feed; buttons still stop
	_build()

func setup(width: float, player_handle: String) -> void:
	card_width = width
	_player_handle = player_handle
	custom_minimum_size.x = width
	_apply_body_width()

func _build() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.10, 0.12)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = PAD
	sb.content_margin_right = PAD
	sb.content_margin_top = PAD
	sb.content_margin_bottom = PAD
	sb.border_color = Color(1, 1, 1, 0.05)
	sb.set_border_width_all(1)
	add_theme_stylebox_override("panel", sb)

	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", int(GAP))
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.custom_minimum_size.y = HEADER_H
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(header)

	var avatar := PanelContainer.new()
	avatar.custom_minimum_size = Vector2(AVATAR, AVATAR)
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var asb := StyleBoxFlat.new()
	asb.bg_color = Color(0.22, 0.22, 0.26)
	asb.set_corner_radius_all(int(AVATAR / 2.0))
	avatar.add_theme_stylebox_override("panel", asb)
	header.add_child(avatar)

	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(names)

	_name_lbl = Label.new()
	_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_lbl.add_theme_color_override("font_color", Color(0.92, 0.92, 0.95))
	_name_lbl.add_theme_font_size_override("font_size", 16)
	names.add_child(_name_lbl)

	_handle_lbl = Label.new()
	_handle_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_handle_lbl.add_theme_color_override("font_color", Color(0.55, 0.55, 0.6))
	_handle_lbl.add_theme_font_size_override("font_size", 12)
	names.add_child(_handle_lbl)

	_body = RichTextLabel.new()
	_body.bbcode_enabled = false
	_body.fit_content = true
	_body.scroll_active = false
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_theme_color_override("default_color", Color(0.85, 0.85, 0.88))
	_body.add_theme_font_size_override("normal_font_size", 15)
	_root.add_child(_body)

	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 6)
	_bar.custom_minimum_size.y = BAR_H
	_root.add_child(_bar)

	_apply_body_width()

func _apply_body_width() -> void:
	if _body:
		_body.custom_minimum_size.x = card_width - 2.0 * PAD

func bind(p: PostData) -> void:
	post = p
	_chosen = ""
	_reported = false
	_name_lbl.text = p.display_name if p.display_name != "" else p.handle
	_handle_lbl.text = _decorate_handle(p)
	_body.text = p.resolved_body(_player_handle)
	_rebuild_bar(p)
	tint_for(p)

func _decorate_handle(p: PostData) -> String:
	var h := p.handle.replace("[handle]", _player_handle)
	match p.type:
		"share": return "%s · shared a post" % h
		"dm": return "%s · Message" % h
		"ad": return "%s · Sponsored" % h
		"page": return "%s · Page" % h
		_: return h

func tint_for(p: PostData) -> void:
	var sb := get_theme_stylebox("panel") as StyleBoxFlat
	if sb == null:
		return
	if p.type == "scare" or p.has_tag("heavy_scare"):
		sb.bg_color = Color(0.06, 0.05, 0.06)
		sb.border_color = Color(0.5, 0.45, 0.5, 0.18)
	elif p.is_cult():
		sb.bg_color = Color(0.11, 0.11, 0.13)
		sb.border_color = Color(0.8, 0.85, 0.95, 0.10)
	else:
		sb.bg_color = Color(0.10, 0.10, 0.12)
		sb.border_color = Color(1, 1, 1, 0.05)

func _rebuild_bar(p: PostData) -> void:
	for c in _bar.get_children():
		c.queue_free()
	_buttons.clear()
	for kind in p.interactions:
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 13)
		var k: String = kind   # capture by value
		b.pressed.connect(func(): _on_button(k))
		_bar.add_child(b)
		_buttons[k] = b
	_refresh_bar_visuals()

func _on_button(kind: String) -> void:
	match kind:
		"like", "dislike":
			if _chosen == kind:
				# toggle OFF (visible state only; the Director logs the retraction)
				_chosen = ""
				_bump_count(kind, -1)
				emit_signal("retracted", post, kind)
			else:
				if _chosen != "":
					# switching sides: retract the old one first
					_bump_count(_chosen, -1)
					emit_signal("retracted", post, _chosen)
				_chosen = kind
				_bump_count(kind, +1)
				emit_signal("interacted", post, kind)
		"report":
			_reported = not _reported
			if _reported:
				emit_signal("interacted", post, kind)
			else:
				emit_signal("retracted", post, kind)
		"comment":
			emit_signal("comment_pressed", post)   # feed opens the comment view
		_:
			emit_signal("interacted", post, kind)
	_refresh_bar_visuals()

func _bump_count(kind: String, by: int) -> void:
	if kind == "like":
		post.likes = maxi(0, post.likes + by)
	elif kind == "dislike":
		post.dislikes = maxi(0, post.dislikes + by)

func _refresh_bar_visuals() -> void:
	if post == null:
		return
	var base := Color(0.6, 0.6, 0.66)
	var dim := Color(0.36, 0.36, 0.42)
	if _buttons.has("like"):
		var b: Button = _buttons["like"]
		b.text = "👍 " + _fmt(post.likes)
		b.add_theme_color_override("font_color",
			Color(0.55, 0.85, 0.6) if _chosen == "like" else (dim if _chosen == "dislike" else base))
	if _buttons.has("dislike"):
		var b2: Button = _buttons["dislike"]
		b2.text = "👎 " + _fmt(post.dislikes)
		b2.add_theme_color_override("font_color",
			Color(0.9, 0.55, 0.5) if _chosen == "dislike" else (dim if _chosen == "like" else base))
	if _buttons.has("comment"):
		var b3: Button = _buttons["comment"]
		b3.text = "💬 " + _fmt(post.comments)
		b3.add_theme_color_override("font_color", base)
	if _buttons.has("report"):
		var b4: Button = _buttons["report"]
		b4.text = "⚑ Reported" if _reported else "⚑ Report"
		b4.add_theme_color_override("font_color", Color(0.9, 0.6, 0.4) if _reported else base)

func _fmt(n: int) -> String:
	return ("%.1fk" % (n / 1000.0)) if n >= 1000 else str(n)

## The feed refreshes counts after the comment view posts.
func refresh_counts() -> void:
	_refresh_bar_visuals()
