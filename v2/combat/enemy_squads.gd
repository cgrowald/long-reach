extends RefCounted
## A2 their squads in the fight (docs/depth/A2.md): the NCO's orders on top of each man's own brain
## (v2/combat/enemy_ai.gd). Every 4 s the NCO of a squad in contact picks one order and shouts it, so you hear
## it coming: fall back, grenade the one who sat still too long, suppress the ones in cover (the MG doesn't need
## to see you), flank a gap in your line, move up when it's quiet. Kill the NCO: his men lose nerve, the squad
## is leaderless for a while (no flanking, no bounding, no grenades, slow), then the steadiest steps up (army,
## the Bureau) or nobody does. Numbers: data/v2/army.json.

signal said(text: String)

const Content := preload("res://v2/sim/content.gd")

var fight: Node
var en: RefCounted
var level: Node3D
var nades: RefCounted
var A: Dictionary = {}
var squads: Dictionary = {}      # tag -> {members, nco, first_nco, force, name, order_t, leaderless_t, down_t, fell_back, contact, said_return}
var still: Dictionary = {}       # our fighter -> {pos, t}
var known: Dictionary = {}       # our fighter -> the time any of them last had eyes on them
var orders: Dictionary = {}      # order kind -> how many were given (the bot, the report)
var nco_downs := 0
var step_ups := 0
var t := 0.0
var rng := RandomNumberGenerator.new()


func setup(p_fight: Node, p_nades: RefCounted) -> void:
	fight = p_fight
	en = p_fight.en
	level = p_fight.level
	nades = p_nades
	A = Content.get_file("army")
	rng.seed = 2024
	for e in fight.enemies:
		add(e)


## Someone joins a squad (at the start, or out of a car mid-fight).
func add(e) -> void:
	var d: Dictionary = e.get_meta("def")
	var tag := str(d.get("squad", ""))
	if tag == "":
		return
	if not squads.has(tag):
		squads[tag] = {"members": [], "nco": null, "first_nco": null, "force": str(d.get("force", "watch")), "name": str(d.get("squad_name", tag)),
			"order_t": rng.randf_range(1.0, 3.0), "leaderless_t": 0.0, "leaderless": false, "fell_back": false, "contact": false, "said_return": false, "size": 0}
	var S: Dictionary = squads[tag]
	S["members"].append(e)
	S["size"] = int(S["size"]) + 1
	e.set_meta("squad", tag)
	if d.get("nco", false) and S["nco"] == null:
		S["nco"] = e
		S["first_nco"] = e
		e.set_meta("nco", true)


func _ok(e) -> bool:
	return e != null and is_instance_valid(e) and e.state == "ok"


func tick(delta: float) -> void:
	t += delta
	_watch_us(delta)
	for tag in squads:
		var S: Dictionary = squads[tag]
		var alive: Array = (S["members"] as Array).filter(func(e) -> bool: return _ok(e))
		if alive.is_empty():
			if S["nco"] != null and not S["leaderless"]:
				S["leaderless"] = true          # (the last of them: still counts as losing him)
				nco_downs += 1
			continue
		if not S["contact"]:
			S["contact"] = alive.any(func(e) -> bool: return str(e.get_meta("ai")["mode"]) in ["combat", "react"])
			if S["contact"]:
				_first_contact(S)
		_leader(S, alive, delta)
		if not S["contact"]:
			continue
		S["order_t"] = float(S["order_t"]) - delta
		if float(S["order_t"]) > 0.0:
			continue
		S["order_t"] = float(A.get("order_every", 4.0)) * rng.randf_range(0.85, 1.2)
		if S["nco"] == null or not _ok(S["nco"]) or S["leaderless"]:
			continue
		_order(S, alive)


# ------------------------------------------------------------------ what they know about us

func _watch_us(delta: float) -> void:
	for f in fight.squad:
		if f.state != "ok":
			still.erase(f)
			continue
		var s: Dictionary = still.get(f, {"pos": f.global_position, "t": 0.0})
		if f.global_position.distance_to(s["pos"]) > 0.8:
			s = {"pos": f.global_position, "t": 0.0}
		else:
			s["t"] = float(s["t"]) + delta
		still[f] = s
	for e in fight.enemies:
		if not _ok(e) or not e.has_meta("ai"):
			continue
		if e.target != null and is_instance_valid(e.target) and e.target.team == "us":
			known[e.target] = t
			continue
		var ls = e.get_meta("ai").get("last_seen")
		if ls != null and str(e.get_meta("ai")["mode"]) == "combat":
			for f in fight.squad:
				if f.state == "ok" and f.global_position.distance_to(ls) < 2.0:
					known[f] = maxf(float(known.get(f, -100.0)), t - 2.0)


