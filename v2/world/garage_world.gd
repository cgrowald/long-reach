extends Node3D
## The v2 garage in 3D (docs/CONNECTED_LOOP.md section 7): loads art/garage_v3.glb, gives it its surface looks
## (kind_look.gd) and a light in every lamp bulb, and lets you walk it in first person (a capsule that bumps into
## walls and furniture). The centre of the view picks a station within reach; using one glides the camera to that
## station's close-up (lean), and back again (unlean).
## Stations are the empties St_<id> in the .glb (every mesh under one belongs to it); data/v2/stations.json holds
## their close-ups in Blender coords; b2g() converts.

signal lean_finished

const Content := preload("res://v2/sim/content.gd")
const Crafting := preload("res://v2/sim/crafting.gd")
const KindLook := preload("res://v2/world/kind_look.gd")
const GarageBoards := preload("res://v2/world/garage_boards.gd")
const Footsteps := preload("res://v2/world/footsteps.gd")
const GLB := "res://art/garage_v3.glb"
const Outline := preload("res://v2/world/outline.gd")
const DITHER := preload("res://v2/world/dither.gdshader")

const EYE := 1.62                # eye height (m)
const SPEED := 2.4               # walking speed (m/s)
const REACH := 2.3               # how far away you can use a station from (m)
const RADIUS := 0.25
const SEW_STAGES := ["Sew_Starter", "Sew_Improved", "Sew_Upgraded"]
const TITLE_SPOT := [-2.6, -3.9, 1.75]
const TITLE_LOOK := [0.6, 2.0, 1.0]

var camera: Camera3D
var player: CharacterBody3D
var boards                       # GarageBoards: the TONIGHT board and the station signs
var aim_point := Vector3.ZERO    # where the centre of the view last hit a station
var leaning := ""                # station id we're leaned into, or ""
var hovered := ""
var marked := ""                 # a station the TONIGHT board pointed you at
var look_sensitivity := 1.0
var base_fov := 70.0
var title_mode := false          # slow drift for the title screen
var walk_enabled := false        # the garage turns walking on when no screen or menu is up
var move_override := Vector2.ZERO   # tests: walk without keys (x = strafe right, y = forward)
# Face-lift F5 (docs/FACELIFT.md): THE DIORAMA. No walking: the garage is a cut-away model seen from above at an
# angle. Q/E turn it, the wheel zooms, the mouse points, a click uses. The ceiling and the walls nearest you
# hide so you look in; leaning into a station still glides the camera in close.
var diorama := true
var orb_yaw := 0.55
var orb_pitch := deg_to_rad(50.0)
var orb_dist := 9.8
var _orb_yaw_to := 0.55
var _orb_dist_to := 9.8
var _cut_walls := {}             # wall node -> outward normal (Godot xz)
var _cut_top: Array = []         # the ceiling and its beams: always hidden in the diorama

var _stations: Dictionary = {}   # id -> station def (not hidden)
var _meshes: Dictionary = {}     # station id -> Array[MeshInstance3D]
var _body_station: Dictionary = {}   # StaticBody3D -> station id ("" = the room)
var _stage_shapes: Dictionary = {}   # sewing stage name -> Array[CollisionShape3D]
var _stage_nodes: Dictionary = {}    # sewing stage name -> Node3D
var _yaw := 0.0
var _pitch := 0.0
var _guide_t := 0.0              # > 0 while the view turns to a marked station
var _guide_yaw := 0.0
var _guide_pitch := 0.0
var _mark_t := 0.0
var _lean_t := 0.0               # 0 = walking, 1 = leaned in
var _lean_dir := 0
var _lean_from := Transform3D()
var _lean_to := Transform3D()
var _bob := 0.0
var _stride := 0.0
var _soft_floor: Array = []      # rugs and mats (Blender rects): carpet footsteps
var _steps                       # Footsteps (v2/world/footsteps.gd)
var _trauma := 0.0
var _time := 0.0
var _post: ShaderMaterial
var _hover_mat: StandardMaterial3D
var _mark_mat: StandardMaterial3D
var _bench_lights := {}          # station id -> [SpotLight3D]: the bench's own lamp, bright while you work there


