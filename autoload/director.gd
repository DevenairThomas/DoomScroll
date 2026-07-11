extends Node
##  THE DIRECTOR  (autoload name: "Director")
##  ============================================================================
##  ⚠ CHUNK 2 STUB ⚠  The PUBLIC API and SIGNALS below are FINAL — the feed,
##  audio, scares, and debug panel all bind to them. The *serving brain* is a
##  placeholder (fixed beat schedule + filler/noise roll) so we can verify the
##  run's SHAPE in plain text before any UI exists. Milestone 3 swaps the brain
##  (affinity-driven serving, frozen alignment, rolled scares, soft rails)
##  WITHOUT changing anything below.
##  ============================================================================

# ---- SIGNALS (final) -------------------------------------------------------
signal slot_served(slot: int, post: PostData)
signal phase_changed(phase_idx: int, phase_name: String)
signal beat_advanced(beat_idx: int, post: PostData)
signal thread_locked(thread: String)
signal affinity_changed(thread: String, value: float)
signal alignment_changed(value: float)
signal scare_requested(channel: String, intensity: String, payload: Dictionary)
signal run_concluded(ending: String)
signal refreshed()

# ---- TUNABLE KNOBS (debug panel binds to these in M3) ----------------------
const TOTAL_SLOTS := 100
const THREAD := "hollow_church"
const PHASE_BOUNDS := [12, 34, 60, 84]                        # slot upper bounds of phases 0..3
const PHASE_NAMES := ["Calibration", "Lean", "Escalation", "Dread", "Finale"]
@export var filler_pct: Array = [0.85, 0.72, 0.60, 0.48, 0.35]
## Folders scanned (recursively) for content CSVs. Add a path here if a thread
## folder lives outside res://data — no code change needed.
@export var content_roots: Array[String] = ["res://data"]
## 0 = randomize each run. Non-zero = deterministic (used by tests / repro).
@export var rng_seed: int = 0
## Debug: force which ending B7 resolves to until M3 derives it from alignment.
@export_enum("bad", "neutral", "good") var debug_force_ending := "bad"

## STUB pacing only. Lock = Beat 2, placed EARLY IN PHASE 2 (Lean) per design.
## M3 makes these emergent from affinity + cooldowns (slot 20 becomes a failsafe).
const BEAT_SCHEDULE := {2: 0, 14: 1, 20: 2, 40: 3, 55: 4, 68: 5, 82: 6, 95: 7}

# ---- RUN STATE -------------------------------------------------------------
var served: Array[PostData] = []   # append-only timeline; the Feed virtualizes over this
var slot := 0
var current_beat := -1
var locked := false
var affinity := 0.0
var alignment := -2.0

var _phase := -1
var _concluded := false
var _all: Array[PostData] = []
var _by_beat := {}                 # int -> Array[PostData]
var _filler: Array[PostData] = []
var _filler_weight_total := 0.0
var _revealed_beats: Array = []
var interaction_log: Array = []   # {slot, post_id, kind, engaged, time}
var _fx_applied := {}             # "post_id|kind" -> true (effects fired once)
var _rng := RandomNumberGenerator.new()
var comment_bank: CommentBank = null

func _ready() -> void:
	if rng_seed != 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()
	_load_content()

func _load_content() -> void:
	_all = ContentLoader.load_dirs(content_roots)
	comment_bank = CommentBank.new(ContentLoader.load_comment_dirs(content_roots))
	_by_beat.clear()
	_filler.clear()
	_filler_weight_total = 0.0
	for p in _all:
		if p.pool == "cult" and p.beat >= 0:
			if not _by_beat.has(p.beat):
				_by_beat[p.beat] = []
			_by_beat[p.beat].append(p)
		elif p.pool == "filler":
			_filler.append(p)
			_filler_weight_total += p.weight
	print("[Director] loaded %d posts (%d filler, %d beats) from %s"
		% [_all.size(), _filler.size(), _by_beat.size(), str(content_roots)])

