extends RefCounted
## A1 sabotage in the fight (docs/depth/A1.md; numbers in data/v2/sites.json). Made by fight.gd when the
## level's objective is {"kind": "sabotage"} (v2/sim/site_gen.gd builds those levels).
##   - The SAPPER: whoever carries charges (the best tech first) walks to the nearest unplanted spot and kneels
##     (7 s, less with tech). Shot while planting: the clock starts over. Down: the next one takes over.
##   - THE ALARM: a guard who sees you, a shot, a guard who's hit. The hut man runs for the radio (6 s); dead
##     or cuffed before he gets there, the call goes out late.
##   - WAVES: police, then army, then the Bureau, by car up the road from either end, at times after the call.
##     The mast being down (v2/sim/sabotage.gd wave_mod) thins and slows them. The hour changes the pace.
##   - THE FUSE lights once enough charges are on; your people inside the blast ring get clear. Their men run
##     in to pull a charge (one at a time, 5 s un-shot next to it). Below the need: the fuse dies.
##   - THE BLAST: everyone inside the ring gets hurt; the mast falls / the yard's lights die; the team bounds out.

signal said(text: String)

const Content := preload("res://v2/sim/content.gd")
const People := preload("res://v2/sim/people_gen.gd")
const Audio := preload("res://v2/combat/combat_audio.gd")
const BLAST_DMG := 130.0

var fight: Node
var level: Node3D
var sq: RefCounted
var en: RefCounted
var D: Dictionary
var obj: Dictionary
var type := "mast"
var spots: Array = []            # {id, name, pos: Vector3 (where you kneel), at: Vector3 (the thing), state: ""|"planted"|"blown", pull: float}
var need := 1
var want := 1                    # how many to plant before lighting (a substation: both if you have the charges)
var fuse_len := 40.0
var blast_r := 7.0
var fuse := -1.0                 # seconds left, -1 = not lit
var blown := 0
var boomed := false
var boom_t := 0.0
var t := 0.0
var alarm_t := -1.0
var call_t := -1.0               # when the call went out (-1: not yet)
var late := false
var waves: Array = []            # {at, who, n, spawned}
var wave_mult := 1.0
var sapper = null
var plant_spot: Dictionary = {}
var plant_t := 0.0
var plant_need := 7.0
var pull_cd := 0.0
var tower: Node3D = null
var floods: Array = []           # {light, pole}
var cars: Array = []
var queued: Array = []           # wave men still in their cars: {def, at}
var fetcher = null               # the one running to take the charges off a downed sapper
var drags: Array = []            # {carrier, body, picked}: pulling the downed out of the blast ring
var _stuck_at := Vector3.INF
var _stuck_t := 0.0
var rng := RandomNumberGenerator.new()
var _said := {}
var _spawned := 0
var _out := false
var aborted := false           # GET EVERYONE OUT: stop planting, leave the fuse as it is
var lit_need := 1               # charges that must stay on for the lit fuse to keep burning


func setup(p_fight: Node) -> void:
	fight = p_fight
	level = fight.level
	sq = fight.sq
	en = fight.en
	D = Content.get_file("sites")
	obj = fight.data.get("objective", {})
	type = str(obj.get("site", "mast"))
	rng.seed = hash(str(fight.data.get("name", "site")))
	for s in obj.get("spots", []):
		spots.append({"id": s["id"], "name": s["name"], "pos": Vector3(float(s["pos"][0]), 0, float(s["pos"][1])),
			"at": Vector3(float(s["at"][0]), 0, float(s["at"][1])), "state": "", "pull": 0.0})
	need = int(obj.get("need", 1))
	fuse_len = float(obj.get("fuse", 40.0))
	blast_r = float(obj.get("blast_r", 7.0))
	# the hour sets their pace; the mast being down thins them out
	for h in D.get("hours", []):
		if str(h["id"]) == str(fight.plan.get("hour", "night")):
			wave_mult = float(h.get("wave_mult", 1.0))
	var mod: Dictionary = fight.data.get("wave_mod", {})
	var ws: Array = D.get("waves", [])
	for i in maxi(0, ws.size() - int(mod.get("less", 0))):
		var w: Dictionary = ws[i]
		waves.append({"at": float(w["at"]) * wave_mult + float(mod.get("later", 0.0)), "who": str(w["who"]), "n": w["n"], "spawned": false})
	# charges: what the team carries (a standalone test gets a kit)
	var total := 0
	for f in fight.squad:
		total += int(f.charges)
	if total < spots.size() and not (fight.game and fight.game.has_meta("op_team")):
		var best = _best_tech(fight.squad)          # a test run from the title screen: the best tech gets a full kit
		if best:
			total += spots.size() - int(best.charges)
			best.charges = spots.size()
	want = mini(spots.size(), maxi(need, total)) if type == "transformer" else need
	plant_need = float(D.get("plant_t", 7.0))
	_build_site()


# ------------------------------------------------------------------ the look