static func b2g(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[2]), -float(a[1]))


func setup() -> void:
	var data := Content.stations()
	_soft_floor = data.get("soft_floor", [])
	for s in data.get("stations", []):
		if not s.get("hidden", false):
			_stations[s["id"]] = s
	var scene: PackedScene = load(GLB)
	var garage := scene.instantiate()
	add_child(garage)
	KindLook.apply(garage)
	_environment()
	_cut_setup(garage)
	_bodies(garage)
	_bulbs(garage)
	boards = GarageBoards.new()
	add_child(boards)
	boards.setup(_stations)
	_player(data)
	camera = Camera3D.new()
	camera.near = 0.03
	camera.far = 40.0
	add_child(camera)
	_post_quad()
	_hover_mat = StandardMaterial3D.new()
	_hover_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hover_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_hover_mat.albedo_color = Color(0.16, 0.11, 0.05)
	_mark_mat = _hover_mat.duplicate() as StandardMaterial3D
	_process(0.0)


# ------------------------------------------------------------------ look

func _environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.01, 0.025)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# B4 (concepts 01, 02): a warm amber room you want to be in. Warm fill everywhere, pools under every lamp,
	# cool night blue only at the windows and under the roller door, the kitchen's glow at the house door.
	e.ambient_light_color = Color(0.62, 0.46, 0.32)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.25
	e.glow_enabled = true
	e.glow_intensity = 0.7
	e.glow_bloom = 0.08
	e.fog_enabled = true
	e.fog_light_color = Color(0.2, 0.12, 0.07)
	e.fog_density = 0.012
	if diorama and not title_mode:   # face-lift: a lit model on a dark table, no haze between you and it
		e.background_color = Color(0.05, 0.07, 0.08)
		e.fog_enabled = false
		e.ambient_light_energy = 0.85
		e.tonemap_exposure = 1.45
		var key := DirectionalLight3D.new()       # one soft moon-ish key so the cut walls read as shapes
		key.light_color = Color(0.85, 0.82, 0.95)
		key.light_energy = 0.35
		key.rotation = Vector3(deg_to_rad(-60), deg_to_rad(35), 0)
		key.shadow_enabled = true
		add_child(key)
	env.environment = e
	add_child(env)
	_omni(Color(1.0, 0.66, 0.36), 2.2, 3.6, [-3.75, -4.2, 1.3], true)     # the kitchen through the house door
	_omni(Color(0.4, 0.55, 0.95), 0.45, 1.6, [-3.7, 0.0, 2.0])             # night through the windows
	_omni(Color(0.4, 0.55, 0.95), 0.45, 1.6, [-3.7, 2.6, 2.0])
	_omni(Color(0.45, 0.6, 1.0), 0.6, 1.3, [0.0, 4.7, 0.1])              # the street under the roller door
	_omni(Color(1.0, 0.7, 0.42), 0.8, 4.5, [0.0, -2.0, 1.4])              # warm fill for the walk-in half
	_omni(Color(0.6, 0.85, 1.0), 0.5, 1.4, [3.3, 4.0, 1.0])               # the CRT's glow