## Start a fresh run. seed >= 0 makes it deterministic (roguelite re-run / tests).
func reset(seed: int = -1) -> void:
	served.clear()
	slot = 0
	current_beat = -1
	locked = false
	affinity = 0.0
	alignment = -2.0
	_phase = -1
	_concluded = false
	_revealed_beats.clear()
	interaction_log.clear()
	_fx_applied.clear()
	if seed >= 0:
		_rng.seed = seed
	if _all.is_empty():
		_load_content()

# ---- PULL API (final) ------------------------------------------------------
## Feed calls this when it needs another card. Returns null when the run is over.
func request_next_post() -> PostData:
	if slot >= TOTAL_SLOTS:
		if not _concluded:
			_conclude()
		return null

	slot += 1
	_update_phase()

	var post: PostData = null
	if BEAT_SCHEDULE.has(slot):
		post = _pick_beat(int(BEAT_SCHEDULE[slot]))

	if post == null:
		var fp: float = filler_pct[_phase]
		if locked and not _revealed_beats.is_empty() and _rng.randf() > fp:
			post = _pick_thread_noise()
		if post == null:
			post = _pick_filler()

	served.append(post)
	emit_signal("slot_served", slot, post)
	if slot >= TOTAL_SLOTS:
		_conclude()
	return post

# ---- ENGAGEMENT API (final; stub applies deltas, doesn't yet steer serving) -
## Engagement effects apply ONCE per post+kind: toggling off and back on doesn't
## re-apply (the algorithm saw you; it doesn't unsee, and there's nothing to farm).
## Every on/off event is logged in interaction_log for later use.
func apply_engagement(post: PostData, kind: String) -> void:
	if post == null:
		return
	_log_interaction(post, kind, true)
	var key := "%s|%s" % [post.id, kind]
	if _fx_applied.has(key):
		return
	_fx_applied[key] = true
	for d in _resolve_deltas(post, kind):
		_apply_delta(d["stat"], d["value"])

## The player un-selected an interaction. Visible state only — effects are NOT
## reversed. Logged for later (the Director may care that you took a like back).
func retract_engagement(post: PostData, kind: String) -> void:
	if post == null:
		return
	_log_interaction(post, kind, false)

func _log_interaction(post: PostData, kind: String, engaged: bool) -> void:
	interaction_log.append({
		"slot": slot, "post_id": post.id, "kind": kind, "engaged": engaged,
		"time": Time.get_ticks_msec() / 1000.0,
	})

## Dwell is the ONE automatic, non-authored signal: attention itself feeds the
## thread. Lingering on a cult post deepens it; fast-scrolling past pulls back a
## little. (Only counts on cult posts.)
func apply_dwell(post: PostData, seconds: float) -> void:
	if post == null or not post.is_cult():
		return
	if seconds > 3.0:
		_apply_delta("aff", 1.0)       # linger (scrolling past no longer subtracts)

func notify_refresh() -> void:
	emit_signal("refreshed")
	emit_signal("scare_requested", "stinger", "light", {"reason": "refresh"})

# ---- DEBUG JIG (final) -----------------------------------------------------
func force_beat(n: int) -> void:
	var p := _pick_beat(n)
	if p != null:
		slot += 1
		served.append(p)
		emit_signal("slot_served", slot, p)

func jump_phase(idx: int) -> void:
	idx = clampi(idx, 0, PHASE_BOUNDS.size())
	slot = 0 if idx == 0 else int(PHASE_BOUNDS[idx - 1])
	_update_phase()

# ---- INTERNALS -------------------------------------------------------------
## No global defaults. A post's authored `effects` are the single source of truth;
## an interaction with no authored effect does nothing. (The report trap, the
## engagement weights — all live in the content's effects column now.)
func _resolve_deltas(post: PostData, kind: String) -> Array:
	return post.override_for(kind)

