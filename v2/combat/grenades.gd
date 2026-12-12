extends RefCounted
## Frag and smoke grenades in the fight (A2: their grenadiers; A3: yours, and smoke for both). A throw is a visible arc; it lands,
## cooks, then blasts everyone in the ring. Cover between you and it (a wall: almost all of it; low cover: half)
## and lying low help. Anyone who sees it land shouts and runs out of the ring if they can (`dodge` meta: the
## squad brains leave a dodging fighter alone until it's gone off). Numbers: data/v2/army.json "grenade".

signal said(text: String)

const Audio := preload("res://v2/combat/combat_audio.gd")
const Content := preload("res://v2/sim/content.gd")

var fight: Node
var level: Node3D
var G: Dictionary = {}
var S: Dictionary = {}           # smoke numbers (A3)
var live: Array = []             # {node, from, to, t, flight, cook, landed, team, thrower}
var thrown := 0                  # for the bots and the report
var blasts := 0
var smokes_thrown := 0
var their_thrown := 0            # frags thrown by their side (the report, bot_army_fight)
var rng := RandomNumberGenerator.new()


func setup(p_fight: Node) -> void:
	fight = p_fight
	level = p_fight.level
	G = Content.get_file("army").get("grenade", {})
	S = Content.get_file("army").get("smoke", {})
	rng.seed = 4711


func radius() -> float:
	return float(G.get("radius", 4.5))


## Throw from `who` at a point. The arc takes `flight` seconds.
func throw(who, to: Vector3, kind := "frag") -> void:
	var from: Vector3 = who.global_position + Vector3(0, 1.6, 0)
	to = _land_point(from, to)
	var n := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	n.mesh = sm
	n.material_override = level.flat(Color(0.22, 0.26, 0.16) if kind == "frag" else Color(0.55, 0.57, 0.55))
	level.add_child(n)
	n.global_position = from
	live.append({"node": n, "from": from, "to": to, "t": 0.0, "flight": float(G.get("flight", 1.0)) * clampf(from.distance_to(to) / 14.0, 0.6, 1.3),
		"cook": float(G.get("cook", 1.6)), "landed": false, "team": who.team, "thrower": who, "kind": kind})
	if kind == "smoke":
		smokes_thrown += 1
	else:
		thrown += 1
		if who.team != "us":
			their_thrown += 1
	Audio.play_at(level, "click", from, -10.0, 1.4)


## A throw lobs over low things (cars, sandbags): it only falls short when the arc itself hits something (a wall,
## a roof): up from the hand to the top of the arc, then down to the spot.
func _land_point(from: Vector3, to: Vector3) -> Vector3:
	var apex := from.lerp(to, 0.5) + Vector3(0, 2.6, 0)
	var space := level.get_world_3d().direct_space_state
	for seg in [[from, apex], [apex, to + Vector3(0, 0.3, 0)]]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(seg[0], seg[1]))
		if hit.is_empty():
			continue
		var p: Vector3 = hit["position"]
		var back := from - p
		back.y = 0.0
		p += back.normalized() * 0.6
		p.y = 0.0
		return p
	return to


## Is p inside a ring that's about to go? (the squad brains keep out)
func danger_at(p: Vector3, pad := 1.0) -> bool:
	for g in live:
		if g.get("kind", "frag") == "smoke":
			continue
		if (g["to"] as Vector3).distance_to(Vector3(p.x, 0, p.z)) < radius() + pad:
			return true
	return false


func tick(delta: float) -> void:
	level.tick_smoke(delta, S)
	for g in live.duplicate():
		var n: MeshInstance3D = g["node"]
		if not g["landed"]:
			g["t"] = float(g["t"]) + delta
			var k := clampf(float(g["t"]) / float(g["flight"]), 0.0, 1.0)
			var p: Vector3 = (g["from"] as Vector3).lerp(g["to"], k)
			p.y = lerpf(float((g["from"] as Vector3).y), 0.08, k) + sin(k * PI) * 2.6
			n.global_position = p
			if k >= 1.0:
				g["landed"] = true
				Audio.play_at(level, "click", g["to"], -4.0, 0.6)
				if g.get("kind", "frag") == "smoke":
					level.add_smoke(g["to"])
					Audio.play_at(level, "squelch", g["to"], -6.0, 0.5)
					n.queue_free()
					live.erase(g)
				else:
					_warn(g)
			continue
		g["cook"] = float(g["cook"]) - delta
		if float(g["cook"]) <= 0.0:
			_blow(g)
			live.erase(g)


## Everyone close who can see it: shout, get out of the ring.
func _warn(g: Dictionary) -> void:
	var at: Vector3 = g["to"]
	var barks: Array = Content.get_file("army").get("barks", {}).get("ours_grenade", ["GRENADE!"])
	var warned := false
	for a in fight.squad + fight.enemies:
		if a.state != "ok" or a.global_position.distance_to(at) > radius() + 1.5:
			continue
		if not level.clear_line(a.eye(), at + Vector3(0, 0.2, 0)) and a.global_position.distance_to(at) > 1.5:
			continue          # didn't see it come over
		if a.stunned > 0.0 or a.busy > 0.5:
			continue
		if level.cover and a.global_position.distance_to(at) > 1.6 and level.cover.between(at + Vector3(0, 0.3, 0), a.chest_pos(), true) > 0.0:
			a.ducked = true          # it's on the far side of their cover: get down behind it, don't run into the open
			a.crouch = 1.0
			continue
		var away: Vector3 = a.global_position - at
		away.y = 0.0
		if away.length() < 0.1:
			away = Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1))
		var dest := at + away.normalized() * (radius() + 1.8)
		if not level.walkable(dest):
			dest = _walkable_ring(at, a.global_position)
		if dest == Vector3.INF:
			a.ducked = true
			a.crouch = 1.0
			continue
		a.set_meta("dodge", true)
		if level.cover:
			level.cover.release(a)
		a.ducked = false
		a.cowering = false
		var pts: Array = level.path(a.global_position, dest)
		a.go(pts if not pts.is_empty() else [dest], a.RUN)
		if a.team == "us" and not warned:
			warned = true
			a.say(str(barks[rng.randi() % barks.size()]), true)
			said.emit("GRENADE near %s" % str(a.fighter_name).split(" ")[0].capitalize())


