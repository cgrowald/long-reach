extends "res://v2/combat/sabotage.gd"
## A4 propaganda in the fight (docs/depth/A4.md): take a square, tear down Krall's poster, pull the flag, paint
## the Wall, while the camera carrier films it. The alarm, the kiosk radio, the waves by car and the way out are
## the A1 sabotage op's (this extends it). Every job and every moment worth seeing is a SHOT on the reel:
## a good shot when the camera saw it, the crowd's phones when not, or lost. Numbers: data/v2/sites.json
## "propaganda".

const Pal := preload("res://v2/ui/pal.gd")

var P: Dictionary = {}
var jobs: Array = []              # {id, name, pos: Vector3, at: Vector3, need, done (seconds), finished, worker}
var reel: Array = []              # {what, points, how: "camera"|"phones"|"lost", t}
var score := 0
var stage := 0                    # mural stages finished (0..3)
var mural_done := false
var painter = null
var runner = null
var camera = null
var wall_nodes: Array = []        # the stage panels on the wall
var flag_node: Node3D = null
var poster_node: Node3D = null
var _downs := {}                  # who's already been put on the reel as downed
var _hurt_seen := 0
var _quiet := 0.0
var _gathered := false


func setup(p_fight: Node) -> void:
	fight = p_fight
	level = fight.level
	sq = fight.sq
	en = fight.en
	D = Content.get_file("sites")
	P = D.get("propaganda", {})
	obj = fight.data.get("objective", {})
	type = "square"
	rng.seed = hash(str(fight.data.get("name", "square")))
	need = 1
	want = 0
	var J: Dictionary = P.get("jobs", {})
	for j in obj.get("jobs", []):
		var jd: Dictionary = J.get(str(j["id"]), {})
		jobs.append({"id": str(j["id"]), "name": str(j["name"]), "pos": Vector3(float(j["pos"][0]), 0, float(j["pos"][1])),
			"at": Vector3(float(j["at"][0]), 0, float(j["at"][1])), "need": float(jd.get("t", 5.0)), "done": 0.0, "finished": false, "worker": null})
	for h in P.get("hours", []):
		if str(h["id"]) == str(fight.plan.get("hour", "night")):
			wave_mult = float(h.get("wave_mult", 1.0))
	var mod: Dictionary = fight.data.get("wave_mod", {})
	var ws: Array = D.get("waves", [])
	for i in maxi(0, ws.size() - int(mod.get("less", 0))):
		var w: Dictionary = ws[i]
		waves.append({"at": float(w["at"]) * wave_mult + float(mod.get("later", 0.0)), "who": str(w["who"]), "n": w["n"], "spawned": false})
	# a test run from the title screen: somebody gets a camera and paint
	if not (fight.game and fight.game.has_meta("op_team")):
		if not fight.squad.any(func(f) -> bool: return f.cameras > 0):
			fight.squad[fight.squad.size() - 1].cameras = 1
		if not fight.squad.any(func(f) -> bool: return f.paints > 0):
			var b = _best_tech(fight.squad.filter(func(f) -> bool: return f.cameras == 0))
			if b:
				b.paints = 1
				b.st["paints"] = 1          # as if packed: the report's paint use adds up
	for f in fight.squad:
		if f.cameras > 0 and camera == null:
			camera = f
	_build_site()


func _job(id: String) -> Dictionary:
	for j in jobs:
		if j["id"] == id:
			return j
	return {}


# ------------------------------------------------------------------ the look

