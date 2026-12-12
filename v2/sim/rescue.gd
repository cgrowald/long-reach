extends RefCounted
## A5 rescue (docs/depth/A5.md; numbers in data/v2/rescue.json). No nodes.
## Everyone the regime takes has a name and is held in a police post's cells in their district for a few nights,
## then moved to the citadel and lost. Reprisals take militia (town.gd); an op can leave one of yours behind
## (loadout.gd apply_op). A hit on the place holding them can get them out (v2/combat/rescue_op.gd).
## State: state.targets["cells"] = {"list": [{id, name, first, face, did, from: "reprisal"|"ours"|"sting",
##   person (our person id or ""), where (target id), day, until, hurt}], "next": n}.

const Content := preload("res://v2/sim/content.gd")
const People := preload("res://v2/sim/people_gen.gd")


static func R() -> Dictionary:
	return Content.get_file("rescue")


static func hs(state: RefCounted) -> Dictionary:
	var T: Dictionary = load("res://v2/sim/targets.gd").ts(state)
	if not T.has("cells"):
		T["cells"] = {"list": [], "next": 1}
	return T["cells"]


static func held(state: RefCounted) -> Array:
	return hs(state)["list"]


static func at(state: RefCounted, tid: String) -> Array:
	return held(state).filter(func(h: Dictionary) -> bool: return str(h["where"]) == tid)


## The place that holds people from this district: an open police post there, else one we make (a pop-up).
static func cells_for(state: RefCounted, did: String, avoid := "") -> String:
	var Targets = load("res://v2/sim/targets.gd")
	var Town = load("res://v2/sim/town.gd")
	if did != "" and Town.held(state, did):
		did = _their_district(state, did)          # a district we hold has no regime cells: they take them across the line
	for t in Targets.ts(state)["list"]:
		if str(t["type"]) == "police" and str(t.get("district", "")) == did and str(t.get("status", "open")) == "open" and str(t["id"]) != avoid:
			return str(t["id"])
	var t: Dictionary = Targets._new(state, "police", "word", {"tier": 2, "know": 1})
	if did != "":
		t["district"] = did
	t["name"] = "THE CELLS ON %s" % str(t.get("street", "THE STREET")).to_upper()
	t["line"] = "PLACEHOLDER: A police post with holding cells. They keep the people they take here, a few nights at most."
	t.erase("fade")          # it stays while it holds people; night() lets it fade once it's empty
	t["cells_post"] = true
	Town.place_target(state, t)
	if did != "":
		t["district"] = did
	return str(t["id"])


## The nearest district still theirs (on the front first): where people taken from one of ours are held.
static func _their_district(state: RefCounted, did: String) -> String:
	var Town = load("res://v2/sim/town.gd")
	var L: Dictionary = Town.layout(state)
	var best := ""
	for d in L["districts"]:
		var id := str(d["id"])
		if Town.held(state, id):
			continue
		if best == "" or (Town.on_front(state, id) and not Town.on_front(state, best)):
			best = id
	return best


static func _where_name(state: RefCounted, tid: String) -> String:
	for t in load("res://v2/sim/targets.gd").ts(state)["list"]:
		if str(t["id"]) == tid:
			return str(t.get("name", "the cells")).capitalize()
	return "the cells"


static func _dn(state: RefCounted, did: String) -> String:
	var Town = load("res://v2/sim/town.gd")
	return str(Town.district(Town.layout(state), did).get("name", did if did != "" else "the town")).capitalize()


## n people taken in a district (reprisals, a sting). Returns ledger lines with their names.
static func take(state: RefCounted, did: String, n: int, from := "reprisal") -> Array:
	var lines: Array = []
	if n <= 0:
		return lines
	var H := hs(state)
	var tid := cells_for(state, did)
	for k in n:
		var hid := int(H["next"])
		H["next"] = hid + 1
		var p := People.make(hash("%d:held:%d" % [int(state.world_seed), hid]), "prisoner")
		var h := {"id": hid, "name": str(p["name"]), "first": str(p["first"]), "face": str(p["face"]), "did": did, "from": from,
			"person": "", "where": tid, "day": int(state.day), "until": int(state.day) + 1 + int(R().get("held_nights", 4)),
			"hurt": false, "line": str(p.get("motive", {}).get("line", ""))}
		(H["list"] as Array).append(h)
		lines.append(str(R().get("lines", {}).get("taken_reprisal", "{name}")).format({"name": str(h["name"]).capitalize(), "d": _dn(state, did), "where": _where_name(state, tid)}))
	return lines