func _known(f, within: float) -> bool:
	return t - float(known.get(f, -100.0)) < within


# ------------------------------------------------------------------ the NCO

func _leader(S: Dictionary, alive: Array, delta: float) -> void:
	var F: Dictionary = A.get("forces", {}).get(str(S["force"]), {})
	if S["nco"] != null and not _ok(S["nco"]) and not S["leaderless"]:
		# he's down: the men feel it
		S["leaderless"] = true
		S["leaderless_t"] = float(A.get("leaderless_t", 12.0))
		nco_downs += 1
		var hit := float(A.get("nco_down_morale", 0.35)) + (0.3 if str(S["force"]) == "conscript" else 0.0)
		for e in alive:
			en.shaken(e, hit)
			(e.get_meta("ai") as Dictionary)["leaderless"] = true
			e.st["react"] = float(e.st.get("react", 0.5)) + 0.25
		var who = alive[rng.randi() % alive.size()]
		who.bark_custom(_bark("nco_down"))
		said.emit("THEIR %s IS DOWN: %s leaderless" % [_nco_word(S), str(S["name"]).to_upper()])
		S["nco"] = null
	if S["leaderless"] and float(S["leaderless_t"]) > 0.0:
		S["leaderless_t"] = float(S["leaderless_t"]) - delta
		if float(S["leaderless_t"]) <= 0.0 and F.get("successor", false):
			var best = null
			var bm := -1.0
			for e in alive:
				var m := float(e.get_meta("ai")["morale"])
				if m > bm:
					bm = m
					best = e
			if best != null:
				S["nco"] = best
				S["leaderless"] = false
				best.set_meta("nco", true)
				step_ups += 1
				for e in alive:
					(e.get_meta("ai") as Dictionary)["leaderless"] = false
					e.st["react"] = maxf(0.2, float(e.st.get("react", 0.5)) - 0.25)
				best.bark_custom(_bark("step_up"))
				said.emit("%s has a new %s: %s" % [str(S["name"]).left(1).to_upper() + str(S["name"]).substr(1), _nco_word(S).to_lower(), str(best.fighter_name)])


func _nco_word(S: Dictionary) -> String:
	return {"police": "SERGEANT", "bureau": "LEAD", "watch": "SENIOR"}.get(str(S["force"]), "NCO")


func _first_contact(S: Dictionary) -> void:
	var nco = S["nco"]
	if nco == null or S["said_return"]:
		return
	var d: Dictionary = nco.get_meta("def")
	if d.get("returning", false):
		S["said_return"] = true
		var ours: Array = fight.squad.filter(func(f) -> bool: return f.state == "ok")
		if not ours.is_empty():
			ours[0].say(str(d.get("return_line", "It's him again.")), true)
		said.emit("THEY KNOW US: %s is back" % str(nco.fighter_name))


