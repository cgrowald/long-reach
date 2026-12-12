extends RefCounted

const Pal := preload("res://v2/ui/pal.gd")
## A5 rescue, in the fight (docs/depth/A5.md). The people they took sit in the holding cells as civilians with
## a "prisoner" id. Once the cells are clear of their guards, the first of ours to get within reach frees them;
## they then follow the nearest of ours, a step behind, and count as got out if they're alive near the way in
## when it ends (or anywhere on our side of a win).

signal said(text: String)

var fight: Node = null
var R: Dictionary = {}
var prisoners: Array = []            # civ actors with meta "prisoner" (the held id)
var freed: Array = []
var rng := RandomNumberGenerator.new()
var _repath := 0.0


func setup(p_fight: Node) -> void:
	fight = p_fight
	R = load("res://v2/sim/content.gd").get_file("rescue")
	rng.seed = 77
	for c in fight.civilians:
		if c.has_meta("prisoner"):
			prisoners.append(c)
			c.set_meta("mode", "held")          # civ_ai leaves them be (they don't run off on noise)
			c.crouch = 0.7


func any() -> bool:
	return not prisoners.is_empty()


func tick(delta: float) -> void:
	_repath -= delta
	for c in prisoners:
		if c.state != "ok":
			continue
		if freed.has(c):
			_follow(c)
			continue
		var cell_room: String = fight.level.room_at(c.global_position)
		if _guarded(cell_room):
			continue
		for a in fight.squad:
			if a.state == "ok" and a.global_position.distance_to(c.global_position) <= float(R.get("free_r", 2.0)):
				_free(c, a)
				break
	if _repath <= 0.0:
		_repath = 0.6

func _guarded(room: String) -> bool:
	for e in fight.enemies:
		if e.state == "ok" and fight.level.room_at(e.global_position) == room:
			return true
	return false


func _free(c, a) -> void:
	freed.append(c)
	c.set_meta("mode", "follow")
	c.crouch = 0.0
	c.pose_mode = "idle"
	var L: Dictionary = R.get("lines", {})
	var fl: Array = L.get("free", ["Follow me."])
	var tl: Array = L.get("thanks", ["Thank you."])
	a.bark_custom(str(fl[rng.randi() % fl.size()]))
	c.bark_custom(str(tl[rng.randi() % tl.size()]))
	said.emit("%s IS OUT OF THE CELL" % str(c.fighter_name).to_upper())


func _follow(c) -> void:
	var lead = null
	var bd := 1e9
	for a in fight.squad:
		if a.state != "ok":
			continue
		var d: float = a.global_position.distance_to(c.global_position)
		if d < bd:
			bd = d
			lead = a
	if lead == null:
		c.crouch = move_toward(c.crouch, 1.0, 0.05)          # alone: they get down and wait
		return
	var gap := float(R.get("follow_gap", 1.5))
	if bd > gap + 0.8 and (_repath <= 0.0 or not c.moving()):
		var to: Vector3 = lead.global_position + (c.global_position - lead.global_position).normalized() * gap
		c.go(_route(c.global_position, to), c.RUN if bd > 5.0 and not c.has_meta("hurt") else c.WALK)


func abort() -> void:
	pass


## Door to door, like the squad indoors (the walking grid is for open ground); stops at a door still shut.
func _route(a: Vector3, b: Vector3) -> Array:
	var L = fight.level
	var ra: String = L.room_near(a)
	var rb: String = L.room_near(b)
	if ra == rb or ra == "" or rb == "":
		var p: Array = L.path(a, b)
		return p if not p.is_empty() else [b]
	var rooms: Array = L.room_path(ra, rb)
	if rooms.is_empty():
		return [b]
	var pts: Array = []
	for i in rooms.size() - 1:
		var d: Dictionary = L.door_between(str(rooms[i]), str(rooms[i + 1]))
		if d.is_empty():
			continue          # open ground into open ground: just walk on
		if str(d["state"]) == "closed":
			pts.append(L.door_world(d) - L.door_normal(d, str(rooms[i + 1])) * 0.7)
			return pts          # they wait at a shut door
		pts.append(L.door_world(d) - L.door_normal(d, str(rooms[i + 1])) * 0.5)
		pts.append(L.door_world(d) + L.door_normal(d, str(rooms[i + 1])) * 0.7)
	pts.append(b)
	return pts


## Freed, on their feet, and not yet with us at the way in.
func coming() -> bool:
	var start: Vector3 = fight._start_pos()
	return freed.any(func(c) -> bool: return c.state == "ok" and c.global_position.distance_to(start) > float(R.get("out_r", 12.0)) * 0.5)


## Who got out: freed, alive and on their feet, near the way in (or anywhere, on a win).
func out_ids(outcome: String) -> Array:
	var ids: Array = []
	if outcome == "failed":
		return ids
	var start: Vector3 = fight._start_pos()
	for c in freed:
		if c.state != "ok":
			continue
		if outcome == "success" or c.global_position.distance_to(start) <= float(R.get("out_r", 12.0)):
			ids.append(int(c.get_meta("prisoner")))
	return ids


func report_lines(outcome: String) -> Array:
	var out := out_ids(outcome)
	var lines: Array = []
	for c in prisoners:
		var nm := str(c.fighter_name)
		var pid := int(c.get_meta("prisoner"))
		var how := "OUT" if out.has(pid) else ("hit" if c.state != "ok" else ("left behind" if freed.has(c) else "still in the cell"))
		lines.append("%s: %s" % [nm, how])
	return lines


## On the overview: each of them by first name, amber in the cell, green once out and following.
func draw(ci: CanvasItem, ov, img: Rect2) -> void:
	if img.size.x <= 0.0 or img.size.y <= 0.0:
		return
	var sc := img.size / Vector2(ov.vp.size)
	var k := -1
	for c in prisoners:
		k += 1
		if c.state == "fled":
			continue
		var px: Vector2 = ov.to_px(c.global_position)
		if px.x < 0:
			continue
		var p := img.position + px * sc
		var col := Color(0.5, 0.9, 0.5) if freed.has(c) else Color(0.95, 0.72, 0.3)
		if c.state != "ok":
			col = Color(0.9, 0.3, 0.25)
		ci.draw_arc(p, 7.0, 0, TAU, 16, col, 1.5)
		Pal.text(ci, p + Vector2(9, -5 + 10 * k), ("" if freed.has(c) else "HELD: ") + str(c.fighter_name).split(" ")[0].to_upper(), 8, col)