## One of ours left behind at an op: in the cells, hurt, no kit. Returns the ledger line.
static func capture(state: RefCounted, p: Dictionary, did: String, op_name: String) -> String:
	var H := hs(state)
	var tid := cells_for(state, did)
	var hid := int(H["next"])
	H["next"] = hid + 1
	p["captured"] = true
	(H["list"] as Array).append({"id": hid, "name": str(p["name"]), "first": str(p["name"]).split(" ")[0].capitalize(), "face": str(p.get("face", p["name"])),
		"did": did, "from": "ours", "person": str(p["id"]), "where": tid, "day": int(state.day),
		"until": int(state.day) + 1 + int(R().get("held_nights_ours", 3)), "hurt": true, "line": str(p.get("line", ""))})
	return str(R().get("lines", {}).get("taken_ours", "{name}")).format({"name": str(p["name"]).capitalize(), "op": op_name, "where": _where_name(state, tid)})


static func nights_left(state: RefCounted, h: Dictionary) -> int:
	return maxi(0, int(h["until"]) - int(state.day))


## The prisoners as people in a level's holding cells (they replace the generic ones there).
static func into_level(state: RefCounted, tid: String, lv: Dictionary) -> void:
	var here := at(state, tid)
	if here.is_empty():
		return
	var cells: Array = (lv.get("rooms", []) as Array).filter(func(r: Dictionary) -> bool: return str(r.get("kind", "")) == "cells")
	if cells.is_empty():
		cells = (lv.get("rooms", []) as Array).filter(func(r: Dictionary) -> bool: return not r.get("outdoor", false))
	if cells.is_empty():
		return
	var rect: Array = cells[0]["rect"]
	var r := Rect2(float(rect[0]), float(rect[1]), float(rect[2]) - float(rect[0]), float(rect[3]) - float(rect[1])).abs()
	var civs: Array = (lv.get("civilians", []) as Array).filter(func(c: Dictionary) -> bool:
		var p: Array = c["pos"]
		return not r.has_point(Vector2(float(p[0]), float(p[1]))))
	var k := 0
	for h in here:
		var px := r.position.x + 0.8 + fmod(k * 1.3, maxf(0.5, r.size.x - 1.6))
		var pz := r.position.y + 0.8 + float(int(k * 1.3 / maxf(0.5, r.size.x - 1.6))) * 1.2
		civs.append({"id": "held_%d" % int(h["id"]), "name": str(h["name"]).capitalize(), "pos": [snappedf(px, 0.05), snappedf(minf(pz, r.end.y - 0.6), 0.05)],
			"yaw": 0.0, "camo": "street", "prisoner": int(h["id"]), "hurt": h.get("hurt", false), "ours": str(h["from"]) == "ours"})
		k += 1
	lv["civilians"] = civs


## The op's result: ids got out. The rest held there are moved sooner (they know we'll come back).
static func after_hit(state: RefCounted, t: Dictionary, freed_ids: Array, outcome: String, hit_ids: Array = []) -> Array:
	var lines: Array = []
	var Targets = load("res://v2/sim/targets.gd")
	var Town = load("res://v2/sim/town.gd")
	var L: Dictionary = R().get("lines", {})
	var here := at(state, str(t["id"]))
	if here.is_empty():
		return lines
	for h in here.duplicate():
		if not hit_ids.has(int(h["id"])):
			continue
		here.erase(h)
		held(state).erase(h)          # caught in the crossfire: there's no one left to come back for
		Targets._mood(state, {"district": str(h["did"])}, int(R().get("lost_mood", -3)))
		if str(h["from"]) == "ours":
			var q: Dictionary = load("res://v2/sim/loadout.gd").person(state, str(h["person"]))
			if not q.is_empty():
				q["alive"] = false
				q.erase("captured")
				q["fate"] = "PLACEHOLDER: died in the cells during the raid"
		lines.append(str(L.get("died_in_raid", "{name}")).format({"name": str(h["name"]).capitalize()}))
	var got := 0
	for h in here:
		if not freed_ids.has(int(h["id"])):
			continue
		got += 1
		held(state).erase(h)
		if str(h["from"]) == "ours":
			var p: Dictionary = load("res://v2/sim/loadout.gd").person(state, str(h["person"]))
			if not p.is_empty():
				p.erase("captured")
				p["injury_days"] = maxi(int(p.get("injury_days", 0)), int(R().get("injury_days", 3)))
				p["hp"] = minf(float(p.get("hp", 100.0)), 40.0)
			lines.append(str(L.get("rescued_ours", "{name}")).format({"name": str(h["name"]).capitalize()}))
		else:
			var did := str(h["did"])
			if str(h["from"]) == "reprisal":
				if did != "" and Town.held(state, did):
					Town.dstate(state, did)["garrison"] = Town.garrison(state, did) + 1
				else:
					var M: Dictionary = Town.ms(state)
					M["militia"] = Town.militia(state) + 1
			Targets._mood(state, {"district": did}, int(R().get("freed_mood", 2)))
			var m: Dictionary = load("res://v2/sim/intel_market.gd")._m(state)
			m["followers"] = int(m.get("followers", 0)) + int(R().get("freed_followers", 3))
			lines.append(str(L.get("rescued", "{name}")).format({"name": str(h["name"]).capitalize()}))
	var left := at(state, str(t["id"]))
	if not left.is_empty() and outcome != "":
		var other := cells_for(state, str(t.get("district", "")), str(t["id"])) if outcome == "success" else ""
		for h in left:
			h["until"] = maxi(int(state.day) + 2, int(h["until"]) - int(R().get("raid_moves_them", 1)))
			if other != "":
				h["where"] = other          # the place is shut after a win: the rest go to other cells, still reachable
		lines.append(str(L.get("moved_after_raid", "")))
	if got > 0:
		load("res://v2/sim/krall.gd").bump(state, float(R().get("jail_heat", 1.0)), "the jailbreak at %s" % str(t["name"]))
	return lines


