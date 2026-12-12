extends Node
## The fight's main view (docs/CONNECTED_LOOP.md section 9, C1; user 2026-11-24): a raised cutaway of the building,
## roofs off and walls cut low (level.gd LAYER_CUT), and an HQ DRONE mode high overhead. Only what your people
## and hacked cameras have seen shows: unseen rooms stay dark (fog), guards appear only while someone sees them,
## then a fading "?" where they were last seen. Your own people always show (their radio trackers).
## Drag pans, the wheel zooms, a double click fits the building again.

const Level := preload("res://v2/combat/level.gd")
const Pal := preload("res://v2/ui/pal.gd")

const Outline := preload("res://v2/world/outline.gd")

var fight: Node
var vp: SubViewport
var cam: Camera3D
var mode := "overview"           # overview, drone
var seen_rooms := {}             # room id -> true
var focus := Vector3.ZERO
var dist := 30.0
var _fit_dist := 30.0
var _fit_focus := Vector3.ZERO
var _fog := {}                   # room id -> MeshInstance3D
var _enemy_vis := {}             # enemy -> Array[VisualInstance3D]
var _t := 0.0
var follow := true               # face-lift: the camera keeps your people (and the guards you've seen) in frame
var yaw := YAW                   # Q/E turn the model
var _yaw_to := YAW
var shake := 0.0                 # face-lift: blasts kick the camera (trauma, squared, decays)

const PITCH := -0.95             # about 54 degrees down
const YAW := PI * 0.5            # looking along -X: the building's long axis runs across the screen
const SEEN_FOR := 0.6            # a guard counts as seen for this long after the last sighting


func setup(p_fight: Node) -> void:
	fight = p_fight
	vp = SubViewport.new()
	vp.size = Vector2i(400, 240)
	vp.world_3d = fight.view.vp.find_world_3d()
	vp.audio_listener_enable_3d = false
	vp.msaa_3d = Viewport.MSAA_4X          # face-lift: sharp
	add_child(vp)
	cam = Camera3D.new()
	cam.near = 0.1
	cam.far = 120.0
	cam.fov = 46.0
	cam.cull_mask = 1 | Level.LAYER_CUT | Level.LAYER_SEEN
	vp.add_child(cam)
	cam.current = true
	Outline.attach(cam)                  # face-lift: ink lines round every shape
	cam.environment = _env()
	var b: Rect2 = fight.level._bounds()
	_fit_focus = Vector3(b.get_center().x, 0.0, b.get_center().y)
	_fit_dist = clampf(maxf(b.size.x, b.size.y) * 0.86, 10.0, 60.0)
	reset()
	_make_fog()
	for e in fight.enemies:
		_cache_enemy(e)


func _cache_enemy(e) -> void:
	var vis: Array = []
	for n in (e as Node).find_children("*", "VisualInstance3D", true, false):
		if not (n is Light3D):
			vis.append(n)
	_enemy_vis[e] = vis


func reset() -> void:
	focus = _fit_focus
	dist = _fit_dist
	follow = true


func texture() -> Texture2D:
	return vp.get_texture()


func fit(px: Vector2i) -> void:
	if px.x > 8 and px.y > 8 and vp.size != px:
		vp.size = px


## A dark lid over every room until someone has seen inside (overview only).
func _make_fog() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.02, 0.025, 0.03, 0.93)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for r in fight.level.rooms:
		var rc: Rect2 = r["rect"]
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(rc.size.x - 0.06, Level.LOW_H + 0.06, rc.size.y - 0.06)
		m.mesh = bm
		m.material_override = mat
		m.position = Vector3(rc.get_center().x, (Level.LOW_H + 0.06) * 0.5, rc.get_center().y)
		m.layers = Level.LAYER_CUT
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fight.level.add_child(m)
		_fog[r["id"]] = m


func turn(steps: float) -> void:
	_yaw_to += steps * PI * 0.25


## Frame your people and the guards on show: ease the focus and distance there.
func _follow(delta: float) -> void:
	var pts: Array = []
	for a in fight.squad:
		if a.state != "dead":
			pts.append(a.global_position)
	for e in fight.enemies:
		if e.state == "ok" and seen(e):
			pts.append(e.global_position)
	if pts.is_empty():
		return
	var c := Vector3.ZERO
	for p in pts:
		c += p
	c /= float(pts.size())
	var r := 0.0
	for p in pts:
		r = maxf(r, Vector2(p.x - c.x, p.z - c.z).length())
	var k := 1.0 - exp(-2.2 * delta)
	focus = focus.lerp(Vector3(c.x, 0.0, c.z), k)
	dist = lerpf(dist, clampf(r * 2.1 + 15.0, 18.0, 48.0), k)


