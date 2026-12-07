extends RefCounted
## Our side's heavier tools in a fight (A3, docs/depth/A3.md): frags and smoke you order thrown at a spot, the
## frag they throw on their own at a man they can't shift, smoke popped when you pull them back under fire, and
## SUPPRESS (rounds on a spot, seen or not). The grenade itself flies in grenades.gd; smoke lives in level.gd.
## Numbers: data/v2/army.json "kit" and "grenade".

signal said(text: String)

const Content := preload("res://v2/sim/content.gd")

var fight: Node
var K: Dictionary = {}
var G: Dictionary = {}
var barks: Dictionary = {}
var rng := RandomNumberGenerator.new()
var t := 0.0
var _scan := 0.0
var _auto_last := -100.0
var trading := {}                 # fighter -> {"e": enemy, "t": seconds shooting at the same man}
# counters for the report and the bots
var frags := 0
var smokes := 0
var auto_frags := 0
var auto_smokes := 0
var suppress_orders := 0


func setup(p_fight: Node) -> void:
	fight = p_fight
	var A: Dictionary = Content.get_file("army")
	K = A.get("kit", {})
	G = A.get("grenade", {})
	barks = A.get("barks", {})
	rng.seed = 9311


func _bark(kind: String, args := {}) -> String:
	var l: Array = barks.get(kind, ["..."])
	return str(l[rng.randi() % l.size()]).format(args)


func _first(a) -> String:
	return str(a.fighter_name).split(" ")[0].capitalize()


## The order from you: throw a frag or smoke at p. `who` = the people you picked (everyone when empty).
## Returns true if someone threw.
func throw_at(kind: String, p: Vector3, who: Array = []) -> bool:
	p = Vector3(p.x, 0.0, p.z)
	var pool: Array = (who if not who.is_empty() else fight.squad).filter(func(a) -> bool: return a.alive())
	var has := pool.filter(func(a) -> bool: return (a.frags if kind == "frag" else a.smokes) > 0)
	if has.is_empty():
		if not pool.is_empty():
			pool[0].say(_bark("ours_none"), true)
		said.emit("No %s on them" % ("frags" if kind == "frag" else "smoke"))
		return false
	has.sort_custom(func(a, b) -> bool: return a.global_position.distance_to(p) < b.global_position.distance_to(p))
	var by = has[0]
	if by.global_position.distance_to(p) > float(G.get("range", 20.0)):
		by.say(_bark("ours_far"), true)
		return false
	if kind == "frag":
		var r := float(G.get("radius", 3.5)) + 1.0
		for f in fight.squad:
			if f.state in ["ok", "down"] and f.global_position.distance_to(p) < r:
				by.say(_bark("ours_close", {"name": _first(f)}), true)
				return false
	_throw(by, kind, p)
	return true


func _throw(by, kind: String, p: Vector3) -> void:
	if kind == "frag":
		by.frags -= 1
		frags += 1
	else:
		by.smokes -= 1
		smokes += 1
	by.look_at_point = p + Vector3(0, 0.8, 0)
	by.busy = maxf(by.busy, 0.8)
	by.ducked = false
	by.say(_bark("ours_frag" if kind == "frag" else "ours_smoke"), true)
	fight.nades.throw(by, p, kind)
	said.emit("%s: %s out" % [_first(by), "FRAG" if kind == "frag" else "SMOKE"])


## SUPPRESS: everyone picked (or all) puts rounds on p, seen or not. The MG keeps at it longer.
func suppress(p: Vector3, who: Array = []) -> int:
	var n := 0
	var pool: Array = (who if not who.is_empty() else fight.squad)
	for a in pool:
		if not a.alive() or not a.armed or not a.weapons_free:
			continue
		a.suppress_at = p
		a.suppress_t = float(K.get("suppress_t_mg", 12.0)) if str(a.st.get("wid", "")) == "lmg" else float(K.get("suppress_t", 8.0))
		a.target = null
		a.aim_time = 0.0
		n += 1
		if n == 1:
			a.say(_bark("ours_suppress"), true)
	if n > 0:
		suppress_orders += 1
	return n


## Pulling back under fire (FALL BACK, "everyone out"): whoever has smoke pops it between us and them.
func smoke_cover() -> bool:
	if not fight.sq.in_contact:
		return false
	var by = null
	for a in fight.squad:
		if a.alive() and a.smokes > 0:
			by = a
			break
	if by == null:
		return false
	var e = _nearest_known(by)
	if e == null:
		return false
	var dir: Vector3 = e.global_position - by.global_position
	dir.y = 0.0
	var p: Vector3 = by.global_position + dir.normalized() * minf(5.0, dir.length() * 0.5)
	if not fight.level.walkable(p):
		p = by.global_position + dir.normalized() * 2.0
	auto_smokes += 1
	_throw(by, "smoke", p)
	return true


func _nearest_known(by):
	var best = null
	var bd := 1e9
	for e in fight.enemies:
		if e.state != "ok":
			continue
		var d: float = e.global_position.distance_to(by.global_position)
		if d < bd:
			bd = d
			best = e
	return best


func tick(delta: float) -> void:
	t += delta
	# who has been shooting at the same man, and for how long
	for a in fight.squad:
		var tg = a.target
		if not a.alive() or tg == null or not is_instance_valid(tg) or not tg.alive():
			trading.erase(a)
			continue
		var tr: Dictionary = trading.get(a, {})
		if tr.get("e") != tg:
			trading[a] = {"e": tg, "t": 0.0}
		else:
			tr["t"] = float(tr["t"]) + delta
	_scan -= delta
	if _scan > 0.0:
		return
	_scan = 0.5
	_auto_frag()


## They throw on their own: at a man in cover they've been trading shots with too long.
func _auto_frag() -> void:
	if t - _auto_last < float(K.get("auto_frag_every", 15.0)):
		return
	var r := float(G.get("radius", 3.5)) + 1.0
	for a in trading:
		if not is_instance_valid(a) or not a.alive() or a.frags <= 0 or a.moving() or a.busy > 0.0 or a.stunned > 0.0:
			continue
		var tr: Dictionary = trading[a]
		if float(tr["t"]) < float(K.get("auto_frag_after", 10.0)):
			continue
		var e = tr["e"]
		var d: float = a.global_position.distance_to(e.global_position)
		if d < float(K.get("auto_frag_min", 7.0)) or d > float(G.get("range", 20.0)):
			continue
		var covered: bool = e.ducked or (fight.level.cover != null and fight.level.cover.between(a.eye(), e.chest_pos(), true) > 0.0)
		if not covered:
			continue
		if fight.squad.any(func(f) -> bool: return f.state in ["ok", "down"] and f.global_position.distance_to(e.global_position) < r):
			continue
		_auto_last = t
		auto_frags += 1
		tr["t"] = 0.0
		_throw(a, "frag", e.global_position)
		return


func summary() -> Array:
	var out: Array = []
	if frags > 0:
		out.append("Frags thrown: %d%s." % [frags, (" (%d on their own)" % auto_frags) if auto_frags > 0 else ""])
	if smokes > 0:
		out.append("Smoke popped: %d." % smokes)
	if suppress_orders > 0:
		out.append("Suppressing fire called %d time%s." % [suppress_orders, "" if suppress_orders == 1 else "s"])
	if int(fight.sq.shotguns) > 0:
		out.append("Locks shot off: %d." % int(fight.sq.shotguns))
	return out
