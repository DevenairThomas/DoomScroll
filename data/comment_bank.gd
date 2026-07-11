class_name CommentBank
extends RefCounted

var _npc := {}
var _player := {}

func _init(comments: Array = []) -> void:
	for c in comments:
		if c.is_player():
			_player[c.comment_id] = c
		else:
			if not _npc.has(c.comment_id):
				_npc[c.comment_id] = []
			_npc[c.comment_id].append(c)

func has_pool(comment_id: String) -> bool:
	return _npc.has(comment_id) or _player.has(comment_id)

func npc_pool(comment_id: String) -> Array:
	return _npc.get(comment_id, [])

func player_comment(comment_id: String) -> CommentData:
	return _player.get(comment_id, null)
	
func sample_for_post(post: PostData, rng: RandomNumberGenerator) -> Array:
	if post.comment_id == "":
		return []
	var n := post.comment_min
	if post.comment_max > post.comment_min:
		n = post.comment_min + (rng.randi() % (post.comment_max - post.comment_min + 1))
	return sample(post.comment_id, n, rng)

func sample(comment_id: String, count: int, rng: RandomNumberGenerator) -> Array:
	var pool: Array = _npc.get(comment_id, [])
	if count <= 0 or pool.is_empty():
		return []
	if pool.size() <= count:
		return pool.duplicate()
	var idxs: Array = []
	for i in pool.size():
		idxs.append(i)
	# Fisher-Yates with the provided rng
	for i in range(idxs.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = idxs[i]
		idxs[i] = idxs[j]
		idxs[j] = t
	var pick: Array = idxs.slice(0, count)
	pick.sort()
	var out: Array = []
	for i in pick:
		out.append(pool[i])
	return out
