extends RefCounted
## A1 sabotage (docs/depth/A1.md): outdoor sites from a type and a seed, in the same level shape as the
## buildings (v2/sim/building_gen.gd). Numbers and words in data/v2/sites.json. No nodes.
##
## The layout: a road along the front (+z, where their cars come from either end), a fenced compound behind
## it with a guard hut in one front corner (its two outer walls are part of the fence), a gate next to the hut,
## fields on the other three sides. Inside the fence: the mast on three concrete footings, or two
## transformers; cable drums, crates and barrels; floodlight poles in the corners. Outside: parked cars,
## barriers and low walls to set a line behind. Ways in: the gate, a cut in the back fence, a cut in the side
## fence by the ditch (the mast). Level id: "site:<type>:<seed>".

const Content := preload("res://v2/sim/content.gd")
const People := preload("res://v2/sim/people_gen.gd")

const ROAD_X := 34.0
const FENCE_SEG := 2.5
const GATE_W := 3.5
const HUT_W := 4.0
const HUT_D := 3.0


static func data() -> Dictionary:
	return Content.get_file("sites")


static func is_site(type: String) -> bool:
	return (data().get("types", {}) as Dictionary).has(type)


static func type_def(type: String) -> Dictionary:
	return data().get("types", {}).get(type, {})


