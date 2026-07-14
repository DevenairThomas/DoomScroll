class_name Feed
extends Control
## ============================================================================
## THE FEED — streaming momentum scroll. This is the FEEL.
## No virtualization: every served card is a real node in a VBoxContainer (≤100 a
## run — nothing), so the container handles variable heights for free. We own the
## scroll OFFSET and integrate physics each frame so it reads like a real phone:
##   • 1:1 finger/drag tracking      • flick -> inertia (frame-rate-independent)
##   • mouse wheel                   • rubber-band overscroll + soft spring-back
## Cards stream in from the Director as the bottom approaches (scroll-driven).
## The values below are the TUNING SURFACE — they're @export so you can dial feel
## live in the Inspector.
## ============================================================================

# ── layout ──────────────────────────────────────────────────────────────────
@export var card_width := 460.0
@export var card_gap := 12.0
@export var top_pad := 14.0
@export var prefetch_px := 1200.0          # keep this much buffered below the view

# ── feel ────────────────────────────────────────────────────────────────────
@export var friction := 3.0                # inertia decay rate (lower = glidier)
@export var min_velocity := 8.0            # px/s below which inertia stops
@export var fling_scale := 1.0             # multiplier on release velocity
@export var wheel_impulse := 1100.0        # px/s per wheel notch
@export var overscroll_resist := 0.45      # 0..1 finger resistance past the edge
@export var spring_stiffness := 16.0       # edge spring-back speed
@export var snap_strength := 0.0           # 0 = off; small (~0.08) = gentle settle
@export var pull_refresh_threshold := 90.0 # overscroll px at top to trigger refresh
@export var momentum_overscroll_resist := 0.18 # how much momentum penetrates past an edge (1 = fully)

var _player_handle := "@you"
var _cards_root: VBoxContainer
var _scroll := 0.0
var _velocity := 0.0
var _max_scroll := 0.0
var _content_h := 0.0
var _dragging := false
var _drag_pointer0 := 0.0
var _drag_scroll0 := 0.0
var _drag_touch := false
var _samples: Array = []
var _ended := false

# dwell (attention feeds the narrative)
var _focused_card: PostCard = null
var _focus_start := 0.0
# pull-to-refresh
var _refresh_ui: Label
var _refreshing := false
# comment view (full-screen narrative over the feed)
var _comment_view: CommentView

func setup(player_handle: String) -> void:
	_player_handle = player_handle

func _init() -> void:
	# Create the container at construction time so it can never be null, even if a
	# sibling's _process reaches into debug_state() before our _ready runs.
	_cards_root = VBoxContainer.new()

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_cards_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards_root.add_theme_constant_override("separation", int(card_gap))
	_cards_root.custom_minimum_size.x = card_width
	add_child(_cards_root)

	_refresh_ui = Label.new()
	_refresh_ui.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_refresh_ui.add_theme_color_override("font_color", Color(0.6, 0.65, 0.75))
	_refresh_ui.add_theme_font_size_override("font_size", 14)
	_refresh_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh_ui.modulate.a = 0.0
	add_child(_refresh_ui)   # added after cards -> renders on top

	_comment_view = CommentView.new()
	_comment_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_comment_view.posted.connect(_on_comment_posted)
	add_child(_comment_view)   # last child -> covers everything when open
	_focus_start = _now()

# ── FRAME LOOP ──────────────────────────────────────────────────────────────
func _process(delta: float) -> void:
	# Safety net: if a mouse drag lost its release event (pointer left the feed while
	# overscrolling), end it here so physics can resume instead of freezing.
	if _dragging and not _drag_touch and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_end_drag()
	_stream()
	var min_h := _cards_root.get_combined_minimum_size().y
	_cards_root.size = Vector2(card_width, min_h)   # explicit size so the VBox lays out
	_content_h = min_h + top_pad
	_max_scroll = maxf(0.0, _content_h - size.y)
	if not _dragging:
		_integrate(delta)
	_cards_root.position = Vector2((size.x - card_width) * 0.5, top_pad - _scroll)
	_update_dwell()
	_update_refresh()

