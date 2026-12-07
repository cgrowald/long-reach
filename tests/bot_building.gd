extends SceneTree
## Bot check: a raid on a generated building (M4 V3). The bot answers every door with "open" and every
## objection with "do it anyway". PASS = the op ends in success.
## Run: $GODOT --headless --fixed-fps 60 --path . --script tests/bot_building.gd -- gen:office:123

var fight
var t := 0.0
var stage := 0
var lid := "gen:office:123"


func _initialize() -> void:
	load("res://v2/sim/save_store.gd").dir = "user://bot_saves"          # never the real saves
	load("res://v2/sim/settings.gd").path = "user://bot_settings.cfg"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		lid = args[0]


func _physics_process(delta: float) -> bool:
	t += delta
	var game = root.get_node_or_null("/root/Game")
	if stage == 0:
		if t > 0.3:
			game.set_meta("fight_level", lid)
			game.set_meta("fight_plan", {})
			change_scene_to_file("res://v2/combat/fight.tscn")
			stage = 1
		return false
	if stage == 1:
		fight = current_scene
		if fight == null or fight.get("sq") == null:
			return false
		stage = 2
		t = 0.0
		return false
	var sq = fight.sq
	if (sq.task.get("type") == "stacked" or sq.task.get("await_call", false)) and sq.task.has("door") and not sq.task.has("botted"):
		sq.task["botted"] = true
		fight.issue("open", "OPEN", "Open it.", sq.task["door"])
	if not sq.objection.is_empty():
		fight.orders.anyway()
	if fight.phase == "report" or t > 420.0:
		var dead: int = fight.squad.filter(func(a) -> bool: return a.state == "dead").size()
		print("%s bot_building %s: outcome=%s dead=%d t=%.0f" % ["PASS" if fight.outcome == "success" else "FAIL", lid, fight.outcome, dead, t])
		return true
	return false
