extends Control
## ============================================================================
## CHUNK 4 — THE CARD (static render, flat 2D)
## ----------------------------------------------------------------------------
## Renders a few REAL posts as PostCards (no scroll yet) and routes every button
## through the Director. Watch the HUD: clicking Like/Share on the cult card
## raises affinity; clicking the alignment-setter's buttons moves alignment; and
## crucially, HIDE and REPORT on the cult card RAISE affinity too — the report
## trap, visible. This is the card that later drops into the 3D phone.
## ============================================================================

const HANDLE := "@you"
const SHOW_IDS := ["cult_b2_establish", "fill_help_stranger", "fill_c_dog", "fill_pileon"]

var _hud: Label
var _log: Label
var _log_lines: Array[String] = []

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_hud = Label.new()
	_hud.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
	_hud.add_theme_font_size_override("font_size", 16)
	_hud.position = Vector2(16, 10)
	add_child(_hud)

	_log = Label.new()
	_log.add_theme_color_override("font_color", Color(0.55, 0.6, 0.65))
	_log.add_theme_font_size_override("font_size", 12)
	_log.position = Vector2(16, 34)
	add_child(_log)

	# Fresh run so affinity/alignment start from baseline.
	Director.reset(1)

	var posts := ContentLoader.load_dirs(["res://data"])
	var by_id := {}
	for p in posts:
		by_id[p.id] = p

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.position = Vector2(20, 64)
	col.custom_minimum_size.x = 500
	add_child(col)

	for id in SHOW_IDS:
		var p: PostData = by_id.get(id)
		if p == null:
			continue
		var card := PostCard.new()
		card.setup(500.0, HANDLE)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.interacted.connect(_on_interacted)
		col.add_child(card)
		card.bind(p)

	_refresh_hud()

func _on_interacted(p: PostData, kind: String) -> void:
	var aff_before: float = Director.affinity
	var align_before: float = Director.alignment
	Director.apply_engagement(p, kind)
	var d_aff: float = Director.affinity - aff_before
	var d_align: float = Director.alignment - align_before
	var note := ""
	if p.is_cult() and kind == "report":
		note = "   ← TRAP (reporting to escape still feeds the thread)"
	_log_lines.push_front("%s on %s  →  aff %+.0f  align %+.0f%s" % [kind, p.id, d_aff, d_align, note])
	if _log_lines.size() > 8:
		_log_lines.resize(8)
	_refresh_hud()

func _refresh_hud() -> void:
	_hud.text = "affinity: %.0f      alignment: %+.0f" % [Director.affinity, Director.alignment]
	_log.text = "\n".join(_log_lines)
