extends Node

func on_fact(fact: String, arg: Variant) -> void:
	match fact:
		"thread_locked":
			fire("stinger", "light", {"reason": "lock"})
		"beat_advanced":
			match int(arg):
				3, 4, 5: fire("in_feed", "light", {"beat": arg})
                6:       fire("in_feed", "medium", {"beat": arg})
                7:       if Director.alignment <= -3: fire("room", "heavy", {"reason": "finale"})
		"refreshed":
            if Director.phase_index() >= 3: fire("stinger", "light", {"reason": "refresh"})
