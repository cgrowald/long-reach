extends SceneTree
## Bot check (A2, their army): Kessel Road with the roadblock guards swapped for an army fire team (NCO, machine
## gunner, grenadier, rifleman). Set up like a player would, hold the ring a while (sitting still invites the
## grenade), then push. PASS = the NCO gave orders (suppress at least), a grenade was thrown and went off, the
## machine gun put rounds down, their NCO was put out of the fight (down, ran or gave up), and the fight ended.
## Run: $GODOT --headless --fixed-fps 60 --path . --script tests/bot_army_fight.gd

var fight
var t := 0.0
var stage := 0
var quiet_t := 0.0
var mg_shots := 0


func _initialize() -> void:
	load("res://v2/sim/save_store.gd").dir = "user://bot_saves"          # never the real saves
	load("res://v2/sim/settings.gd").path = "user://bot_settings.cfg"


func _physics_process(delta: float) -> bool:
	t += delta
	var game = root.get_node_or_null("/root/Game")
	if stage == 0:
		if t > 0.3:
			game.set_meta("fight_level", "combat/kessel_road")
			game.set_meta("fight_plan", {"hour": "morning", "entry": "front"})
			game.set_meta("fight_squad", "army_fireteam")
			change_scene_to_file("res://v2/combat/fight.tscn")
			stage = 1
		return false
	if stage == 1:
		fight = current_scene
		if fight == null or fight.get("line") == null or fight.get("squads") == null:
			return false
		if fight.phase != "deploy":
			print("FAIL bot_army_fight: no set-up screen (phase %s)" % fight.phase)
			return true
		_setup()
		fight._deploy_go()
		stage = 2
		t = 0.0
		return false
	var sq = fight.sq
	var S = fight.squads
	for e in fight.enemies:
		if e.get_meta("def").get("lmg", false):
			mg_shots = maxi(mg_shots, e.shots)
	quiet_t = 0.0 if sq.in_contact else quiet_t + delta
	if OS.get_environment("BOT_VERBOSE") != "" and int(t * 60) % 600 == 0:
		print("t=%.0f orders=%s thrown=%d blasts=%d nco_downs=%d step=%d mg=%d them=%s us=%s" % [t, str(S.orders), fight.nades.thrown, fight.nades.blasts, S.nco_downs, S.step_ups, mg_shots,
			str(fight.enemies.map(func(e) -> String: return e.state)), str(fight.squad.map(func(a) -> String: return a.state))])
	if OS.get_environment("BOT_VERBOSE") == "2" and int(t * 60) % 300 == 0:
		for a in fight.squad:
			var hb = a.get_meta("hit_by") if a.has_meta("hit_by") else null
			print("   %s %s hp=%.0f sup=%.2f duck=%s by=%s" % [a.fighter_name, a.state, a.hp, a.suppress, str(a.ducked), str(hb.get_meta("def").get("role")) if hb != null and is_instance_valid(hb) else "-"])
		for e in fight.enemies:
			print("   E %s %s %s acc=%.2f shots=%d hits=%d" % [e.fighter_name, e.get_meta("def").get("role"), e.state, e.st["acc"], e.shots, e.hits])
	if stage == 2 and t > 40.0 and (quiet_t > 6.0 or t > 110.0):
		fight.issue("push", "PUSH", "Push in.", "back")
		stage = 3
	if stage == 3 and t > 150.0 and fight.phase == "op":
		fight._on_leave_chosen("everyone")          # what a player does when it's going nowhere
		stage = 4
	if fight.phase == "report" or t > 300.0:
		var dead: int = fight.squad.filter(func(a) -> bool: return a.state == "dead").size()
		var fails: Array = []
		if int(S.orders.get("suppress", 0)) < 1:
			fails.append("no suppress order")
		if fight.nades.their_thrown < 1 or fight.nades.blasts < 1:
			fails.append("no grenade")
		if mg_shots < 8:
			fails.append("the MG barely fired")
		var nco_out := false
		for tag in S.squads:
			var n0 = S.squads[tag]["first_nco"]
			if n0 != null and is_instance_valid(n0) and n0.state != "ok":
				nco_out = true
		if not nco_out:
			fails.append("their NCO was never put out of the fight")
		if fight.phase != "report":
			fails.append("the fight never ended")
		if S.summary().is_empty():
			fails.append("no squad summary")
		print("%s bot_army_fight: outcome=%s orders=%s grenades=%d/%d mg=%d nco_downs=%d step_ups=%d dead=%d t=%.0f %s" % ["PASS" if fails.is_empty() else "FAIL",
			fight.outcome, str(S.orders), fight.nades.thrown, fight.nades.blasts, mg_shots, S.nco_downs, S.step_ups, dead, t, "" if fails.is_empty() else str(fails)])
		return true
	return false


func _setup() -> void:
	var cv = fight.level.cover
	var c: Vector3 = fight._start_pos()
	var obj: Vector3 = fight._toward()
	var used: Array = []
	for a in fight.squad:
		var bs = null
		var bd := 1e9
		for s in cv.spots:
			if used.has(s) or (s["pos"] as Vector3).distance_to(c) > 7.0 or not cv.good_against(s, obj):
				continue
			var d: float = (s["pos"] as Vector3).distance_to(obj)
			if d < bd:
				bd = d
				bs = s
		if bs != null:
			used.append(bs)
			fight._deploy_move(a, bs["pos"])
	var fwd: Vector3 = (obj - c).normalized()
	var n: int = fight.squad.size()
	for i in n:
		var a = fight.squad[i]
		fight.line.aim_sector(a, a.global_position + fwd.rotated(Vector3.UP, -(float(i) - (n - 1) * 0.5) * 0.75) * 6.0, 0.55)