func _walkable_ring(at: Vector3, near: Vector3) -> Vector3:
	var best := Vector3.INF
	var bd := 1e9
	for i in 12:
		var ang := TAU * i / 12.0
		var p := at + Vector3(cos(ang), 0, sin(ang)) * (radius() + 1.8)
		if level.walkable(p) and p.distance_to(near) < bd:
			bd = p.distance_to(near)
			best = p
	return best


func _blow(g: Dictionary) -> void:
	var at: Vector3 = g["to"]
	(g["node"] as Node).queue_free()
	blasts += 1
	level._boom(at + Vector3(0, 0.6, 0), Color(1.0, 0.7, 0.35), 30.0)
	Audio.play_at(level, "blast", at, -2.0, 1.3)
	if fight.en:
		fight.en.noise(at, 30.0)
	level.box(Vector3(1.2, 0.01, 1.2), at + Vector3(0, 0.012, 0), level.flat(Color(0.06, 0.055, 0.05)), Vector3(0, rng.randf() * TAU, 0))
	var r := radius()
	for a in fight.squad + fight.enemies + fight.civilians:
		if a.state == "dead":
			continue
		var d: float = a.global_position.distance_to(at)
		if a.state == "down" and d > r * 0.35:
			continue               # lying flat: the fragments mostly go over them
		if d >= r:
			if a.has_meta("dodge"):
				a.remove_meta("dodge")
			continue
		var dmg := float(G.get("dmg", 150.0)) * pow(1.0 - d / r, 1.4)
		var src := at + Vector3(0, 0.3, 0)
		if not level.solid_line(src, a.chest_pos()):
			dmg *= 0.15            # a wall between
		elif level.cover and level.cover.between(src, a.chest_pos(), a.crouch > 0.5) > 0.0:
			dmg *= 0.5             # behind something low
		a.take_blast(dmg, at)
		if a.team == "us" and a.has_method("can_fight"):
			a.nerve = maxf(0.0, a.nerve - 0.2)
		if a.has_meta("dodge"):
			a.remove_meta("dodge")
	for a in fight.squad + fight.enemies:
		if a.has_meta("dodge") and not danger_at(a.global_position, 0.0):
			a.remove_meta("dodge")
	if fight.en:
		for e in fight.enemies:
			if e.state == "ok" and e.global_position.distance_to(at) < r * 2.0:
				fight.en.shaken(e, 0.15)


## The arcs in the air and the rings on the ground (the overview).
func draw(ci: CanvasItem, ov, img: Rect2) -> void:
	if (live.is_empty() and level.smokes.is_empty()) or img.size.x <= 0.0:
		return
	var sc := img.size / Vector2(ov.vp.size)
	var red := Color(1.0, 0.25, 0.15)
	var grey := Color(0.85, 0.88, 0.9)
	for s in level.smokes:
		var sc2: Vector2 = ov.to_px(s["pos"])
		if sc2.x < 0 or float(s["r"]) < 0.3:
			continue
		var ce: Vector2 = img.position + sc2 * sc
		var ed: Vector2 = img.position + ov.to_px((s["pos"] as Vector3) + Vector3(float(s["r"]), 0, 0)) * sc
		ci.draw_circle(ce, ed.distance_to(ce), Color(grey, 0.28))
		ci.draw_arc(ce, ed.distance_to(ce), 0, TAU, 28, Color(grey, 0.6), 1.0)
	for g in live:
		if g.get("kind", "frag") == "smoke":
			var np2: Vector2 = ov.to_px((g["node"] as Node3D).global_position)
			var tp: Vector2 = ov.to_px(g["to"])
			if np2.x >= 0 and tp.x >= 0:
				ci.draw_line(img.position + np2 * sc, img.position + tp * sc, Color(grey, 0.5), 1.0)
				ci.draw_circle(img.position + np2 * sc, 2.5, grey)
			continue
		var pc: Vector2 = ov.to_px(g["to"])
		if pc.x < 0:
			continue
		var c: Vector2 = img.position + pc * sc
		var edge: Vector2 = ov.to_px((g["to"] as Vector3) + Vector3(radius(), 0, 0))
		var rpx: float = (img.position + edge * sc).distance_to(c)
		if g["landed"]:
			var blink := fmod(float(g["cook"]), 0.3) < 0.15
			ci.draw_arc(c, rpx, 0, TAU, 32, red if blink else red.darkened(0.4), 2.0)
			ci.draw_circle(c, 3.0, red)
		else:
			ci.draw_arc(c, rpx, 0, TAU, 32, Color(red, 0.45), 1.0)
			var np: Vector2 = ov.to_px((g["node"] as Node3D).global_position)
			if np.x >= 0:
				ci.draw_line(img.position + np * sc, c, Color(red, 0.5), 1.0)
				ci.draw_circle(img.position + np * sc, 2.5, Color(0.9, 0.9, 0.6))