func pan(delta_px: Vector2, img_size: Vector2) -> void:
	follow = false
	var k := dist * 0.0028 * (480.0 / maxf(img_size.x, 1.0))
	var right := cam.global_basis.x
	var up := Vector3(-cam.global_basis.z.x, 0, -cam.global_basis.z.z).normalized()
	focus -= right * delta_px.x * k
	focus += up * delta_px.y * k * 1.4
	var b: Rect2 = fight.level._bounds().grow(4.0)
	focus.x = clampf(focus.x, b.position.x, b.end.x)
	focus.z = clampf(focus.z, b.position.y, b.end.y)


func zoom(steps: float) -> void:
	follow = false
	dist = clampf(dist * pow(0.88, steps), 6.0, 70.0)


## World point -> overview viewport pixels (behind = (-1, -1)).
func to_px(p: Vector3) -> Vector2:
	if cam.is_position_behind(p):
		return Vector2(-1, -1)
	return cam.unproject_position(p)


func tick(delta: float) -> void:
	_t += delta
	_seen()
	for id in _fog:
		var m: MeshInstance3D = _fog[id]
		m.visible = not seen_rooms.get(id, false)
	var now: float = fight.sq._t
	for e in fight.enemies:
		if not _enemy_vis.has(e):           # reinforcements arrive later
			_cache_enemy(e)
		var shown: bool = e.has_meta("seen_t") and (now - float(e.get_meta("seen_t")) < SEEN_FOR or e.state != "ok")
		var layers := Level.LAYER_ENEMY | (Level.LAYER_SEEN if shown else 0)
		for v in _enemy_vis[e]:
			(v as VisualInstance3D).layers = layers
	if follow and mode != "drone":
		_follow(delta)
	yaw = lerpf(yaw, _yaw_to, 1.0 - exp(-8.0 * delta))
	var basis: Basis
	var d := dist
	if mode == "drone":
		var yaw := YAW + _t * 0.05
		basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -1.25)
		d = dist * 1.25
		cam.fov = 38.0
	else:
		basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PITCH)
		cam.fov = 46.0
	shake = maxf(0.0, shake - delta * 1.6)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake * shake * 0.6
	cam.global_transform = Transform3D(basis, focus + basis.z * d + jolt)      # the camera looks along -z at the focus


## Rooms someone has seen: the room each fighter is in, rooms they can see into through an open doorway close by,
## and rooms a hacked camera looks into.
## A guard on the overview right now (seen within SEEN_FOR).
func seen(e) -> bool:
	return e.has_meta("seen_t") and fight.sq._t - float(e.get_meta("seen_t")) < SEEN_FOR


func _seen() -> void:
	var lv = fight.level
	for a in fight.squad:
		if a.state == "dead":
			continue
		var p: Vector3 = a.global_position
		var r: String = lv.room_near(p)
		if r != "":
			seen_rooms[r] = true
		for d in lv.doors:
			if d["state"] == "closed":
				continue
			var dw: Vector3 = lv.door_world(d)
			if Vector2(dw.x, dw.z).distance_to(Vector2(p.x, p.z)) < 2.2:
				seen_rooms[d["a"]] = true
				seen_rooms[d["b"]] = true
	for f in fight.feeds:
		if f["kind"] == "cctv":
			var l: Array = f["def"]["look"]
			var r2: String = lv.room_at(Vector3(l[0], 0, l[2]))
			if r2 != "":
				seen_rooms[r2] = true


