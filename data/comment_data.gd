class_name CommentData
extends Resource

@export var comment_id: String = ""
@export var role: String = "npc"
@export var handle: String = ""
@export var display_name: String = ""
@export var text: String = ""
@export var effects: Array = []

func is_player() -> bool:
	return role == "player"

func resolved_text(player_handle: String) -> String:
	return text.replace("[handle]", player_handle)
