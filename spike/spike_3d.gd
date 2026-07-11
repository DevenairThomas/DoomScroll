extends Node3D

# De-risk 2D to 3D bridge
# Renders a screen into a SubViewport, paints it onto a 3D phone
#	Lights room with it, forwards mouse input


const VP_SIZE := Vector2i(540, 1080)
const SCREEN_SIZE := Vector2(0.15, 0.30)   # metres; aspect (0.5) matches VP_SIZE

@export var flip_u := false    # toggle if the screen is mirrored left/right
@export var flip_v := false    # toggle if the screen is upside-down
@export var swap_uv := false   # toggle if the screen is rotated 90°
@export var screen_energy := 1.0

var _camera: Camera3D
var _screen: MeshInstance3D
var _subviewport: SubViewport
var _capturing := false

func _ready() -> void:
	_build_environment()
	_build_room()
	_build_phone_with_screen()
	_build_light()
	_build_camera()
	print("[spike] running — drag the phone screen to scroll, click Like to tap.")
	print("[spike] mirrored/upside-down/rotated? toggle flip_u / flip_v / swap_uv in the Inspector.")

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.015)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.05, 0.06, 0.08)
	env.ambient_light_energy = 0.6
	we.environment = env
	add_child(we)

func _build_room() -> void:
	var room := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(4, 3, 4)
	room.mesh = box
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.10, 0.10, 0.12)
	m.cull_mode = BaseMaterial3D.CULL_FRONT   # render interior faces (we're inside the box)
	m.roughness = 1.0
	room.material_override = m
	room.position = Vector3(0, 0.4, -0.6)
	add_child(room)

func _build_phone_with_screen() -> void:
	# SubViewport holds the dummy 2D screen.
	_subviewport = SubViewport.new()
	_subviewport.size = VP_SIZE
	_subviewport.transparent_bg = false
	_subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_subviewport.gui_disable_input = false    # we push input in manually
	add_child(_subviewport)

	var screen_ui: Control = preload("res://spike/dummy_screen.gd").new()
	_subviewport.add_child(screen_ui)
	screen_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_ui.size = Vector2(VP_SIZE)

	# Phone body (dark slab) behind the screen.
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(SCREEN_SIZE.x + 0.012, SCREEN_SIZE.y + 0.012, 0.012)
	body.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.02, 0.02, 0.03)
	bmat.roughness = 0.4
	bmat.metallic = 0.3
	body.material_override = bmat
	add_child(body)

	# Screen quad just in front of the body, facing +Z.
	_screen = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = SCREEN_SIZE
	_screen.mesh = q
	_screen.position = Vector3(0, 0, 0.0062)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # a screen is self-lit
	smat.albedo_texture = _subviewport.get_texture()
	_screen.material_override = smat
	add_child(_screen)

func _build_light() -> void:
	# Placeholder for "the screen lights the room" — a real light tinted to the screen.
	var l := OmniLight3D.new()
	l.light_color = Color(0.62, 0.74, 1.0)
	l.light_energy = 1.8 * screen_energy
	l.omni_range = 2.6
	l.position = Vector3(0, 0.05, 0.18)
	add_child(l)

func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.fov = 48
	add_child(_camera)
	_camera.position = Vector3(0, 0.02, 0.52)
	_camera.look_at(Vector3.ZERO, Vector3.UP)
	_camera.current = true

# ---- INPUT BRIDGE: mouse on the 3D screen -> pixels in the SubViewport ----
func _input(event: InputEvent) -> void:
	if _camera == null or _subviewport == null:
		return
	if not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return

	var mp := get_viewport().get_mouse_position()
	var from := _camera.project_ray_origin(mp)
	var dir := _camera.project_ray_normal(mp)

	# Intersect the camera ray with the screen quad's plane.
	var origin := _screen.global_transform.origin
	var normal := _screen.global_transform.basis.z.normalized()
	var denom := dir.dot(normal)
	if absf(denom) < 1e-6:
		return
	var t := (origin - from).dot(normal) / denom
	if t < 0.0:
		return
	var hit := from + dir * t
	var local := _screen.to_local(hit)

	var u := local.x / SCREEN_SIZE.x + 0.5
	var v := 0.5 - local.y / SCREEN_SIZE.y
	if swap_uv:
		var tmp := u
		u = v
		v = tmp
	if flip_u:
		u = 1.0 - u
	if flip_v:
		v = 1.0 - v

	var on := u >= 0.0 and u <= 1.0 and v >= 0.0 and v <= 1.0
	if event is InputEventMouseButton:
		if event.pressed and on:
			_capturing = true
		elif not event.pressed:
			_capturing = false
	if not (on or _capturing):
		return

	var px := Vector2(clampf(u, 0.0, 1.0) * VP_SIZE.x, clampf(v, 0.0, 1.0) * VP_SIZE.y)
	var e := event.duplicate()
	if e is InputEventMouseButton:
		(e as InputEventMouseButton).position = px
		(e as InputEventMouseButton).global_position = px
	elif e is InputEventMouseMotion:
		(e as InputEventMouseMotion).position = px
		(e as InputEventMouseMotion).global_position = px
	_subviewport.push_input(e, true)