func _build_site() -> void:
	var site: Dictionary = fight.data.get("site", {})
	var zb := float(site.get("wall_z", -16.0))
	var mural := _job("mural")
	# the Wall's stage panels (hidden until painted), left to right across a 9 m stretch
	if not mural.is_empty():
		var cx: float = (mural["at"] as Vector3).x
		var cols := [Color(0.08, 0.08, 0.08), Color(0.85, 0.25, 0.18), Color(0.95, 0.85, 0.3)]
		var sizes := [Vector3(8.0, 3.2, 0.04), Vector3(6.6, 2.4, 0.05), Vector3(7.2, 0.7, 0.06)]
		var ys := [2.3, 2.4, 3.4]
		for k in 3:
			var m: MeshInstance3D = level.box(sizes[k], Vector3(cx, ys[k], zb + 0.03 + k * 0.012), level.flat(cols[k], 0.4 if k == 2 else 0.0), Vector3.ZERO, false)
			m.visible = false
			m.scale = Vector3(0.05, 1, 1)
			wall_nodes.append(m)
	# the flag: a pole on the plinth with the regime's colours
	var fj := _job("flag")
	if not fj.is_empty():
		var at: Vector3 = fj["at"]
		level.box(Vector3(0.1, 7.0, 0.1), at + Vector3(0, 4.8, 0), level.flat(Color(0.7, 0.7, 0.68)), Vector3.ZERO, false)
		flag_node = Node3D.new()
		level.add_child(flag_node)
		flag_node.position = at + Vector3(0.75, 7.6, 0)
		level.box(Vector3(1.4, 0.45, 0.03), Vector3(0, 0.22, 0), level.flat(Color(0.12, 0.15, 0.13)), Vector3.ZERO, false, flag_node)
		level.box(Vector3(1.4, 0.45, 0.03), Vector3(0, -0.23, 0), level.flat(Color(0.62, 0.1, 0.08)), Vector3.ZERO, false, flag_node)
	# Krall's poster on the hoarding: a pale face-shaped block on dark paper
	var pj := _job("poster")
	if not pj.is_empty():
		poster_node = Node3D.new()
		level.add_child(poster_node)
		poster_node.position = (pj["at"] as Vector3) + Vector3(0, 1.4, 0.15)
		level.box(Vector3(2.4, 1.8, 0.02), Vector3.ZERO, level.flat(Color(0.18, 0.2, 0.26)), Vector3.ZERO, false, poster_node)
		level.box(Vector3(0.8, 1.0, 0.02), Vector3(0, 0.15, 0.01), level.flat(Color(0.82, 0.74, 0.62)), Vector3.ZERO, false, poster_node)
		level.box(Vector3(2.0, 0.22, 0.02), Vector3(0, -0.66, 0.01), level.flat(Color(0.75, 0.15, 0.1)), Vector3.ZERO, false, poster_node)


# ------------------------------------------------------------------ the op

func tick(delta: float) -> void:
	t += delta
	_alarm()
	_waves()
	_wave_minds()
	if boomed:
		_after(delta)
		return
	if fight.phase != "op":
		return
	_downs_on_camera()
	_crowd(delta)
	if aborted:
		return
	_workers()
	_film(delta)
	for j in jobs:
		if not j["finished"] and j["worker"] != null:
			_work(j, delta)


func _bark(key: String, fill := {}, who = null) -> void:
	var l: Array = P.get("barks", {}).get(key, [])
	if l.is_empty():
		return
	var txt := str(l[rng.randi() % l.size()]).format(fill)
	if who != null and is_instance_valid(who) and who.state == "ok":
		who.say(txt, true)
	else:
		said.emit(txt)


func _can_work(f) -> bool:
	return f != null and is_instance_valid(f) and f.state == "ok" and not f.cowering and f != camera


## Who does what: the painter (best tech with paint) on the wall, a runner on the poster then the flag. With
## nobody else to run, the painter does those first.
func _workers() -> void:
	var mural := _job("mural")
	if painter != null and not _can_work(painter):
		_free(painter)
		painter = null
	if runner != null and not _can_work(runner):
		_free(runner)
		runner = null
	if painter == null and not mural.is_empty() and not mural["finished"]:
		var with_paint: Array = fight.squad.filter(func(f) -> bool: return _can_work(f) and f.paints > 0 and f != runner)
		if with_paint.is_empty():
			if _once("no_paint"):
				_bark("no_paint")
		else:
			painter = _best_tech(with_paint)
			_take(painter)
	var odd: Array = jobs.filter(func(j: Dictionary) -> bool: return j["id"] != "mural" and not j["finished"])
	if runner == null and not odd.is_empty():
		var free: Array = fight.squad.filter(func(f) -> bool: return _can_work(f) and f != painter)
		if not free.is_empty():
			var oj: Dictionary = odd[0]
			free.sort_custom(func(a, b) -> bool: return a.global_position.distance_to(oj["pos"]) < b.global_position.distance_to(oj["pos"]))
			runner = free[0]
			_take(runner)
	# hand out the jobs
	for j in jobs:
		if j["finished"]:
			j["worker"] = null
			continue
		var w = null
		if j["id"] == "mural":
			w = painter if (runner != null or odd.is_empty()) else null
		elif runner != null:
			w = runner if odd[0] == j else null
		elif painter != null and odd[0] == j:
			w = painter            # nobody else: the painter tears the poster and pulls the flag first
		if j["worker"] != w:
			j["worker"] = w
			if w != null:
				w.go(_route_to(w, j["pos"]), sq.RUN)
				if j["id"] == "mural":
					_bark("paint_go", {}, w)