static func generate(type: String, p_seed: int) -> Dictionary:
	if type == "square":
		return load("res://v2/sim/square_gen.gd").generate(p_seed)          # A4: a town square, not a fenced yard
	var D := data()
	var T := type_def(type)
	if T.is_empty():
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("site:%s:%d" % [type, p_seed])
	var W := float(rng.randi_range(int(T["w"][0]), int(T["w"][1])))
	var Dp := float(rng.randi_range(int(T["d"][0]), int(T["d"][1])))
	var hw := W * 0.5
	var z0 := -2.0                    # the front fence line
	var zb := z0 - Dp                 # the back fence line
	var far := zb - 9.0
	var right := rng.randf() < 0.5    # the hut in the front-right corner (else front-left)
	var hx0 := hw - HUT_W if right else -hw
	var hx1 := hw if right else -hw + HUT_W
	var hut := Rect2(hx0, z0 - HUT_D, HUT_W, HUT_D)
	# --- the ground
	var rooms: Array = []
	rooms.append({"id": "road", "name": "THE ROAD", "rect": [-ROAD_X, z0, ROAD_X, 8.0], "outdoor": true, "lamps": 0})
	if right:
		rooms.append({"id": "compound", "name": "THE COMPOUND", "rect": [-hw, zb, hx0, z0], "outdoor": true, "lamps": 0})
		rooms.append({"id": "compound2", "name": "THE COMPOUND", "rect": [hx0, zb, hw, hut.position.y], "outdoor": true, "lamps": 0})
	else:
		rooms.append({"id": "compound", "name": "THE COMPOUND", "rect": [hx1, zb, hw, z0], "outdoor": true, "lamps": 0})
		rooms.append({"id": "compound2", "name": "THE COMPOUND", "rect": [-hw, zb, hx1, hut.position.y], "outdoor": true, "lamps": 0})
	rooms.append({"id": "hut", "name": "GUARD HUT", "kind": "guard_room", "rect": [hut.position.x, hut.position.y, hut.end.x, hut.end.y], "lamp_energy": 1.6})
	rooms.append({"id": "west", "name": "WEST FIELD", "rect": [-ROAD_X, far, -hw, z0], "outdoor": true, "lamps": 0})
	rooms.append({"id": "east", "name": "EAST FIELD", "rect": [hw, far, ROAD_X, z0], "outdoor": true, "lamps": 0})
	rooms.append({"id": "back", "name": "THE BACK FIELD", "rect": [-hw, far, hw, zb], "outdoor": true, "lamps": 0})
	var door_x := hx0 if right else hx1
	var doors: Array = [{"id": "hut_door", "name": "HUT DOOR", "pos": [door_x, hut.position.y + HUT_D * 0.5], "axis": "x",
		"a": "compound", "b": "hut"}]
	# --- the fence (the hut's outer walls close its corner), the gate next to the hut
	var gate_lo := (hx0 - GATE_W) if right else hx1
	var gate_hi := hx0 if right else hx1 + GATE_W
	var cover: Array = []
	if right:
		_fence_x(cover, -hw, gate_lo, z0, "front")
	else:
		_fence_x(cover, gate_hi, hw, z0, "front")
	_fence_x(cover, -hw, hw, zb, "back")
	var side_hut := hw if right else -hw
	_fence_z(cover, zb, hut.position.y, side_hut, "hutside")
	_fence_z(cover, zb, z0, -side_hut, "far")
	# the cuts the plan can open: the back fence's middle piece, the far side's middle piece
	_mark_cut(cover, "back", Vector2(0, zb), "cut_back")
	_mark_cut(cover, "far", Vector2(-side_hut, (zb + z0) * 0.5), "cut_side")
	# --- what you came to blow
	var P: Dictionary = T["plant"]
	var c := Vector2(rng.randf_range(-1.5, 1.5) - (1.5 if right else -1.5), (z0 + zb) * 0.5 - 0.5)
	var spots: Array = []
	var keep_out: Array = [hut.grow(1.5), Rect2(gate_lo - 0.5, z0 - 3.0, gate_hi - gate_lo + 1.0, 3.0)]
	var names: Array = P.get("names", [])
	if type == "mast":
		for k in int(P["count"]):
			var a := -PI * 0.5 + k * TAU / float(P["count"])
			var dir := Vector2(cos(a), sin(a))
			var lp := c + dir * 3.4
			var id := "leg%d" % k
			cover.append({"kind": "footing", "id": id, "pos": [snappedf(lp.x, 0.05), snappedf(lp.y, 0.05)], "turn": rad_to_deg(-a)})
			var st := lp + dir * 1.7          # clear of the footing's corners (a rotated 1.4 m block)
			spots.append({"id": id, "name": str(names[k]) if k < names.size() else "LEG %d" % (k + 1), "pos": [snappedf(st.x, 0.05), snappedf(st.y, 0.05)],
				"at": [snappedf(lp.x, 0.05), snappedf(lp.y, 0.05)]})
			keep_out.append(Rect2(lp - Vector2(2.2, 2.2), Vector2(4.4, 4.4)))
	else:
		for k in int(P["count"]):
			var tp := c + Vector2((float(k) - 0.5 * (int(P["count"]) - 1)) * 4.6, 0.0)
			var id := "tr%d" % k
			cover.append({"kind": "transformer", "id": id, "pos": [snappedf(tp.x, 0.05), snappedf(tp.y, 0.05)], "turn": 0.0})
			var st := tp + Vector2(0, 1.55)
			spots.append({"id": id, "name": str(names[k]) if k < names.size() else "TRANSFORMER %d" % (k + 1), "pos": [snappedf(st.x, 0.05), snappedf(st.y, 0.05)],
				"at": [snappedf(tp.x, 0.05), snappedf(tp.y, 0.05)]})
			keep_out.append(Rect2(tp - Vector2(2.4, 2.4), Vector2(4.8, 4.8)))
	# --- clutter inside the fence, cover outside it
	var inner := Rect2(-hw + 1.2, zb + 1.2, W - 2.4, Dp - 2.4)
	for cl in T.get("clutter", []):
		for _i in int(cl[1]):
			_place(rng, cover, str(cl[0]), inner, keep_out)
	_place(rng, cover, "car", Rect2(-ROAD_X + 4.0, 4.6, ROAD_X * 2.0 - 8.0, 1.6), keep_out, 0.0)
	_place(rng, cover, "car", Rect2(-ROAD_X + 4.0, 4.6, ROAD_X * 2.0 - 8.0, 1.6), keep_out)
	_place(rng, cover, "barrier", Rect2(-hw - 4.0, 1.0, W + 8.0, 2.0), keep_out)
	_place(rng, cover, "barrier", Rect2(-hw - 4.0, 1.0, W + 8.0, 2.0), keep_out)
	_place(rng, cover, "sandbags", Rect2(gate_lo - 2.0, 0.4, gate_hi - gate_lo + 4.0, 1.2), keep_out)       # the gate post
	for side in [Rect2(-ROAD_X + 3.0, far + 2.0, ROAD_X - hw - 5.0, Dp + 5.0), Rect2(hw + 2.0, far + 2.0, ROAD_X - hw - 5.0, Dp + 5.0)]:
		_place(rng, cover, "low_wall", side, keep_out, 90.0)
		_place(rng, cover, "crate", side, keep_out)
		_place(rng, cover, "barrel", side, keep_out)
	_place(rng, cover, "low_wall", Rect2(-hw + 2.0, far + 1.5, W - 4.0, 4.0), keep_out)
	_place(rng, cover, "crate", Rect2(-hw + 2.0, far + 1.5, W - 4.0, 4.0), keep_out)
	# --- floodlight poles in the corners (and one by the gate)
	var floods: Array = []
	var corners := [Vector2(-hw + 0.6, zb + 0.6), Vector2(hw - 0.6, zb + 0.6), Vector2(-side_hut + (0.6 if right else -0.6), z0 - 0.6), Vector2((gate_lo + gate_hi) * 0.5, z0 - 0.8)]
	for k in mini(int(T.get("floods", 4)), corners.size()):
		var fp: Vector2 = corners[k]
		floods.append({"pos": [snappedf(fp.x, 0.05), snappedf(fp.y, 0.05)], "look": [snappedf(c.x, 0.05), snappedf(c.y, 0.05)]})
	# --- names and the plan
	var street_name: String = _one(rng, Content.get_file("buildings").get("streets", ["THE HILL ROAD"]))
	var dnames: Array = []
	for d in (Content.get_file("districts").get("districts", {}) as Dictionary).values():
		dnames.append(str(d.get("name", "DISTRICT")))
	var nm := str(_one(rng, T.get("names", [str(T["name"]).to_upper()]))).replace("{n}", str(rng.randi_range(2, 9))).replace("{d}", str(_one(rng, dnames)) if not dnames.is_empty() else "DISTRICT")
	var lv := {
		"name": "%s, %s" % [nm, street_name.capitalize()],
		"generated": {"type": type, "seed": p_seed, "site": true},
		"doctrine": false, "deploy": true, "daylight": false, "flood": true,
		"rooms": rooms, "doors": doors, "cctv": [], "cover": cover,
		"lights": [{"pos": [snappedf(hut.get_center().x, 0.05), snappedf(hut.get_center().y, 0.05)], "energy": 0.9, "color": [1.0, 0.85, 0.6]}],
		"squad": Content.get_file("combat/depot").get("squad", []),
		"site": {"type": type, "floods": floods, "centre": [snappedf(c.x, 0.05), snappedf(c.y, 0.05)], "hut": "hut",
			"roads": [[-ROAD_X + 1.0, 4.0], [ROAD_X - 1.0, 4.0]], "dismount": [[-hw - 12.0, 4.5], [hw + 12.0, 4.5]]},
		"objective": {"kind": "sabotage", "site": type, "text": str(T.get("objective_text", "Blow it")), "room": "compound",
			"pos": [snappedf(c.x, 0.05), snappedf(c.y, 0.05)], "spots": spots, "need": int(P.get("need", 1)),
			"fuse": float(T.get("fuse", 40.0)), "blast_r": float(T.get("blast_r", 7.0)), "done_line": str(T.get("done_line", "IT'S DOWN"))},
	}
	_people(rng, lv, T, type, hut, Vector2((gate_lo + gate_hi) * 0.5, z0), spots, inner, p_seed)
	# the ways in
	var gate_c := (gate_lo + gate_hi) * 0.5
	var E: Dictionary = D.get("entries", {})
	var entries: Array = [
		{"id": "gate", "title": str(E.get("gate", {}).get("title", "THE GATE")), "line": str(E.get("gate", {}).get("line", "")), "pos": [snappedf(gate_c + (-6.0 if right else 6.0), 0.1), 5.0]},
		{"id": "back", "title": str(E.get("back", {}).get("title", "THE BACK")), "line": str(E.get("back", {}).get("line", "")), "pos": [0.0, snappedf(zb - 5.0, 0.1)], "cut": ["cut_back"]},
	]
	if type == "mast":
		entries.append({"id": "ditch", "title": str(E.get("ditch", {}).get("title", "THE DITCH")), "line": str(E.get("ditch", {}).get("line", "")),
			"pos": [snappedf(-side_hut + (-5.0 if right else 5.0), 0.1), snappedf((zb + z0) * 0.5, 0.1)], "cut": ["cut_side"]})
	lv["start"] = {"pos": entries[0]["pos"], "facing": 0.0}
	lv["plan"] = {"title": nm, "brief": str(T.get("brief", "")).format({"name": nm, "street": street_name.capitalize()}),
		"hours": D.get("hours", []), "entries": entries}
	return lv


