extends "res://v2/os/app.gd"
## DOSSIER (A2, v2/sim/army.gd): what you know about their side. Left: every officer you've met, the living
## first, with a face, the rank they've reached and how many of yours they've hurt. Right: the chosen one's
## file, and below it who holds each district and how hard (from where it is and how hot you are).

const Army := preload("res://v2/sim/army.gd")
const Town := preload("res://v2/sim/town.gd")
const Face := preload("res://v2/ui/face.gd")

const LIST_W := 170.0
const ROW_H := 30.0

var sel := 0
var hover := Vector2(-1, -1)
var scroll := 0


func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _row(i: int) -> Rect2:
	return Rect2(4, 18 + i * (ROW_H + 2), LIST_W - 4, ROW_H)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		hover = e.position
		queue_redraw()
	elif e is InputEventMouseButton and e.pressed:
		accept_event()
		var n := Army.dossier(state()).size()
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll = mini(scroll + 1, maxi(0, n - _rows()))
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll = maxi(0, scroll - 1)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			for i in _rows():
				if _row(i).has_point(e.position) and scroll + i < n:
					sel = scroll + i
					os.game.click()
		queue_redraw()


func _rows() -> int:
	return maxi(1, int((size.y - 22) / (ROW_H + 2)))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), P.FACE)
	var dos := Army.dossier(state())
	P.text(self, Vector2(6, 3), "DOSSIER: THEIR SIDE", P.INK)
	P.text(self, Vector2(LIST_W - 100, 3), "%d known" % dos.size(), P.INK_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 96)
	if dos.is_empty():
		P.text(self, Vector2(8, 22), "Nobody yet.", P.INK_DIM)
		P.text(self, Vector2(8, 34), P.fit("The men who lead them", LIST_W - 12), P.INK_DIM)
		P.text(self, Vector2(8, 45), P.fit("get written down here", LIST_W - 12), P.INK_DIM)
		P.text(self, Vector2(8, 56), P.fit("once you've met them.", LIST_W - 12), P.INK_DIM)
	sel = clampi(sel, 0, maxi(0, dos.size() - 1))
	for i in _rows():
		var k := scroll + i
		if k >= dos.size():
			break
		var o: Dictionary = dos[k]
		var r := _row(i)
		var alive := str(o["status"]) == "alive"
		draw_rect(r, P.COPPER.lightened(0.55) if k == sel else (P.WIN.darkened(0.04) if r.has_point(hover) else P.WIN))
		draw_rect(r, P.FACE_D, false, 1.0)
		Face.draw(self, Rect2(r.position + Vector2(2, 2), Vector2(22, 26)), str(o.get("face", o["name"])), "", not alive)
		P.text(self, r.position + Vector2(28, 2), P.fit("%s %s" % [Army.rank_name(o).capitalize(), str(o["name"])], r.size.x - 32), P.INK if alive else P.INK_DIM)
		var st: String = {"alive": "AT LARGE", "dead": "DEAD", "taken": "OURS"}.get(str(o["status"]), str(o["status"]).to_upper())
		P.text(self, r.position + Vector2(28, 14), P.fit("%s  met %d" % [st, int(o.get("met", 0))], r.size.x - 32), P.BAD if alive and int(o.get("kills", 0)) > 0 else P.INK_DIM)
	var dr := Rect2(LIST_W + 6, 4, size.x - LIST_W - 10, size.y - 8)
	draw_rect(dr, P.WIN)
	draw_rect(dr, P.FACE_D, false, 1.0)
	var x := dr.position.x + 6
	var y := dr.position.y + 4
	var w := dr.size.x - 12
	if not dos.is_empty():
		var o: Dictionary = dos[sel]
		var alive := str(o["status"]) == "alive"
		Face.draw(self, Rect2(Vector2(x, y), Vector2(44, 52)), str(o.get("face", o["name"])), "", not alive)
		var tx := x + 52
		P.text(self, Vector2(tx, y), P.fit("%s %s" % [Army.rank_name(o).to_upper(), str(o["name"]).to_upper()], w - 52), P.COPPER)
		P.text(self, Vector2(tx, y + 12), P.fit(str(Army.force(str(o["force"])).get("name", o["force"])).capitalize() + ", " + _district_name(str(o.get("district", ""))), w - 52), P.INK)
		P.text(self, Vector2(tx, y + 24), P.fit("First met: %s (day %d)" % [str(o.get("where", "?")).capitalize(), int(o.get("first_day", 0))], w - 52), P.INK_DIM)
		P.text(self, Vector2(tx, y + 36), P.fit("Last: %s (day %d)" % [str(o.get("last_where", o.get("where", "?"))).capitalize(), int(o.get("last_day", 0))], w - 52), P.INK_DIM)
		y += 58
		var kills := int(o.get("kills", 0))
		var met := int(o.get("met", 0))
		var line := "Met %s. %s" % ["once" if met == 1 else "%d times" % met, ("Hurt %d of ours." % kills) if kills > 0 else "Hasn't hurt any of ours."]
		P.text(self, Vector2(x, y), P.fit(line, w), P.BAD if kills > 0 else P.INK)
		y += 12
		var fate: String = {"alive": "Still out there. He may turn up again where he serves, a rank higher each time.",
			"dead": "Dead. Nobody will lead them like he did.",
			"taken": "In our hands."}.get(str(o["status"]), "")
		var words := fate.split(" ")
		var cur := ""
		for wd in words:
			if P.fit(cur + " " + wd, w) != cur + " " + wd and cur != "":
				P.text(self, Vector2(x, y), cur.strip_edges(), P.INK_DIM)
				y += 11
				cur = ""
			cur += " " + wd
		P.text(self, Vector2(x, y), cur.strip_edges(), P.INK_DIM)
		y += 16
	# who holds each district
	y = maxf(y, dr.position.y + 4)
	P.text(self, Vector2(x, y), "WHO HOLDS WHERE  (heat %d)" % int(state().attention), P.PETROL)
	y += 12
	var L: Dictionary = Town.layout(state())
	for d in L["districts"]:
		if y > dr.end.y - 12:
			break
		var did := str(d["id"])
		var held := Town.held(state(), did)
		P.text(self, Vector2(x, y), P.fit(str(d["name"]).capitalize(), 90), P.INK if not held else P.INK_DIM)
		P.text(self, Vector2(x + 94, y), P.fit("ours" if held else Army.forces_line(state(), did), w - 94), P.INK_DIM if held else P.INK)
		y += 11


func _district_name(did: String) -> String:
	if did == "":
		return "no fixed district"
	return str(Town.district(Town.layout(state()), did).get("name", did)).capitalize()