func _stream() -> void:
	if _ended:
		return
	var guard := 0
	while _cards_root.get_combined_minimum_size().y - (_scroll + size.y) < prefetch_px and guard < 6:
		var p: PostData = Director.request_next_post()
		if p == null:
			_ended = true
			break
		_add_card(p)
		guard += 1

func _add_card(p: PostData) -> void:
	var c := PostCard.new()
	c.setup(card_width, _player_handle)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.interacted.connect(_on_card_interacted)
	c.comment_pressed.connect(_open_comments)
	c.retracted.connect(_on_card_retracted)
	_cards_root.add_child(c)
	c.bind(p)

func _integrate(delta: float) -> void:
	# Velocity ALWAYS moves the scroll — including while overscrolled — so wheel
	# input is never dead. But past an edge, momentum digs in with heavy resistance
	# (momentum_overscroll_resist) and the spring fights it, so flicks/wheel produce
	# a small, tight bounce instead of a deep one. Drag overscroll is separate and
	# unaffected (deliberate pulls, incl. pull-to-refresh, keep their full travel).
	var oob := _scroll < 0.0 or _scroll > _max_scroll
	_scroll += _velocity * delta * (momentum_overscroll_resist if oob else 1.0)
	if _scroll < 0.0 or _scroll > _max_scroll:
		var target := clampf(_scroll, 0.0, _max_scroll)
		_scroll = lerpf(_scroll, target, 1.0 - exp(-spring_stiffness * delta))
		_velocity *= exp(-friction * 2.0 * delta)
		if absf(_scroll - target) < 0.5 and absf(_velocity) < min_velocity:
			_scroll = target
			_velocity = 0.0
	else:
		_velocity *= exp(-friction * delta)
		if absf(_velocity) < min_velocity:
			_velocity = 0.0
			_maybe_snap(delta)

func _maybe_snap(delta: float) -> void:
	if snap_strength <= 0.0 or _cards_root.get_child_count() == 0:
		return
	var best := 0.0
	var best_d := INF
	for c in _cards_root.get_children():
		var top: float = (c as Control).position.y
		var d := absf(top - _scroll)
		if d < best_d:
			best_d = d
			best = top
	_scroll = lerpf(_scroll, best, snap_strength)

# ── INPUT ───────────────────────────────────────────────────────────────────
func _gui_input(event: InputEvent) -> void:
	# Only drag-START + wheel live here (gated to the feed). MOUSE motion & release
	# are handled in _input() so a drag keeps tracking — and always ends — even when
	# the pointer leaves the feed (e.g. while overscrolling to a top/bottom edge).
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_velocity -= wheel_impulse
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_velocity += wheel_impulse
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_begin_drag(get_global_mouse_position().y, false)
	elif event is InputEventScreenTouch:
		if event.pressed: _begin_drag(event.position.y, true)
		else: _end_drag()
	elif event is InputEventScreenDrag and _dragging and _drag_touch:
		_update_drag(event.position.y)

func _input(event: InputEvent) -> void:
	# Mouse drags only; touch is fully handled in _gui_input.
	if not _dragging or _drag_touch:
		return
	if event is InputEventMouseMotion:
		_update_drag(get_global_mouse_position().y)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_end_drag()

func _begin_drag(y: float, is_touch: bool) -> void:
	_dragging = true
	_drag_touch = is_touch
	_velocity = 0.0
	_drag_pointer0 = y
	_drag_scroll0 = _scroll
	_samples.clear()
	_push_sample(y)

func _update_drag(y: float) -> void:
	var proposed := _drag_scroll0 - (y - _drag_pointer0)
	if proposed < 0.0:
		proposed *= overscroll_resist
	elif proposed > _max_scroll:
		proposed = _max_scroll + (proposed - _max_scroll) * overscroll_resist
	_scroll = proposed
	_push_sample(y)