func _omni(col: Color, energy: float, rng: float, at: Array, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.1
	l.shadow_enabled = shadow
	l.position = b2g(at)
	add_child(l)
	return l


## A light in every lamp bulb (art/src/make_garage_v3.py names them *Hang_Bulb* / *Lamp_Bulb*). The light is a
## child of the bulb, so it hides with the bulb (the sewing table's stages). A desk lamp on a bench also gets a
## spot onto the bench's work point: dim while you walk, a bright pool while you work there.
func _bulbs(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var nm := str(m.name)
		var hang := nm.contains("Hang_Bulb")
		if not hang and not nm.contains("Lamp_Bulb"):
			continue
		var l := OmniLight3D.new()       # the glow around the bulb itself
		l.light_color = Color(1.0, 0.74, 0.46)
		l.light_energy = 0.6 if hang else 0.7
		l.omni_range = 1.4 if hang else 1.2
		l.omni_attenuation = 1.0
		m.add_child(l)
		if hang:                         # a shaded lamp throws its light down: a warm pool, a dark ceiling
			var pool := SpotLight3D.new()
			pool.light_color = Color(1.0, 0.72, 0.44)
			pool.light_energy = 5.0
			pool.spot_range = 4.6
			pool.spot_angle = 62.0
			pool.spot_attenuation = 0.8
			pool.shadow_enabled = true
			m.add_child(pool)
			pool.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2), m.global_position)
		var id := _station_of(m)
		if hang or id == "" or not _stations[id].has("work"):
			continue
		var spot := SpotLight3D.new()
		spot.light_color = Color(1.0, 0.64, 0.32)
		spot.light_energy = LAMP_IDLE
		spot.spot_range = 1.8
		spot.spot_angle = 55.0
		spot.spot_attenuation = 0.9
		spot.shadow_enabled = true
		m.add_child(spot)
		var at := m.global_position
		var target := b2g(_stations[id]["work"])
		if not at.is_equal_approx(target):
			spot.look_at_from_position(at, target, Vector3.UP if absf((target - at).normalized().y) < 0.99 else Vector3.FORWARD)
		if not _bench_lights.has(id):
			_bench_lights[id] = []
		_bench_lights[id].append(spot)


func _post_quad() -> void:
	var q := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1, 1)
	q.mesh = mesh
	_post = ShaderMaterial.new()
	_post.shader = DITHER
	_post.set_shader_parameter("shadow_tint", Vector3(0.07, 0.045, 0.02))    # warm shadows, not bruise purple (B4)
	_post.set_shader_parameter("vignette", 0.4)
	if diorama:                      # face-lift: sharp, no banding or dither (the shader still does flash/darken)
		_post.set_shader_parameter("levels", 256.0)
		_post.set_shader_parameter("dither_amount", 0.0)
		_post.set_shader_parameter("vignette", 0.25)
	q.material_override = _post
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = Vector3(0, 0, -0.5)
	camera.add_child(q)
	if diorama:
		Outline.attach(camera, 0.7)      # face-lift: ink lines round every shape


func set_flash(x: float) -> void:
	_post.set_shader_parameter("flash", x)


func set_darken(x: float) -> void:
	_post.set_shader_parameter("darken", x)


