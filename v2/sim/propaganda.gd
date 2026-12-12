extends RefCounted
## A4 propaganda on the town (docs/depth/A4.md; numbers in data/v2/sites.json "propaganda"). No nodes.
##   - A square in every district on the front (made as the front grows, like the A1 substations).
##   - After a square op: the reel's points become Nod followers and district mood; the regime answers in the
##     morning's ledger (PLACEHOLDER headlines until D1 builds the news).
##   - A finished mural stands for a few nights (longer with the mast down): +mood and +followers each night it
##     stands, then they paint it over and put another man on the square.
## State: state.targets["prop"] = {"squares": {district: target id}, "murals": {district: {"until": day,
##   "sq": square name, "words": text}}, "reels": [{day, district, points}]}.

const Content := preload("res://v2/sim/content.gd")


static func P() -> Dictionary:
	return Content.get_file("sites").get("propaganda", {})


static func ps(state: RefCounted) -> Dictionary:
	var T: Dictionary = load("res://v2/sim/targets.gd").ts(state)
	if not T.has("prop"):
		T["prop"] = {"squares": {}, "murals": {}, "reels": []}
	return T["prop"]


static func mural_up(state: RefCounted, did: String) -> bool:
	return did != "" and int(state.day) < int((ps(state)["murals"] as Dictionary).get(did, {}).get("until", 0))


static func mural_nights(state: RefCounted, did: String) -> int:
	return maxi(0, int((ps(state)["murals"] as Dictionary).get(did, {}).get("until", 0)) - int(state.day))


## A square for every district on the front (not the citadel).
static func ensure_squares(state: RefCounted) -> void:
	var Town = load("res://v2/sim/town.gd")
	var Targets = load("res://v2/sim/targets.gd")
	var L: Dictionary = Town.layout(state)
	var sqs: Dictionary = ps(state)["squares"]
	for d in L["districts"]:
		var did := str(d["id"])
		if d["role"] == "citadel" or sqs.has(did) or not Town.on_front(state, did):
			continue
		var t: Dictionary = Targets._new(state, "square", "fixed", {"id": "sq_" + did, "tier": clampi(int(d.get("row", 1)), 1, 2), "know": 1,
			"name": "THE SQUARE IN %s" % str(d["name"]),
			"line": "PLACEHOLDER: The square in %s. Krall on the hoarding, the flag on the pole, a police kiosk, and a big blank wall." % str(d["name"]).capitalize()})
		t["fixed"] = true
		t["district"] = did
		sqs[did] = t["id"]
		Town.place_target(state, t)


static func promise(_t: Dictionary) -> String:
	var p := P()
	return "Take the square for a few minutes: poster, flag, paint the wall, film it. The footage grows Nod and the district's mood; a finished mural keeps working for %d nights." % int(p.get("mural_nights", 4))


static func status_line(state: RefCounted) -> String:
	var parts: Array = []
	var L = load("res://v2/sim/town.gd").layout(state)
	for did in ps(state)["murals"]:
		if mural_up(state, did):
			parts.append("MURAL %s %dn" % [str(load("res://v2/sim/town.gd").district(L, did).get("name", did)), mural_nights(state, did)])
	return "  ".join(PackedStringArray(parts))


## After a square op. res: {points, mural, stage, flag, poster, civ_hurt, words}.
static func after_hit(state: RefCounted, t: Dictionary, res: Dictionary) -> Array:
	var lines: Array = []
	var p := P()
	var Targets = load("res://v2/sim/targets.gd")
	var pts := int(res.get("points", 0))
	var did := str(t.get("district", ""))
	var sqn := str(t.get("name", "the square")).capitalize()
	var m: Dictionary = load("res://v2/sim/intel_market.gd")._m(state)
	var fol := maxi(0, int(floor(float(pts) / float(p.get("followers_per", 3.0)))))
	if fol > 0:
		m["followers"] = int(m.get("followers", 0)) + fol
		lines.append("The footage from %s went out on Nod: %d points on the reel, %d new followers." % [sqn, pts, fol])
	elif pts < 0:
		lines.append("The footage from %s did us harm (%d on the reel)." % [sqn, pts])
	var mood := 0
	for pair in p.get("mood_at", [[30, 1], [60, 2], [100, 3]]):
		if pts >= int(pair[0]):
			mood = int(pair[1])
	if pts < 0:
		mood = -1
	if mood != 0 and did != "":
		Targets._mood(state, t, mood)
		lines.append("%s's mood %s%d." % [_dn(state, did), "+" if mood > 0 else "", mood])
	if res.get("mural", false) and did != "":
		var Sab = load("res://v2/sim/sabotage.gd")
		var nights := int(p.get("mural_nights_silent", 6)) if Sab.mast_down(state) else int(p.get("mural_nights", 4))
		ps(state)["murals"][did] = {"until": int(state.day) + 1 + nights, "sq": sqn, "words": str(res.get("words", ""))}
		lines.append("The mural on %s stands. It'll take them about %d nights to paint it over." % [sqn, nights])
	(ps(state)["reels"] as Array).append({"day": int(state.day), "district": did, "points": pts})
	# the regime's answer (PLACEHOLDER until D1, the news)
	var led: Dictionary = p.get("ledger", {})
	var key := "news_poor"
	if int(res.get("civ_hurt", 0)) > 0:
		key = "news_hurt"
	elif pts >= 100:
		key = "news_big"
	elif pts >= 40:
		key = "news_mid"
	lines.append(str(led.get(key, "STATENET: {sq}")).format({"sq": sqn, "SQ": sqn.to_upper()}))
	return lines


## Overnight: standing murals work on their district; when one is painted over, the square gets another man.
static func night(state: RefCounted) -> Array:
	var lines: Array = []
	var p := P()
	var led: Dictionary = p.get("ledger", {})
	var Targets = load("res://v2/sim/targets.gd")
	var tomorrow := int(state.day) + 1
	var murals: Dictionary = ps(state)["murals"]
	for did in murals.keys():
		var mu: Dictionary = murals[did]
		if not mural_up(state, did):
			continue
		if tomorrow < int(mu["until"]):
			Targets._mood(state, {"district": did}, int(p.get("mural_mood", 1)))
			var m: Dictionary = load("res://v2/sim/intel_market.gd")._m(state)
			m["followers"] = int(m.get("followers", 0)) + int(p.get("mural_followers", 2))
			lines.append(str(led.get("stands", "{sq}")).format({"sq": str(mu.get("sq", "the square"))}))
		else:
			lines.append(str(led.get("painted_over", "{sq}")).format({"sq": str(mu.get("sq", "the square"))}))
			var tid := str(ps(state)["squares"].get(did, ""))
			for t in Targets.ts(state)["list"]:
				if str(t["id"]) == tid:
					t["reinforce"] = mini(3, int(t.get("reinforce", 0)) + 1)
	return lines


static func _dn(state: RefCounted, did: String) -> String:
	var Town = load("res://v2/sim/town.gd")
	return str(Town.district(Town.layout(state), did).get("name", did)).capitalize()