func _take(f) -> void:
	f.set_meta("sapper", true)          # the squad brain leaves a worker alone (A1)
	f.remove_meta("post")
	if level.cover:
		level.cover.release(f)
	f.ducked = false


func _free(f) -> void:
	if f != null and is_instance_valid(f):
		f.remove_meta("sapper")


func _route_to(f, p: Vector3) -> Array:
	var pts: Array = level.path(f.global_position, p)
	if pts.is_empty():
		pts = level.path(f.global_position, _walkable_near(p))
	return pts if not pts.is_empty() else [p]


func _work(j: Dictionary, delta: float) -> void:
	var w = j["worker"]
	var reach: bool = Vector2(w.global_position.x, w.global_position.z).distance_to(Vector2((j["pos"] as Vector3).x, (j["pos"] as Vector3).z)) < 1.0
	if not reach:
		if not w.moving():
			w.go(_route_to(w, j["pos"]), sq.RUN)
		return
	if w.moving():
		w.stop()
	var J: Dictionary = P.get("jobs", {}).get(str(j["id"]), {})
	if j["id"] == "mural" and float(j["done"]) == 0.0:
		j["need"] = maxf(float(J.get("min", 26.0)), float(J.get("t", 40.0)) - float(J.get("per_tech", 4.0)) * maxi(0, int(w.st.get("tech", 0)) - 1))
	# pinned or just hit: the work stops (the paint keeps)
	if w.suppress > float(J.get("pin", 0.6)) or w.flinch > 0.9:
		w.crouch = 1.0
		return
	w.busy = 0.3
	w.crouch = 0.2 if j["id"] == "mural" else 0.5
	w.look_at_point = (j["at"] as Vector3) + Vector3(0, 1.6 if j["id"] != "poster" else 1.3, 0)
	j["done"] = float(j["done"]) + delta
	var k := clampf(float(j["done"]) / float(j["need"]), 0.0, 1.0)
	if j["id"] == "mural":
		_paint(k, w, J)
	if k >= 1.0:
		_finish(j, w)


## The wall grows: each stage panel widens while it's being painted; a stage done is a shot.
func _paint(k: float, w, J: Dictionary) -> void:
	var stages := int(J.get("stages", 3))
	var s := mini(int(k * stages), stages - 1)
	var within := k * stages - s
	if s < wall_nodes.size():
		var m: MeshInstance3D = wall_nodes[s]
		m.visible = true
		m.scale = Vector3(maxf(0.05, within), 1, 1)
	while stage < int(k * stages) and stage < stages:
		if stage < wall_nodes.size():
			(wall_nodes[stage] as MeshInstance3D).scale = Vector3.ONE
		stage += 1
		var lines: Array = P.get("barks", {}).get("stage", [])
		if stage - 1 < lines.size():
			w.say(str(lines[stage - 1]), true)
		_shot("The wall, stage %d of %d" % [stage, stages], int(J.get("stage_points", 15)), (_job("mural")["pos"] as Vector3) + Vector3(0, 2.0, 0))


