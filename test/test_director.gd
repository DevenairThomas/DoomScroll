extends Control
## ============================================================================
## CHUNK 2 — DIRECTOR (run-shape verification)
## ----------------------------------------------------------------------------
## Run this scene (F5). It does a full deterministic 100-slot run with NO UI and
## reports the SHAPE of the run: phase transitions, beat timing, the lock landing
## at slot 20, and the filler% curve narrowing phase-by-phase. PASS/FAIL checks at
## the bottom. Confirm the pacing reads right here before any feed sits on top.
## ============================================================================

const SEED := 20260626   # deterministic so the run is repeatable

var _phase_changes: Array = []      # [{slot, idx, name}]
var _beats: Array = []              # [{slot, beat, id}]
var _lock_slot := -1
var _ending := ""

func _ready() -> void:
	# Record events as they fire, then drive a full run.
	Director.phase_changed.connect(func(idx, n): _phase_changes.append({"slot": Director.slot, "idx": idx, "name": n}))
	Director.beat_advanced.connect(func(b, p): _beats.append({"slot": Director.slot, "beat": b, "id": p.id}))
	Director.narrative_locked.connect(func(_t): _lock_slot = Director.slot)
	Director.run_concluded.connect(func(e): _ending = e)

	Director.reset(SEED)
	var timeline: Array[PostData] = []
	while true:
		var p: PostData = Director.request_next_post()
		if p == null:
			break
		timeline.append(p)

	var report := _build_report(timeline)
	print(report)
	_show_on_screen(report)

func _build_report(timeline: Array[PostData]) -> String:
	var L: Array[String] = []
	L.append("DOOM SCROLL · Chunk 2 — Director run shape   (seed %d)" % SEED)
	L.append("============================================================")
	L.append("Served %d / %d slots" % [timeline.size(), Director.TOTAL_SLOTS])
	L.append("")

	# ---- Timeline strip: one glyph per slot, grouped by phase ----
	#   .  filler        c  narrative-noise (cult, post-lock)
	#   B  story beat    L  lock (Beat 2)
	var beat_slots := {}
	for b in _beats:
		beat_slots[b["slot"]] = b["beat"]
	L.append("Timeline (. filler  c narrative-noise  B beat  L lock):")
	var line := ""
	var last_phase := 0
	for i in timeline.size():
		var s := i + 1
		var ph: int = _phase_of(s)
		if ph != last_phase:
			L.append("  P%d %-12s %s" % [last_phase, Director.PHASE_NAMES[last_phase], line])
			line = ""
			last_phase = ph
		var g := "."
		if s == _lock_slot:
			g = "L"
		elif beat_slots.has(s):
			g = "B"
		elif timeline[i].pool == "cult":
			g = "c"
		line += g
	L.append("  P%d %-12s %s" % [last_phase, Director.PHASE_NAMES[last_phase], line])
	L.append("")

	# ---- Beat timeline ----
	L.append("Beats advanced:")
	for b in _beats:
		var tag := "   ← LOCK" if b["beat"] == 2 else ""
		L.append("  slot %3d  ·  Beat %d  ·  %s%s" % [b["slot"], b["beat"], b["id"], tag])
	L.append("")

	# ---- Observed filler ratio per phase (the narrowing) ----
	L.append("Filler ratio per phase  (observed vs configured):")
	var counts := []
	for i in 5:
		counts.append({"filler": 0, "total": 0})
	for i in timeline.size():
		var ph: int = _phase_of(i + 1)
		counts[ph]["total"] += 1
		if timeline[i].pool == "filler":
			counts[ph]["filler"] += 1
	var observed: Array[float] = []
	for i in 5:
		var c = counts[i]
		var obs: float = (float(c["filler"]) / c["total"]) if c["total"] > 0 else 0.0

		observed.append(obs)
		L.append("  P%d %-12s  observed %3.0f%%   configured %3.0f%%" %
			[i, Director.PHASE_NAMES[i], obs * 100.0, float(Director.filler_pct[i]) * 100.0])
	L.append("")

	# ---- CHECKS ----
	L.append("CHECKS")
	L.append("------------------------------------------------------------")
	L.append(_chk("Served all 100 slots", timeline.size() == 100))

	var seen_beats := {}
	for b in _beats:
		seen_beats[b["beat"]] = true
	var all8 := true
	for n in range(8):
		if not seen_beats.has(n):
			all8 = false
	L.append(_chk("All 8 beats advanced (0-7)", all8))

	var ordered := true
	for i in range(1, _beats.size()):
		if _beats[i]["beat"] < _beats[i - 1]["beat"]:
			ordered = false
	L.append(_chk("Beats advance in order", ordered))

	var lock_beat_is_2 := false
	for b in _beats:
		if b["slot"] == _lock_slot and b["beat"] == 2:
			lock_beat_is_2 = true
	L.append(_chk("Lock fired at slot 20, on Beat 2 (Phase 2 / Lean)",
		_lock_slot == 20 and lock_beat_is_2 and _phase_of(_lock_slot) == 1))

	L.append(_chk("Narrowing visible: P0 filler%% > Finale filler%%", observed[0] > observed[4]))
	L.append(_chk("Run concluded with an ending ('%s')" % _ending, _ending != ""))
	L.append(_chk("Ending matches debug_force_ending ('%s')" % Director.debug_force_ending,
		_ending == Director.debug_force_ending))
	return "\n".join(L)

func _chk(label: String, ok: bool) -> String:
	return "  [%s] %s" % ["PASS" if ok else "FAIL", label]

## Phase of a slot, computed locally from PHASE_BOUNDS so the harness doesn't
## depend on any Director helper beyond the consts every version has.
func _phase_of(s: int) -> int:
	var bounds: Array = Director.PHASE_BOUNDS
	for i in bounds.size():
		if s <= int(bounds[i]):
			return i
	return bounds.size()

func _show_on_screen(report: String) -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.06)
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.anchor_right = 1.0
	scroll.anchor_bottom = 1.0
	scroll.add_theme_constant_override("margin_left", 16)
	add_child(scroll)
	var label := RichTextLabel.new()
	label.bbcode_enabled = false
	label.fit_content = true
	label.scroll_active = false
	label.custom_minimum_size = Vector2(1000, 0)
	label.add_theme_font_size_override("normal_font_size", 13)
	label.add_theme_color_override("default_color", Color(0.82, 0.86, 0.82))
	label.text = report
	scroll.add_child(label)