## One order, the most urgent first.
func _order(S: Dictionary, alive: Array) -> void:
	var nco = S["nco"]
	var can: Array = A.get("forces", {}).get(str(S["force"]), {}).get("orders", [])        # each force has its own drill
	# 1. half of them down: fall back to the next cover away from you
	if can.has("fall_back") and not S["fell_back"] and alive.size() * 2 <= int(S["size"]) and int(S["size"]) >= 3:
		S["fell_back"] = true
		_give("fall_back", nco)
		_pop_smoke(alive)
		for e in alive:
			_fall_back(e)
		return
	# 2. someone of ours sat still too long where they can see him: a grenade
	var gren = null
	for e in alive:
		if int(e.get_meta("def").get("grenades", 0)) - int(e.get_meta("thrown", 0)) > 0 and e.stunned <= 0.0 and e.busy <= 0.0 \
				and t - float(e.get_meta("throw_t", -100.0)) > float(A.get("grenade", {}).get("cooldown", 6.0)):
			gren = e
			break
	if gren != null and can.has("grenade"):
		var f = _grenade_target(gren, alive)
		if f != null:
			_give("grenade", nco)
			gren.set_meta("thrown", int(gren.get_meta("thrown", 0)) + 1)
			gren.set_meta("throw_t", t)
			gren.ducked = false
			gren.busy = 0.9
			gren.look_at_point = f.global_position + Vector3(0, 0.8, 0)
			if gren != nco:
				gren.bark_custom(_bark("grenade").format({"cover": "cover"}))
			nades.throw(gren, f.global_position)
			still.erase(f)
			return
	# 3. ours in cover where they know it: pin them (the MG first, and a rifleman who has nobody in sight)
	var pin = null
	var pd := 1e9
	for f in fight.squad:
		if f.state != "ok" or not _known(f, 6.0):
			continue
		if not (f.ducked or (level.cover and level.cover.in_cover(f))):
			continue
		var d: float = f.global_position.distance_to(nco.global_position)
		if d < pd:
			pd = d
			pin = f
	if pin != null and can.has("suppress") and t - float(S.get("sup_t", -100.0)) > 7.0:
		var gunners: Array = alive.filter(func(e) -> bool: return e.get_meta("def").get("lmg", false))
		for e in alive:
			if gunners.size() >= 2:
				break
			if not gunners.has(e) and e.target == null and e != nco and not e.has_meta("pulling"):
				gunners.append(e)
		if not gunners.is_empty():
			_give("suppress", nco)
			S["sup_t"] = t
			for g in gunners:
				g.suppress_at = pin.global_position
				g.suppress_t = 4.0
				g.ducked = false
			return
	# 4. a gap in your line: two of them go round
	var dd: Dictionary = nco.get_meta("def")
	if can.has("flank") and dd.get("can_flank", true) and en.line != null:
		var gp = en.line.gap_point(nco.global_position)
		if gp != null:
			var sent := 0
			for e in alive:
				if e == nco or e.get_meta("def").get("lmg", false) or e.get_meta("def").get("timid", false):
					continue
				(e.get_meta("ai") as Dictionary)["go_flank"] = true
				sent += 1
				if sent >= 2:
					break
			if sent > 0:
				var side: float = ((gp as Vector3) - nco.global_position).cross(Vector3.UP).dot(_toward_us(nco))
				_give("flank_l" if side > 0.0 else "flank_r", nco)
				return
	# 5. it's gone quiet: move up by pairs
	if can.has("move_up") and en.quiet() > 4.0:
		var mover = null
		for e in alive:
			if e != nco and not e.get_meta("def").get("lmg", false) and not e.get_meta("def").get("timid", false):
				mover = e
				break
		if mover != null:
			(mover.get_meta("ai") as Dictionary)["go_up"] = true
			_give("move_up", nco)


func _toward_us(e) -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for f in fight.squad:
		if f.state == "ok":
			c += f.global_position
			n += 1
	if n == 0:
		return Vector3.FORWARD
	return ((c / n) - e.global_position).normalized()


## Who to throw at: sat still long enough, seen lately, in range, none of ours close to him.
func _grenade_target(gren, alive: Array):
	var G: Dictionary = A.get("grenade", {})
	var best = null
	var bs := 0.0
	for f in fight.squad:
		if f.state != "ok" or not still.has(f):
			continue
		var s := float(still[f]["t"])
		if s < float(A.get("sit_still", 8.0)) or not _known(f, 5.0):
			continue
		var d: float = gren.global_position.distance_to(f.global_position)
		if d > float(G.get("range", 20.0)) or d < float(G.get("radius", 4.5)) + 1.0:
			continue
		if alive.any(func(e) -> bool: return e.global_position.distance_to(f.global_position) < float(G.get("radius", 4.5)) + 1.0):
			continue
		if s > bs:
			bs = s
			best = f
	return best


## A3: whoever carries smoke pops it between them and us as they pull back.
func _pop_smoke(alive: Array) -> void:
	for e in alive:
		if int(e.get_meta("def").get("smokes", 0)) - int(e.get_meta("smoked", 0)) <= 0 or e.stunned > 0.0:
			continue
		var to_us: Vector3 = _toward_us(e)
		var p: Vector3 = e.global_position + to_us * 4.0
		p.y = 0.0
		if not level.walkable(p):
			p = e.global_position + to_us * 2.0
			p.y = 0.0
		e.set_meta("smoked", int(e.get_meta("smoked", 0)) + 1)
		e.bark_custom(_bark("smoke"))
		nades.throw(e, p, "smoke")
		return


func _fall_back(e) -> void:
	var cv = level.cover
	if cv == null or cv.spots.is_empty():
		return
	var threat: Vector3 = e.global_position + _toward_us(e) * 8.0
	var away: Vector3 = e.global_position - _toward_us(e) * 8.0
	var s: Dictionary = cv.best(e, threat, 12.0, away)
	if s.is_empty():
		return
	cv.claim(s, e)
	e.ducked = false
	e.go(level.path(e.global_position, s["pos"]), e.RUN)


