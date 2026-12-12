extends RefCounted
## The line (M4 V6.0, docs/M4_VARIETY.md section 14; the user's Jagged Alliance note 2026-11-30: "setting up your
## guys to give them the best shot possible, and keeping them in a line that doesn't get broken").
## Three rules, all answers to V6-3 (a + b + c):
##  - SECTORS: each fighter watches a wedge you drag out. What comes from inside it they're ready for; from outside
##    it they're slow to turn (off guard). Bearings toward the enemy nobody watches are GAPS: red on the overview,
##    and the enemy's movers go for them.
##  - BUDDY PAIRS: picked on the deploy screen. A buddy close by steadies you; lose yours and you fall back.
##  - NERVE: a man down near you, a buddy lost, shots from your flank, rounds snapping past wear it down; the
##    radio (your voice) and a buddy beside you bring it back. Shaky = slower and worse aim; broken = they get
##    down and won't come up until it comes back.
## HOLD FIRE (V6-2 d): nobody shoots until the trigger: fire at will, until we're spotted, until one of them
## reaches the mark, or until your call (F). Whatever you picked, if they shoot at us we shoot back.

signal said(text: String)

const Pal := preload("res://v2/ui/pal.gd")
const SECTOR_R := 9.0            # how far a sector wedge is drawn (it reaches further than that)
const GAP_R := 12.0              # gaps are judged on a ring this far out from the line's middle
const BIN := PI / 12.0           # 15 degree slices
const FRONT := PI * 0.6          # judge gaps within 108 degrees either side of the enemy's direction
const HALF_DEFAULT := 0.6        # a 70 degree wedge
const HALF_MIN := 0.25
const HALF_MAX := 1.4
const SHAKY := 0.5
const BROKEN := 0.2
const RECOVER := 0.4
const TRIGGERS := ["free", "spotted", "mark", "call"]
const TRIGGER_SHORT := {"free": "AT WILL", "spotted": "WHEN SEEN", "mark": "AT THE MARK", "call": "ON MY CALL (F)"}
const TRIGGER_LABEL := {"free": "FIRE AT WILL", "spotted": "UNTIL WE'RE SPOTTED", "mark": "UNTIL THE MARK", "call": "UNTIL MY CALL (F)"}

var squad: Array = []
var enemies: Array = []
var level: Node3D
var pairs: Array = []            # [[a, b], ...]; a lone fighter is [a]
var pair_scheme := 0
var trigger := "free"
var mark = null                  # Vector3: hold fire until one of them is this close to it
const MARK_R := 3.5
var firing := true               # false while holding fire
var front_dir := Vector3(0, 0, -1)
var _gaps: Array = []            # bin indexes (relative to front_dir) nobody covers
var _t := 0.0
var rng := RandomNumberGenerator.new()


## sectors: give everyone a wedge toward the enemy (open places with a set-up). Inside a building, no wedges:
## the clearing doctrine turns them room by room, and there are no gaps to judge.
func setup(p_squad: Array, p_enemies: Array, p_level: Node3D, toward: Vector3, sectors := true) -> void:
	squad = p_squad
	enemies = p_enemies
	level = p_level
	rng.seed = 31
	var c := centre()
	var d := toward - c
	d.y = 0.0
	if d.length() > 0.5:
		front_dir = d.normalized()
	for a in squad:
		a.nerve = {"steady": 1.0, "careful": 0.9, "jumpy": 0.75, "cocky": 1.0}.get(a.trait_name, 0.9)
		if sectors and a.sector_half <= 0.0:
			aim_sector(a, a.global_position + front_dir * 6.0)
	set_pairs(0)


# ------------------------------------------------------------------ set up (deploy screen, or paused)

func aim_sector(a, at: Vector3, half := -1.0) -> void:
	var v: Vector3 = at - a.global_position
	v.y = 0.0
	if v.length() < 0.2:
		return
	a.sector_yaw = atan2(-v.x, -v.z)
	if half > 0.0:
		a.sector_half = clampf(half, HALF_MIN, HALF_MAX)
	elif a.sector_half <= 0.0:
		a.sector_half = HALF_DEFAULT
	a.look_at_point = a.global_position + Vector3(-sin(a.sector_yaw), 0, -cos(a.sector_yaw)) * 6.0 + Vector3(0, 1.2, 0)


