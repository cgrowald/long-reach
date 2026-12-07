extends SceneTree
## Bot check (A2 their army, v2/sim/army.gd). No fight: the rules only.
## PASS = who shows up depends on the district and the heat (police at home, the army in the middle at high heat,
## the Bureau at the citadel); an army section has its NCO, machine gunner and grenadier; a hard target gets a
## squad billeted in it, an easy one never does; an officer who lives is written down, comes back a rank up
## (a lieutenant brings an extra man), shows on the ready read, and his death pays out; it all survives a save.
## Run: $GODOT --headless --path . --script tests/bot_army.gd

const GameState := preload("res://v2/sim/game_state.gd")
const Targets := preload("res://v2/sim/targets.gd")
const Town := preload("res://v2/sim/town.gd")
const Army := preload("res://v2/sim/army.gd")

var fails: Array = []


func _initialize() -> void:
	load("res://v2/sim/save_store.gd").dir = "user://bot_saves"          # never the real saves
	load("res://v2/sim/settings.gd").path = "user://bot_settings.cfg"


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails.append(what)


func _process(_d: float) -> bool:
	var st = GameState.new_game(777)
	Targets.list(st)
	var L: Dictionary = Town.layout(st)
	var home := str(Town.data().get("home", "canal"))
	var mid := ""
	var cit := ""
	for d in L["districts"]:
		if int(d["row"]) == 2 and mid == "":
			mid = str(d["id"])
		if str(d["role"]) == "citadel":
			cit = str(d["id"])
	# ---- who shows up where
	st.attention = 0.0
	var m_home := Army.mix_for(st, home)
	_check(m_home.has("police_patrol") and not m_home.has("army_section"), "home at heat 0: %s" % str(m_home))
	_check(not Army.mix_for(st, mid).has("army_section"), "the middle at heat 0 has the army")
	st.attention = 50.0
	_check(Army.mix_for(st, mid).has("army_section"), "the middle at heat 50 has no army")
	_check(Army.mix_for(st, cit).has("bureau_team"), "the citadel has no Bureau")
	_check(Army.forces_line(st, cit) != "", "no forces line")
	# ---- an army section
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var men := Army.make_squad("army_section", rng, 5, "a", [], Vector2.ZERO)
	var roles := men.map(func(e: Dictionary) -> String: return str(e["role"]))
	_check(roles.has("nco") and roles.has("mg") and roles.has("grenadier"), "army section roles %s" % str(roles))
	for e in men:
		if e["role"] == "mg":
			_check(str(e["gear"]["weapon"]) == "lmg" and e.get("lmg", false), "the gunner has no machine gun")
		if e["role"] == "grenadier":
			_check(int(e.get("grenades", 0)) > 0, "the grenadier has no grenades")
		if e["role"] == "nco":
			_check(e.has("officer") and e.get("nco", false), "the NCO is nobody")
	var cons := Army.make_squad("conscript_section", rng, 6, "c", [], Vector2.ZERO)
	_check(cons.size() >= 5 and cons.all(func(e: Dictionary) -> bool: return float(e["morale"]) < 0.8), "conscripts: %d, nerve too high" % cons.size())
	# ---- a stationed squad: never in an easy place at no heat, sometimes in a hard one
	st.attention = 0.0
	var easy := Targets._new(st, "office", "word", {"tier": 1})
	easy["district"] = home
	var hard := Targets._new(st, "police", "word", {"tier": 3})
	hard["district"] = mid
	var easy_ever := false
	var hard_n := 0
	for k in 12:
		easy["seed"] = 1000 + k
		hard["seed"] = 2000 + k
		if str(Targets.level_for(st, easy).get("stationed", "")) != "":
			easy_ever = true
		if str(Targets.level_for(st, hard).get("stationed", "")) != "":
			hard_n += 1
	_check(not easy_ever, "a squad billeted in an easy place at no heat")
	_check(hard_n >= 3, "a hard place got a squad only %d/12 times" % hard_n)
	# ---- an officer who lives, comes back, rises, dies
	var nco: Dictionary = {}
	for e in men:
		if e["role"] == "nco":
			nco = e
	var o: Dictionary = nco["officer"]
	o["district"] = mid
	var lines := Targets.after_hit(st, hard, {"outcome": "success", "officers": [{"officer": o, "state": "fled", "kills": 1}]})
	var dos := Army.dossier(st)
	_check(dos.size() == 1 and str(dos[0]["status"]) == "alive" and int(dos[0]["kills"]) == 1, "the officer wasn't written down: %s" % str(dos))
	_check(lines.any(func(l) -> bool: return str(l).contains(str(o["name"]))), "no ledger line for the one who got away")
	var oid := str(dos[0]["id"])
	# he comes back (40% a fight, one fight a night): try nights until he does
	var back: Dictionary = {}
	for k in 40:
		st.day = int(st.day) + 1
		var r2 := RandomNumberGenerator.new()
		r2.seed = 300 + k
		var sq2 := Army.make_squad("army_section", r2, 300 + k, "b", [], Vector2.ZERO, {"state": st, "district": mid, "where": "the test"})
		for e in sq2:
			if e.get("returning", false):
				back = e
		if not back.is_empty():
			break
	_check(not back.is_empty() and str(back["name"]).contains(str(o["name"])), "he never came back")
	if not back.is_empty():
		Army.after_op(st, hard, [{"officer": back["officer"], "state": "ok", "kills": 0}])
		_check(int(Army.ast(st)["officers"][oid]["rank"]) >= 1 and int(Army.ast(st)["officers"][oid]["met"]) == 2, "no rank up after the second meeting")
		Army.after_op(st, hard, [{"officer": Army.ast(st)["officers"][oid], "state": "ok", "kills": 0}])
		_check(int(Army.ast(st)["officers"][oid]["rank"]) == 2, "no lieutenant after the third meeting")
		# a lieutenant brings an extra man
		var big: Array = []
		for k in 60:
			st.day = int(st.day) + 1
			var r3 := RandomNumberGenerator.new()
			r3.seed = 900 + k
			var sq3 := Army.make_squad("army_section", r3, 900 + k, "c", [], Vector2.ZERO, {"state": st, "district": mid})
			if sq3.any(func(e: Dictionary) -> bool: return e.get("returning", false)):
				big = sq3
				break
		_check(not big.is_empty() and big.size() >= 5, "the lieutenant brought no extra man (%d)" % big.size())
		# the ready read names him
		var lv := {"enemies": big, "objective": {}}
		var rr := Targets.ready_read(st, hard, lv, "night")
		hard["know"] = 2
		rr = Targets.ready_read(st, hard, lv, "night")
		_check((rr["lines"] as Array).any(func(l) -> bool: return str(l).contains("met him before")) or Targets.team(st, hard).is_empty(), "the ready read doesn't name him: %s" % str(rr))
		# killed: he stays dead, it pays
		var f0 := int(load("res://v2/sim/intel_market.gd")._m(st).get("followers", 0))
		var dl := Army.after_op(st, hard, [{"officer": Army.ast(st)["officers"][oid], "state": "dead", "kills": 0}])
		_check(str(Army.ast(st)["officers"][oid]["status"]) == "dead" and not dl.is_empty(), "his death didn't count")
		_check(int(load("res://v2/sim/intel_market.gd")._m(st).get("followers", 0)) > f0, "no followers for killing him")
	# ---- a save keeps the dossier
	var st2 = GameState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	_check(Army.dossier(st2).size() == Army.dossier(st).size(), "the dossier didn't survive a save")
	return _done()


func _done() -> bool:
	print("%s bot_army: %s" % ["PASS" if fails.is_empty() else "FAIL", "officers, forces, stations" if fails.is_empty() else str(fails)])
	return true