func _build_site() -> void:
	var site: Dictionary = fight.data.get("site", {})
	var night: bool = not fight.data.get("daylight", false)
	for fl in site.get("floods", []):
		var p := Vector3(float(fl["pos"][0]), 0, float(fl["pos"][1]))
		var look := Vector3(float(fl["look"][0]), 0, float(fl["look"][1]))
		var pole := Node3D.new()
		level.add_child(pole)
		pole.position = p
		var grey: Material = level.flat(Color(0.35, 0.36, 0.35))
		level.box(Vector3(0.14, 6.0, 0.14), Vector3(0, 3.0, 0), grey, Vector3.ZERO, false, pole)
		var head: MeshInstance3D = level.box(Vector3(0.7, 0.35, 0.3), Vector3(0, 6.0, 0), level.flat(Color(1.0, 0.95, 0.8), 3.0 if night else 0.3), Vector3.ZERO, false, pole)
		var sl := SpotLight3D.new()
		level.add_child(sl)
		sl.position = p + Vector3(0, 6.0, 0)
		sl.look_at_from_position(sl.position, look + Vector3(0, 0, 0), Vector3.UP)
		sl.light_color = Color(1.0, 0.94, 0.8)
		sl.light_energy = 5.0 if night else 0.0
		sl.spot_range = 24.0
		sl.spot_angle = 42.0
		sl.shadow_enabled = true
		sl.light_volumetric_fog_energy = 1.2
		# level.lit() reads these: someone standing in the pool of light can be seen from far off
		level.lights.append({"light": sl, "mesh": head, "base": sl.light_energy, "flicker": false, "r": 7.5})
		floods.append({"light": sl, "pole": pole})
	var c: Array = site.get("centre", [0, 0])
	if type == "mast":
		# a lattice tower on the three footings: three legs leaning in, rungs, a mast head with dishes
		tower = Node3D.new()
		level.add_child(tower)
		tower.position = Vector3(float(c[0]), 0, float(c[1]))
		var steel: Material = level.flat(Color(0.42, 0.24, 0.16))
		var white: Material = level.flat(Color(0.75, 0.74, 0.7))
		var H := 26.0
		var legs: Array = []
		for s in spots:
			legs.append((s["at"] as Vector3) - tower.position)
		for i in legs.size():
			var base: Vector3 = legs[i] + Vector3(0, 1.0, 0)
			var top := Vector3(0, H, 0) + (legs[i] as Vector3) * 0.12
			_beam(base, top, 0.22, steel if i % 2 == 0 else white, tower)
		for k in 12:
			var h := 1.6 + k * (H - 2.0) / 12.0
			var f := 1.0 - (h - 1.0) / H * 0.88
			for i in legs.size():
				var a: Vector3 = (legs[i] as Vector3) * f + Vector3(0, h, 0)
				var b: Vector3 = (legs[(i + 1) % legs.size()] as Vector3) * f + Vector3(0, h, 0)
				_beam(a, b, 0.08, steel if k % 2 == 0 else white, tower)
				var b2: Vector3 = (legs[(i + 1) % legs.size()] as Vector3) * (1.0 - (h + 2.0 - 1.0) / H * 0.88) + Vector3(0, h + 2.0, 0)
				_beam(a, b2, 0.05, steel, tower)
		level.box(Vector3(1.2, 1.2, 1.2), Vector3(0, H + 0.6, 0), steel, Vector3.ZERO, false, tower)
		for k in 3:
			var dish: MeshInstance3D = level.box(Vector3(0.9, 0.9, 0.15), Vector3(0, H - 2.5 - k * 1.6, 0), white, Vector3(0, k * 2.1, 0), false, tower)
			dish.position += Vector3(-sin(k * 2.1), 0, -cos(k * 2.1)) * 0.9
		var beacon := OmniLight3D.new()
		beacon.position = Vector3(0, H + 1.4, 0)
		beacon.light_color = Color(1.0, 0.15, 0.1)
		beacon.light_energy = 2.0
		beacon.omni_range = 5.0
		tower.add_child(beacon)
		level.box(Vector3(0.25, 0.25, 0.25), Vector3(0, H + 1.3, 0), level.flat(Color(1, 0.2, 0.1), 4.0), Vector3.ZERO, false, tower)
	else:
		# overhead lines off the transformers to a gantry at the back
		var wire: Material = level.flat(Color(0.12, 0.12, 0.12))
		for s in spots:
			var a: Vector3 = s["at"]
			level.box(Vector3(0.25, 7.0, 0.25), a + Vector3(-1.6, 3.5, -4.0), level.flat(Color(0.4, 0.4, 0.38)), Vector3.ZERO, false)
			level.box(Vector3(0.25, 7.0, 0.25), a + Vector3(1.6, 3.5, -4.0), level.flat(Color(0.4, 0.4, 0.38)), Vector3.ZERO, false)
			level.box(Vector3(3.6, 0.25, 0.25), a + Vector3(0, 7.0, -4.0), level.flat(Color(0.4, 0.4, 0.38)), Vector3.ZERO, false)
			for k in 3:
				_beam(a + Vector3(-0.6 + k * 0.6, 3.0, 0), a + Vector3(-1.2 + k * 1.2, 6.9, -4.0), 0.03, wire, level)