## Fence pieces along x (a front or back line) from a to b at z.
static func _fence_x(cover: Array, a: float, b: float, z: float, tag: String) -> void:
	var lo := minf(a, b)
	var hi := maxf(a, b)
	var n := maxi(1, int(ceil((hi - lo) / FENCE_SEG - 0.01)))
	var seg := (hi - lo) / n
	for k in n:
		cover.append({"kind": "fence", "id": "%s_%d" % [tag, k], "pos": [snappedf(lo + seg * (k + 0.5), 0.01), z], "turn": 0.0, "len": snappedf(seg, 0.01)})


## Fence pieces along z (a side line) from a to b at x.
static func _fence_z(cover: Array, a: float, b: float, x: float, tag: String) -> void:
	var lo := minf(a, b)
	var hi := maxf(a, b)
	var n := maxi(1, int(ceil((hi - lo) / FENCE_SEG - 0.01)))
	var seg := (hi - lo) / n
	for k in n:
		cover.append({"kind": "fence", "id": "%s_%d" % [tag, k], "pos": [x, snappedf(lo + seg * (k + 0.5), 0.01)], "turn": 90.0, "len": snappedf(seg, 0.01)})


## The fence piece of a line nearest p gets a cut id (a plan entry can take it out).
static func _mark_cut(cover: Array, tag: String, p: Vector2, id: String) -> void:
	var best := -1
	var bd := 1e9
	for i in cover.size():
		var c: Dictionary = cover[i]
		if c["kind"] != "fence" or not str(c["id"]).begins_with(tag + "_"):
			continue
		var d := Vector2(float(c["pos"][0]), float(c["pos"][1])).distance_to(p)
		if d < bd:
			bd = d
			best = i
	if best >= 0:
		cover[best]["id"] = id