## Marks drawn over the overview image: "?" where a guard was last seen, the drone's reticle.
func draw_marks(ci: CanvasItem, img: Rect2) -> void:
	if img.size.x <= 0.0 or img.size.y <= 0.0:
		return
	var now: float = fight.sq._t
	var sc := img.size / Vector2(vp.size)
	for e in fight.enemies:
		if not e.has_meta("seen_t") or e.state != "ok":
			continue
		var age := now - float(e.get_meta("seen_t"))
		if age < SEEN_FOR or age > 25.0:
			continue
		var px := to_px(e.get_meta("seen_pos") + Vector3(0, 1.0, 0))
		if px.x < 0:
			continue
		var p := img.position + px * sc
		if not img.has_point(p):
			continue
		var a := clampf(1.0 - age / 25.0, 0.25, 1.0)
		ci.draw_circle(p, 6.0, Color(0.9, 0.25, 0.2, 0.35 * a))
		Pal.text(ci, p - Vector2(4, 6), "?", 10, Color(1.0, 0.45, 0.35, a))
	if mode == "drone":
		var c := img.get_center()
		var col := Color(0.75, 0.95, 0.8, 0.7)
		ci.draw_arc(c, 18.0, 0.0, TAU, 32, col, 1.0)
		for s in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			ci.draw_line(c + s * 24.0, c + s * 34.0, col, 1.0)
		Pal.text(ci, img.position + Vector2(6, img.size.y - 14), "HQ DRONE   ALT %dm   ORBIT" % int(dist * 1.25), 8, col)


## The overview's own light: brighter and clearer than the helmet cams (it's a planning view), no fog.
func _env() -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.022, 0.025)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.58, 0.52)
	e.ambient_light_energy = 1.05          # face-lift: brighter, so you can read the room
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.75
	e.glow_enabled = true
	e.glow_intensity = 0.4
	return e


## Your people on the overview: a coloured ring at their feet and their number and name (radio trackers).
func draw_squad(ci: CanvasItem, img: Rect2, cols: Array, main_actor) -> void:
	if img.size.x <= 0.0 or img.size.y <= 0.0:
		return
	var sc := img.size / Vector2(vp.size)
	var placed: Array = []         # tags already drawn: a crowded stack stacks its tags upward
	for i in fight.squad.size():
		var a = fight.squad[i]
		var px := to_px(a.global_position + Vector3(0, 2.1, 0))
		if px.x < 0:
			continue
		var p := img.position + px * sc
		if not img.has_point(p):
			continue
		var col: Color = cols[i % cols.size()]
		if a.state == "dead":
			col = Color(0.5, 0.5, 0.5)
		# face-lift: a ring at their feet in their colour and a number badge over the head; the name only for
		# whoever you're talking to (the cards at the bottom carry the rest)
		var fp := to_px(a.global_position + Vector3(0, 0.05, 0))
		var feet := img.position + fp * sc
		var sel: bool = fight.recipients.has(a) or a == main_actor
		if a.state != "dead":
			ci.draw_arc(feet, 7.0 if sel else 5.5, 0, TAU, 20, Color(col, 0.9), 2.0 if sel else 1.5)
		var bc := p + Vector2(0, -4)
		var guard := 0
		while placed.any(func(o: Vector2) -> bool: return o.distance_to(bc) < 11.0) and guard < 6:
			bc.y -= 11.0
			guard += 1
		placed.append(bc)
		ci.draw_circle(bc, 5.5, Color(0.08, 0.1, 0.11, 0.9))
		ci.draw_arc(bc, 5.5, 0, TAU, 16, col, 1.5)
		Pal.text(ci, bc - Vector2(5, 5), str(i + 1), 8, col, HORIZONTAL_ALIGNMENT_CENTER, 10)
		if sel:
			var nm := str(a.fighter_name).split(" ")[0].to_upper()
			Pal.text(ci, bc + Vector2(8, -5), nm, 7, col)
		if fight.orders and fight.orders.is_holding(a) and a.state == "ok":
			Pal.text(ci, bc + Vector2(-30, -17), "HOLDING", 7, Color(0.85, 0.55, 0.28), HORIZONTAL_ALIGNMENT_CENTER, 60)
		if a.state == "down":
			Pal.text(ci, bc + Vector2(-30, -17), "DOWN", 8, Color(0.86, 0.27, 0.22), HORIZONTAL_ALIGNMENT_CENTER, 60)


## Overview viewport pixels -> the point on the floor under them (Vector3.INF if the ray misses).
func ground_at(px: Vector2) -> Vector3:
	var o := cam.project_ray_origin(px)
	var d := cam.project_ray_normal(px)
	if absf(d.y) < 0.001:
		return Vector3.INF
	var t := -o.y / d.y
	if t < 0.0:
		return Vector3.INF
	return o + d * t
