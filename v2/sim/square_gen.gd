extends RefCounted
## A4 propaganda (docs/depth/A4.md): a town square as a fight level. No nodes.
## x runs across, z runs back (negative = further from the road). The road is along the front (z 0..8), the
## square behind it, the Wall (the mural) at the back, building fronts down both sides with an alley on one
## side (the side-street way in), the flag on a plinth, a statue, planters and benches, a police kiosk, Krall's
## poster on a hoarding by the wall. The crowd and the police depend on the hour (data/v2/sites.json "propaganda").

const Content := preload("res://v2/sim/content.gd")
const People := preload("res://v2/sim/people_gen.gd")
const SiteGen := preload("res://v2/sim/site_gen.gd")

const ROAD_X := 34.0
const ALLEY_W := 3.0


static func generate(p_seed: int) -> Dictionary:
	var S: Dictionary = Content.get_file("sites")
	var T: Dictionary = S.get("types", {}).get("square", {})
	var P: Dictionary = S.get("propaganda", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("square:%d" % p_seed)
	var W := float(rng.randi_range(int(T.get("w", [24, 28])[0]), int(T.get("w", [24, 28])[1])))
	var Dp := float(rng.randi_range(int(T.get("d", [16, 19])[0]), int(T.get("d", [16, 19])[1])))
	var hw := W * 0.5
	var zb := -Dp                       # the Wall's face
	var kiosk_right := rng.randf() < 0.5
	var ks := 1.0 if kiosk_right else -1.0
	var alley_z := snappedf(zb * 0.5, 0.1)
	# --- the ground
	var rooms: Array = [
		{"id": "road", "name": "THE ROAD", "rect": [-ROAD_X, 0.0, ROAD_X, 8.0], "outdoor": true, "lamps": 0},
		{"id": "square", "name": "THE SQUARE", "rect": [-hw, zb, hw, 0.0], "outdoor": true, "lamps": 0},
	]
	var ax0 := hw if kiosk_right else -hw - 8.0
	rooms.append({"id": "alley", "name": "THE SIDE STREET", "rect": [ax0, alley_z - ALLEY_W * 0.5, ax0 + 8.0, alley_z + ALLEY_W * 0.5], "outdoor": true, "lamps": 0})
	var cover: Array = []
	# --- the Wall at the back, building fronts down the sides (the kiosk side has the alley gap)
	cover.append({"kind": "facade", "id": "wall", "pos": [0.0, snappedf(zb - 0.3, 0.01)], "turn": 0.0, "len": W + 1.2})
	for side in [-1.0, 1.0]:
		var x: float = side * (hw + 0.3)
		if side == ks:
			var a_len := absf(zb - (alley_z - ALLEY_W * 0.5))
			var b_len := absf((alley_z + ALLEY_W * 0.5) - (-1.0))
			cover.append({"kind": "facade", "id": "side_a%d" % int(side), "pos": [x, snappedf(zb + a_len * 0.5, 0.01)], "turn": 90.0, "len": snappedf(a_len, 0.01)})
			cover.append({"kind": "facade", "id": "side_b%d" % int(side), "pos": [x, snappedf(-1.0 - b_len * 0.5, 0.01)], "turn": 90.0, "len": snappedf(b_len, 0.01)})
			# the alley's own walls
			for zz in [alley_z - ALLEY_W * 0.5 - 0.3, alley_z + ALLEY_W * 0.5 + 0.3]:
				cover.append({"kind": "facade", "id": "alley_%d" % int(zz * 10), "pos": [snappedf(x + side * 4.3, 0.01), snappedf(zz, 0.01)], "turn": 0.0, "len": 8.0})
		else:
			cover.append({"kind": "facade", "id": "side%d" % int(side), "pos": [x, snappedf((zb - 1.0) * 0.5, 0.01)], "turn": 90.0, "len": snappedf(absf(zb + 1.0), 0.01)})
	# --- the jobs: the flag (middle), the poster (by the wall, away from the kiosk), the mural (the wall)
	var keep_out: Array = []
	var flag := Vector2(snappedf(rng.randf_range(-2.5, 2.5), 0.1), snappedf(zb * 0.52, 0.1))
	cover.append({"kind": "plinth", "id": "flag_plinth", "pos": [flag.x, flag.y], "turn": 0.0})
	keep_out.append(Rect2(flag - Vector2(2.6, 2.6), Vector2(5.2, 5.2)))
	var statue := Vector2(snappedf(-ks * rng.randf_range(5.5, hw - 4.0), 0.1), snappedf(zb * 0.3, 0.1))
	cover.append({"kind": "plinth", "id": "statue", "pos": [statue.x, statue.y], "turn": rng.randf_range(-10, 10), "len": 2.6})
	keep_out.append(Rect2(statue - Vector2(2.4, 2.4), Vector2(4.8, 4.8)))
	var post := Vector2(snappedf(-ks * (hw * 0.6), 0.1), snappedf(zb + 1.0, 0.1))
	cover.append({"kind": "hoarding", "id": "hoarding", "pos": [post.x, post.y], "turn": 0.0})
	keep_out.append(Rect2(post - Vector2(2.2, 1.0), Vector2(4.4, 3.4)))
	var wall_spot := Vector2(snappedf(ks * 2.0, 0.1), snappedf(zb + 1.1, 0.1))
	keep_out.append(Rect2(Vector2(-5.0, zb), Vector2(10.0, 3.0)))
	var kiosk := Vector2(snappedf(ks * (hw - 2.2), 0.1), -3.0)
	cover.append({"kind": "kiosk", "id": "kiosk", "pos": [kiosk.x, kiosk.y], "turn": 0.0})
	keep_out.append(Rect2(kiosk - Vector2(2.4, 2.2), Vector2(4.8, 4.6)))
	keep_out.append(Rect2(Vector2(ks * hw - 3.0 if kiosk_right else -hw, alley_z - 2.0), Vector2(3.0, 4.0)))      # the alley mouth stays open
	var J: Dictionary = P.get("jobs", {})
	var jobs: Array = [
		{"id": "poster", "name": str(J.get("poster", {}).get("name", "THE POSTER")), "pos": [post.x, snappedf(post.y + 1.0, 0.1)], "at": [post.x, post.y]},
		{"id": "flag", "name": str(J.get("flag", {}).get("name", "THE FLAG")), "pos": [flag.x, snappedf(flag.y + 1.7, 0.1)], "at": [flag.x, flag.y]},
		{"id": "mural", "name": str(J.get("mural", {}).get("name", "THE WALL")), "pos": [wall_spot.x, wall_spot.y], "at": [wall_spot.x, zb]},
	]
	# --- the ways in stay clear (a parked car on the start spot wedges the team in)
	var road_in := Vector2(snappedf(-ks * (hw * 0.5), 0.1), 5.5)
	var side_in := Vector2(snappedf(ks * (hw + 6.0), 0.1), alley_z)
	keep_out.append(Rect2(road_in - Vector2(4.5, 4.5), Vector2(9.0, 9.0)))
	keep_out.append(Rect2(side_in - Vector2(3.0, 2.0), Vector2(6.0, 4.0)))
	keep_out.append(Rect2(Vector2(road_in.x - 2.0, -4.0), Vector2(4.0, 6.0)))      # the way up off the road
	# --- street furniture (cover)
	var plaza := Rect2(-hw + 1.5, zb + 3.0, W - 3.0, Dp - 5.0)
	for _i in 4:
		SiteGen._place(rng, cover, "planter", plaza, keep_out, 0.0)
	for _i in 4:
		SiteGen._place(rng, cover, "bench", plaza, keep_out)
	SiteGen._place(rng, cover, "car", Rect2(-ROAD_X + 4.0, 4.6, ROAD_X * 2.0 - 8.0, 1.6), keep_out, 0.0)
	SiteGen._place(rng, cover, "car", Rect2(-ROAD_X + 4.0, 4.6, ROAD_X * 2.0 - 8.0, 1.6), keep_out, 0.0)
	SiteGen._place(rng, cover, "barrier", Rect2(-hw, 0.8, W, 1.4), keep_out)
	SiteGen._place(rng, cover, "low_wall", Rect2(-hw - 6.0, 1.5, 4.0, 2.0), keep_out, 0.0)
	SiteGen._place(rng, cover, "low_wall", Rect2(hw + 2.0, 1.5, 4.0, 2.0), keep_out, 0.0)
	# --- names
	var street_name: String = str(SiteGen._one(rng, Content.get_file("buildings").get("streets", ["THE HIGH STREET"])))
	var nm := str(SiteGen._one(rng, T.get("names", ["THE SQUARE"])))
	var words: Array = P.get("words", ["PLACEHOLDER: WE ARE STILL HERE"])
	var lv := {
		"name": "%s, %s" % [nm, street_name.capitalize()],
		"generated": {"type": "square", "seed": p_seed, "site": true},
		"doctrine": false, "deploy": true, "daylight": false, "flood": false,
		"rooms": rooms, "doors": [], "cctv": [], "cover": cover,
		"lights": [{"pos": [kiosk.x, kiosk.y], "energy": 1.2, "color": [1.0, 0.85, 0.6]},
			{"pos": [0.0, snappedf(zb + 3.0, 0.1)], "energy": 1.4, "color": [1.0, 0.8, 0.55]},
			{"pos": [flag.x, flag.y], "energy": 1.0, "color": [1.0, 0.85, 0.6]}],
		"squad": Content.get_file("combat/depot").get("squad", []),
		"site": {"type": "square", "floods": [], "centre": [flag.x, flag.y], "wall_z": zb, "wall_w": W, "kiosk": [kiosk.x, kiosk.y],
			"roads": [[-ROAD_X + 1.0, 4.0], [ROAD_X - 1.0, 4.0]], "dismount": [[-hw - 8.0, 4.5], [hw + 8.0, 4.5]],
			"words": str(SiteGen._one(rng, words))},
		"objective": {"kind": "propaganda", "site": "square", "text": str(T.get("objective_text", "Paint the wall")), "room": "square",
			"pos": [wall_spot.x, snappedf(zb + 2.0, 0.1)], "jobs": jobs, "done_line": str(T.get("done_line", "THE WALL SPEAKS"))},
	}
	_people(rng, lv, P, kiosk, flag, plaza, zb, p_seed)
	# --- the ways in
	var E: Dictionary = P.get("entries", {})
	var entries: Array = [
		{"id": "road", "title": str(E.get("road", {}).get("title", "THE ROAD")), "line": str(E.get("road", {}).get("line", "")),
			"pos": [road_in.x, road_in.y]},
		{"id": "side", "title": str(E.get("side", {}).get("title", "THE SIDE STREET")), "line": str(E.get("side", {}).get("line", "")),
			"pos": [side_in.x, side_in.y]},
	]
	lv["start"] = {"pos": entries[0]["pos"], "facing": 0.0}
	lv["plan"] = {"title": nm, "brief": str(T.get("brief", "")).format({"name": nm, "street": street_name.capitalize()}),
		"hours": P.get("hours", []), "entries": entries}
	return lv


## The police (the kiosk man has the radio; more of them in the evening) and the crowd (more in the evening).
static func _people(rng: RandomNumberGenerator, lv: Dictionary, P: Dictionary, kiosk: Vector2, flag: Vector2, plaza: Rect2, zb: float, p_seed: int) -> void:
	var hours: Array = P.get("hours", [])
	var night_n := 2
	var eve_n := 4
	var night_c := 4
	var eve_c := 10
	for h in hours:
		if str(h["id"]) == "night":
			night_n = int(h.get("police", 2))
			night_c = int(h.get("crowd", 4))
		else:
			eve_n = int(h.get("police", 4))
			eve_c = int(h.get("crowd", 10))
	var eve_id := "evening"
	var posts: Array = [
		{"id": "kiosk", "pos": kiosk + Vector2(0, 1.6), "look": flag, "state": "idle", "title": "constable"},
		{"id": "beat", "pos": flag + Vector2(2.5, 1.0), "state": "patrol", "title": "constable",
			"patrol": [[plaza.position.x, plaza.end.y], [plaza.end.x, plaza.end.y], [plaza.end.x, plaza.position.y], [plaza.position.x, plaza.position.y]]},
		{"id": "sergeant", "pos": kiosk + Vector2(-1.8 if kiosk.x > 0 else 1.8, 0.8), "look": flag, "state": "idle", "title": "sergeant"},
		{"id": "wall", "pos": Vector2(0, zb + 3.5), "look": Vector2(0, 0), "state": "idle", "title": "constable"},
	]
	lv["enemies"] = []
	lv["posts"] = []
	for i in mini(maxi(night_n, eve_n), posts.size()):
		var post: Dictionary = posts[i]
		var pp: Vector2 = post["pos"]
		var po := {"pos": [snappedf(pp.x, 0.05), snappedf(pp.y, 0.05)], "yaw": SiteGen._yaw(pp, post.get("look", pp + Vector2(0, 1))), "state": post["state"], "room": "square", "w": 1.0}
		if post.has("patrol"):
			po["patrol"] = post["patrol"]
		lv["posts"].append(po)
		var person := People.make(hash("%d:square:%d" % [p_seed, i]), "guard")
		var e := {"id": "q_" + str(post["id"]), "name": "%s %s" % [str(post["title"]).capitalize(), person["last"]], "kind": "guard",
			"pos": po["pos"], "yaw": po["yaw"], "state": post["state"], "camo": "navy", "head": "cap",
			"acc_mult": snappedf(rng.randf_range(0.5, 0.65), 0.01),
			"gear": {"weapon": "pump_shotgun" if post["id"] == "sergeant" else "pistol", "round": "fmj", "attach": [], "plate": 0, "mags": 4, "meds": 0}}
		if post.has("patrol"):
			e["patrol"] = post["patrol"]
		if post["id"] == "kiosk":
			e["radio"] = true
		if post["id"] == "sergeant":
			e["nco"] = true
		if i >= night_n:
			e["hours"] = [eve_id]
		lv["enemies"].append(e)
	var civs: Array = []
	for k in maxi(night_c, eve_c):
		var p := Vector2(rng.randf_range(plaza.position.x, plaza.end.x), rng.randf_range(plaza.position.y, plaza.end.y))
		var c := {"id": "crowd%d" % k, "name": "a passer-by", "pos": [snappedf(p.x, 0.05), snappedf(p.y, 0.05)], "yaw": rng.randf_range(-PI, PI),
			"camo": ["street", "navy", "street"][k % 3], "crowd": true}
		if k >= night_c:
			c["hours"] = [eve_id]
		civs.append(c)
	lv["civilians"] = civs