## One piece somewhere free in an area.
static func _place(rng: RandomNumberGenerator, cover: Array, kind: String, area: Rect2, keep_out: Array, turn := -1.0) -> void:
	var sz := {"car": Vector2(4.6, 2.2), "low_wall": Vector2(3.2, 0.6), "barrier": Vector2(2.2, 0.8), "sandbags": Vector2(2.0, 0.9),
		"cable_drum": Vector2(1.6, 1.1), "crate": Vector2(1.1, 1.1), "barrel": Vector2(0.8, 0.8),
		"planter": Vector2(1.8, 1.8), "bench": Vector2(2.0, 0.7)}.get(kind, Vector2(1, 1)) as Vector2
	var tn := turn if turn >= 0.0 else (0.0 if kind in ["car", "barrier", "sandbags"] else rng.randf_range(0.0, 90.0))
	if is_equal_approx(fmod(tn, 180.0), 90.0):
		sz = Vector2(sz.y, sz.x)
	for _i in 20:
		var p := Vector2(area.position.x + rng.randf() * maxf(0.0, area.size.x), area.position.y + rng.randf() * maxf(0.0, area.size.y))
		var f := Rect2(p - sz * 0.5, sz).grow(0.7)
		var ok := true
		for k in keep_out:
			if (k as Rect2).intersects(f):
				ok = false
				break
		if ok:
			keep_out.append(f)
			cover.append({"kind": kind, "pos": [snappedf(p.x, 0.1), snappedf(p.y, 0.1)], "turn": tn + (rng.randf_range(-6.0, 6.0) if kind != "fence" else 0.0)})
			return