func widen(a, by: float) -> void:
	a.sector_half = clampf(a.sector_half + by, HALF_MIN, HALF_MAX)


## The ways to pair up four (or three) people: 1+2 3+4, 1+3 2+4, 1+4 2+3.
func set_pairs(scheme: int) -> void:
	var n := squad.size()
	var orders := [[0, 1, 2, 3], [0, 2, 1, 3], [0, 3, 1, 2]]
	if n < 4:
		orders = [[0, 1, 2], [0, 2, 1], [1, 2, 0]]
	pair_scheme = posmod(scheme, orders.size()) if n >= 3 else 0
	pairs.clear()
	var o: Array = orders[pair_scheme] if n >= 3 else [0, 1]
	var k := 0
	while k < o.size():
		var p: Array = []
		for j in 2:
			if k + j < o.size() and int(o[k + j]) < n:
				p.append(squad[int(o[k + j])])
		if not p.is_empty():
			pairs.append(p)
		k += 2


func pairs_text(first: Callable) -> String:
	var parts: Array = []
	for p in pairs:
		parts.append(" + ".join(PackedStringArray(p.map(func(a) -> String: return "%d %s" % [squad.find(a) + 1, first.call(a)]))))
	return "   ".join(PackedStringArray(parts))


func buddy_of(a):
	for p in pairs:
		if p.size() == 2 and p.has(a):
			return p[1] if p[0] == a else p[0]
	return null


func set_trigger(t: String) -> void:
	trigger = t
	firing = t == "free"
	for a in squad:
		a.hold_fire = not firing


# ------------------------------------------------------------------ the tick

func tick(delta: float) -> void:
	_t += delta
	_update_front()
	_gaps = _find_gaps()
	if not firing:
		_check_trigger()
	for a in squad:
		if a.state != "ok":
			continue
		# nerve: rounds snapping past wear it down; quiet, a buddy close and your voice bring it back
		var b = buddy_of(a)
		var buddy_near: bool = b != null and b.state == "ok" and b.global_position.distance_to(a.global_position) < 6.0
		if a.suppress > 0.7:
			a.nerve -= 0.05 * delta
		else:
			a.nerve += (0.025 + (0.025 if buddy_near else 0.0)) * delta
		a.nerve = clampf(a.nerve, 0.0, 1.0)
		if a.cowering:
			if a.nerve > RECOVER:
				a.cowering = false
				a.say(["Okay. Okay, I'm good.", "I'm back up.", "Right. Back in it."][rng.randi() % 3], true)
		elif a.nerve < BROKEN:
			_break(a)


func _break(a) -> void:
	a.cowering = true
	a.ducked = true
	a.target = null
	a.say(["I can't! I can't get up!", "They're everywhere!", "I'm pinned, I'm pinned!"][rng.randi() % 3], true)
	said.emit("%s has lost it: down and not shooting" % a.fighter_name.split(" ")[0].capitalize())
	_fall_back(a)


## Back to the next cover away from the shooting.
func _fall_back(a) -> void:
	var cv = level.cover
	if cv == null or cv.spots.is_empty():
		return
	var threat := _nearest_threat(a)
	if threat == Vector3.INF:
		return
	var away: Vector3 = a.global_position + (a.global_position - threat).normalized() * 8.0
	var s: Dictionary = cv.best(a, threat, 8.0, away)
	if not s.is_empty():
		cv.claim(s, a)
		a.go(level.path(a.global_position, s["pos"]), a.RUN)
		a.set_meta("post", s["pos"])


func _nearest_threat(a) -> Vector3:
	var best := Vector3.INF
	var bd := 1e9
	for e in enemies:
		if e.state != "ok" or e.kind == "vip":
			continue
		var p: Vector3 = e.get_meta("seen_pos") if e.has_meta("seen_pos") else e.global_position
		var d: float = p.distance_to(a.global_position)
		if d < bd:
			bd = d
			best = p
	return best


# ------------------------------------------------------------------ what happens to them