func shake(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


# ------------------------------------------------------------------ stations, collision, picking

## The station a mesh belongs to: a prefix in a station's "objects" wins, else the nearest St_<id> above it.
func _station_of(m: Node) -> String:
	var nm := str(m.name)
	for id in _stations:
		for prefix in _stations[id].get("objects", []):
			if nm.begins_with(prefix):
				return id
	var n := m.get_parent()
	while n != null and n != self:
		var pn := str(n.name)
		if pn.begins_with("St_"):
			var id := pn.substr(3)
			if _stations.has(id):
				return id
		n = n.get_parent()
	return ""


func _stage_of(m: Node) -> String:
	var n := m.get_parent()
	while n != null and n != self:
		if SEW_STAGES.has(str(n.name)):
			return str(n.name)
		n = n.get_parent()
	return ""


## One StaticBody3D per station (and one for the room) with a box per mesh: you bump into them, and the view's
## ray picks them. Flat things on the floor (rugs, mats) and things up near the ceiling get no box.
func _bodies(root: Node) -> void:
	var room := _body("")
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	room.add_child(floor_shape)
	var by_id := {"": room}
	for node in SEW_STAGES:
		_stage_shapes[node] = []
		_stage_nodes[node] = root.find_child(node, true, false)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var id := _station_of(m)
		if id != "":
			if not _meshes.has(id):
				_meshes[id] = []
			_meshes[id].append(m)
		var gt := m.global_transform
		var aabb := m.get_aabb()
		var world_box := gt * aabb
		if world_box.end.y < 0.06 or world_box.position.y > 1.9:
			continue
		if not by_id.has(id):
			by_id[id] = _body(id)
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = (aabb.size * gt.basis.get_scale()).max(Vector3(0.04, 0.04, 0.04))
		shape.shape = b
		shape.transform = Transform3D(gt.basis.orthonormalized(), gt * aabb.get_center())
		(by_id[id] as StaticBody3D).add_child(shape)
		var stage := _stage_of(m)
		if stage != "":
			_stage_shapes[stage].append(shape)


func _body(id: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	_body_station[body] = id
	return body


## Show the sewing table's stage you've earned (Crafting.bench_stage), and only its boxes collide.
func refresh_stages(state) -> void:
	var stage := Crafting.bench_stage(state, "armor") if state != null else 0
	for i in SEW_STAGES.size():
		var on := i == stage
		var n: Node3D = _stage_nodes.get(SEW_STAGES[i])
		if n:
			n.visible = on
		for s in _stage_shapes[SEW_STAGES[i]]:
			(s as CollisionShape3D).disabled = not on


func sew_stage_visible() -> String:
	for nm in SEW_STAGES:
		var n: Node3D = _stage_nodes.get(nm)
		if n and n.visible:
			return nm
	return ""


## The station in the centre of the view, within reach, or "".
func aim() -> String:
	if camera == null:
		return ""
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * REACH
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return ""
	aim_point = hit["position"]
	return _body_station.get(hit["collider"], "")


func set_hover(id: String) -> void:
	if id == hovered:
		return
	var old := hovered
	hovered = id
	_paint(old)
	_paint(id)


func _paint(id: String) -> void:
	if id == "":
		return
	var mat: Material = null
	if id == hovered:
		mat = _hover_mat
	elif id == marked:
		mat = _mark_mat
	for m in _meshes.get(id, []):
		(m as MeshInstance3D).material_overlay = mat


## The TONIGHT board sent you to a station: turn the view to it and make it glow until you use it.
func guide_to(id: String) -> void:
	if not _stations.has(id):
		return
	var old := marked
	marked = id
	_paint(old)
	_paint(id)
	_mark_t = 0.0
	var d := station_center(id) - _eye_pos()
	_guide_yaw = _yaw + wrapf(atan2(-d.x, -d.z) - _yaw, -PI, PI)
	_guide_pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.2, 1.2)
	_guide_t = 0.6


func clear_mark() -> void:
	var old := marked
	marked = ""
	_paint(old)


func station_center(id: String) -> Vector3:
	var ms: Array = _meshes.get(id, [])
	var c := Vector3.ZERO
	var n := 0
	for m in ms:
		var mi := m as MeshInstance3D
		if not mi.is_visible_in_tree():
			continue
		c += mi.global_transform * mi.get_aabb().get_center()
		n += 1
	if n == 0:
		return b2g(_stations.get(id, {}).get("look", [0, 0, 1]))
	return c / n


## Screen position (viewport pixels) of a station's centre, for labels.
func station_screen_pos(id: String) -> Vector2:
	if not _meshes.has(id):
		return Vector2(-100, -100)
	var c := station_center(id)
	if camera.is_position_behind(c):
		return Vector2(-100, -100)
	return camera.unproject_position(c)


## Show or hide every garage mesh whose name starts with prefix.
func set_prefix_visible(prefix: String, on: bool) -> void:
	for n in find_children(prefix + "*", "MeshInstance3D", true, false):
		(n as Node3D).visible = on


# ------------------------------------------------------------------ walking

func _player(data: Dictionary) -> void:
	player = CharacterBody3D.new()
	player.collision_layer = 2
	player.collision_mask = 1
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = 1.75
	shape.shape = cap
	shape.position = Vector3(0, 0.875, 0)
	player.add_child(shape)
	add_child(player)
	_steps = Footsteps.new()
	add_child(_steps)
	if title_mode:
		return
	player.global_position = b2g(data.get("spawn", [-3.0, -4.2, 0.0]))
	face_point(b2g(data.get("spawn_look", [0, 2, 1.2])))


## Put the player somewhere (Blender coords) facing a point (tests, after an op).
func place(at_b: Array, look_b: Array) -> void:
	player.global_position = b2g(at_b)
	player.velocity = Vector3.ZERO
	face_point(b2g(look_b))


func face_point(p: Vector3) -> void:
	var d := p - _eye_pos()
	_yaw = atan2(-d.x, -d.z)
	_pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.4, 1.4)


