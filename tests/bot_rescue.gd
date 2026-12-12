extends SceneTree
## Bot check (A5 rescue: v2/sim/rescue.gd, v2/combat/rescue_op.gd).
## Rules: reprisals take named people into a police post's cells; one of ours left behind is captured (kit gone,
## not fit for duty); held people show on the ready read and in that post's holding cells; nights count down,
## ours talk (heat), time up = moved to the citadel and lost (ours dead); freeing gives militia / our person back
## (hurt); the held list survives a save.
## Fight: a police post with two held; PASS = at least one gets out of the cell and the op ends.
## Run: $GODOT --headless --fixed-fps 60 --path . --script tests/bot_rescue.gd

const GameState := preload("res://v2/sim/game_state.gd")
const Targets := preload("res://v2/sim/targets.gd")
const Town := preload("res://v2/sim/town.gd")
const Rescue := preload("res://v2/sim/rescue.gd")
const Loadout := preload("res://v2/sim/loadout.gd")

var fight
var t := 0.0
var stage := 0
var fails: Array = []
var st
var tid := ""
var fstage := 0
var ft := 0.0


func _initialize() -> void:
	load("res://v2/sim/save_store.gd").dir = "user://bot_saves"          # never the real saves
	load("res://v2/sim/settings.gd").path = "user://bot_settings.cfg"


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails.append(what)


func _front() -> String:
	var L := Town.layout(st)
	for d in L["districts"]:
		if Town.on_front(st, str(d["id"])):
			return str(d["id"])
	return str(L["districts"][0]["id"])


func _rules() -> void:
	st = GameState.new_game(4242)
	Targets.list(st)
	var did := _front()
	var lines := Rescue.take(st, did, 2, "reprisal")
	_check(lines.size() == 2 and Rescue.held(st).size() == 2, "reprisal didn't take two named people: %s" % str(lines))
	tid = str(Rescue.held(st)[0]["where"])
	var t0 := Targets.find(st, tid)
	_check(str(t0.get("type", "")) == "police" and str(t0.get("district", "")) == did, "they're not held at a police post in %s: %s" % [did, str(t0)])
	_check(Rescue.at(st, tid).size() == 2, "both should be at the same post")
	var lv := Targets.level_for(st, t0)
	var held_civs: Array = (lv["civilians"] as Array).filter(func(c: Dictionary) -> bool: return c.has("prisoner"))
	_check(held_civs.size() == 2, "the prisoners aren't in the level: %d" % held_civs.size())
	var cells: Array = (lv["rooms"] as Array).filter(func(r: Dictionary) -> bool: return str(r.get("kind", "")) == "cells")
	if not cells.is_empty() and not held_civs.is_empty():
		var rc: Array = cells[0]["rect"]
		var p: Array = held_civs[0]["pos"]
		_check(float(p[0]) >= minf(rc[0], rc[2]) and float(p[0]) <= maxf(rc[0], rc[2]) and float(p[1]) >= minf(rc[1], rc[3]) and float(p[1]) <= maxf(rc[1], rc[3]), "a prisoner isn't inside the holding cells")
	var rr: Dictionary = Targets.ready_read(st, t0, lv, "night")
	_check((rr["lines"] as Array).any(func(l) -> bool: return str(l).begins_with("In the cells tonight")), "the ready read doesn't name who's held: %s" % str(rr["lines"]))
	# one of ours, left behind
	var p0: Dictionary = st.people[0]
	var notes: Array = Loadout.apply_op(st, [{"id": p0["id"], "state": "down", "left_behind": true, "did": did, "op": "the test"}], [])
	_check(p0.get("captured", false) and (p0["kit"] as Dictionary).is_empty() and not Loadout.fit_for_duty(p0), "a person left behind wasn't captured")
	_check(notes.any(func(l) -> bool: return str(l).contains("cell")), "no ledger line for the captured: %s" % str(notes))
	_check(Rescue.held(st).size() == 3 and Rescue.status_line(st).begins_with("HELD 3"), "status %s" % Rescue.status_line(st))
	# save
	var st2 = GameState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	_check(Rescue.held(st2).size() == 3, "the cells didn't survive a save")
	# overnight: ours talk (heat), nights count down, time up = gone
	var talked := Rescue.night(st).any(func(l) -> bool: return str(l).contains("talk"))
	_check(talked, "ours in the cells didn't count down")
	var st3 = GameState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	var lost := false
	for k in 8:
		st3.day = int(st3.day) + 1
		if Rescue.night(st3).any(func(l) -> bool: return str(l).contains("citadel")):
			lost = true
	_check(lost and Rescue.held(st3).is_empty(), "nobody was ever moved to the citadel (%d still held)" % Rescue.held(st3).size())
	var q: Dictionary = Loadout.person(st3, str(p0["id"]))
	_check(not q.get("alive", true), "our person moved to the citadel should be lost")
	# freeing them (the sim half)
	var mil0: int = Town.militia(st)
	var ids: Array = Rescue.held(st).map(func(h: Dictionary) -> int: return int(h["id"]))
	var ours_tid := ""
	for h in Rescue.held(st):
		if str(h["from"]) == "ours":
			ours_tid = str(h["where"])
	var fl: Array = Rescue.after_hit(st, Targets.find(st, tid), ids, "success")
	if ours_tid != tid:
		fl.append_array(Rescue.after_hit(st, Targets.find(st, ours_tid), ids, "success"))
	_check(Rescue.held(st).is_empty(), "freed people still held: %d" % Rescue.held(st).size())
	_check(Town.militia(st) + Town.garrison(st, did) > mil0, "freed militia didn't come back")
	_check(not p0.get("captured", false) and int(p0.get("injury_days", 0)) >= 3, "our person didn't come home hurt")
	# a win shuts the post: whoever wasn't freed goes to other cells (still reachable); one hit in the crossfire is gone
	Rescue.take(st, did, 3, "reprisal")
	var hs: Array = Rescue.held(st)
	var tA := str(hs[0]["where"])
	Rescue.after_hit(st, Targets.find(st, tA), [int(hs[0]["id"])], "success", [int(hs[1]["id"])])
	_check(Rescue.held(st).size() == 1 and str(Rescue.held(st)[0]["where"]) != tA, "after a win the rest weren't moved on (%s)" % str(Rescue.held(st)))
	var tB: Dictionary = Targets.find(st, str(Rescue.held(st)[0]["where"])) if not Rescue.held(st).is_empty() else {}
	_check(str(tB.get("status", "")) == "open", "they were moved somewhere you can't hit")
	Rescue.held(st).clear()
	# for the fight: two held at the post again
	Rescue.take(st, did, 2, "reprisal")
	tid = str(Rescue.held(st)[0]["where"])