## Overnight: ours who are held might talk (heat); whoever's time is up is moved to the citadel and lost.
static func night(state: RefCounted) -> Array:
	var lines: Array = []
	var L: Dictionary = R().get("lines", {})
	var Targets = load("res://v2/sim/targets.gd")
	var tomorrow := int(state.day) + 1
	for h in held(state).duplicate():
		var ours := str(h["from"]) == "ours"
		var where: Dictionary = {}
		for t in Targets.ts(state)["list"]:
			if str(t["id"]) == str(h["where"]):
				where = t
		if where.is_empty() or str(where.get("status", "open")) == "gone":
			h["where"] = cells_for(state, str(h["did"]))          # the place burned: they're somewhere else now
		if tomorrow >= int(h["until"]):
			held(state).erase(h)
			Targets._mood(state, {"district": str(h["did"])}, int(R().get("lost_mood", -3)))
			if ours:
				var p: Dictionary = load("res://v2/sim/loadout.gd").person(state, str(h["person"]))
				if not p.is_empty():
					p["alive"] = false
					p.erase("captured")
					p["fate"] = "PLACEHOLDER: died in the citadel's cells"
			lines.append(str(L.get("moved_ours" if ours else "moved", "{name}")).format({"name": str(h["name"]).capitalize()}))
		elif ours:
			load("res://v2/sim/krall.gd").bump(state, float(R().get("ours_talk_heat", 3.0)), "%s in the cells" % str(h["name"]).capitalize())
			lines.append(str(L.get("talking", "{name}")).format({"name": str(h["name"]).capitalize(), "where": _where_name(state, str(h["where"])), "n": int(h["until"]) - tomorrow}))
	for t in Targets.ts(state)["list"]:
		if t.get("cells_post", false) and not t.has("fade") and at(state, str(t["id"])).is_empty():
			t["fade"] = tomorrow + 3          # nobody held there now: it drops off the list like any other word
	return lines


## For the ready read: who's in the cells tonight.
static func ready_lines(state: RefCounted, t: Dictionary) -> Array:
	var here := at(state, str(t["id"]))
	if here.is_empty():
		return []
	var names: Array = here.map(func(h: Dictionary) -> String: return "%s (%s%s)" % [str(h["name"]).capitalize(), "ours" if str(h["from"]) == "ours" else ("militia, " if str(h["from"]) == "reprisal" else "off the street, ") + _dn(state, str(h["did"])), ", hurt" if h.get("hurt", false) else ""])
	return ["In the cells tonight: %s." % ", ".join(PackedStringArray(names))]


## For the Targets app: who's held at this place, nights left.
static func here_lines(state: RefCounted, t: Dictionary) -> Array:
	var out: Array = []
	for h in at(state, str(t["id"])):
		var n := nights_left(state, h)          # nights we can still hit the place, tonight included
		out.append("HELD HERE: %s (%s)  %s" % [str(h["name"]).capitalize(), "one of ours" if str(h["from"]) == "ours" else ("militia" if str(h["from"]) == "reprisal" else "off the street"),
			"TONIGHT is the last night before the citadel" if n <= 1 else "%d nights before the citadel" % n])
	return out


static func status_line(state: RefCounted) -> String:
	if held(state).is_empty():
		return ""
	var soon := 99
	for h in held(state):
		soon = mini(soon, nights_left(state, h))
	return "HELD %d (%dn)" % [held(state).size(), soon]