## A thin box from a to b (lattice bars, wires).
func _beam(a: Vector3, b: Vector3, th: float, mat: Material, parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var l := a.distance_to(b)
	bm.size = Vector3(th, th, l)
	mi.mesh = bm
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = (a + b) * 0.5
	if l > 0.001:
		var up := Vector3.UP if absf((b - a).normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
		mi.look_at_from_position(mi.position, mi.position + (b - a), up)
	mi.position = (a + b) * 0.5


# ------------------------------------------------------------------ the tick

func tick(delta: float) -> void:
	t += delta
	_alarm()
	_waves()
	_wave_minds()
	if not boomed:
		_sapper(delta)
		_fuse(delta)
		_pullers(delta)
	else:
		_after(delta)


func _say(key: String, fill := {}, who = null) -> void:
	var l: Array = D.get("barks", {}).get(key, [])
	if l.is_empty():
		return
	var txt := str(l[rng.randi() % l.size()]).format(fill)
	if who != null and is_instance_valid(who):
		who.say(txt, true)
	else:
		said.emit(txt)


func _once(key: String) -> bool:
	if _said.has(key):
		return false
	_said[key] = true
	return true


## Has anyone on their side noticed? Then the hut man goes for the radio.
func _alarm() -> void:
	if alarm_t < 0.0:
		var loud: bool = en.us_fired_t > -50.0
		for e in fight.enemies:
			if e.state != "ok" and e.state != "fled":
				loud = true            # someone's down: they know
			elif e.has_meta("ai") and str(e.get_meta("ai")["mode"]) in ["alert", "react", "combat"]:
				loud = true
		if not loud:
			return
		alarm_t = t
		said.emit("They know we're here.")
	if call_t >= 0.0:
		return
	var radio_t := float(D.get("radio_t", 6.0))
	if t - alarm_t < radio_t:
		return
	var man = null
	for e in fight.enemies:
		if (e.get_meta("def") as Dictionary).get("radio", false):
			man = e
	if man != null and man.state == "ok":
		call_t = t
		_say("radio", {"site": "mast" if type == "mast" else "substation"}, man)
		said.emit("THEY'VE CALLED IT IN. Cars on the way.")
	else:
		call_t = t + float(D.get("late_call", 35.0))
		late = true
		_say("late")
		said.emit("The radio man never made it. The call goes out late.")


# ------------------------------------------------------------------ their reaction

func _waves() -> void:
	if call_t < 0.0:
		return
	for w in waves:
		if w["spawned"] or t < call_t + float(w["at"]):
			continue
		w["spawned"] = true
		_spawn_wave(w)


func next_wave_in() -> float:
	if call_t < 0.0:
		return -1.0
	for w in waves:
		if not w["spawned"]:
			return maxf(0.0, call_t + float(w["at"]) - t)
	return -1.0


func _spawn_wave(w: Dictionary) -> void:
	var R: Dictionary = D.get("rosters", {}).get(str(w["who"]), {})
	var site: Dictionary = fight.data.get("site", {})
	var roads: Array = site.get("roads", [[-30, 4], [30, 4]])
	var drops: Array = site.get("dismount", [[-20, 4.5], [20, 4.5]])
	# from the end of the road furthest from where most of your people are
	var c := Vector3.ZERO
	var n_ok := 0
	for f in fight.squad:
		if f.state == "ok":
			c += f.global_position
			n_ok += 1
	c = c / maxf(1.0, n_ok)
	var side := 0 if c.x > 0.0 else 1
	if rng.randf() < 0.3:
		side = 1 - side
	var from := Vector3(float(roads[side][0]), 0, float(roads[side][1]))
	var drop := Vector3(float(drops[side][0]), 0, float(drops[side][1]))
	_car(from, drop, R.get("car", [0.2, 0.2, 0.2]))
	var nr: Array = w["n"]
	var n := rng.randi_range(int(nr[0]), int(nr[1]))
	var titles: Array = R.get("title", ["soldier"])
	var ar: Array = R.get("acc", [0.6, 0.75])
	for k in n:
		var person := People.make(hash("%s:wave:%d:%d" % [str(fight.data.get("name", "")), _spawned, k]), "guard")
		var p := drop + Vector3((float(k) - 0.5 * (n - 1)) * 0.9, 0, 1.6 + (k % 2) * 0.6)
		var wpn := _weighted(R.get("weapons", {"pistol": 1}))
		var def := {"id": "w%d" % _spawned, "name": "%s %s" % [str(titles[rng.randi() % titles.size()]).capitalize(), person["last"]], "kind": str(R.get("kind", "guard")),
			"pos": [p.x, p.z], "yaw": PI * 0.5 if side == 0 else -PI * 0.5, "state": "alert",
			"camo": _one(R.get("camo", ["regime_low"])), "head": _one(R.get("head", ["helmet"])),
			"acc_mult": snappedf(rng.randf_range(float(ar[0]), float(ar[1])), 0.01),
			"gear": {"weapon": wpn, "round": "fmj", "attach": [], "plate": 1 if rng.randf() < float(R.get("plate", 0.0)) else 0, "mags": 4, "meds": 0}, "wave": true}
		_spawned += 1
		queued.append({"def": def, "at": t + 2.6})          # out of the car once it stops
	_say("wave", {"n": n, "who": {"police": "police", "army": "soldiers", "bureau": "the Bureau"}.get(str(w["who"]), "them")})


## Where a fresh wave heads: the nearest planted charge, else the middle of the compound.
func _goal_for() -> Vector3:
	for s in spots:
		if s["state"] == "planted":
			return s["at"]
	var c: Array = fight.data.get("site", {}).get("centre", [0, 0])
	return Vector3(float(c[0]), 0, float(c[1]))


## The cars: a box with lights that drives in and stops (looks only; it doesn't stop rounds).
func _car(from: Vector3, to: Vector3, col: Array) -> void:
	var car := Node3D.new()
	level.add_child(car)
	car.position = from
	car.rotation.y = PI * 0.5 if to.x > from.x else -PI * 0.5
	var body: Material = level.flat(Color(float(col[0]), float(col[1]), float(col[2])))
	level.box(Vector3(1.8, 0.75, 4.2), Vector3(0, 0.55, 0), body, Vector3.ZERO, false, car)
	level.box(Vector3(1.6, 0.5, 2.0), Vector3(0, 1.15, 0.2), level.flat(Color(0.08, 0.09, 0.1)), Vector3.ZERO, false, car)
	for sx in [-0.6, 0.6]:
		level.box(Vector3(0.25, 0.12, 0.05), Vector3(sx, 0.7, -2.11), level.flat(Color(1, 0.95, 0.8), 4.0), Vector3.ZERO, false, car)
	var bar: MeshInstance3D = level.box(Vector3(0.9, 0.12, 0.25), Vector3(0, 1.45, 0.2), level.flat(Color(0.2, 0.35, 1.0), 4.0), Vector3.ZERO, false, car)
	var hl := SpotLight3D.new()
	hl.position = Vector3(0, 0.8, -2.2)
	hl.light_energy = 3.0
	hl.spot_range = 18.0
	hl.spot_angle = 35.0
	car.add_child(hl)
	var tw := car.create_tween()
	tw.tween_property(car, "position", to, 2.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	cars.append({"node": car, "bar": bar})
	Audio.play_at(level, "kick", to, -12.0, 0.5)


## Fresh arrivals: out of the car after it stops; if they see nobody they walk in toward the job.
func _wave_minds() -> void:
	for q in queued.duplicate():
		if t < float(q["at"]):
			continue
		queued.erase(q)
		var ne = fight.spawn_enemy(q["def"])
		ne.set_meta("arrived_t", t)
		(ne.get_meta("ai") as Dictionary)["last_seen"] = _goal_for()
	for e in fight.enemies:
		if not e.has_meta("arrived_t"):
			continue
		if e.state != "ok":
			continue
		var ai: Dictionary = e.get_meta("ai")
		if str(ai["mode"]) == "alert" and not e.moving() and t - float(e.get_meta("arrived_t")) > 4.0:
			var g := _goal_for()
			e.go(level.path(e.global_position, g + Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(2, 5))), e.WALK)
			ai["last_seen"] = g


# ------------------------------------------------------------------ the charges

func planted() -> int:
	return spots.filter(func(s: Dictionary) -> bool: return s["state"] == "planted").size()


func _best_tech(list: Array):
	var best = null
	var bt := -1
	for f in list:
		if f.state != "ok" or f.cowering:
			continue
		var tk := int(f.st.get("tech", 0)) * 10 + (5 if f.charges > 0 else 0)
		if tk > bt:
			bt = tk
			best = f
	return best


func _sapper(delta: float) -> void:
	if aborted or fuse >= 0.0 or fight.phase != "op":
		return
	if planted() >= want or (planted() >= need and _charges_left() == 0):
		_light(fuse_len)
		return
	# who: the current one if they still can, else the best tech with a charge
	if sapper != null and (not is_instance_valid(sapper) or sapper.state != "ok" or sapper.charges <= 0 or sapper.cowering):
		_release_sapper()
	if sapper == null:
		var carriers: Array = fight.squad.filter(func(f) -> bool: return f.state == "ok" and f.charges > 0 and not f.cowering)
		if carriers.is_empty() and _fetch_charges():
			return
		if carriers.is_empty():
			if planted() >= need:
				_light(fuse_len)
			elif _charges_left() == 0 and _once("no_charges"):
				_say("no_charges")
			return
		sapper = _best_tech(carriers)
		sapper.set_meta("sapper", true)
		sapper.remove_meta("post")
		if level.cover:
			level.cover.release(sapper)
		plant_spot = {}
	if plant_spot.is_empty() or plant_spot["state"] != "":
		plant_spot = _nearest_free(sapper.global_position)
		if plant_spot.is_empty():
			return
		plant_t = 0.0
		sapper.ducked = false
		sapper.go(level.path(sapper.global_position, plant_spot["pos"]), sq.RUN)
		_say("plant_go", {"spot": str(plant_spot["name"]).to_lower()}, sapper)
		return
	# close enough to reach the thing: kneel (also when the last step is blocked by someone or something)
	var reach: bool = Vector2(sapper.global_position.x, sapper.global_position.z).distance_to(Vector2((plant_spot["at"] as Vector3).x, (plant_spot["at"] as Vector3).z)) < 2.2
	if sapper.moving():
		var moved: float = sapper.global_position.distance_to(_stuck_at)
		if moved > 0.25:
			_stuck_at = sapper.global_position
			_stuck_t = 0.0
		else:
			_stuck_t += delta
		if not (reach and (_stuck_t > 1.0 or sapper.global_position.distance_to(plant_spot["pos"]) < 0.8)):
			if _stuck_t > 4.0:
				_stuck_t = 0.0             # wedged: step clear, then try a way round to another side of it
				if not level.walkable(sapper.global_position):
					sapper.global_position = _walkable_near(sapper.global_position)
				sapper.go(level.path(sapper.global_position, _walkable_near((plant_spot["at"] as Vector3) + (sapper.global_position - (plant_spot["at"] as Vector3)).normalized() * 1.6)), sq.RUN)
			return
		sapper.stop()
	if not reach:
		var pts: Array = level.path(sapper.global_position, plant_spot["pos"])
		if pts.is_empty():
			pts = level.path(sapper.global_position, _walkable_near(plant_spot["pos"]))
		sapper.go(pts, sq.RUN)
		return
	if plant_t == 0.0:
		_say("planting", {}, sapper)
		plant_need = maxf(float(D.get("plant_min", 4.0)), float(D.get("plant_t", 7.0)) - float(D.get("plant_per_tech", 1.0)) * maxi(0, int(sapper.st.get("tech", 0)) - 1))
	if sapper.flinch > 0.9:
		plant_t = 0.0001          # hit while wiring it: start over
	sapper.busy = 0.3
	sapper.crouch = 0.9
	sapper.look_at_point = (plant_spot["at"] as Vector3) + Vector3(0, 0.6, 0)
	plant_t += delta
	if plant_t >= plant_need:
		plant_spot["state"] = "planted"
		sapper.charges -= 1
		_say("planted", {"spot": str(plant_spot["name"]).to_lower()}, sapper)
		Audio.play_at(level, "click", plant_spot["at"], -6.0)
		plant_spot = {}
		plant_t = 0.0


## The charges are on someone who's down (or dead): the nearest one still up runs over and takes them.
## true while that's happening.
func _fetch_charges() -> bool:
	var body = null
	for f in fight.squad:
		if f.state != "ok" and f.charges > 0:
			body = f
	if body == null:
		return false
	var runner = null
	if fetcher != null and is_instance_valid(fetcher) and fetcher.state == "ok" and not fetcher.cowering:
		runner = fetcher
	else:
		var bd := 1e9
		for f in fight.squad:
			if f.state == "ok" and not f.cowering and f.global_position.distance_to(body.global_position) < bd:
				bd = f.global_position.distance_to(body.global_position)
				runner = f
		if runner == null:
			return false
		if fetcher != null and is_instance_valid(fetcher):
			fetcher.remove_meta("sapper")          # the last runner lost their nerve: back to the squad brain
		fetcher = runner
		runner.set_meta("sapper", true)          # the squad brain leaves them alone for this
		runner.remove_meta("post")
		if level.cover:
			level.cover.release(runner)
		runner.go(level.path(runner.global_position, body.global_position), sq.RUN)
		runner.say("%s's got the charges! I'm getting them!" % str(body.fighter_name).split(" ")[0].capitalize(), true)
		return true
	if runner.global_position.distance_to(body.global_position) < 1.1:
		runner.charges += body.charges
		# the kit moves with the charges, so the report charges the stash once for what was used
		runner.st["charges"] = int(runner.st.get("charges", 0)) + body.charges
		body.st["charges"] = maxi(0, int(body.st.get("charges", 0)) - body.charges)
		body.charges = 0
		runner.say("Got the charges!", true)
		runner.remove_meta("sapper")
		fetcher = null
		return false
	if not runner.moving():
		runner.go(level.path(runner.global_position, body.global_position), sq.RUN)
	return true


func _charges_left() -> int:
	var n := 0
	for f in fight.squad:
		if f.state == "ok":
			n += int(f.charges)
	return n


func _nearest_free(from: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var bd := 1e9
	for s in spots:
		if s["state"] != "":
			continue
		var d := from.distance_to(s["pos"])
		if d < bd:
			bd = d
			best = s
	return best


func _release_sapper() -> void:
	if sapper != null and is_instance_valid(sapper):
		sapper.remove_meta("sapper")
	sapper = null
	plant_spot = {}
	plant_t = 0.0


## Light it now with what's on (the WITHDRAW card does this with a short fuse if enough isn't on yet).
func light_now() -> bool:
	if boomed or fuse >= 0.0 or planted() == 0:
		return false
	_light(minf(fuse_len, 15.0))
	return true


## GET EVERYONE OUT: nobody goes back for a charge (a lit fuse keeps burning).
func abort() -> void:
	aborted = true
	_release_sapper()
	if fetcher != null and is_instance_valid(fetcher):
		fetcher.remove_meta("sapper")
	fetcher = null


func _light(secs: float) -> void:
	fuse = secs
	lit_need = clampi(planted(), 1, need)          # lit early with less on: it burns on what's there
	var who = sapper
	_release_sapper()
	_say("fuse", {"t": int(secs)}, who if who != null else (sq.alive_fighters()[0] if not sq.alive_fighters().is_empty() else null))
	said.emit("FUSE LIT: %d s. Get clear of the ring." % int(secs))
	# anyone down inside the ring: the nearest one up drags them clear
	for d in fight.squad:
		if d.state != "down" or _blast_dist(d.global_position) >= blast_r + 1.0:
			continue
		var best = null
		var bd := 1e9
		for f in fight.squad:
			if f.state == "ok" and not drags.any(func(x: Dictionary) -> bool: return x["carrier"] == f):
				var dd: float = f.global_position.distance_to(d.global_position)
				if dd < bd:
					bd = dd
					best = f
		if best != null:
			best.set_meta("sapper", true)          # the squad brain leaves them to it
			best.remove_meta("post")
			best.go(level.path(best.global_position, d.global_position), sq.RUN)
			best.say("%s's down in there! I've got them!" % str(d.fighter_name).split(" ")[0].capitalize(), true)
			drags.append({"carrier": best, "body": d, "picked": false})
	# everyone else inside the ring gets clear (and holds where they land)
	for f in fight.squad:
		if f.state != "ok" or drags.any(func(x: Dictionary) -> bool: return x["carrier"] == f):
			continue
		var near := _blast_dist(f.global_position)
		if near >= blast_r + 1.0:
			continue
		sq.place(f, _clear_spot(f))


## Somewhere outside every blast ring, near them, and on the way back to where we came in.
func _clear_spot(f) -> Vector3:
	var home: Vector3 = fight._start_pos()
	var best: Vector3 = home
	var bs := 1e9
	for s in spots:
		if s["state"] != "planted":
			continue
		for k in 16:
			var a := k * TAU / 16.0
			var p: Vector3 = (s["at"] as Vector3) + Vector3(cos(a), 0, sin(a)) * (blast_r + 2.0)
			if _blast_dist(p) < blast_r + 1.5 or not level.walkable(p):
				continue
			var score: float = f.global_position.distance_to(p) * 0.6 + p.distance_to(home)
			if score < bs:
				bs = score
				best = p
	return best


func _walkable_near(p: Vector3) -> Vector3:
	for r in [1.0, 2.0, 3.0, 4.0]:
		for k in 8:
			var q: Vector3 = p + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * r
			if level.walkable(q):
				return q
	return fight._start_pos()


func _nearest_planted(p: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var bd := 1e9
	for s in spots:
		if s["state"] != "planted":
			continue
		var d := p.distance_to(s["at"])
		if d < bd:
			bd = d
			best = s["at"]
	return best


func _blast_dist(p: Vector3) -> float:
	var bd := 1e9
	for s in spots:
		if s["state"] == "planted":
			bd = minf(bd, Vector2(p.x, p.z).distance_to(Vector2((s["at"] as Vector3).x, (s["at"] as Vector3).z)))
	return bd


## Dragging the downed out of the ring: reach them, then walk out slowly with them behind.
func _drags() -> void:
	for x in drags.duplicate():
		var c = x["carrier"]
		var b = x["body"]
		if not is_instance_valid(c) or c.state != "ok" or not is_instance_valid(b) or b.state == "dead":
			if is_instance_valid(c):
				c.remove_meta("sapper")
			drags.erase(x)
			continue
		if not x["picked"]:
			if c.global_position.distance_to(b.global_position) < 1.1:
				x["picked"] = true
				c.go(level.path(c.global_position, _clear_spot(c)), sq.WALK * 0.75)
			elif not c.moving():
				c.go(level.path(c.global_position, b.global_position), sq.RUN)
			continue
		b.global_position = c.global_position + c.global_basis.z * 0.45
		b.rotation.y = c.rotation.y
		if not c.moving():
			c.remove_meta("sapper")
			c.set_meta("post", c.global_position)
			drags.erase(x)


func _fuse(delta: float) -> void:
	_drags()
	if fuse < 0.0:
		return
	if planted() < lit_need:
		fuse = -1.0
		said.emit("The fuse is dead: not enough charges on. Plant again.")
		return
	fuse -= delta
	if fuse <= 0.0:
		_boom()


## Their men try to pull a charge: one at a time, someone nobody is shooting at.
func _pullers(delta: float) -> void:
	if planted() == 0:
		return
	pull_cd -= delta
	for e in fight.enemies:
		if not e.has_meta("pulling"):
			continue
		var s: Dictionary = _spot_by_id(str(e.get_meta("pulling")))
		if e.state != "ok" or s.is_empty() or s["state"] != "planted":
			e.remove_meta("pulling")
			if not s.is_empty():
				s["pull"] = 0.0
			continue
		if e.moving():
			continue
		if e.global_position.distance_to(s["pos"]) > 1.4:
			e.go(level.path(e.global_position, s["pos"]), e.RUN)
			continue
		e.crouch = 0.9
		e.busy = 0.3
		s["pull"] = float(s["pull"]) + delta
		if float(s["pull"]) >= float(D.get("pull_t", 5.0)):
			s["state"] = ""
			s["pull"] = 0.0
			e.remove_meta("pulling")
			_say("pulled", {"spot": str(s["name"]).to_lower()})
	if pull_cd > 0.0 or fight.enemies.any(func(e) -> bool: return e.has_meta("pulling")):
		return
	pull_cd = float(D.get("pull_every", 8.0))
	var best = null
	var bs: Dictionary = {}
	var bd := 25.0
	for e in fight.enemies:
		if e.state != "ok" or e.kind == "vip" or (e.get_meta("def") as Dictionary).get("timid", false) or not e.has_meta("ai"):
			continue
		if str(e.get_meta("ai")["mode"]) != "combat" or en._under_fire(e):
			continue
		for s in spots:
			if s["state"] != "planted":
				continue
			var d: float = e.global_position.distance_to(s["pos"])
			if d < bd:
				bd = d
				best = e
				bs = s
	if best != null:
		best.set_meta("pulling", bs["id"])
		if level.cover:
			level.cover.release(best)
		best.ducked = false
		best.go(level.path(best.global_position, bs["pos"]), best.RUN)
		_say("pull", {}, best)


func _spot_by_id(id: String) -> Dictionary:
	for s in spots:
		if s["id"] == id:
			return s
	return {}


# ------------------------------------------------------------------ the blast

func _boom() -> void:
	boomed = true
	boom_t = 0.0
	fuse = -1.0
	var hits: Array = []
	for s in spots:
		if s["state"] != "planted":
			continue
		s["state"] = "blown"
		blown += 1
		var at: Vector3 = s["at"]
		level._boom(at + Vector3(0, 1.0, 0), Color(1.0, 0.6, 0.25), 60.0)
		Audio.play_at(level, "blast", at, 4.0)
		en.noise(at, 60.0)
		_scorch(at)
		hits.append(at)
	for a in fight.squad + fight.enemies + fight.civilians:
		if a.state == "dead":
			continue
		var bd := 1e9
		for h in hits:
			bd = minf(bd, a.global_position.distance_to(h))
		if bd < blast_r:
			a.take_blast(BLAST_DMG * pow(1.0 - bd / blast_r, 1.3), a.global_position)
	for e in fight.enemies:
		e.remove_meta("pulling")
	if type == "mast":
		_topple()
		_say("boom_mast", {}, sq.alive_fighters()[0] if not sq.alive_fighters().is_empty() else null)
	else:
		for fl in floods:
			(fl["light"] as Light3D).light_energy = 0.0
		for l in level.lights:
			l["base"] = 0.0
			(l["light"] as Light3D).light_energy = 0.0
			if l.get("mesh") != null:
				(l["mesh"] as MeshInstance3D).visible = false
		_say("boom_transformer", {}, sq.alive_fighters()[0] if not sq.alive_fighters().is_empty() else null)
	sq.have_objective = true
	sq.log_line.emit(str(obj.get("done_line", "IT'S DOWN")))
	sq.objective_done.emit()


## Black ground and a fire where a charge went.
func _scorch(at: Vector3) -> void:
	level.box(Vector3(2.4, 0.01, 2.4), at + Vector3(0, 0.01, 0), level.flat(Color(0.05, 0.045, 0.04)), Vector3(0, rng.randf() * TAU, 0))
	var fire := OmniLight3D.new()
	fire.position = at + Vector3(0, 0.8, 0)
	fire.light_color = Color(1.0, 0.5, 0.18)
	fire.light_energy = 2.5
	fire.omni_range = 6.0
	level.add_child(fire)
	var tw := fire.create_tween().set_loops()
	tw.tween_property(fire, "light_energy", 1.4, 0.13)
	tw.tween_property(fire, "light_energy", 2.8, 0.17)


## The mast leans away from its blown legs and comes down.
func _topple() -> void:
	if tower == null:
		return
	var dir := Vector3.ZERO
	for s in spots:
		if s["state"] == "blown":
			dir += (s["at"] as Vector3) - tower.position
	dir.y = 0.0
	if dir.length() < 0.1:
		dir = Vector3(1, 0, 0)
	dir = dir.normalized()
	var axis := Vector3.UP.cross(dir).normalized()
	var tw := tower.create_tween()
	tw.tween_interval(0.6)
	tw.tween_method(func(a: float) -> void: tower.basis = Basis(axis, a), 0.0, 0.08, 1.2).set_ease(Tween.EASE_IN)
	tw.tween_method(func(a: float) -> void: tower.basis = Basis(axis, a), 0.08, PI * 0.48, 2.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		var end := tower.position + dir * 24.0
		level._boom(end + Vector3(0, 1, 0), Color(1.0, 0.8, 0.6), 25.0)
		Audio.play_at(level, "blast", end, 0.0, 0.7))


## After the blast: a breath, then out. On open ground nobody goes back in to bound out from the deepest man:
## everyone runs straight home, the first ones there turn and cover the rest. Anyone down: the usual bound
## out with carriers (v2/combat/squad_ai.gd).
func _after(delta: float) -> void:
	boom_t += delta
	if fight.phase != "op" or boom_t < 1.8:
		return
	var home: Vector3 = fight._start_pos()
	if not _out:
		_out = true
		if fight.squad.any(func(f) -> bool: return f.state == "down"):
			sq.bound_out(false)
			return
		sq.task = {"type": "exit", "t": 0.0}
		var i := 0
		for f in sq.alive_fighters():
			f.remove_meta("post")
			f.cowering = false
			f.hold_fire = false
			if level.cover:
				level.cover.release(f)
			f.ducked = false
			f.go(level.path(f.global_position, home + Vector3((i % 2) * 1.0 - 0.5, 0, (i / 2) * 0.9)), sq.RUN)
			i += 1
		return
	if str(sq.task.get("type", "")) != "exit":
		return
	sq.task["t"] = float(sq.task["t"]) + delta
	var all_home := true
	for f in sq.alive_fighters():
		var d: float = f.global_position.distance_to(home)
		if d > 2.6:
			all_home = false
			if not f.moving():
				f.go(level.path(f.global_position, home), sq.RUN)
		elif not f.moving():
			f.crouch = 0.6            # home: turn and cover the ones still coming
			if f.target == null:
				f.look_at_point = _goal_for() + Vector3(0, 1.2, 0)
	if all_home or float(sq.task["t"]) > 90.0:
		sq.task = {"type": "done", "abort": false}
		sq.exfil_done.emit()


# ------------------------------------------------------------------ what the op report and the town get

func result() -> Dictionary:
	return {"blown": blown, "need": need, "count": spots.size(), "planted": planted(), "late": late}


func hud_line() -> String:
	if boomed:
		return str(obj.get("done_line", "DOWN")) + "  - get out"
	var bits: Array = ["CHARGES %d/%d" % [planted(), want]]
	if fuse >= 0.0:
		bits.append("FUSE %d" % int(ceil(fuse)))
	var nw := next_wave_in()
	if call_t >= 0.0 and nw >= 0.0:
		bits.append("CARS ~%d s" % int(ceil(nw / 5.0) * 5.0))
	elif alarm_t >= 0.0 and call_t < 0.0:
		bits.append("RADIO!")
	if fight.enemies.any(func(e) -> bool: return e.has_meta("pulling")):
		bits.append("THEY'RE PULLING A CHARGE")
	return "   ".join(PackedStringArray(bits))


## On the overview: the spots (planted ones blink), the sapper's progress, the blast ring once lit.
func draw(ci: CanvasItem, ov, img: Rect2) -> void:
	if img.size.x <= 0.0 or img.size.y <= 0.0:
		return
	var sc := img.size / Vector2(ov.vp.size)
	var to := func(p: Vector3) -> Vector2:
		var px: Vector2 = ov.to_px(p)
		return Vector2(-9999, -9999) if px.x < 0 else img.position + px * sc
	var red := Color(1.0, 0.3, 0.2)
	var amber := Color(0.95, 0.72, 0.3)
	var blink := fmod(t, 0.8) < 0.4
	for s in spots:
		var p: Vector2 = to.call(s["at"])
		if p.x < -9000:
			continue
		match str(s["state"]):
			"":
				ci.draw_arc(p, 7.0, 0, TAU, 20, amber, 1.5)
				ci.draw_line(p + Vector2(-4, -4), p + Vector2(4, 4), amber, 1.5)
				ci.draw_line(p + Vector2(-4, 4), p + Vector2(4, -4), amber, 1.5)
			"planted":
				ci.draw_circle(p, 5.0, red if blink else red.darkened(0.5))
				ci.draw_arc(p, 8.0, 0, TAU, 20, red, 1.5)
				if float(s["pull"]) > 0.0:
					ci.draw_arc(p, 11.0, -PI * 0.5, -PI * 0.5 + TAU * float(s["pull"]) / float(D.get("pull_t", 5.0)), 20, Color(0.6, 0.8, 1.0), 2.0)
			"blown":
				ci.draw_circle(p, 6.0, Color(0.1, 0.08, 0.06))
		if fuse >= 0.0 and s["state"] == "planted":
			# the blast ring: sample a circle on the ground
			var pts := PackedVector2Array()
			for k in 33:
				var a := k * TAU / 32.0
				pts.append(to.call((s["at"] as Vector3) + Vector3(cos(a), 0, sin(a)) * blast_r))
			if not Array(pts).any(func(q: Vector2) -> bool: return q.x < -9000):
				ci.draw_polyline(pts, Color(red, 0.75 if blink else 0.4), 2.0)
	if not plant_spot.is_empty() and plant_t > 0.0:
		var pp: Vector2 = to.call(plant_spot["at"])
		if pp.x > -9000:
			ci.draw_arc(pp, 11.0, -PI * 0.5, -PI * 0.5 + TAU * plant_t / plant_need, 24, amber, 2.5)


func _one(a: Array):
	return a[rng.randi() % a.size()] if not a.is_empty() else null


func _weighted(w: Dictionary) -> String:
	var tot := 0.0
	for k in w:
		tot += float(w[k])
	var r := rng.randf() * tot
	for k in w:
		r -= float(w[k])
		if r <= 0.0:
			return str(k)
	return str(w.keys()[0])