## Mouse look (relative motion in window pixels).
func look(rel: Vector2) -> void:
	var k := 0.0024 * look_sensitivity
	_yaw -= rel.x * k
	_pitch = clampf(_pitch - rel.y * k, deg_to_rad(-80.0), deg_to_rad(80.0))
	_guide_t = 0.0


func _eye_pos() -> Vector3:
	if player == null:
		return Vector3(0, EYE, 0)
	return player.global_position + Vector3(0, EYE, 0)


func _eye_transform() -> Transform3D:
	if title_mode:
		var p := b2g(TITLE_SPOT)
		var d := b2g(TITLE_LOOK) - p
		var yaw := atan2(-d.x, -d.z) + sin(_time * 0.06) * 0.55
		var pitch := atan2(d.y, Vector2(d.x, d.z).length())
		return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), p)
	if diorama:
		return _orbit_transform()
	var basis := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	var bob := Vector3(0, sin(_bob * 2.0) * 0.018 + sin(_time * 0.9) * 0.004, 0)
	return Transform3D(basis, _eye_pos() + bob)


func _physics_process(delta: float) -> void:
	if player == null or title_mode or diorama:
		return
	var input := move_override
	if input == Vector2.ZERO and walk_enabled and leaning == "" and _lean_dir == 0:
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			input.y += 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			input.y -= 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			input.x += 1.0
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			input.x -= 1.0
	if leaning != "" or _lean_dir != 0:
		input = Vector2.ZERO
	input = input.limit_length(1.0)
	var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var want := (fwd * input.y + right * input.x) * SPEED
	var k := 1.0 - exp(-(12.0 if input != Vector2.ZERO else 16.0) * delta)
	player.velocity.x = lerpf(player.velocity.x, want.x, k)
	player.velocity.z = lerpf(player.velocity.z, want.z, k)
	player.velocity.y = 0.0 if player.is_on_floor() else player.velocity.y - 9.8 * delta
	player.move_and_slide()
	var sp := Vector2(player.velocity.x, player.velocity.z).length()
	_bob += delta * sp * 3.2
	_stride += delta * sp
	if _stride > 0.68:                # one step every ~0.7 m walked
		_stride = 0.0
		_steps.step(_on_soft_floor())


# ------------------------------------------------------------------ using a station (the lean)

func lean(id: String) -> void:
	var s: Dictionary = _stations.get(id, {})
	if s.is_empty():
		s = Content.station(id)
	if s.is_empty():
		return
	leaning = id
	set_hover("")
	if marked == id:
		clear_mark()
	_lean_from = camera.global_transform if camera else _eye_transform()
	_lean_to = _look_xf(s["cam"], s["look"])
	_lean_dir = 1
	_lean_t = 0.0


## While leaned in: glide to another close-up (e.g. down onto the bench top to work).
func refocus(cam_b: Array, look_b: Array) -> void:
	if leaning == "":
		return
	_lean_from = camera.global_transform
	_lean_to = _look_xf(cam_b, look_b)
	_lean_dir = 1
	_lean_t = 0.0


static func _look_xf(cam_b: Array, look_b: Array) -> Transform3D:
	var pos := b2g(cam_b)
	var at := b2g(look_b)
	var up := Vector3.UP if absf((at - pos).normalized().y) < 0.99 else Vector3.FORWARD
	return Transform3D(Basis(), pos).looking_at(at, up)