## One of ours went down: everyone near loses some nerve, their buddy more, and the buddy falls back.
func on_down(who) -> void:
	for a in squad:
		if a == who or a.state != "ok":
			continue
		var d: float = a.global_position.distance_to(who.global_position)
		if d < 10.0:
			a.nerve -= 0.2
	var b = buddy_of(who)
	if b != null and b.state == "ok":
		b.nerve -= 0.3
		b.say("They got %s! Falling back!" % who.fighter_name.split(" ")[0].capitalize(), true)
		said.emit("%s lost their buddy and is falling back" % b.fighter_name.split(" ")[0].capitalize())
		_fall_back(b)
	if not firing:
		_open_fire("They got one of us!")


## Hit: a bit of nerve; a lot more if it came from where nobody was watching (the flank).
func on_hit(who, from) -> void:
	who.nerve -= 0.12
	if from == null or not is_instance_valid(from):
		return
	var src: Vector3 = from.global_position
	var watched: bool = who.in_sector(src)
	var b = buddy_of(who)
	if b != null and b.state == "ok" and b.in_sector(src):
		watched = true
	if not watched:
		who.nerve -= 0.18
		if rng.randf() < 0.7:
			who.say(["They're on our flank!", "Taking fire from the side!", "Who's watching that side?!"][rng.randi() % 3], true)
	if not firing:
		_open_fire("")


## They fired at us: whatever the trigger, we shoot back (their lives first).
func on_enemy_fired() -> void:
	if not firing:
		_open_fire("")


## Your voice on the radio steadies whoever you talk to.
func rally(who: Array) -> void:
	for a in (squad if who.is_empty() else who):
		if a.state == "ok":
			a.nerve = minf(1.0, a.nerve + 0.12)


## F: your call.
func call_fire() -> void:
	if not firing:
		_open_fire("")


func _open_fire(why: String) -> void:
	firing = true
	for a in squad:
		a.hold_fire = false
	var lead = null
	for a in squad:
		if a.state == "ok":
			lead = a
			break
	if lead:
		lead.say(why if why != "" else ["FIRE! FIRE!", "Now! Open up!", "Hit them!"][rng.randi() % 3], true)
	said.emit("Open fire")


func _check_trigger() -> void:
	match trigger:
		"spotted":
			for e in enemies:
				if e.state == "ok" and e.has_meta("ai") and str(e.get_meta("ai")["mode"]) in ["react", "combat"] and e.target != null:
					_open_fire("They've seen us! Fire!")
					return
		"mark":
			if mark is Vector3:
				for e in enemies:
					if e.state == "ok" and Vector2(e.global_position.x, e.global_position.z).distance_to(Vector2(mark.x, mark.z)) < MARK_R:
						_open_fire("On the mark! Fire!")
						return


# ------------------------------------------------------------------ the shape of the line

func centre() -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for a in squad:
		if a.state == "ok":
			c += a.global_position
			n += 1
	return c / n if n > 0 else Vector3.ZERO


## Where the enemy is: the ones seen lately, else the direction we set up facing.
func _update_front() -> void:
	var c := centre()
	var sum := Vector3.ZERO
	var n := 0
	for e in enemies:
		if e.state == "ok" and e.kind != "vip" and e.has_meta("seen_t"):
			var v: Vector3 = (e.get_meta("seen_pos") as Vector3) - c
			v.y = 0.0
			if v.length() > 0.5:
				sum += v.normalized()
				n += 1
	if n > 0 and sum.length() > 0.3:
		front_dir = front_dir.slerp(sum.normalized(), 0.05).normalized()


func _bin_dir(i: int) -> Vector3:
	var base := atan2(front_dir.x, front_dir.z)
	var ang := base + (float(i) + 0.5) * BIN
	return Vector3(sin(ang), 0, cos(ang))


func _bins() -> Array:
	var half := int(ceil(FRONT / BIN))
	return range(-half, half)


func covered_at(p: Vector3) -> bool:
	for a in squad:
		if a.state != "ok" or a.cowering:
			continue
		if a.in_sector(p) and a.global_position.distance_to(p) < 35.0:
			return true
	return false


func _find_gaps() -> Array:
	var out: Array = []
	var c := centre()
	for i in _bins():
		if not covered_at(c + _bin_dir(i) * GAP_R):
			out.append(i)
	return out


func gaps() -> Array:
	return _gaps


