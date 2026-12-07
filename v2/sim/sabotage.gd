extends RefCounted
## A1 sabotage on the town (docs/depth/A1.md; numbers in data/v2/sites.json "effects"). No nodes.
##   - The relay mast down: their radios are deaf. Fewer, later reaction waves in ops; counterattacks on your
##     districts rarer and weaker; no state broadcasts (mood up everywhere, Nod grows); hits cost less heat.
##   - A substation down: its district is dark. No cameras, lamps or alarm in ops there, one guard fewer, half
##     the patrols on the map (and on the curfew trip if it's home). The people lose their power too (mood).
##   - The sites: the Hollin Mast (fixed, data/v2/targets.json) and a substation for every district on the
##     front, made as the front grows. A blown site is shut until it's repaired (the effect ends), then comes
##     back with more on the gate.
## State: state.targets["sab"] = {"mast_until": day, "dark": {district: day}, "subs": {district: target id}}.

const Content := preload("res://v2/sim/content.gd")


static func E() -> Dictionary:
	return Content.get_file("sites").get("effects", {})


static func ss(state: RefCounted) -> Dictionary:
	var T: Dictionary = load("res://v2/sim/targets.gd").ts(state)
	if not T.has("sab"):
		T["sab"] = {"mast_until": 0, "dark": {}, "subs": {}}
	return T["sab"]


static func is_site_type(type: String) -> bool:
	return type in ["mast", "transformer"]


## The effect lasts through the night of day `until - 1`: down on day d means d < until.
static func mast_down(state: RefCounted) -> bool:
	return int(state.day) < int(ss(state).get("mast_until", 0))


static func mast_nights(state: RefCounted) -> int:
	return maxi(0, int(ss(state).get("mast_until", 0)) - int(state.day))


static func dark(state: RefCounted, did: String) -> bool:
	return did != "" and int(state.day) < int(ss(state)["dark"].get(did, 0))


static func dark_nights(state: RefCounted, did: String) -> int:
	return maxi(0, int(ss(state)["dark"].get(did, 0)) - int(state.day))


## How their reaction waves change in any op: {"less": waves dropped, "later": seconds added}.
static func wave_mod(state: RefCounted) -> Dictionary:
	if state == null or not mast_down(state):
		return {"less": 0, "later": 0.0}
	return {"less": int(E().get("wave_less", 1)), "later": float(E().get("wave_later", 30))}


## Their counterattack on a district tonight: (chance multiplier, strength multiplier).
static func attack_mults(state: RefCounted) -> Vector2:
	if not mast_down(state):
		return Vector2.ONE
	return Vector2(float(E().get("attack_chance_mult", 0.5)), float(E().get("attack_strength_mult", 0.75)))


static func heat_mult(state: RefCounted) -> float:
	return float(E().get("heat_mult", 0.75)) if mast_down(state) else 1.0


## What dropping this site does, in a line for the Targets app.
static func promise(t: Dictionary) -> String:
	var e := E()
	if str(t["type"]) == "mast":
		return "Drop it: for %d nights no reaction squads to speak of, their attacks on our districts rarer and weaker, no state radio. One leg only: %d night." % [int(e.get("mast_nights", 4)), int(e.get("mast_partial_nights", 1))]
	return "Blow a transformer: the district goes dark for %d nights (both: %d). No cameras, no lamps, half the patrols. People lose their power too." % [int(e.get("dark_nights", 3)), int(e.get("dark_full_nights", 5))]


## Now in force, for the Targets app's header and the map.
static func status_line(state: RefCounted) -> String:
	var parts: Array = []
	if mast_down(state):
		parts.append("MAST DOWN %dn" % mast_nights(state))
	var L = load("res://v2/sim/town.gd").layout(state)
	for did in ss(state)["dark"]:
		if dark(state, did):
			parts.append("%s DARK %dn" % [str(load("res://v2/sim/town.gd").district(L, did).get("name", did)), dark_nights(state, did)])
	return "  ".join(PackedStringArray(parts))