func unlean() -> void:
	if leaning == "":
		return
	leaning = ""
	_lean_from = camera.global_transform
	_lean_dir = -1
	_lean_t = 0.0


func is_moving() -> bool:
	return _lean_dir != 0


## Old API (the swivel chair had a mouse-follow look); benches still call it. Nothing to do now.
func set_cursor(_pos: Vector2, _view_size: Vector2) -> void:
	pass


func _process(delta: float) -> void:
	_time += delta
	if diorama and not title_mode:
		_orbit_tick(delta)
	if _guide_t > 0.0:
		var g := 1.0 - exp(-9.0 * delta)
		_yaw = lerp_angle(_yaw, _guide_yaw, g)
		_pitch = lerpf(_pitch, _guide_pitch, g)
		_guide_t -= delta
	if marked != "":
		_mark_t += delta
		var p := 0.5 + 0.5 * sin(_mark_t * 6.0)
		_mark_mat.albedo_color = Color(0.25, 0.16, 0.04) * p
	var t := _eye_transform()
	if _lean_dir != 0:
		_lean_t = clampf(_lean_t + delta / 0.45, 0.0, 1.0)
	if _lean_dir > 0 or (leaning != "" and _lean_dir == 0):
		t = _lean_from.interpolate_with(_lean_to, _ease(_lean_t))
		if _lean_t >= 1.0 and _lean_dir > 0:
			_lean_dir = 0
			lean_finished.emit()
	elif _lean_dir < 0:
		t = _lean_from.interpolate_with(_eye_transform(), _ease(_lean_t))
		if _lean_t >= 1.0:
			_lean_dir = 0
	if _trauma > 0.001:
		var s := _trauma * _trauma
		t.origin += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.02 * s
		t.basis = t.basis * Basis(Vector3.FORWARD, randf_range(-1, 1) * 0.02 * s)
		_trauma = maxf(0.0, _trauma - delta * 1.8)
	if camera:
		camera.global_transform = t
		var lean_k := 0.0
		if leaning != "":
			lean_k = _ease(_lean_t) if _lean_dir > 0 else 1.0
		elif _lean_dir < 0:
			lean_k = 1.0 - _ease(_lean_t)
		camera.fov = base_fov - 8.0 * lean_k
	_bench_lamp_tick(delta)


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


# ------------------------------------------------------------------ bench lamps

const LAMP_IDLE := 0.8
const LAMP_WORK := 6.0


func _bench_lamp_tick(delta: float) -> void:
	var k := 1.0 - exp(-delta * 4.0)
	for id in _bench_lights:
		var on: bool = leaning == id
		for spot in _bench_lights[id]:
			(spot as SpotLight3D).light_energy = lerpf((spot as SpotLight3D).light_energy, LAMP_WORK if on else LAMP_IDLE, k)


func _on_soft_floor() -> bool:
	var p := player.global_position
	var bx := p.x
	var by := -p.z
	for r in _soft_floor:
		if bx >= float(r[0]) and bx <= float(r[2]) and by >= float(r[1]) and by <= float(r[3]):
			return true
	return false


# ------------------------------------------------------------------ props that come and go (D: the haul)

var _props := {}                 # station id -> {node, body}


## A station that isn't in the .glb: a piece from another model placed in the room (stations.json "prop":
## {kit, piece, at (Blender), turn}). Usable like any station; shown only while show_prop(id, true).
func add_prop(id: String) -> void:
	var s: Dictionary = _stations.get(id, {})
	if s.is_empty() or not s.has("prop") or _props.has(id):
		return
	var pr: Dictionary = s["prop"]
	var ps: PackedScene = load(str(pr["kit"]))
	var src := ps.instantiate()
	var piece := src.find_child(str(pr["piece"]), true, false) as Node3D
	if piece == null:
		src.free()
		return
	var n := piece.duplicate() as Node3D
	src.free()
	add_child(n)
	n.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(pr.get("turn", 0.0)))), b2g(pr["at"]))
	KindLook.apply(n)
	var body := _body(id)
	_meshes[id] = []
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		_meshes[id].append(m)
		var gt := m.global_transform
		var aabb := m.get_aabb()
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = (aabb.size * gt.basis.get_scale()).max(Vector3(0.04, 0.04, 0.04))
		shape.shape = b
		shape.transform = Transform3D(gt.basis.orthonormalized(), gt * aabb.get_center())
		body.add_child(shape)
	_props[id] = {"node": n, "body": body}


