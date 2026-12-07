extends SceneTree
## Bot check (A1 sabotage, docs/depth/A1.md): a generated site (default the mast, "site:mast:5") from the gate
## at night, set up like a player would (behind cover near the start, wedges toward the compound), then GO and
## leave it to the sapper. PASS = enough charges went off and the team got out (outcome success).
## Run: $GODOT --headless --fixed-fps 60 --path . --script tests/bot_sabotage.gd -- site:mast:5 [hour] [entry]

var fight
var t := 0.0
var stage := 0
var lv_id := "site:mast:5"
var hour := "night"
var entry := "gate"
var mode := ""                  # "light1": light it with one charge on (the WITHDRAW card), expect a partial blast


func _initialize() -> void:
	load("res://v2/sim/save_store.gd").dir = "user://bot_saves"          # never the real saves
	load("res://v2/sim/settings.gd").path = "user://bot_settings.cfg"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		lv_id = args[0]
	if args.size() > 1:
		hour = args[1]
	if args.size() > 2:
		entry = args[2]
	if args.size() > 3:
		mode = args[3]


func _physics_process(delta: float) -> bool:
	t += delta
	var game = root.get_node_or_null("/root/Game")
	if stage == 0:
		if t > 0.3:
			game.set_meta("fight_level", lv_id)
			game.set_meta("fight_plan", {"hour": hour, "entry": entry})
			change_scene_to_file("res://v2/combat/fight.tscn")
			stage = 1
		return false
	if stage == 1:
		fight = current_scene
		if fight == null or fight.get("line") == null or fight.get("sq") == null:
			return false
		if fight.sab == null:
			print("FAIL bot_sabotage %s: no sabotage controller" % lv_id)
			return true
		if fight.phase != "deploy":
			print("FAIL bot_sabotage %s: no set-up screen (phase %s)" % [lv_id, fight.phase])
			return true
		_setup()
		fight._deploy_go()
		stage = 2
		t = 0.0
		return false
	var sab = fight.sab
	if mode == "light1" and sab.planted() == 1 and sab.fuse < 0.0 and not sab.boomed:
		fight._on_leave_chosen("light")
	if OS.get_environment("BOT_VERBOSE") != "" and int(t * 60) % 300 == 0:
		var sp = sab.sapper
		print("t=%.0f sapper=%s pos=%s spot=%s plant_t=%.1f planted=%d fuse=%.0f call=%.0f en=%d sq=%s task=%s" % [t, sp.fighter_name if sp else "-",
			str(sp.global_position.snapped(Vector3.ONE * 0.1)) if sp else "-", str(sab.plant_spot.get("name", "")), sab.plant_t, sab.planted(), sab.fuse, sab.call_t,
			fight.enemies.filter(func(e) -> bool: return e.state == "ok").size(), str(fight.squad.map(func(a) -> String: return a.state + ("/c" if a.cowering else "") + ("/m" if a.moving() else ""))), str(fight.sq.task.get("type"))])
	if OS.get_environment("BOT_VERBOSE") == "2" and int(t * 60) % 300 == 0 and sab.sapper != null:
		var sp2 = sab.sapper
		print("   pos=%s path=%s walk=%s stuck=%.1f busy=%.1f stun=%.1f fw=%.1f tgt=%s blk=%.1f" % [str(sp2.global_position.snapped(Vector3.ONE * 0.01)), str(sp2.path.map(func(p: Vector3) -> Vector3: return p.snapped(Vector3.ONE * 0.1))), str(fight.level.walkable(sp2.global_position)), sab._stuck_t, sp2.busy, sp2.stunned, sp2._fire_wait, str(sp2.target != null), sp2._blocked])
	if fight.phase == "report" or t > 300.0:
		var dead: int = fight.squad.filter(func(a) -> bool: return a.state == "dead").size()
		var waves: int = sab.waves.filter(func(w: Dictionary) -> bool: return w["spawned"]).size()
		var ok: bool = sab.blown >= sab.need and fight.outcome == "success"
		if mode == "light1":
			ok = sab.blown == 1 and fight.phase == "report"
		print("%s bot_sabotage %s %s/%s: outcome=%s blown=%d/%d dead=%d waves=%d late=%s t=%.0f" % ["PASS" if ok else "FAIL",
			lv_id, hour, entry, fight.outcome, sab.blown, sab.need, dead, waves, str(sab.late), t])
		return true
	return false


## Each fighter behind a different bit of cover near the start, facing the compound; wedges fanned.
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