## A spot in the widest gap, as far out as the enemy is (where a flanker would go). null = no gap.
func gap_point(from: Vector3):
	if _gaps.is_empty():
		return null
	var c := centre()
	var best_i: int = _gaps[0]
	var bd := 1e9
	for i in _gaps:
		var p: Vector3 = c + _bin_dir(i) * GAP_R
		var d := p.distance_to(from)
		if d < bd:
			bd = d
			best_i = i
	var r := clampf(from.distance_to(c) * 0.7, 5.0, 18.0)
	return c + _bin_dir(best_i) * r


# ------------------------------------------------------------------ drawing on the overview

## ov = the overview (to_px), img = its rect on screen, cols = the squad colours.
func draw(ci: CanvasItem, ov, img: Rect2, cols: Array, show_gaps := true) -> void:
	if img.size.x <= 0.0 or img.size.y <= 0.0:
		return
	var sc := img.size / Vector2(ov.vp.size)
	var to := func(p: Vector3) -> Vector2:
		var px: Vector2 = ov.to_px(p)
		return Vector2(-9999, -9999) if px.x < 0 else img.position + px * sc
	# sectors: a wedge on the ground from each fighter
	for i in squad.size():
		var a = squad[i]
		if a.state != "ok":
			continue
		var col: Color = cols[i % cols.size()]
		if a.cowering:
			col = Color(0.9, 0.3, 0.22)
		var o: Vector3 = a.global_position + Vector3(0, 0.05, 0)
		var pts := PackedVector2Array([to.call(o)])
		var steps := 10
		for k in steps + 1:
			var yw: float = a.sector_yaw - a.sector_half + 2.0 * a.sector_half * float(k) / steps
			pts.append(to.call(o + Vector3(-sin(yw), 0, -cos(yw)) * SECTOR_R))
		if pts.size() < 3 or Array(pts).any(func(p: Vector2) -> bool: return p.x < -9000):
			continue
		ci.draw_colored_polygon(pts, Color(col, 0.13))
		# face-lift: a narrow sector (stacked at a door) would draw as a long hair line across the room; skip its outline
		if a.sector_half > 0.25:
			ci.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(col, 0.4), 1.0)
	# buddy lines
	for p in pairs:
		if p.size() == 2 and p[0].state == "ok" and p[1].state == "ok":
			var a0: Vector2 = to.call(p[0].global_position + Vector3(0, 0.1, 0))
			var a1: Vector2 = to.call(p[1].global_position + Vector3(0, 0.1, 0))
			if a0.x > -9000 and a1.x > -9000:
				ci.draw_dashed_line(a0, a1, Color(0.95, 0.85, 0.6, 0.6), 1.0, 3.0)
	# gaps: red slices on a ring round the line
	if show_gaps:
		var c := centre() + Vector3(0, 0.05, 0)
		for i in _gaps:
			var d0 := _bin_dir(i)
			var base := atan2(front_dir.x, front_dir.z) + float(i) * BIN
			var arc := PackedVector2Array()
			for k in 5:
				var ang := base + BIN * float(k) / 4.0
				arc.append(to.call(c + Vector3(sin(ang), 0, cos(ang)) * GAP_R))
			if Array(arc).any(func(p: Vector2) -> bool: return p.x < -9000):
				continue
			ci.draw_polyline(arc, Color(0.86, 0.27, 0.22, 0.6), 2.0)
			if i == _gaps[0]:
				var lp: Vector2 = to.call(c + d0 * (GAP_R + 1.5))
				if lp.x > -9000:
					Pal.text(ci, lp - Vector2(12, 5), "GAP", 8, Color(1.0, 0.4, 0.35))
	# the mark
	if mark is Vector3:
		var mp: Vector2 = to.call(mark)
		if mp.x > -9000:
			var col := Color(1.0, 0.35, 0.3) if not firing else Color(0.6, 0.6, 0.6)
			ci.draw_line(mp + Vector2(-6, -6), mp + Vector2(6, 6), col, 2.0)
			ci.draw_line(mp + Vector2(-6, 6), mp + Vector2(6, -6), col, 2.0)
			var rim: Vector2 = to.call(mark + Vector3(MARK_R, 0, 0))
			if rim.x > -9000:
				ci.draw_arc(mp, mp.distance_to(rim), 0.0, TAU, 28, Color(col, 0.5), 1.0)