## A substation for every district on the front that doesn't have one (not the citadel).
static func ensure_sites(state: RefCounted) -> void:
	var Town = load("res://v2/sim/town.gd")
	var Targets = load("res://v2/sim/targets.gd")
	var L: Dictionary = Town.layout(state)
	var subs: Dictionary = ss(state)["subs"]
	for d in L["districts"]:
		var did := str(d["id"])
		if d["role"] == "citadel" or subs.has(did) or not Town.on_front(state, did):
			continue
		var nm := "%s SUBSTATION" % str(d["name"])
		var t: Dictionary = Targets._new(state, "transformer", "fixed", {"id": "sub_" + did, "tier": clampi(int(d.get("row", 1)), 1, 3), "know": 1, "name": nm,
			"line": "PLACEHOLDER: The transformer yard that powers %s. Fenced, floodlit, a watchman in a hut." % str(d["name"]).capitalize()})
		t["fixed"] = true
		t["district"] = did
		subs[did] = t["id"]
		Town.place_target(state, t)


## After a sabotage op: what went off. res: {outcome, blown (charges that went off), need}.
static func after_hit(state: RefCounted, t: Dictionary, res: Dictionary) -> Array:
	var lines: Array = []
	var blown := int(res.get("blown", 0))
	if blown <= 0:
		return lines
	var e := E()
	var need := maxi(1, int(res.get("need", 1)))
	var day := int(state.day)
	var nights := 0
	if str(t["type"]) == "mast":
		nights = int(e.get("mast_nights", 4)) if blown >= need else int(e.get("mast_partial_nights", 1))
		ss(state)["mast_until"] = maxi(int(ss(state).get("mast_until", 0)), day + 1 + nights)
		lines.append(("The mast is down. Their radios are deaf for %d nights." if blown >= need else "The mast is damaged, not down. They'll have it patched in %d night.") % nights)
	else:
		var did := str(t.get("district", ""))
		nights = int(e.get("dark_full_nights", 5)) if blown >= int(res.get("count", 2)) else int(e.get("dark_nights", 3))
		if did != "":
			ss(state)["dark"][did] = maxi(int(ss(state)["dark"].get(did, 0)), day + 1 + nights)
		var L = load("res://v2/sim/town.gd").layout(state)
		var dn := str(load("res://v2/sim/town.gd").district(L, did).get("name", "The district")).capitalize()
		lines.append("%s is dark. %d nights before they get the power back." % [dn, nights])
	t["status"] = "shut"
	t["shut_until"] = day + 1 + nights
	t["reinforce"] = mini(3, int(t.get("reinforce", 0)) + int(e.get("repair_reinforce", 1)))
	return lines


## Overnight: the silence and the dark do their work; when they end, the ledger says so.
static func night(state: RefCounted) -> Array:
	var lines: Array = []
	var e := E()
	var led: Dictionary = Content.get_file("sites").get("ledger", {})
	var Targets = load("res://v2/sim/targets.gd")
	var Town = load("res://v2/sim/town.gd")
	var tomorrow := int(state.day) + 1
	var s := ss(state)
	if mast_down(state):
		for d in Town.layout(state)["districts"]:
			if d["role"] != "citadel":
				Targets._mood(state, {"district": d["id"]}, int(e.get("silence_mood", 1)))
		var m: Dictionary = load("res://v2/sim/intel_market.gd")._m(state)
		m["followers"] = int(m.get("followers", 0)) + int(e.get("silence_followers", 4))
		lines.append(str(led.get("silence", "No broadcast tonight.")) if tomorrow < int(s["mast_until"]) else str(led.get("silence_end", "The mast is back up.")))
	var L: Dictionary = Town.layout(state)
	for did in s["dark"]:
		if not dark(state, did):
			continue
		Targets._mood(state, {"district": did}, int(e.get("dark_mood", -1)))
		var dn := str(Town.district(L, did).get("name", did)).capitalize()
		lines.append(str(led.get("dark" if tomorrow < int(s["dark"][did]) else "dark_end", "{d}")).format({"d": dn}))
	return lines


## An op's level in a dark district: no cameras, no lamps, no alarm box, one guard fewer.
static func darken(lv: Dictionary) -> void:
	lv["cctv"] = []
	lv["lights"] = []
	lv["dark"] = true
	if lv.has("marks"):
		(lv["marks"] as Dictionary).erase("alarm")
	for r in lv.get("rooms", []):
		r["lamp_energy"] = 0.0
		r["lamps"] = 0
	var en: Array = lv.get("enemies", [])
	if en.size() > 1:
		for i in range(en.size() - 1, -1, -1):
			var d: Dictionary = en[i]
			if str(d.get("kind", "guard")) == "guard" and not d.get("vip", false) and not d.get("radio", false):
				en.remove_at(i)          # the man who watched the cameras went home
				break
	if lv.has("site"):
		lv["site"]["floods"] = []
