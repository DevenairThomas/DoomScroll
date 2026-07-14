class_name HollowChurchEvents
extends NarrativeEvents

const AMBIENT_COOLDOWN := 20.0    # min seconds between ambient room events
const REFRESH_COOLDOWN := 10.0    # don't sting every compulsive pull

func on_fact(fact: String, arg: Variant) -> void:
	match fact:
		"narrative_locked":
			fire_once("lock", "stinger", "light", {"reason": "lock"})

		"beat_advanced":
			_on_beat(int(arg["beat"]), arg["post"] as PostData)

		"refreshed":
			fire_cooldown("refresh", REFRESH_COOLDOWN, "stinger", "light", {"reason": "refresh"})

		"run_concluded":
			# Belt-and-braces with the beat-7 path below; the shared fire_once
			# key guarantees the heavy scare can never double-fire.
			if String(arg) == "bad":
				fire_once("finale_room", "room", "heavy", {"reason": "finale"})

func _on_beat(beat: int, post: PostData) -> void:
	match beat:
		3, 4, 5:
			fire("in_feed", "light", {"beat": beat, "post_id": post.id})
		6:
			fire("in_feed", "medium", {"beat": beat, "post_id": post.id})
		7:
			if post != null and post.has_tag("heavy_scare"):
				fire_once("finale_room", "room", "heavy", {"reason": "finale", "post_id": post.id})

## Ambient pressure: from Dread (phase 3) onward, while locked, roll against
## affinity — the deeper in the narrative, the less quiet the apartment. Uses
## global randf(), NOT Director's rng: staging must never consume the seeded
## stream, or scares would perturb deterministic serving.
func tick(_run_time: float) -> void:
	if not Director.locked or Director.phase_index() < 3:
		return
	var chance := Director.affinity / 100.0 * 0.35
	if randf() < chance:
		fire_cooldown("ambient", AMBIENT_COOLDOWN, "room", "light", {"reason": "ambient"})