func _finish(j: Dictionary, w) -> void:
	j["finished"] = true
	j["worker"] = null
	match str(j["id"]):
		"poster":
			_bark("poster", {}, w)
			if poster_node:
				var tw := poster_node.create_tween()
				tw.tween_property(poster_node, "rotation:z", 1.3, 0.4)
				tw.parallel().tween_property(poster_node, "position:y", 0.1, 0.5)
			_shot("Krall's face comes down", int(P.get("jobs", {}).get("poster", {}).get("points", 15)), (j["pos"] as Vector3) + Vector3(0, 1.4, 0))
		"flag":
			_bark("flag", {}, w)
			if flag_node:
				var tw := flag_node.create_tween()
				tw.tween_property(flag_node, "position:y", flag_node.position.y - 6.4, 1.2)
				tw.tween_callback(func() -> void:
					for c in flag_node.get_children():
						(c as MeshInstance3D).material_override = level.flat(Color(0.95, 0.85, 0.3) if c.position.y > 0 else Color(0.85, 0.25, 0.18)))
				tw.tween_property(flag_node, "position:y", flag_node.position.y, 1.6)
			_shot("Their flag comes down, ours goes up", int(P.get("jobs", {}).get("flag", {}).get("points", 30)), (j["at"] as Vector3) + Vector3(0, 5.0, 0))
		"mural":
			mural_done = true
			w.paints = maxi(0, w.paints - 1)          # one box paints one wall (spent from the rig after the op)
			sq.have_objective = true                   # the job's done: it comes home as a success
			sq.log_line.emit(str(obj.get("done_line", "THE WALL SPEAKS")))
			sq.objective_done.emit()
			_bark("mural_done", {}, w)
			_shot("The wall speaks: \"%s\"" % str(fight.data.get("site", {}).get("words", "")).trim_prefix("PLACEHOLDER: "), int(P.get("jobs", {}).get("mural", {}).get("done_points", 25)), (j["pos"] as Vector3) + Vector3(0, 2.0, 0))
			# the people who stayed to watch
			var n := 0
			for c in fight.civilians:
				if c.state == "ok" and str(c.get_meta("mode", "calm")) == "calm" and c.global_position.distance_to(j["at"]) < float(P.get("crowd_r", 14.0)):
					n += 1
			if n > 0:
				_shot("%d people watched it go up" % n, mini(int(P.get("crowd_max", 30)), n * int(P.get("crowd_points", 3))), (j["at"] as Vector3) + Vector3(0, 1.0, 6.0))
	_free(w)
	if w == runner:
		runner = null
	if w == painter and str(j["id"]) == "mural":
		painter = null
	Audio.play_at(level, "click", j["at"], -4.0, 0.8)
	if mural_done:
		boomed = true          # the job's done: the A1 exit takes them home
		blown = 1
		boom_t = 0.0
		for jj in jobs:
			_free(jj["worker"])


var _film_cd := 0.0


## The camera carrier goes where they can see the work (8-12 m off, a clear line), when it's quiet; under fire
## they stay down where they are. Free to move them yourself: they film from wherever they stand.
func _film(delta: float) -> void:
	_film_cd -= delta
	if _film_cd > 0.0 or camera == null or not is_instance_valid(camera) or camera.state != "ok":
		return
	_film_cd = 2.0
	if sq.in_contact:
		_free(camera)              # under fire the camera carrier is a fighter again: down, into cover
		return
	if camera.moving():
		return
	var focus = null
	for j in jobs:
		if not j["finished"] and j["worker"] != null:
			focus = j
			if j["id"] != "mural":
				break
	if focus == null:
		return
	var at: Vector3 = (focus["pos"] as Vector3) + Vector3(0, 1.6, 0)          # the work in front of the thing (a wall stops a line to its own face)
	if camera.global_position.distance_to(at) < 16.0 and level.clear_line(camera.eye(), at):
		camera.look_at_point = at
		_free(camera)              # there: back under the squad's care (cover, ducking) while filming
		return
	var away: Vector3 = camera.global_position - (focus["at"] as Vector3)
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(0, 0, 1)
	for k in 9:
		var dir := away.normalized().rotated(Vector3.UP, (k / 2) * 0.35 * (1 if k % 2 == 0 else -1))
		var p := _walkable_near((focus["at"] as Vector3) + dir * 10.0)
		if level.walkable(p) and level.clear_line(p + Vector3(0, 1.6, 0), at):
			_take(camera)              # the camera is their own job now: the squad brain leaves them be
			camera.go(_route_to(camera, p), sq.WALK)
			camera.look_at_point = at
			return