func show_prop(id: String, on: bool) -> void:
	if not _props.has(id):
		if not on:
			return
		add_prop(id)
		if not _props.has(id):
			return
	var p: Dictionary = _props[id]
	(p["node"] as Node3D).visible = on
	for c in (p["body"] as Node).get_children():
		(c as CollisionShape3D).disabled = not on


# ------------------------------------------------------------------ the diorama (face-lift F5)

const ORB_CENTER := Vector3(0.0, 0.5, -0.2)


func _cut_setup(root: Node) -> void:
	var normals := {"Wall_Front": Vector2(0, 1), "Wall_Back": Vector2(0, -1), "Wall_Left": Vector2(-1, 0), "Wall_Right": Vector2(1, 0)}
	for n in root.find_children("*", "", true, false):
		var nm := str(n.name)
		if not n is Node3D:
			continue
		for w in normals:
			if nm == w or nm.begins_with(w + "_") or nm.begins_with(w + "."):
				_cut_walls[n] = normals[w]
		if nm == "Ceiling" or nm.begins_with("Beam_") or nm.begins_with("Ceiling"):
			_cut_top.append(n)


func _orbit_dir() -> Vector3:
	return Vector3(sin(orb_yaw) * cos(orb_pitch), sin(orb_pitch), cos(orb_yaw) * cos(orb_pitch))


func _orbit_transform() -> Transform3D:
	var pos := ORB_CENTER + _orbit_dir() * orb_dist
	return Transform3D(Basis(), pos).looking_at(ORB_CENTER, Vector3.UP)


## Q/E: turn the model a quarter-ish step; the wheel: zoom.
func turn_view(steps: float) -> void:
	_orb_yaw_to += steps * deg_to_rad(45.0)


func zoom_view(f: float) -> void:
	_orb_dist_to = clampf(_orb_dist_to * f, 6.5, 16.0)


func _orbit_tick(delta: float) -> void:
	var k := 1.0 - exp(-8.0 * delta)
	if walk_enabled:
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			_orb_yaw_to -= delta * 1.6
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			_orb_yaw_to += delta * 1.6
	orb_yaw = lerpf(orb_yaw, _orb_yaw_to, k)
	orb_dist = lerpf(orb_dist, _orb_dist_to, k)
	# the walls between you and the room hide; all come back while you're leaned in at a station
	var inside := leaning != "" and _lean_dir == 0
	var d := Vector2(_orbit_dir().x, _orbit_dir().z)
	for w in _cut_walls:
		if is_instance_valid(w):
			(w as Node3D).visible = inside or (_cut_walls[w] as Vector2).dot(d) < 0.2
	for c in _cut_top:
		if is_instance_valid(c):
			(c as Node3D).visible = inside


## What's under the mouse (a point in the 3D viewport's pixels): a station id, or "". The room's own boxes
## (walls, floor, clutter) don't count, so a hidden wall never blocks a click.
func mouse_aim(px: Vector2) -> String:
	if camera == null:
		return ""
	var o := camera.project_ray_origin(px)
	var q := PhysicsRayQueryParameters3D.create(o, o + camera.project_ray_normal(px) * 60.0, 1)
	var ex: Array[RID] = []
	for b in _body_station:
		if _body_station[b] == "" and is_instance_valid(b):
			ex.append((b as StaticBody3D).get_rid())
	q.exclude = ex
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return ""
	aim_point = hit["position"]
	return _body_station.get(hit["collider"], "")
