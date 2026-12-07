extends RefCounted
## A2 their army (docs/depth/A2.md; numbers in data/v2/army.json). No nodes.
##   - Forces (the watch, conscripts, police, army, the Bureau) with their own nerve, aim, kit and drill.
##   - Squads of roles (NCO, machine gunner, grenadier, marksman, breacher, riflemen): enemy defs for a level.
##   - Who shows up where: by the district's row and your heat; a stationed squad in a hard target.
##   - Named officers: every NCO is someone. The ones who live are written down and may come back, a rank up.
## State: state.targets["army"] = {"officers": {id: officer}, "next": n}.

const Content := preload("res://v2/sim/content.gd")
const People := preload("res://v2/sim/people_gen.gd")

const MESH := {"bolt_rifle": "Gear_BoltRifle", "marksman": "Gear_BoltRifle", "pump_shotgun": "Gear_Shotgun"}


static func A() -> Dictionary:
	return Content.get_file("army")


static func force(id: String) -> Dictionary:
	return A().get("forces", {}).get(id, A().get("forces", {}).get("watch", {}))


static func squad_def(id: String) -> Dictionary:
	return A().get("squads", {}).get(id, {})


static func ast(state: RefCounted) -> Dictionary:
	var T: Dictionary = load("res://v2/sim/targets.gd").ts(state)
	if not T.has("army"):
		T["army"] = {"officers": {}, "next": 1}
	return T["army"]


# ------------------------------------------------------------------ men and squads

## One man of a force in a role. pos: [x, z]; yaw. Everything the fight needs is in the def.
static func make_man(force_id: String, role: String, rng: RandomNumberGenerator, p_seed: int, i: int, pos: Array, yaw: float) -> Dictionary:
	var F := force(force_id)
	var R: Dictionary = A().get("roles", {}).get(role, {})
	var person := People.make(hash("%d:army:%s:%d" % [p_seed, force_id, i]), "guard")
	var wpn := str(R.get("weapon", ""))
	if wpn == "":
		wpn = _weighted(rng, A().get("weapons", {}).get(force_id, {"pistol": 1}))
	var titles: Array = F.get("titles", ["guard"])
	var title := str(titles[rng.randi() % titles.size()])
	if role == "nco":
		title = str((F.get("ranks", ["sergeant"]) as Array)[0])
	var ar: Array = F.get("acc", [0.6, 0.8])
	var acc := rng.randf_range(float(ar[0]), float(ar[1])) + float(R.get("acc_add", 0.0))
	var plate := 0
	if rng.randf() < float(F.get("plate", 0.0)):
		plate = 2 if force_id == "bureau" else 1
	var e := {"id": "%s%d" % [force_id.substr(0, 2), i], "name": "%s %s" % [title.capitalize(), person["last"]], "kind": str(F.get("kind", "guard")),
		"force": force_id, "role": role, "pos": pos, "yaw": yaw, "state": "idle",
		"camo": _one(rng, F.get("camo", ["black"])), "head": _one(rng, F.get("head", ["cap"])),
		"acc_mult": snappedf(acc, 0.01), "slow": float(F.get("slow", 0.0)),
		"morale": float(F.get("morale", 0.85)) + float(R.get("morale_add", 0.0)),
		"break_at": float(F.get("break_at", 0.25)), "surrender": float(F.get("surrender", 0.55)),
		"face": str(person.get("face", person["last"])),
		"gear": {"weapon": wpn, "round": "ap" if force_id == "bureau" else "fmj", "attach": [], "plate": plate, "mags": 3 if role == "mg" else 4, "meds": 0}}
	if MESH.has(wpn):
		e["weapon_mesh"] = MESH[wpn]
	e["can_flank"] = bool(F.get("flank", true))
	if F.get("aggressive", false):
		e["aggressive"] = true
	if role == "mg":
		e["lmg"] = true
	if int(R.get("grenades", 0)) > 0:
		e["grenades"] = int(R["grenades"])
	if int(R.get("smokes", 0)) > 0:
		e["smokes"] = int(R["smokes"])
	if role == "nco":
		e["nco"] = true
		e["marks"] = {"patches": [{"body": "arm_l", "slot": "clothes", "colour": "red"}]}       # the armband
	if force_id == "conscript":
		e["timid"] = rng.randf() < 0.35
	return e