## Did the camera see it? Good shot: full points. Else the crowd's phones (half, if enough are watching). Else lost.
func _shot(what: String, pts: int, at: Vector3) -> void:
	var how := "lost"
	if camera != null and is_instance_valid(camera) and camera.state == "ok" and camera.global_position.distance_to(at) < float(P.get("camera_r", 28.0)) \
			and level.clear_line(camera.eye(), at):
		how = "camera"
	else:
		var phones := 0
		for c in fight.civilians:
			if c.state == "ok" and c.global_position.distance_to(at) < float(P.get("phones_r", 20.0)):
				phones += 1
		if phones >= int(P.get("phones_min", 2)):
			how = "phones"
	var got := pts if how == "camera" else (int(round(pts * float(P.get("phones_mult", 0.5)))) if how == "phones" else 0)
	if pts < 0:
		got = pts              # the bad ones always get out: the regime has its own cameras
	score += got
	reel.append({"what": what, "points": got, "how": how, "t": t})
	if how == "camera" and pts > 0:
		_bark("good_shot", {}, camera)
		said.emit("GOOD SHOT: %s (+%d)" % [what, got])
	elif how == "phones" and pts > 0:
		said.emit("The crowd filmed it: %s (+%d)" % [what, got])
	elif pts > 0:
		said.emit("Nobody got that on film.")


## Their NCOs and ours going down, civilians hurt: on the reel.
func _downs_on_camera() -> void:
	for e in fight.enemies:
		if _downs.has(e) or e.state in ["ok", "fled"]:
			continue
		_downs[e] = true
		var def: Dictionary = e.get_meta("def") if e.has_meta("def") else {}
		if def.get("nco", false) or def.has("officer"):
			_shot("%s goes down" % str(e.fighter_name), int(P.get("officer_points", 20)), e.global_position + Vector3(0, 1.0, 0))
	for f in fight.squad:
		if _downs.has(f) or f.state in ["ok"]:
			continue
		_downs[f] = true
		_shot("%s goes down" % str(f.fighter_name).split(" ")[0].capitalize(), int(P.get("ours_down_points", -10)), f.global_position + Vector3(0, 1.0, 0))
	if fight.civ != null and fight.civ.hurt.size() > _hurt_seen:
		for i in range(_hurt_seen, fight.civ.hurt.size()):
			var c = fight.civ.hurt[i]
			_shot("A passer-by is hit", int(P.get("civ_hurt_points", -35)), c.global_position + Vector3(0, 1.0, 0))
		_hurt_seen = fight.civ.hurt.size()


## The crowd: once it's been quiet a while and the wall is going up, the calm ones drift over to watch.
func _crowd(delta: float) -> void:
	_quiet = 0.0 if sq.in_contact else _quiet + delta
	if stage < 1 or _quiet < float(P.get("gather_quiet", 8.0)):
		return
	var mural := _job("mural")
	if mural.is_empty():
		return
	var k := 0
	for c in fight.civilians:
		if c.state != "ok" or str(c.get_meta("mode", "calm")) != "calm" or c.moving():
			continue
		var spot: Vector3 = (mural["at"] as Vector3) + Vector3((k % 5) * 1.4 - 2.8, 0, 6.0 + (k / 5) * 1.3)
		k += 1
		if c.global_position.distance_to(spot) > 2.0 and c.global_position.distance_to(mural["at"]) > 9.0:
			c.go(_route_to(c, _walkable_near(spot)), c.WALK)
			c.look_at_point = (mural["at"] as Vector3) + Vector3(0, 2.0, 0)
			if not _gathered:
				_gathered = true
				_bark("crowd")


func _goal_for() -> Vector3:
	var m := _job("mural")
	return m["at"] if not m.is_empty() else super._goal_for()


func abort() -> void:
	aborted = true
	for j in jobs:
		_free(j["worker"])
		j["worker"] = null
	_free(painter)
	_free(runner)
	_free(camera)
	painter = null
	runner = null


func light_now() -> bool:
	return false


func result() -> Dictionary:
	return {"points": score, "reel": reel.map(func(r: Dictionary) -> Dictionary: return {"what": r["what"], "points": r["points"], "how": r["how"]}),
		"mural": mural_done, "stage": stage, "flag": _job("flag").get("finished", false), "poster": _job("poster").get("finished", false),
		"square": true, "words": str(fight.data.get("site", {}).get("words", ""))}


