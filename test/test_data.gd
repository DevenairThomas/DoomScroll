extends Control
## ============================================================================
## CHUNK 1 — DATA LAYER VERIFICATION
## ----------------------------------------------------------------------------
## Run this scene (F5). It loads data/posts.csv through ContentLoader and reports
## exactly what parsed, with PASS/FAIL checks. No feed, no Director, no scroll —
## this chunk proves ONLY that authored content becomes correct PostData objects.
## Confirm the checks are green, then we move to Chunk 2 (the Director).
## ============================================================================

const CSV := "res://data/posts.csv"
const SAMPLE_HANDLE := "@you"

func _ready() -> void:
	var posts := ContentLoader.load_posts(CSV)
	var report := _build_report(posts)
	print(report)          # Output panel
	_show_on_screen(report)  # on-screen, so F5 alone is enough to verify

func _build_report(posts: Array[PostData]) -> String:
	var lines: Array[String] = []
	lines.append("DOOM SCROLL · Chunk 1 — Data Layer")
	lines.append("==================================================")

	# ---- Totals ----
	var cult := posts.filter(func(p): return p.pool == "cult")
	var filler := posts.filter(func(p): return p.pool == "filler")
	lines.append("Parsed %d posts   (cult %d · filler %d)" % [posts.size(), cult.size(), filler.size()])

	# ---- Beat coverage ----
	var beats := {}
	for p in cult:
		if p.beat >= 0:
			beats[p.beat] = int(beats.get(p.beat, 0)) + 1
	var beat_keys := beats.keys()
	beat_keys.sort()
	var beat_str := ""
	for b in beat_keys:
		beat_str += "b%d×%d  " % [b, beats[b]]
	lines.append("Cult beats: " + beat_str)

	# ---- Filler tag tally ----
	var tagcount := {}
	for p in filler:
		for t in p.tags:
			tagcount[t] = int(tagcount.get(t, 0)) + 1
	lines.append("Filler tags: " + str(tagcount))
	lines.append("")

	# ---- CHECKS ----
	lines.append("CHECKS")
	lines.append("--------------------------------------------------")
	lines.append(_check("All 59 posts loaded", posts.size() == 59))
	var all_beats := true
	for b in range(8):
		if not beats.has(b):
			all_beats = false
	lines.append(_check("All 8 cult beats present (0-7)", all_beats))

	var b7 := cult.filter(func(p): return p.beat == 7)
	var has_good := b7.any(func(p): return p.conditions.get("ending", "") == "good")
	var has_neut := b7.any(func(p): return p.conditions.get("ending", "") == "neutral")
	var has_bad := b7.any(func(p): return p.conditions.get("ending", "") == "bad")
	lines.append(_check("B7 branches good/neutral/bad all exist", has_good and has_neut and has_bad))

	# effects DSL parsed into deltas (migrated: share is gone, valence on like/dislike)
	var helper := _find(posts, "fill_help_stranger")
	var eff_ok: bool = false
	if helper:
		var likes := helper.override_for("like")
		var dis := helper.override_for("dislike")
		eff_ok = likes.size() == 1 and likes[0]["stat"] == "align" and likes[0]["value"] == 2.0 \
			and dis.size() == 1 and dis[0]["stat"] == "align" and dis[0]["value"] == -1.0
	lines.append(_check("effects DSL parses (fill_help_stranger like:align+2 dislike:align-1)", eff_ok))

	# negative delta sign (fill_pileon: liking cruelty hurts, disliking it helps)
	var pileon := _find(posts, "fill_pileon")
	var neg_ok: bool = pileon != null and pileon.override_for("like").size() == 1 and pileon.override_for("like")[0]["value"] == -2.0
	lines.append(_check("negative deltas parse (fill_pileon like:align-2)", neg_ok))

	# [handle] token resolves
	var b5 := _find(posts, "cult_b5_dread")
	var tok_ok: bool = b5 != null and ("[handle]" in b5.body) and (not ("[handle]" in b5.resolved_body(SAMPLE_HANDLE))) and (SAMPLE_HANDLE in b5.resolved_body(SAMPLE_HANDLE))
	lines.append(_check("[handle] token resolves (cult_b5_dread)", tok_ok))

	# interactions list parsed
	var seed := _find(posts, "cult_b0_seed")
	var inter_ok: bool = seed != null and seed.interactions.has("like") and seed.interactions.has("report")
	lines.append(_check("interactions list parses (like..report)", inter_ok))

	# blank effects -> empty (now a no-op, NOT a fallback)
	var comedy := _find(posts, "fill_c_microwave")
	var blank_ok: bool = comedy != null and comedy.effects.is_empty()
	lines.append(_check("blank effects -> no-op (fill_c_microwave)", blank_ok))

	# --- post-migration invariants (defaults are gone; catch silent omissions) ---
	var allowed := ["like", "dislike", "comment", "report"]
	var only_four := true
	var no_removed := true
	for p in posts:
		for it in p.interactions:
			if not allowed.has(it):
				only_four = false
		for kind in p.effects.keys():
			if kind == "share" or kind == "save" or kind == "hide":
				no_removed = false
	lines.append(_check("all interactions within {like,dislike,comment,report}", only_four))
	lines.append(_check("no effects reference removed interactions", no_removed))

	# Every cult post that has interactions must feed affinity on something (the trap
	# must exist — with defaults gone, a forgotten effect would be a silent no-op).
	var trap_ok := true
	var trapless: Array[String] = []
	for p in cult:
		if p.interactions.is_empty():
			continue
		var feeds := false
		for kind in p.effects.keys():
			for d in p.effects[kind]:
				if d["stat"] == "aff" and d["value"] > 0.0:
					feeds = true
		if not feeds:
			trap_ok = false
			trapless.append(p.id)
	lines.append(_check("every cult post feeds affinity (trap present)%s"
		% ("" if trap_ok else " — MISSING: " + ", ".join(trapless)), trap_ok))
	lines.append("")

	# ---- SAMPLE DUMP (eyeball a few) ----
	lines.append("SAMPLES")
	lines.append("--------------------------------------------------")
	for sid in ["cult_b2_establish", "fill_help_stranger", "fill_c_dog"]:
		var p := _find(posts, sid)
		if p:
			lines.append(_dump(p))
	return "\n".join(lines)

func _check(label: String, ok: bool) -> String:
	return "  [%s] %s" % ["PASS" if ok else "FAIL", label]

func _find(posts: Array[PostData], id: String) -> PostData:
	for p in posts:
		if p.id == id:
			return p
	return null

func _dump(p: PostData) -> String:
	var eff := ""
	for k in p.effects.keys():
		var parts := []
		for d in p.effects[k]:
			parts.append("%s%+0.0f" % [d["stat"], d["value"]])
		eff += "%s:[%s] " % [k, ", ".join(parts)]
	if eff == "":
		eff = "(inherits defaults)"
	return "• %s  [%s%s]\n    %s — %s\n    \"%s\"\n    interactions: %s\n    effects: %s\n" % [
		p.id, p.pool, ("/beat%d" % p.beat if p.beat >= 0 else ""),
		p.display_name, p.handle,
		p.resolved_body(SAMPLE_HANDLE).replace("\n", " / "),
		", ".join(p.interactions), eff,
	]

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
	label.custom_minimum_size = Vector2(900, 0)
	label.add_theme_font_size_override("normal_font_size", 14)
	label.add_theme_color_override("default_color", Color(0.82, 0.86, 0.82))
	label.text = report
	scroll.add_child(label)