## A squad around a centre: [{def}...]. tag: the squad's id in this fight. ctx: {state, district, where} (optional)
## for the named officers. spots: where they stand ([[x, z, yaw]...]); missing spots are spread round `at`.
static func make_squad(sq_id: String, rng: RandomNumberGenerator, p_seed: int, tag: String, spots: Array, at: Vector2, ctx := {}) -> Array:
	var S := squad_def(sq_id)
	if S.is_empty():
		return []
	var fid := str(S["force"])
	var roles: Array = (S.get("roles", ["rifleman"]) as Array).duplicate()
	var ex: Array = S.get("extra", [0, 0])
	for k in rng.randi_range(int(ex[0]), int(ex[1])):
		roles.append("rifleman")
	if rng.randf() < float(S.get("marksman", 0.0)):
		roles.append("marksman")
	var officer: Dictionary = {}
	if ctx.has("state"):
		officer = pick_officer(ctx["state"], str(ctx.get("district", "")), fid, str(ctx.get("where", tag)))
		if not officer.is_empty() and int(officer.get("rank", 0)) >= 2:
			roles.append("rifleman")          # a lieutenant brings an extra man
	var out: Array = []
	for i in roles.size():
		var p: Array
		if i < spots.size():
			p = spots[i]
		else:
			var ang := rng.randf_range(-PI, PI)
			p = [at.x + cos(ang) * rng.randf_range(0.8, 2.4), at.y + sin(ang) * rng.randf_range(0.8, 2.4), rng.randf_range(-PI, PI)]
		var e := make_man(fid, str(roles[i]), rng, p_seed + hash(tag), i, [float(p[0]), float(p[1])], float(p[2]) if p.size() > 2 else 0.0)
		e["id"] = "%s_%d" % [tag, i]
		e["squad"] = tag
		e["squad_name"] = str(S.get("name", fid))
		if e.get("nco", false):
			_officer_into(e, officer, fid, ctx, rng, p_seed)
		out.append(e)
	return out


## Turn the old building guards into "the watch": the first one is the senior (their NCO).
static func watch(lv: Dictionary) -> void:
	var en: Array = lv.get("enemies", [])
	var first := true
	for e in en:
		if e.has("squad") or str(e.get("kind", "guard")) != "guard" or e.get("vip", false):
			continue
		e["squad"] = "watch"
		e["force"] = "watch"
		e["squad_name"] = "the watch"
		if not e.has("role"):
			e["role"] = "rifleman"
		if first and not e.get("timid", false):
			first = false
			e["role"] = "nco"
			e["nco"] = true
			e["name"] = "Senior " + str(e["name"]).get_slice(" ", str(e["name"]).get_slice_count(" ") - 1)
			e["marks"] = {"patches": [{"body": "arm_l", "slot": "clothes", "colour": "red"}]}
		if MESH.has(str(e.get("gear", {}).get("weapon", ""))) and not e.has("weapon_mesh"):
			e["weapon_mesh"] = MESH[str(e["gear"]["weapon"])]


# ------------------------------------------------------------------ who shows up where

static func _row_rule(state: RefCounted, did: String) -> Dictionary:
	var Town = load("res://v2/sim/town.gd")
	var d: Dictionary = Town.district(Town.layout(state), did)
	var row := int(d.get("row", 0))
	for r in A().get("deploy", []):
		if r.get("citadel", false):
			if str(d.get("role", "")) == "citadel":
				return r
			continue
		if row >= int(r["rows"][0]) and row <= int(r["rows"][1]):
			return r
	return {}


## The squads that can turn up in a district tonight, weighted: {squad id: weight}.
static func mix_for(state: RefCounted, did: String) -> Dictionary:
	var r := _row_rule(state, did)
	var mix: Dictionary = (r.get("mix", {"police_patrol": 1}) as Dictionary).duplicate()
	var heat := float(state.attention)
	for h in r.get("heat", {}):
		if heat >= float(h):
			for k in r["heat"][h]:
				mix[k] = int(mix.get(k, 0)) + int(r["heat"][h][k])
	return mix


