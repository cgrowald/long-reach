extends SceneTree
## Bot check (A8a windows: v2/sim/building_gen.gd _windows, v2/combat/level.gd).
## Rules: generated buildings get windows on outside walls with open ground beyond, never in a door, never in a
## wall two rooms share; libraries have the most, police posts' are barred; every layout still checks clean;
## a window man stands inside his window looking out.
## Fight (a barred police post): you see and shoot through a window above the sill, not through the sill; the
## first round through breaks the glass and the guards hear it; bars sit on the line.
## Run: $GODOT --headless --fixed-fps 60 --path . --script tests/bot_windows.gd

const BG := preload("res://v2/sim/building_gen.gd")

var t := 0.0
var stage := 0
var fails: Array = []
var police_seed := -1


func _initialize() -> void:
	load("res://v2/sim/save_store.gd").dir = "user://bot_saves"          # never the real saves
	load("res://v2/sim/settings.gd").path = "user://bot_settings.cfg"


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails.append(what)


func _rect(r: Dictionary) -> Rect2:
	var a: Array = r["rect"]
	return Rect2(Vector2(minf(a[0], a[2]), minf(a[1], a[3])), Vector2(absf(a[2] - a[0]), absf(a[3] - a[1])))


func _rules() -> void:
	var per := {}
	for ty in ["bar", "office", "clinic", "gun_shop", "police", "library", "depot"]:
		var n := 0
		for sd in 12:
			var lv: Dictionary = BG.generate(ty, sd)
			var probs: Array = BG.check(lv)
			_check(probs.is_empty(), "%s:%d layout: %s" % [ty, sd, str(probs)])
			var rooms := {}
			for r in lv["rooms"]:
				rooms[r["id"]] = r
			for w in lv.get("windows", []):
				n += 1
				var p := Vector2(float(w["pos"][0]), float(w["pos"][1]))
				var nrm := Vector2(float(w["normal"][0]), float(w["normal"][1]))
				_check(rooms.has(w["room"]) and _rect(rooms[w["room"]]).grow(0.05).has_point(p), "%s:%d %s not on its room's wall" % [ty, sd, w["id"]])
				_check(rooms.has(w["out"]) and rooms[w["out"]].get("outdoor", false) and _rect(rooms[w["out"]]).has_point(p + nrm * 0.6), "%s:%d %s doesn't look out on open ground" % [ty, sd, w["id"]])
				for r in lv["rooms"]:
					if r["id"] != w["room"] and not r.get("outdoor", false) and _rect(r).has_point(p + nrm * 0.3):
						_check(false, "%s:%d %s looks into %s" % [ty, sd, w["id"], r["id"]])
				for d in lv["doors"]:
					if d["axis"] != w["axis"]:
						continue
					var dp := Vector2(float(d["pos"][0]), float(d["pos"][1]))
					var same := absf(dp.x - p.x) < 0.05 if d["axis"] == "x" else absf(dp.y - p.y) < 0.05
					var gap := absf(dp.y - p.y) if d["axis"] == "x" else absf(dp.x - p.x)
					_check(not same or gap > (float(d.get("w", 1.0)) + float(w["w"])) * 0.5 + 0.5, "%s:%d %s in door %s" % [ty, sd, w["id"], d["id"]])
				_check(bool(w.get("barred", false)) == (ty == "police"), "%s windows barred=%s" % [ty, str(w.get("barred", false))])
				if ty == "police" and police_seed < 0:
					police_seed = sd
			for e in lv["enemies"]:
				if e.has("window"):
					var wn: Array = (lv["windows"] as Array).filter(func(x: Dictionary) -> bool: return x["id"] == e["window"])
					_check(not wn.is_empty(), "window man at a window that isn't there")
		per[ty] = n / 12.0
	_check(float(per["library"]) > float(per["police"]) and float(per["library"]) >= 2.0, "window counts: %s" % str(per))
	_check(police_seed >= 0, "no police post with a window in 12 tries")
	print("   windows per building: %s" % str(per))


func _physics_process(delta: float) -> bool:
	t += delta
	var game = root.get_node_or_null("/root/Game")
	match stage:
		0:
			if t > 0.3:
				_rules()
				if police_seed < 0:
					return _done()
				game.set_meta("fight_level", "gen:police:%d" % police_seed)
				game.set_meta("fight_plan", {})
				change_scene_to_file("res://v2/combat/fight.tscn")
				stage = 1
		1:
			var fight = current_scene
			if fight == null or fight.get("sq") == null or t < 1.5:
				return false
			var L = fight.level
			var ws: Array = L.windows.filter(func(w: Dictionary) -> bool: return w["barred"])
			_check(not ws.is_empty(), "the police post's window didn't make it into the level")
			if ws.is_empty():
				return _done()
			var w: Dictionary = ws[0]
			var c := Vector3(w["pos"].x, 0, w["pos"].y)
			var n := Vector3(w["normal"].x, 0, w["normal"].y)
			var along := Vector3(0, 0, 1) if w["axis"] == "x" else Vector3(1, 0, 0)
			var off := along * 0.25          # between two bars' worth of light; the bars have no collision
			_check(L.solid_line(c + n * 3.0 + Vector3(0, 1.5, 0) + off, c - n * 2.0 + Vector3(0, 1.5, 0) + off), "you can't see through the window")
			_check(not L.solid_line(c + n * 3.0 + Vector3(0, 0.5, 0), c - n * 2.0 + Vector3(0, 0.5, 0)), "a line under the sill went through")
			_check(not L.solid_line(c + n * 3.0 + Vector3(0, 2.4, 0), c - n * 2.0 + Vector3(0, 2.4, 0)), "a line over the lintel went through")
			_check(L.bars_between(c + n * 3.0 + Vector3(0, 1.5, 0), c - n * 2.0 + Vector3(0, 1.5, 0)), "the bars aren't on the line")
			var heard := [false]
			L.window_broken.connect(func(_at: Vector3) -> void: heard[0] = true)
			L.window_hit(c + n * 3.0 + Vector3(0, 1.5, 0), c - n * 2.0 + Vector3(0, 1.5, 0))
			_check(w["broken"] and not (w["pane"] as Node3D).visible, "the glass didn't break")
			_check(heard[0] and not fight.en.noises.is_empty(), "nobody heard the glass")
			return _done()
	return false


func _done() -> bool:
	print("%s bot_windows: %s" % ["PASS" if fails.is_empty() else "FAIL", "windows placed, see-through, sill and lintel solid, glass breaks loud" if fails.is_empty() else str(fails.slice(0, 6))])
	return true
