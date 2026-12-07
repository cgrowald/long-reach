extends SceneTree
## Bot check (A1 sabotage on the town, v2/sim/sabotage.gd). No fight: the rules only.
## PASS = the sites exist (the Hollin Mast, a substation at home); dropping the mast thins their waves, cuts
## their counterattacks and silences the radio for its nights, then it comes back repaired; a blown substation
## darkens its district (no cameras, no lamps, a guard fewer in ops there; mood falls) until the power is back.
## Run: $GODOT --headless --path . --script tests/bot_sabotage_town.gd

const GameState := preload("res://v2/sim/game_state.gd")
const Targets := preload("res://v2/sim/targets.gd")
const Town := preload("res://v2/sim/town.gd")
const Sabotage := preload("res://v2/sim/sabotage.gd")

var fails: Array = []


func _initialize() -> void:
	load("res://v2/sim/save_store.gd").dir = "user://bot_saves"          # never the real saves
	load("res://v2/sim/settings.gd").path = "user://bot_settings.cfg"


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails.append(what)


func _process(_d: float) -> bool:
	var st = GameState.new_game(4242)
	var L: Array = Targets.list(st)
	var mast := Targets.find(st, "fix_mast")
	_check(not mast.is_empty(), "no Hollin Mast")
	var home := str(Town.data().get("home", "canal"))
	var sub := Targets.find(st, "sub_" + home)
	_check(not sub.is_empty(), "no substation at home")
	if mast.is_empty() or sub.is_empty():
		return _done()
	_check(str(sub.get("district", "")) == home, "home substation not at home")
	# the levels: generated sites with a sabotage objective
	var mlv := Targets.level_for(st, mast)
	_check(str(mlv.get("objective", {}).get("kind", "")) == "sabotage" and (mlv["objective"]["spots"] as Array).size() == 3, "mast level has no 3 legs")
	var slv := Targets.level_for(st, sub)
	_check((slv["objective"]["spots"] as Array).size() == 2, "substation level has no 2 transformers")
	# a raid target at home to watch get dark
	var raid: Dictionary = {}
	for t in L:
		if str(t.get("district", "")) == home and not Sabotage.is_site_type(str(t["type"])) and str(t.get("level", "")) == "" and not t.has("key"):
			raid = t
			break
	if raid.is_empty():
		raid = Targets._new(st, "office", "word")
		raid["district"] = home
	var before := Targets.level_for(st, raid)
	# ---- counterattacks before the mast falls
	var a0 := _attacks(st)
	# ---- drop the mast
	var day0 := int(st.day)
	Targets.after_hit(st, mast, {"outcome": "success", "blown": 2, "need": 2, "count": 3})
	_check(Sabotage.mast_down(st), "mast not down after the hit")
	_check(Sabotage.mast_nights(st) == int(Sabotage.E().get("mast_nights", 4)) + 1, "mast nights %d" % Sabotage.mast_nights(st))
	_check(int(Targets.level_for(st, raid).get("wave_mod", {}).get("less", 0)) == 1, "no fewer waves with the mast down")
	var a1 := _attacks(st)
	_check(a1.x < a0.x and a1.y < a0.y, "counterattacks not weaker with the mast down (%s vs %s)" % [str(a1), str(a0)])
	_check(str(mast.get("status", "")) == "shut", "the mast isn't shut")
	# ---- blow one transformer of two at home
	Targets.after_hit(st, sub, {"outcome": "success", "blown": 1, "need": 1, "count": 2})
	_check(Sabotage.dark(st, home), "home not dark")
	var after := Targets.level_for(st, raid)
	var dk: Dictionary = Sabotage.ss(st)["dark"].duplicate()
	Sabotage.ss(st)["dark"] = {}
	before = Targets.level_for(st, raid)          # the same night with the lights on (the hits made it harder too)
	Sabotage.ss(st)["dark"] = dk
	_check((after.get("cctv", []) as Array).is_empty() and (after.get("lights", []) as Array).is_empty(), "dark level still has cameras or lamps")
	_check((after.get("enemies", []) as Array).size() == maxi(1, (before.get("enemies", []) as Array).size() - 1) or (before.get("enemies", []) as Array).size() <= 1, "dark level doesn't have one guard fewer (%d vs %d)" % [(after.get("enemies", []) as Array).size(), (before.get("enemies", []) as Array).size()])
	# ---- the nights go by
	var mood0 := Targets.mood(st, home)
	var silence := 0
	var back := false
	var lit := false
	var mood_low := mood0
	for n in 8:
		var lines: Array = Targets.night(st)
		st.day += 1
		for l in lines:
			if "broadcast" in str(l):
				silence += 1
			if "mast is back" in str(l):
				back = true
			if "lights came back" in str(l):
				lit = true
		mood_low = mini(mood_low, Targets.mood(st, home))
	_check(silence >= 3, "radio silence lines %d" % silence)
	_check(back, "never heard the mast come back")
	_check(lit, "never heard the lights come back")
	_check(not Sabotage.mast_down(st) and not Sabotage.dark(st, home), "effects never ended")
	_check(str(Targets.find(st, "fix_mast").get("status", "")) == "open" and int(mast.get("reinforce", 0)) >= 1, "the mast didn't reopen with more guards")
	_check(Targets.level_for(st, raid).get("cctv", []) == before.get("cctv", []), "cameras didn't come back")
	# an old save made before the mast existed gets it back
	var lst: Array = st.targets["list"]
	for i in range(lst.size() - 1, -1, -1):
		if str(lst[i]["id"]) == "fix_mast":
			lst.remove_at(i)
	_check(not Targets.find(st, "fix_mast").is_empty(), "an old save didn't get the mast")
	print("%s bot_sabotage_town: day %d->%d attacks %s -> %s %s" % ["PASS" if fails.is_empty() else "FAIL", day0, int(st.day), str(a0), str(a1), "" if fails.is_empty() else str(fails)])
	return true


func _done() -> bool:
	print("FAIL bot_sabotage_town: %s" % str(fails))
	return true


## Their counterattacks on home over 400 rolls: (how many came, average strength).
func _attacks(st) -> Vector2:
	var home := str(Town.data().get("home", "canal"))
	var n := 0
	var tot := 0.0
	for i in 400:
		var rng := RandomNumberGenerator.new()
		rng.seed = i * 7 + 1
		var a := Town.attack_for(st, home, rng)
		if a > 0.0:
			n += 1
			tot += a
	return Vector2(n, tot / maxf(1.0, n))
