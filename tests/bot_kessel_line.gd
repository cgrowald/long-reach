extends SceneTree
## Bot check (M4 V6.0, the line): Kessel Road from the road in the morning, set up like a player would
## (each fighter behind a different bit of cover in the ring, wedges fanned toward them), then push the
## back room once it's quiet. PASS = the deputy is taken and nobody of ours is dead.
## Run: $GODOT --headless --fixed-fps 60 --path . --script tests/bot_kessel_line.gd

var fight
var t := 0.0
var stage := 0
var quiet_t := 0.0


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
			change_scene_to_file("res://v2/combat/fight.tscn")
			stage = 1
		return false
	if stage == 1:
		fight = current_scene
		if fight == null or fight.get("line") == null:
			return false
		if fight.phase != "deploy":
			print("FAIL bot_kessel_line: no set-up screen (phase %s)" % fight.phase)
			return true
		_setup()
		fight._deploy_go()
		stage = 2
		t = 0.0
		return false
	var sq = fight.sq
	quiet_t = 0.0 if sq.in_contact else quiet_t + delta
	if stage == 2 and t > 10.0 and (quiet_t > 6.0 or t > 70.0):
		fight.issue("push", "PUSH", "Push in.", "back")
		stage = 3
	if fight.phase == "report" or t > 260.0:
		var dead: int = fight.squad.filter(func(a) -> bool: return a.state == "dead").size()
		var ok: bool = sq.vip_outcome == "taken" and dead == 0
		print("%s bot_kessel_line: outcome=%s vip=%s dead=%d t=%.0f" % ["PASS" if ok else "FAIL", fight.outcome, sq.vip_outcome, dead, t])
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
