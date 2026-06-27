class_name ContentLoader
extends RefCounted

# Parses data/posts.csv into an Array[PostData]
# Columns:
# id | pool | beat | type | handle | display_name | body | image | interactions | effects | conditions | weight | tags
# body: plain text. \n for line break. [handle] is replaced at display time with players handle
# interactions : like,comment,share,hide,report
# effects: override grammar. Leave BLANK to inherit the Director's default deltas
# 	Syntax: <interaction>:<stat><±N>[,<stat><±N>] ; <interaction>:...
# stats: aff (affinity toward posts thread), align (ending alignment)
#	e.g like:align+2; share:align+3, aff+1
# conditions: OPTIONAL eligibility, key:value pairs separated by ;
#	e.g min_phase:2; ending:good
# tags: comma list,
#	e.g comedy / align_pos / align_neg / cult_nudge / ambiguous_cult

const REQUIRED_COLS := ["id","pool","beat","type","handle","display_name","body","image","interactions","effects","conditions","weight","tags"]

static func load_posts(path: String) -> Array[PostData]:
	var posts: Array[PostData] = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("ContentLoader: cannot open %s" % path)
		return posts
		
	var header := f.get_csv_line()
	var col := {}
	for i in header.size():
		col[header[i].strip_edges()] = i
		
	for c in REQUIRED_COLS:
		if not col.has(c):
			push_warning("ContentLoader: missing column '%s' in %s" % [c, path])
			
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() == 0 or (row.size() == 1 and row[0].strip_edges() == ""):
			continue
		var p := _row_to_post(row, col)
		if p != null and p.id != "":
			posts.append(p)
	f.close()
	return posts
		
static func _field(row: PackedStringArray, col: Dictionary, name: String) -> String:
	if not col.has(name):
		return ""
	var i: int = col[name]
	if i >= row.size():
		return ""
	return row[i]

static func _row_to_post(row: PackedStringArray, col: Dictionary) -> PostData:
	var p := PostData.new()
	p.id = _field(row, col, "id").strip_edges()
	p.pool = _field(row, col, "pool").strip_edges()
	if p.pool == "":
		p.pool = "filler"
		
	var beat_s := _field(row, col, "beat").strip_edges()
	p.beat = int(beat_s) if beat_s.is_valid_int() else -1
	
	p.type = _field(row, col, "type").strip_edges()
	if p.type == "":
		p.type = "text"
	p.handle = _field(row, col, "handle").strip_edges()
	p.display_name = _field(row, col, "display_name").strip_edges()
	p.body = _field(row, col, "body").replace("\\n","\n")
	p.image = _field(row, col, "image").strip_edges()
	
	p.interactions = _split_list(_field(row, col, "interactions"))
	p.effects = _parse_effects(_field(row, col, "effects"))
	p.conditions = _parse_conditions(_field(row, col, "conditions"))
	
	var w := _field(row, col, "weight").strip_edges()
	p.weight = float(w) if w.is_valid_float() else 1.0
	if p.weight <= 0.0:
		p.weight = 1.0
	
	p.tags = _split_list(_field(row, col, "tags"))
	return p
	
static func _split_list(s: String) -> PackedStringArray:
	var out := PackedStringArray()
	for part in s.split(",", false):
		var t := part.strip_edges()
		if t != "":
			out.append(t)
	return out
	
static func _parse_effects(s: String) -> Dictionary:
	var d := {}
	s = s.strip_edges()
	if s == "":
		return d
	for clause in s.split(";", false):
		var c := clause.strip_edges()
		if c == "":
			continue
		var kv := c.split(":", false)
		if kv.size() != 2:
			push_warning("ContentLoader: bad effects clause '%s'" % c)
			continue
		var interaction := kv[0].strip_edges()
		var deltas: Array = []
		for part in kv[1].split(",", false):
			var delta := _parse_delta(part.strip_edges())
			if not delta.is_empty():
				deltas.append(delta)
		if interaction != "":
			d[interaction] = deltas
	return d
	
static func _parse_delta(part: String) -> Dictionary:
	for i in part.length():
		var ch := part[i]
		if ch == "+" or ch == "-":
			var stat := part.substr(0,i).strip_edges()
			var val := float(part.substr(i))
			if stat == "":
				return {}
			return {"stat": stat, "value": val}
	push_warning("ContentLoader: bad delta '%s'" % part)
	return {}
	
static func _parse_conditions(s: String) -> Dictionary:
	var d := {}
	s = s.strip_edges()
	if s == "":
		return d
	for clause in s.split(";", false):
		var kv := clause.strip_edges().split(":", false)
		if kv.size() == 2:
			d[kv[0].strip_edges()] = kv[1].strip_edges()
	return d
	