func _physics_process(delta: float) -> bool:
	t += delta
	var game = root.get_node_or_null("/root/Game")
	match stage:
		0:
			if t > 0.3:
				_rules()
				game.state = st
				var tg := Targets.find(st, tid)
				tg["know"] = 3
				game.set_meta("op_team", Targets.team(st, tg))
				game.set_meta("fight_target", tid)
				game.set_meta("fight_plan", {"hour": "night"})
				change_scene_to_file("res://v2/combat/fight.tscn")
				stage = 1
		1:
			fight = current_scene
			if fight == null or fight.get("rescue") == null or t < 1.0:
				if t > 6.0:
					_check(false, "the fight has no rescue (prisoners didn't make it into the level)")
					return _done()
				return false
			if fight.phase == "deploy":
				fight._deploy_go()
			stage = 2
			t = 0.0
		2:
			var R = fight.rescue
			# the fight itself is other bots' business: here the guards fall, and one of ours walks into the cells
			if t > 2.0 and fstage == 0:
				for e in fight.enemies:
					if e.state == "ok":
						e._die()
				for d in fight.level.doors:
					d["locked"] = false
					fight.level.open_door(d, "open")          # as if we'd breached every door on the way
				var a = fight.squad[0]
				var c = R.prisoners[0]
				a.set_meta("sapper", true)
				a.global_position = c.global_position + Vector3(0.8, 0, 0)
				fstage = 1
			if fstage == 1 and not R.freed.is_empty():
				fight.squad[0].remove_meta("sapper")
				fight.squad[0].global_position = fight._start_pos()
				fstage = 2
				ft = t
			if fstage == 2 and t > ft + 1.0:
				fstage = 3
				var away: float = R.freed[0].global_position.distance_to(fight._start_pos())
				fight._on_leave_chosen("everyone")
				print("   freed one %.1f m from the way in; everyone out" % away)
			if OS.get_environment("BOT_VERBOSE") != "" and int(t * 60) % 600 == 0:
				for c in R.prisoners:
					print("  P %s at %s moving %s path %d mode %s" % [c.fighter_name, str(c.global_position), str(c.moving()), R._route(c.global_position, fight._start_pos()).size(), str(c.get_meta("mode"))])
				print("t=%.0f freed=%d them=%s us=%s" % [t, R.freed.size(), str(fight.enemies.map(func(e) -> String: return e.state)), str(fight.squad.map(func(a) -> String: return a.state))])
			if fight.phase == "report" or t > 400.0:
				_check(R.prisoners.size() == 2, "prisoners in the fight: %d" % R.prisoners.size())
				_check(not R.freed.is_empty(), "nobody was let out of the cell (outcome %s)" % fight.outcome)
				_check(not R.out_ids(fight.outcome).is_empty(), "the freed one never got out (outcome %s)" % fight.outcome)
				_check(fight.phase == "report", "the op never ended (t %.0f)" % t)
				print("   outcome %s, out %s: %s" % [fight.outcome, str(R.out_ids(fight.outcome)), str(R.report_lines(fight.outcome))])
				return _done()
	return false


func _done() -> bool:
	print("%s bot_rescue: %s" % ["PASS" if fails.is_empty() else "FAIL", "taken, held, counted down, lost, freed" if fails.is_empty() else str(fails)])
	return true