func headline() -> String:
	if mural_done:
		return str(obj.get("done_line", "THE WALL SPEAKS"))
	return "HALF A WALL" if stage > 0 else ("THE FLAG CAME DOWN" if _job("flag").get("finished", false) else "NOTHING TO SHOW")


func hud_line() -> String:
	if boomed:
		return "%s  - get out   REEL %d" % [str(obj.get("done_line", "DONE")), score]
	var bits: Array = []
	for j in jobs:
		var k := clampf(float(j["done"]) / maxf(0.1, float(j["need"])), 0.0, 1.0)
		bits.append("%s %s" % [{"poster": "POSTER", "flag": "FLAG", "mural": "WALL"}.get(str(j["id"]), str(j["id"])), "done" if j["finished"] else "%d%%" % int(k * 100)])
	bits.append("REEL %d" % score)
	if camera == null or not is_instance_valid(camera) or camera.state != "ok":
		bits.append("NO CAMERA")
	var nw := next_wave_in()
	if call_t >= 0.0 and nw >= 0.0:
		bits.append("CARS ~%d s" % int(ceil(nw / 5.0) * 5.0))
	elif alarm_t >= 0.0 and call_t < 0.0:
		bits.append("RADIO!")
	return "   ".join(PackedStringArray(bits))


## The overview: the jobs with their progress, the camera's reach.
func draw(ci: CanvasItem, ov, img: Rect2) -> void:
	if img.size.x <= 0.0 or img.size.y <= 0.0:
		return
	var sc := img.size / Vector2(ov.vp.size)
	var to := func(p: Vector3) -> Vector2:
		var px: Vector2 = ov.to_px(p)
		return Vector2(-9999, -9999) if px.x < 0 else img.position + px * sc
	var amber := Color(0.95, 0.72, 0.3)
	var green := Color(0.5, 0.9, 0.5)
	for j in jobs:
		var p: Vector2 = to.call(j["at"])
		if p.x < -9000:
			continue
		if j["id"] == "mural":
			# the mural on the wall line: grows as it's painted, in the colours of its stages
			var km := clampf(float(j["done"]) / maxf(0.1, float(j["need"])), 0.0, 1.0)
			var a0: Vector2 = to.call((j["at"] as Vector3) + Vector3(-4.0, 0, 0.2))
			var a1: Vector2 = to.call((j["at"] as Vector3) + Vector3(-4.0 + 8.0 * km, 0, 0.2))
			var a2: Vector2 = to.call((j["at"] as Vector3) + Vector3(4.0, 0, 0.2))
			if a0.x > -9000 and a2.x > -9000:
				ci.draw_line(a0, a2, Color(0.3, 0.3, 0.3, 0.8), 5.0)
				if km > 0.0 and a1.x > -9000:
					ci.draw_line(a0, a1, [Color(0.9, 0.9, 0.9), Color(0.85, 0.25, 0.18), Color(0.95, 0.85, 0.3)][mini(stage, 2)], 5.0)
		var k := clampf(float(j["done"]) / maxf(0.1, float(j["need"])), 0.0, 1.0)
		var col := green if j["finished"] else amber
		ci.draw_arc(p, 8.0, 0, TAU, 20, col, 1.5)
		if k > 0.0 and not j["finished"]:
			ci.draw_arc(p, 11.0, -PI * 0.5, -PI * 0.5 + TAU * k, 24, amber, 2.5)
		Pal.text(ci, p + Vector2(10, -4), str(j["name"]), 8, col)
	if camera != null and is_instance_valid(camera) and camera.state == "ok":
		var c: Vector2 = to.call(camera.global_position)
		if c.x > -9000:
			var edge: Vector2 = to.call(camera.global_position + Vector3(float(P.get("camera_r", 28.0)), 0, 0))
			if edge.x > -9000:
				ci.draw_arc(c, edge.distance_to(c), 0, TAU, 40, Color(0.6, 0.85, 1.0, 0.25), 1.0)
			ci.draw_rect(Rect2(c + Vector2(6, -10), Vector2(9, 6)), Color(0.6, 0.85, 1.0))
			ci.draw_circle(c + Vector2(10.5, -7), 1.6, Color(0.1, 0.1, 0.1))