## The watch: the hut man (he has the radio), a sentry on the gate, one walking the fence, one at the mast.
## The quiet hour has the first ones only. At the shift change engineers are working by the charges.
static func _people(rng: RandomNumberGenerator, lv: Dictionary, T: Dictionary, type: String, hut: Rect2, gate: Vector2, spots: Array, inner: Rect2, p_seed: int) -> void:
	var c: Array = lv["site"]["centre"]
	var cp := Vector2(float(c[0]), float(c[1]))
	var posts: Array = [
		{"id": "hut", "pos": hut.get_center() + Vector2(0.4, -0.3), "look": gate, "state": "idle"},
		{"id": "fence", "pos": Vector2(inner.position.x, inner.position.y), "state": "patrol",
			"patrol": [[inner.position.x, inner.position.y], [inner.end.x, inner.position.y], [inner.end.x, inner.end.y - 2.0], [inner.position.x, inner.end.y - 2.0]]},
		{"id": "gate", "pos": gate + Vector2(0, 1.6), "look": gate + Vector2(0, 8), "state": "idle"},
		{"id": "mast", "pos": cp + Vector2(0, 2.2), "look": gate, "state": "idle"},
	]
	var quiet := int(T["guards"][1])
	var busy := int(T["shift_guards"][1])
	var titles: Array = T.get("guard_title", ["guard"])
	var ar: Array = T.get("acc", [0.6, 0.75])
	lv["enemies"] = []
	lv["posts"] = []
	for post in posts:
		var pp: Vector2 = post["pos"]
		var po := {"pos": [snappedf(pp.x, 0.05), snappedf(pp.y, 0.05)], "yaw": _yaw(pp, post.get("look", pp + Vector2(0, 1))), "state": post["state"],
			"room": "hut" if post["id"] == "hut" else "compound", "w": 1.0}
		if post.has("patrol"):
			po["patrol"] = post["patrol"]
		lv["posts"].append(po)
	for i in mini(busy, posts.size()):
		var post: Dictionary = posts[i]
		var person := People.make(hash("%d:site:%s:%d" % [p_seed, type, i]), "guard")
		var p: Vector2 = post["pos"]
		var look: Vector2 = post.get("look", p + Vector2(0, 1))
		var e := {"id": "s_" + str(post["id"]), "name": "%s %s" % [titles[rng.randi() % titles.size()], person["last"]], "kind": "guard",
			"pos": [snappedf(p.x, 0.05), snappedf(p.y, 0.05)], "yaw": _yaw(p, look), "state": post["state"],
			"camo": _one(rng, T.get("camo", ["regime_low"])), "head": _one(rng, T.get("head", ["cap"])),
			"acc_mult": snappedf(rng.randf_range(float(ar[0]), float(ar[1])), 0.01),
			"gear": {"weapon": _weighted(rng, T.get("weapons", {"pistol": 1})), "round": "fmj", "attach": [], "plate": 1 if rng.randf() < 0.3 else 0, "mags": 4, "meds": 0}}
		if post.has("patrol"):
			e["patrol"] = post["patrol"]
		if post["id"] == "hut":
			e["radio"] = true
		if i >= quiet:
			e["hours"] = ["shift"]
		lv["enemies"].append(e)
	var civs: Array = []
	for k in mini(int(T.get("engineers", 0)), spots.size()):
		var s: Dictionary = spots[k]
		var at := Vector2(float(s["at"][0]), float(s["at"][1]))
		var sp := Vector2(float(s["pos"][0]), float(s["pos"][1]))
		var wp := sp + (sp - at).normalized().rotated(PI * 0.5) * 0.9
		civs.append({"id": "eng%d" % k, "name": "the engineer", "pos": [snappedf(wp.x, 0.05), snappedf(wp.y, 0.05)], "yaw": _yaw(wp, at), "camo": "navy", "hours": ["shift"]})
	lv["civilians"] = civs


static func _yaw(p: Vector2, q: Vector2) -> float:
	var d := q - p
	if d.length() < 0.01:
		return PI
	return snappedf(atan2(-d.x, -d.y), 0.01)


static func _one(rng: RandomNumberGenerator, a: Array):
	return a[rng.randi() % a.size()] if not a.is_empty() else null


static func _weighted(rng: RandomNumberGenerator, w: Dictionary) -> String:
	var tot := 0.0
	for k in w:
		tot += float(w[k])
	var r := rng.randf() * tot
	for k in w:
		r -= float(w[k])
		if r <= 0.0:
			return str(k)
	return str(w.keys()[0])