## The forces in a district, in words (the dossier, the Targets app).
static func forces_line(state: RefCounted, did: String) -> String:
	var mix := mix_for(state, did)
	var tot := 0
	for k in mix:
		tot += int(mix[k])
	var parts: Array = []
	for k in mix:
		parts.append("%s %d%%" % [str(squad_def(k).get("short", k)), int(round(100.0 * int(mix[k]) / maxf(1, tot)))])
	return ", ".join(PackedStringArray(parts))


## A hard target gets a squad billeted in it (tier 2+ or heat 25+), placed at its free posts. Returns the
## squad's name ("" if none came).
static func station(state: RefCounted, t: Dictionary, lv: Dictionary, rng: RandomNumberGenerator) -> String:
	var S: Dictionary = A().get("station", {})
	var tier := int(t.get("tier", 1))
	if tier < int(S.get("min_tier", 2)) and float(state.attention) < float(S.get("min_heat", 25)):
		return ""
	if rng.randf() > float(S.get("chance", 0.55)) + float(S.get("chance_per_tier", 0.15)) * (tier - 1):
		return ""
	var posts: Array = lv.get("posts", [])
	if posts.is_empty():
		return ""
	var sid := _weighted(rng, mix_for(state, str(t.get("district", ""))))
	# where they're billeted: the posts nobody uses yet, in one room if possible
	var en: Array = lv.get("enemies", [])
	var free: Array = posts.slice(mini(en.size(), posts.size()))
	if free.is_empty():
		free = posts
	var room := str(free[0].get("room", ""))
	var spots: Array = []
	for p in free:
		if str(p.get("room", "")) == room:
			spots.append([float(p["pos"][0]), float(p["pos"][1]), float(p.get("yaw", 0.0))])
	var c := Vector2(float(free[0]["pos"][0]), float(free[0]["pos"][1]))
	var men := make_squad(sid, rng, int(t.get("seed", 0)), "st", spots, c, {"state": state, "district": str(t.get("district", "")), "where": str(t.get("name", ""))})
	for m in men:
		m["extra"] = true
		m["stationed"] = true
	en.append_array(men)
	lv["enemies"] = en
	lv["stationed"] = str(squad_def(sid).get("name", sid))
	return str(lv["stationed"])


# ------------------------------------------------------------------ the named officers

## Someone you've met who could be here tonight (alive, this district, this force), or {}. Decided by the day and
## the place alone (no rng passed in, nothing written): the Targets preview, the plan sheet and the fight itself
## all see the same man.
static func pick_officer(state: RefCounted, did: String, fid: String, where: String) -> Dictionary:
	var cands: Array = []
	for oid in ast(state)["officers"]:
		var o: Dictionary = ast(state)["officers"][oid]
		if str(o["status"]) == "alive" and str(o["force"]) == fid and (did == "" or str(o["district"]) == did):
			cands.append(o)
	if cands.is_empty():
		return {}
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d:officer:%s:%s:%s" % [int(state.day), did, fid, where])
	if r.randf() > float(A().get("officers", {}).get("return_chance", 0.4)):
		return {}
	return cands[r.randi() % cands.size()]


static func _officer_into(e: Dictionary, o: Dictionary, fid: String, ctx: Dictionary, rng: RandomNumberGenerator, p_seed: int) -> void:
	var O: Dictionary = A().get("officers", {})
	var ranks: Array = force(fid).get("ranks", ["sergeant"])
	if o.is_empty():
		e["officer"] = {"id": "", "name": str(e["name"]).get_slice(" ", str(e["name"]).get_slice_count(" ") - 1), "rank": 0, "force": fid,
			"district": str(ctx.get("district", "")), "face": str(e.get("face", "")), "met": 0, "kills": 0, "status": "alive",
			"where": str(ctx.get("where", "")), "first_day": 0}
		return
	var r := mini(int(o.get("rank", 0)), ranks.size() - 1)
	e["officer"] = o.duplicate()
	e["name"] = "%s %s" % [str(ranks[r]).capitalize(), str(o["name"])]
	e["face"] = str(o.get("face", e.get("face", "")))
	e["acc_mult"] = snappedf(float(e["acc_mult"]) + float(O.get("acc_up", 0.05)) * int(o.get("met", 0)), 0.01)
	e["morale"] = float(e["morale"]) + float(O.get("morale_up", 0.1)) * mini(3, int(o.get("met", 0)))
	e["returning"] = true
	var lines: Array = A().get("barks", {}).get("return", ["It's {name} again."])
	e["return_line"] = str(lines[rng.randi() % lines.size()]).format({"name": e["name"], "where": str(o.get("where", "the last place")).capitalize()})