func _give(kind: String, nco) -> void:
	orders[kind] = int(orders.get(kind, 0)) + 1
	var line := _bark(kind)
	nco.bark_custom(line)
	var short := {"fall_back": "FALL BACK", "grenade": "GRENADE", "suppress": "SUPPRESS", "flank_l": "FLANK LEFT", "flank_r": "FLANK RIGHT", "move_up": "MOVE UP"}
	said.emit("THEM (%s): %s" % [str(nco.fighter_name), short.get(kind, kind.to_upper())])


func _bark(kind: String) -> String:
	var l: Array = A.get("barks", {}).get(kind, ["..."])
	return str(l[rng.randi() % l.size()])


# ------------------------------------------------------------------ after the fight

## The officers who led them: [{officer, state, kills}] for v2/sim/army.gd after_op.
func results() -> Array:
	var out: Array = []
	for tag in squads:
		var S: Dictionary = squads[tag]
		var nco = S["first_nco"]
		if nco == null or not is_instance_valid(nco):
			continue
		var d: Dictionary = nco.get_meta("def")
		if not d.has("officer"):
			continue
		out.append({"officer": d["officer"], "state": str(nco.state), "kills": _kills(S), "squad": str(S["name"])})
	return out


func _kills(S: Dictionary) -> int:
	var n := 0
	for f in fight.squad:
		if f.state in ["dead", "down"] and f.has_meta("hit_by") and (S["members"] as Array).has(f.get_meta("hit_by")):
			n += 1
	return n


## The report's "THEIR SIDE" lines.
func summary() -> Array:
	var lines: Array = []
	for tag in squads:
		var S: Dictionary = squads[tag]
		var m: Array = S["members"]
		var down := m.filter(func(e) -> bool: return e.state in ["dead", "down"]).size()
		var gave := m.filter(func(e) -> bool: return e.state in ["surrendered", "cuffed"]).size()
		var ran := m.filter(func(e) -> bool: return e.state == "fled").size()
		var lead := ""
		var nco = S["first_nco"]
		if nco != null and is_instance_valid(nco):
			lead = " Led by %s: %s." % [str(nco.fighter_name), {"dead": "dead", "down": "down", "fled": "ran", "surrendered": "gave up", "cuffed": "taken"}.get(str(nco.state), "got away")]
		var nm := str(S["name"])
		lines.append("%s (%d): %d down, %d gave up, %d ran.%s" % [nm.left(1).to_upper() + nm.substr(1), m.size(), down, gave, ran, lead])
	if nades and nades.their_thrown > 0:
		lines.append("Grenades thrown at us: %d." % nades.their_thrown)
	return lines


# ------------------------------------------------------------------ the overview

func draw(ci: CanvasItem, ov, img: Rect2) -> void:
	if img.size.x <= 0.0:
		return
	var sc := img.size / Vector2(ov.vp.size)
	var gold := Color(0.95, 0.78, 0.3)
	var red := Color(1.0, 0.35, 0.25)
	for tag in squads:
		var S: Dictionary = squads[tag]
		var nco = S["nco"]
		if _ok(nco):
			var px: Vector2 = ov.to_px(nco.global_position)
			if px.x >= 0:
				var p: Vector2 = img.position + px * sc + Vector2(0, -12)
				ci.draw_polyline(PackedVector2Array([p + Vector2(-5, 0), p + Vector2(0, -4), p + Vector2(5, 0)]), gold, 2.0)
				ci.draw_polyline(PackedVector2Array([p + Vector2(-5, 4), p + Vector2(0, 0), p + Vector2(5, 4)]), gold, 2.0)
		for e in S["members"]:
			if not _ok(e) or e.suppress_at == null:
				continue
			var a: Vector2 = ov.to_px(e.global_position)
			var b: Vector2 = ov.to_px(e.suppress_at)
			if a.x < 0 or b.x < 0:
				continue
			var pa: Vector2 = img.position + a * sc
			var pb: Vector2 = img.position + b * sc
			ci.draw_line(pa, pb, Color(red, 0.55), 1.5)
			ci.draw_arc(pb, 10.0, 0, TAU, 20, Color(red, 0.7), 1.5)
	if nades:
		nades.draw(ci, ov, img)
