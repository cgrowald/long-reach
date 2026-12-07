extends SceneTree
## Bot check (A3: frags, smoke, SUPPRESS, the shotgun breach, our MG; v2/combat/kit.gd).
## Rules: frags and smoke in a rig reach the fight and get spent after it; the MG flag goes through.
## Kessel Road: smoke blocks sight both ways (and not blasts), a SMOKE order makes a cloud, a FRAG order goes off,
## SUPPRESS puts our rounds on a spot, the report says so. A generated office: a kick on a locked door turns into
## the shotgun when someone carries one, and the door opens.
## Run: $GODOT --headless --fixed-fps 60 --path . --script tests/bot_kit.gd

const GameState := preload("res://v2/sim/game_state.gd")
const Loadout := preload("res://v2/sim/loadout.gd")

var fight
var t := 0.0
var stage := 0
var fails: Array = []
var smoke_at := Vector3.ZERO
var p1 := Vector3.ZERO
var p2 := Vector3.ZERO
var shots0 := 0
var door: Dictionary = {}


func _initialize() -> void:
	load("res://v2/sim/save_store.gd").dir = "user://bot_saves"          # never the real saves
	load("res://v2/sim/settings.gd").path = "user://bot_settings.cfg"


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails.append(what)


func _rules() -> void:
	var st = GameState.new_game(31)
	var p: Dictionary = st.people[0]
	p["grid"].append({"gear": "frag", "at": [0, 0]})
	p["grid"].append({"gear": "smoke", "at": [1, 0]})
	var f := Loadout.to_fighter(st, p)
	_check(int(f["gear"]["frags"]) == 1 and int(f["gear"]["smokes"]) == 1, "frag/smoke not counted: %s" % str(f["gear"]))
	_check(not f.get("lmg", true), "a bolt action counted as an MG")
	Loadout.apply_op(st, [{"id": p["id"], "state": "ok", "used": {"frags": 1, "smokes": 0}}], [])
	_check(not p["grid"].any(func(e: Dictionary) -> bool: return e["gear"] == "frag") and p["grid"].any(func(e: Dictionary) -> bool: return e["gear"] == "smoke"), "the thrown frag wasn't taken out of the rig")
	var R := load("res://v2/combat/rules.gd")
	var s: Dictionary = R.stats({"weapon": "lmg", "frags": 2, "smokes": 1})
	_check(str(s["wid"]) == "lmg" and int(s["frags"]) == 2 and float(s["suppress_r"]) > 0.0, "our MG stats: %s" % str(s))


func _physics_process(delta: float) -> bool:
	t += delta
	var game = root.get_node_or_null("/root/Game")
	match stage:
		0:
			if t > 0.3:
				_rules()
				game.set_meta("fight_level", "combat/kessel_road")
				game.set_meta("fight_plan", {"hour": "morning", "entry": "front"})
				change_scene_to_file("res://v2/combat/fight.tscn")
				stage = 1
		1:
			fight = current_scene
			if fight == null or fight.get("kit") == null or fight.kit == null:
				return false
			_check(fight.SHOUTS.size() == 13, "the shout wheel has %d shouts" % fight.SHOUTS.size())
			if fight.phase == "deploy":
				fight._deploy_go()
			for a in fight.squad:
				a.frags = 2
				a.smokes = 2
			# smoke test spot: in front of the team, a clear line across it
			var c: Vector3 = fight._start_pos()
			var fwd: Vector3 = (fight._toward() - c).normalized()
			for k in 12:
				smoke_at = c + fwd * (4.0 + k)
				smoke_at.y = 0.0
				var side := fwd.cross(Vector3.UP).normalized() * 3.5
				p1 = smoke_at - side + Vector3(0, 1.1, 0)
				p2 = smoke_at + side + Vector3(0, 1.1, 0)
				if fight.level.solid_line(p1, p2):
					break
			fight.level.add_smoke(smoke_at)
			stage = 2
			t = 0.0
		2:
			if t > 3.0:
				_check(not fight.level.clear_line(p1, p2), "smoke didn't block the line")
				_check(fight.level.solid_line(p1, p2), "smoke counted as a wall for blasts")
				stage = 3
				t = 0.0
		3:
			if t > 22.0:
				_check(fight.level.clear_line(p1, p2), "the smoke never cleared")
				# order a smoke and a frag, then suppress a spot near them
				var a = fight.squad[0]
				var fwd: Vector3 = (fight._toward() - a.global_position)
				fwd.y = 0.0
				var tp: Vector3 = a.global_position + fwd.normalized() * 9.0
				fight.issue("smoke", "SMOKE", "Smoke there!", tp + fwd.normalized().cross(Vector3.UP) * 3.0)
				fight.issue("frag", "FRAG", "Frag it!", tp)
				var e = null
				for x in fight.enemies:
					if x.state == "ok":
						e = x
						break
				shots0 = 0
				for f in fight.squad:
					shots0 += f.shots
				fight.issue("suppress", "SUPPRESS", "Suppress!", e.global_position if e != null else tp + fwd.normalized() * 8.0)
				stage = 4
				t = 0.0
		4:
			if t > 6.0:
				_check(fight.nades.smokes_thrown >= 1 and not fight.level.smokes.is_empty(), "the SMOKE order made no cloud")
				_check(fight.nades.thrown >= 1 and fight.nades.blasts >= 1 and fight.kit.frags >= 1, "the FRAG order didn't go off (thrown %d, blasts %d)" % [fight.nades.thrown, fight.nades.blasts])
				var shots := 0
				for f in fight.squad:
					shots += f.shots
				_check(fight.kit.suppress_orders == 1 and shots > shots0, "SUPPRESS: no rounds went down (%d -> %d)" % [shots0, shots])
				_check(fight.kit.summary().any(func(l) -> bool: return str(l).begins_with("Frags thrown")), "no report line for the frags")
				game.set_meta("fight_level", "gen:office:5")
				game.set_meta("fight_plan", {})
				change_scene_to_file("res://v2/combat/fight.tscn")
				stage = 5
				t = 0.0
		5:
			fight = current_scene
			if fight == null or fight.get("kit") == null or fight.kit == null or t < 1.0:
				return false
			if fight.phase == "deploy":
				fight._deploy_go()
			var sg = fight.squad[fight.squad.size() - 1]
			sg.st["wid"] = "pump_shotgun"
			sg.mag_rounds = maxi(sg.mag_rounds, 4)
			# the nearest closed door, locked
			var bd := 1e9
			for d in fight.level.doors:
				if d["state"] != "closed":
					continue
				var dd: float = fight.level.door_world(d).distance_to(fight.squad[0].global_position)
				if dd < bd:
					bd = dd
					door = d
			if door.is_empty():
				fails.append("no closed door in the office")
				return _done()
			door["locked"] = true
			fight.sq.order("breach", door, [], true)
			stage = 6
			t = 0.0
		6:
			if fight.sq.shotguns >= 1 and door["state"] != "closed":
				return _done()
			if t > 60.0:
				fails.append("the locked door was never shot open (shotguns %d, door %s, task %s)" % [fight.sq.shotguns, door["state"], str(fight.sq.task.get("type"))])
				return _done()
	return false


func _done() -> bool:
	print("%s bot_kit: %s" % ["PASS" if fails.is_empty() else "FAIL", "frags, smoke, suppress, shotgun" if fails.is_empty() else str(fails)])
	return true