## After a fight: the officers who led them. officers: [{officer: dict, state: "dead"|"ok"|..., kills: int}].
## The living are written down (a rank up on each meeting after the third); the dead stay dead. Ledger lines.
static func after_op(state: RefCounted, t: Dictionary, officers: Array) -> Array:
	var lines: Array = []
	var O: Dictionary = A().get("officers", {})
	var L: Dictionary = A().get("ledger", {})
	var AS := ast(state)
	for r in officers:
		var o: Dictionary = r.get("officer", {})
		if o.is_empty():
			continue
		var oid := str(o.get("id", ""))
		var fresh := oid == ""
		if fresh:
			oid = "o%d" % int(AS["next"])
			AS["next"] = int(AS["next"]) + 1
			o = o.duplicate()
			o["id"] = oid
			o["first_day"] = int(state.day)
			if str(o.get("where", "")) == "":
				o["where"] = str(t.get("name", "a raid"))
		else:
			o = (AS["officers"].get(oid, o) as Dictionary)
		o["met"] = int(o.get("met", 0)) + 1
		o["kills"] = int(o.get("kills", 0)) + int(r.get("kills", 0))
		o["last_day"] = int(state.day)
		o["last_where"] = str(t.get("name", ""))
		var ranks: Array = force(str(o["force"])).get("ranks", ["sergeant"])
		var full := "%s %s" % [str(ranks[mini(int(o.get("rank", 0)), ranks.size() - 1)]).capitalize(), str(o["name"])]
		if str(r.get("state", "ok")) == "dead":
			o["status"] = "dead"
			if not fresh:
				lines.append(str(L.get("officer_dead", "{name} is dead.")).format({"name": full, "where": str(o.get("where", "")).capitalize()}))
				var m: Dictionary = load("res://v2/sim/intel_market.gd")._m(state)
				m["followers"] = int(m.get("followers", 0)) + int(O.get("kill_followers", 3))
				load("res://v2/sim/targets.gd")._mood(state, {"district": str(o.get("district", ""))}, int(O.get("kill_mood", 1)))
		elif str(r.get("state", "ok")) == "cuffed":
			o["status"] = "taken"
		else:
			o["status"] = "alive"
			if int(o["met"]) >= int(O.get("lieutenant_after", 3)) and int(o.get("rank", 0)) < 2:
				o["rank"] = 2
			elif int(o["met"]) >= 2:
				o["rank"] = maxi(int(o.get("rank", 0)), 1)
			if int(o.get("kills", 0)) > 0 or not fresh:
				lines.append(str(L.get("officer_lived", "{name} got away.")).format({"name": full, "where": str(o.get("where", "")).capitalize()}))
		AS["officers"][oid] = o
	return lines


## The dossier: every officer you've met, most dangerous first.
static func dossier(state: RefCounted) -> Array:
	var out: Array = (ast(state)["officers"] as Dictionary).values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := (0 if a["status"] == "alive" else 100) - int(a.get("kills", 0)) * 3 - int(a.get("met", 0))
		var sb := (0 if b["status"] == "alive" else 100) - int(b.get("kills", 0)) * 3 - int(b.get("met", 0))
		return sa < sb)
	return out


static func rank_name(o: Dictionary) -> String:
	var ranks: Array = force(str(o.get("force", "army"))).get("ranks", ["sergeant"])
	return str(ranks[mini(int(o.get("rank", 0)), ranks.size() - 1)])


# ------------------------------------------------------------------ helpers

static func _weighted(rng: RandomNumberGenerator, w: Dictionary) -> String:
	var tot := 0.0
	for k in w:
		tot += float(w[k])
	var r := rng.randf() * tot
	for k in w:
		r -= float(w[k])
		if r <= 0.0:
			return str(k)
	return str(w.keys()[0]) if not w.is_empty() else ""


static func _one(rng: RandomNumberGenerator, a: Array):
	return a[rng.randi() % a.size()] if not a.is_empty() else ""
