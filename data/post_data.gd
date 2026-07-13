class_name PostData
extends Resource

# One social-feed post
# Parsed by ContentLoader into this resource
# Fields map 1:1 except 'interactions', 'effects', 'conditions', and 'tags' are parsed from strings into data

@export var id: String = ""
@export var pool: String = "filler"
@export var beat: int = -1
@export var type: String = "text"
@export var handle: String = ""
@export var display_name: String = ""
@export var body: String = ""
@export var image: String = ""
@export var interactions: PackedStringArray = []
@export var effects: Dictionary = {}
@export var conditions: Dictionary = {}
@export var weight: float = 1.0
@export var tags: PackedStringArray = []

# --- comment section + visible counts ---
@export var comment_id: String = ""
@export var comment_min: int = 0
@export var comment_max: int = 0
@export var likes: int = 0
@export var dislikes: int = 0
@export var comments: int = 0

func has_tag(t: String) -> bool:
	return tags.has(t)

func override_for(interaction: String) -> Array:
	return effects.get(interaction, [])
	
func is_cult() -> bool:
	return pool == "cult"

func resolved_body(player_handle: String) -> String:
	return body.replace("[handle]", player_handle)