func _apply_delta(stat: String, value: float) -> void:
	match stat:
		"aff":
			affinity = clampf(affinity + value, 0.0, 100.0)
			emit_signal("affinity_changed", THREAD, affinity)
		"align":
			alignment = clampf(alignment + value, -10.0, 10.0)
			emit_signal("alignment_changed", alignment)

func _update_phase() -> void:
	var p := PHASE_BOUNDS.size()
	for i in PHASE_BOUNDS.size():
		if slot <= int(PHASE_BOUNDS[i]):
			p = i
			break
	if p != _phase:
		_phase = p
		emit_signal("phase_changed", _phase, PHASE_NAMES[_phase])

func _pick_beat(beat_idx: int) -> PostData:
	if not _by_beat.has(beat_idx):
		return null
	var pool: Array = _by_beat[beat_idx]
	if pool.is_empty():
		return null

	var chosen: PostData
	if beat_idx == 7:
		var want := debug_force_ending
		var matches := pool.filter(func(p): return p.conditions.get("ending", "") == want)
		chosen = matches[_rng.randi() % matches.size()] if not matches.is_empty() else pool[0]
	else:
		chosen = pool[_rng.randi() % pool.size()]

	current_beat = beat_idx
	if not _revealed_beats.has(beat_idx):
		_revealed_beats.append(beat_idx)
	emit_signal("beat_advanced", beat_idx, chosen)

	if beat_idx == 2 and not locked:
		locked = true
		emit_signal("thread_locked", THREAD)
		emit_signal("scare_requested", "stinger", "light", {"reason": "lock"})
	if beat_idx >= 3:
		emit_signal("scare_requested", "in_feed", "light", {"reason": "beat_%d" % beat_idx})
	if beat_idx == 7 and chosen.has_tag("heavy_scare"):
		emit_signal("scare_requested", "room", "heavy", {"reason": "finale"})
	return chosen

func _pick_thread_noise() -> PostData:
	var b: int = _revealed_beats[_rng.randi() % _revealed_beats.size()]
	var pool: Array = _by_beat.get(b, [])
	return pool[_rng.randi() % pool.size()] if not pool.is_empty() else null

func _pick_filler() -> PostData:
	if _filler.is_empty():
		return null
	var r := _rng.randf() * _filler_weight_total
	for p in _filler:
		r -= p.weight
		if r <= 0.0:
			return p
	return _filler[_filler.size() - 1]

func _conclude() -> void:
	if _concluded:
		return
	_concluded = true
	emit_signal("run_concluded", debug_force_ending)  # M3: derive from locked alignment

# ---- COMMENT SECTION API (final) -------------------------------------------
## The NPC chorus to render for a post (sampled within its comment_range).
func comments_for(post: PostData) -> Array:
	return comment_bank.sample_for_post(post, _rng) if comment_bank else []

## The single prebaked comment the player may post for this post (or null).
func player_comment_for(post: PostData) -> CommentData:
	if comment_bank == null or post.comment_id == "":
		return null
	return comment_bank.player_comment(post.comment_id)

## Posting the prebaked comment: apply its effects + bump the visible count.
func post_player_comment(post: PostData) -> void:
	var pc := player_comment_for(post)
	if pc == null:
		return
	for d in pc.effects:
		_apply_delta(d["stat"], d["value"])
	post.comments += 1

# ---- READ HELPERS (debug panel) --------------------------------------------
func phase_index() -> int: return _phase
func phase_name() -> String: return PHASE_NAMES[_phase] if _phase >= 0 else "—"
func current_filler_pct() -> float: return filler_pct[_phase] if _phase >= 0 else float(filler_pct[0])
func phase_of_slot(s: int) -> int:
	for i in PHASE_BOUNDS.size():
		if s <= int(PHASE_BOUNDS[i]):
			return i
	return PHASE_BOUNDS.size()
