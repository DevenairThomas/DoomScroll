class_name GamePhone
extends Node3D
## The real 3D integration (Chunk 7). The Feed renders into a SubViewport, painted
## onto the phone's screen; mouse input on the glass is forwarded into the viewport
## (the bridge proven in the spike), and key events are forwarded too so the comment
## view's Left/A back-navigation works. Placeholder slab phone + box room by default;
## your real models drop in via the exports below — no code changes needed:
##
##   phone_scene       your imported phone model (.glb/.gltf). Leave empty = slab.
##   screen_mesh_name  NAME of the MeshInstance3D inside the phone model that is the
##                     screen glass (gets the live feed texture). Wildcards ok
##                     ("*screen*"). Leave empty to auto-detect a mesh named like a
##                     screen; if none is found, every mesh name is printed to the
##                     Output panel so you can see what to type here.
##   screen_size       physical width/height (m) of that screen surface — drives
##                     the touch mapping. Match your model.
##   apartment_scene   your apartment model. Leave empty = dark box room.
##   flip_u/flip_v/swap_uv  orientation fixes, same as the spike.

const VP_SIZE := Vector2i(540, 960)

## Drag UIOverlay here in the Inspector (defaults to the expected path).
@export var screen_path: NodePath = ^"phone/UIOverlay"
@export var run_seed := 3
@export var glow_energy := 1.6

var _camera: Camera3D
var _screen: MeshInstance3D
var _screen_size := Vector2(0.15, 0.2667)   # read from the quad in _ready()
var _subviewport: SubViewport
var _screen_ui: ScreenUI
var _capturing := false

func _ready() -> void:
	Director.reset(run_seed)
	EventEngine.reset()
	EventEngine.event_triggered.connect(func(channel, intensity, payload):
		print("[event] %6.1fs  slot %3d  aff %3.0f  |  %s / %s  %s" 
			% [EventEngine.run_time, Director.slot, Director.affinity, channel, intensity, payload]))

	# ── the screen quad you placed in the editor ──
	_screen = get_node(screen_path) as MeshInstance3D
	assert(_screen != null, "screen_path must point to the UIOverlay MeshInstance3D")
	var quad := _screen.mesh as QuadMesh
	if quad != null:
		_screen_size = quad.size          # touch mapping follows the quad automatically
	else:
		push_warning("[game3d] UIOverlay mesh isn't a QuadMesh; using default screen size %s" % _screen_size)

	# ── offscreen surface the whole 2D game renders into ──
	_subviewport = SubViewport.new()
	_subviewport.size = VP_SIZE
	_subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_subviewport)

	_screen_ui = ScreenUI.new()
	_subviewport.add_child(_screen_ui)
	_screen_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_ui.size = Vector2(VP_SIZE)
	_screen_ui.set_debug(true)

	# ── paint the live feed onto the glass (screens emit light: unshaded) ──
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _subviewport.get_texture()
	_screen.material_override = mat

	_build_environment()
	_build_glow()
	_build_camera()
	print("[game3d] running. F1 toggles the on-glass debug line.")

# ── mood: dark room, screen-tinted glow, camera looking at the phone ──
func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.008, 0.012)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.04, 0.05, 0.07)
	env.ambient_light_energy = 0.5
	we.environment = env
	add_child(we)

func _build_glow() -> void:
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.62, 0.74, 1.0)
	glow.light_energy = glow_energy
	glow.omni_range = 2.8
	glow.position = Vector3(0, 0.05, 0.2)
	add_child(glow)

func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.fov = 46
	add_child(_camera)
	_camera.position = Vector3(0, 0.06, 0.5)
	_camera.look_at(Vector3(0, -0.01, 0), Vector3.UP)
	_camera.current = true

# ── INPUT BRIDGE: glass -> SubViewport pixels; keys forwarded whole ──
func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed and event.keycode == KEY_F1 and not event.echo:
			_screen_ui.set_debug(not _screen_ui._debug.visible)
			return
		_subviewport.push_input(event.duplicate(), true)
		return
	if not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return

	# Camera ray -> the quad's plane.
	var mp := get_viewport().get_mouse_position()
	var from := _camera.project_ray_origin(mp)
	var dir := _camera.project_ray_normal(mp)

	var origin := _screen.global_transform.origin
	var normal := _screen.global_transform.basis.z.normalized()   # QuadMesh faces local +Z
	var denom := dir.dot(normal)
	if absf(denom) < 1e-6:
		return
	var t := (origin - from).dot(normal) / denom
	if t < 0.0:
		return
	var local := _screen.to_local(from + dir * t)

	# Local metres -> UV. A hand-placed QuadMesh has known UVs: no flip/swap needed.
	var u := local.x / _screen_size.x + 0.5
	var v := 0.5 - local.y / _screen_size.y

	# Presses must start ON the glass; motion keeps flowing while held, even if the
	# pointer slides off mid-drag (otherwise long flicks freeze at the screen edge).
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
