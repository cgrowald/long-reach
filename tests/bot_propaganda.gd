extends SceneTree
## Bot check (A4 propaganda: v2/sim/square_gen.gd, v2/combat/propaganda.gd, v2/sim/propaganda.gd).
## Rules: every front district gets a square; a square has the poster, the flag and the wall, the kiosk radio,
## more police and crowd in the evening; a good reel grows Nod and the district; a finished mural stands for
## nights (mood and followers), then is painted over (one more policeman); it all survives a save.
## Fight: the square at night; PASS = the poster, the flag and the mural all get done, the camera caught at
## least one good shot, the reel has points, and the team gets out (the report).
## Run: $GODOT --headless --fixed-fps 60 --path . --script tests/bot_propaganda.gd

const GameState := preload("res://v2/sim/game_state.gd")
const Targets := preload("res://v2/sim/targets.gd")
const Town := preload("res://v2/sim/town.gd")
const SiteGen := preload("res://v2/sim/site_gen.gd")
const Prop := preload("res://v2/sim/propaganda.gd")

var fight
var t := 0.0
var stage := 0
var fails: Array = []


func _initialize() -> void:
	load("res://v2/sim/save_store.gd").dir = "user://bot_saves"          # never the real saves
	load("res://v2/sim/settings.gd").path = "user://bot_settings.cfg"


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails.append(what)


func _rules() -> void:
	var st = GameState.new_game(4242)
	var L: Array = Targets.list(st)
	var sqs: Array = L.filter(func(x: Dictionary) -> bool: return str(x["type"]) == "square")
	_check(not sqs.is_empty(), "no squares on the front")
	var lv := SiteGen.generate("square", 5)
	var jobs: Array = lv.get("objective", {}).get("jobs", [])
	_check(jobs.size() == 3 and str(lv["objective"]["kind"]) == "propaganda", "the square's jobs: %s" % str(jobs))
	_check((lv["enemies"] as Array).any(func(e: Dictionary) -> bool: return e.get("radio", false)), "nobody in the kiosk has the radio")
	var night_e: int = (lv["enemies"] as Array).filter(func(e: Dictionary) -> bool: return not e.has("hours")).size()
	var night_c: int = (lv["civilians"] as Array).filter(func(e: Dictionary) -> bool: return not e.has("hours")).size()
	_check(night_e < (lv["enemies"] as Array).size() and night_c < (lv["civilians"] as Array).size(), "the evening isn't busier than the night")
	if sqs.is_empty():
		return
	var sq: Dictionary = sqs[0]
	var did := str(sq["district"])
	var m: Dictionary = load("res://v2/sim/intel_market.gd")._m(st)
	var f0 := int(m.get("followers", 0))
	var lines: Array = Targets.after_hit(st, sq, {"outcome": "success", "points": 75, "mural": true, "stage": 3, "words": "PLACEHOLDER: LOOK UP", "civ_hurt": 0})
	_check(int(m.get("followers", 0)) >= f0 + 25, "followers from the reel: %d -> %d" % [f0, int(m.get("followers", 0))])
	_check(Prop.mural_up(st, did), "the mural isn't standing")
	_check(lines.any(func(l) -> bool: return str(l).contains("STATENET")), "the regime didn't answer: %s" % str(lines))
	_check(Prop.status_line(st).contains("MURAL"), "the Targets header doesn't show the mural")
	var f1 := int(m.get("followers", 0))
	var nl: Array = Prop.night(st)
	_check(int(m.get("followers", 0)) > f1 and not nl.is_empty(), "a standing mural did nothing overnight")
	var r0 := int(sq.get("reinforce", 0))
	var over := false
	for k in 12:
		st.day = int(st.day) + 1
		if Prop.night(st).any(func(l) -> bool: return str(l).contains("painted over")):
			over = true
			break
	_check(over and int(sq.get("reinforce", 0)) == r0 + 1, "the mural was never painted over (reinforce %d)" % int(sq.get("reinforce", 0)))
	var st2 = GameState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	_check((Prop.ps(st2)["reels"] as Array).size() == 1, "the reels didn't survive a save")


func _physics_process(delta: float) -> bool:
	t += delta
	var game = root.get_node_or_null("/root/Game")
	match stage:
		0:
			if t > 0.3:
				_rules()
				game.set_meta("fight_level", "site:square:5")
				game.set_meta("fight_plan", {"hour": "night", "entry": "road"})
				change_scene_to_file("res://v2/combat/fight.tscn")
				stage = 1
		1:
			fight = current_scene
			if fight == null or fight.get("sab") == null or fight.sab == null or t < 1.0:
				return false
			if fight.phase == "deploy":
				fight._deploy_go()
			stage = 2
			t = 0.0
		2:
			var S = fight.sab
			if OS.get_environment("BOT_VERBOSE") != "" and int(t * 60) % 600 == 0:
				print("t=%.0f %s score=%d them=%s us=%s" % [t, S.hud_line(), S.score, str(fight.enemies.map(func(e) -> String: return e.state)), str(fight.squad.map(func(a) -> String: return a.state))])
			if fight.phase == "report" or t > 300.0:
				var done: Array = S.jobs.filter(func(j: Dictionary) -> bool: return j["finished"]).map(func(j: Dictionary) -> String: return str(j["id"]))
				_check(done.size() == 3, "jobs done: %s" % str(done))
				_check(S.reel.any(func(r: Dictionary) -> bool: return r["how"] == "camera" and int(r["points"]) > 0), "no good shot on the reel: %s" % str(S.reel))
				_check(S.score > 0, "the reel scored %d" % S.score)
				_check(fight.phase == "report", "the team never got out (t %.0f)" % t)
				_check(S.headline() == "THE WALL SPEAKS", "headline %s" % S.headline())
				_check(fight.outcome == "success", "a finished wall came home as %s" % fight.outcome)
				_check(fight.squad.any(func(a) -> bool: return int(a.st["paints"]) - a.paints == 1), "the paint was never used up")
				print("   reel %d: %s" % [S.score, str(S.reel.map(func(r: Dictionary) -> String: return "%s %+d %s" % [r["what"], r["points"], r["how"]]))])
				return _done()
	return false


func _done() -> bool:
	print("%s bot_propaganda: %s" % ["PASS" if fails.is_empty() else "FAIL", "squares, reel, mural, the regime's answer" if fails.is_empty() else str(fails)])
	return true