func _end_drag() -> void:
	if not _dragging:
		return
	_dragging = false
	if _samples.size() >= 2:
		var a: Dictionary = _samples[0]
		var b: Dictionary = _samples[_samples.size() - 1]
		var dt: float = b["t"] - a["t"]
		if dt > 0.0:
			_velocity = -((b["y"] - a["y"]) / dt) * fling_scale
	# Pull-to-refresh: released while overscrolled past the top threshold.
	if _scroll <= -pull_refresh_threshold and not _refreshing:
		_do_refresh()

func _push_sample(y: float) -> void:
	_samples.append({"t": _now(), "y": y})
	while _samples.size() > 2 and (_now() - _samples[0]["t"]) > 0.09:
		_samples.pop_front()

func _on_card_interacted(post: PostData, kind: String) -> void:
	Director.apply_engagement(post, kind)

func _on_card_retracted(post: PostData, kind: String) -> void:
	Director.retract_engagement(post, kind)

func _open_comments(post: PostData) -> void:
	_velocity = 0.0                      # freeze the feed behind the view
	if _dragging:
		_end_drag()
	_comment_view.open(post, _player_handle, card_width)

func _on_comment_posted(post: PostData) -> void:
	# Posting IS the comment engagement: the post's authored comment: effects (if
	# any) + the comment's own effects, then refresh that card's visible counts.
	Director.apply_engagement(post, "comment")
	Director.post_player_comment(post)
	for c in _cards_root.get_children():
		var card := c as PostCard
		if card != null and card.post == post:
			card.refresh_counts()
			break

# ── DWELL: the card nearest the viewport center is "being viewed". When focus
#    moves off a card, report how long it was watched. Lingering on a cult post
#    feeds the narrative; flying past it pulls back. (Director gates this to cult.)
func _update_dwell() -> void:
	var vp_center := size.y * 0.5
	var best: PostCard = null
	var best_d := INF
	for c in _cards_root.get_children():
		var card := c as PostCard
		var center_y: float = _cards_root.position.y + card.position.y + card.size.y * 0.5
		var d := absf(center_y - vp_center)
		if d < best_d:
			best_d = d
			best = card
	if best != _focused_card:
		if _focused_card != null and is_instance_valid(_focused_card) and _focused_card.post != null:
			Director.apply_dwell(_focused_card.post, _now() - _focus_start)
		_focused_card = best
		_focus_start = _now()

# ── PULL-TO-REFRESH ─────────────────────────────────────────────────────────
func _update_refresh() -> void:
	var pull := maxf(0.0, -_scroll)
	_refresh_ui.size.x = size.x
	_refresh_ui.position = Vector2(0, 8 + pull * 0.4)
	if _refreshing:
		_refresh_ui.modulate.a = 1.0
		_refresh_ui.text = "refreshing…"
	else:
		_refresh_ui.modulate.a = clampf(pull / pull_refresh_threshold, 0.0, 1.0)
		_refresh_ui.text = "↑ release to refresh" if pull >= pull_refresh_threshold else "↓ pull to refresh"

func _do_refresh() -> void:
	_refreshing = true
	Director.notify_refresh()   # emits refreshed() + a light stinger hook
	await get_tree().create_timer(0.5).timeout
	_refreshing = false

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

# For the tuning HUD.
func debug_state() -> Dictionary:
	if _cards_root == null:
		return {"scroll": 0.0, "velocity": 0.0, "max": 0.0, "content_h": 0.0, "cards": 0, "focus": "-"}
	var focus := "-"
	if _focused_card != null and is_instance_valid(_focused_card) and _focused_card.post != null:
		focus = _focused_card.post.id
	return {"scroll": _scroll, "velocity": _velocity, "max": _max_scroll,
		"content_h": _content_h, "cards": _cards_root.get_child_count(), "focus": focus}
