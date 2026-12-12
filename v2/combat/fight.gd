extends Control
## The first fight (docs/COMBAT_SLICE.md sections 1, 5, 8): the Dobrev Freight depot at night.
## Your four run it themselves by doctrine; you watch the feeds from the van and shout.
##   Right mouse (hold): the shout wheel. Pick a shout, then click the door / room / enemy on the main feed.
##   1-4: who you're talking to (again to go back to everyone). Tab, or a click on a squad / camera row: change the feed.
##   Ops map: wheel zooms, drag pans, double-click fits the whole plan again.
##   Space: pause (allowed for now). G: carry on (doctrine). Esc: cancel a shout; twice to abort the op.
## The line (M4 V6.0, v2/combat/line.gd): on an open place you SET UP first (drag your people, drag out what each
## one watches, pairs, hold fire until...). In the fight: right-drag from one of yours re-aims their wedge; paused,
## left-drag one of yours plans their move and Space runs every planned move at once; F = open fire.

const Pal := preload("res://v2/ui/pal.gd")
const PixelView := preload("res://v2/ui/pixel_view.gd")
const Content := preload("res://v2/sim/content.gd")
const Level := preload("res://v2/combat/level.gd")
const Actor := preload("res://v2/combat/actor.gd")
const SquadAI := preload("res://v2/combat/squad_ai.gd")
const EnemyAI := preload("res://v2/combat/enemy_ai.gd")
const Audio := preload("res://v2/combat/combat_audio.gd")
const FEED := preload("res://v2/combat/feedcam.gdshader")
const Loadout := preload("res://v2/sim/loadout.gd")
const DepotOp := preload("res://v2/combat/depot_op.gd")
const CivAI := preload("res://v2/combat/civ_ai.gd")
const BuildingGen := preload("res://v2/sim/building_gen.gd")
const Targets := preload("res://v2/sim/targets.gd")
const Line := preload("res://v2/combat/line.gd")
const EnemySquads := preload("res://v2/combat/enemy_squads.gd")
const Grenades := preload("res://v2/combat/grenades.gd")
const Kit := preload("res://v2/combat/kit.gd")
const Army := preload("res://v2/sim/army.gd")
const Sabotage := preload("res://v2/combat/sabotage.gd")
const Propaganda := preload("res://v2/combat/propaganda.gd")
const RescueOp := preload("res://v2/combat/rescue_op.gd")
const DEPLOY_R := 7.0

const SHOUTS := [
	{"id": "stack", "label": "STACK", "needs": "door", "say": "Stack up on that door."},
	{"id": "breach", "label": "BREACH", "needs": "door", "say": "Breach it. Kick it in."},
	{"id": "bang", "label": "BANG & CLEAR", "needs": "door", "say": "Bang it and clear."},
	{"id": "push", "label": "PUSH", "needs": "room", "say": "Push in there."},
	{"id": "hold", "label": "HOLD", "needs": "", "say": "Hold! Hold there."},
	{"id": "fallback", "label": "FALL BACK", "needs": "", "say": "Fall back! Fall back!"},
	{"id": "cover", "label": "COVER", "needs": "point", "say": "Cover that."},
	{"id": "focus", "label": "FOCUS", "needs": "enemy", "say": "Him. Put him down."},
	{"id": "medic", "label": "MEDIC", "needs": "fighter", "say": "Medic! Get to them!"},
	{"id": "go", "label": "CARRY ON", "needs": "", "say": "Carry on. Your call."},
	{"id": "frag", "label": "FRAG", "needs": "point", "say": "Frag it!"},
	{"id": "smoke", "label": "SMOKE", "needs": "point", "say": "Smoke there!"},
	{"id": "suppress", "label": "SUPPRESS", "needs": "point", "say": "Suppress! Keep him down!"},
]
const NAME_COL := [Color(0.93, 0.74, 0.42), Color(0.58, 0.78, 0.88), Color(0.86, 0.6, 0.72), Color(0.7, 0.86, 0.6)]

var game: Node
var data: Dictionary
var view
var world: Node3D
var level: Node3D
var squad: Array = []
var enemies: Array = []
var civilians: Array = []         # people who aren't fighters (M4 V2): the bar's patrons
var civ: RefCounted = null
var plan: Dictionary = {}         # what you picked before going in: {hour, entry}
var sq: RefCounted
var en: RefCounted
var feeds: Array = []            # {kind, actor, label, cam (a Node3D marker), dead_t}; only the chosen one renders
var main_cam: Camera3D
var main_vp: SubViewport          # the big feed renders here (FIELD LINK panel), not full screen
var main_post: ShaderMaterial
var main_i := 3
var hud: Control
var barks: Array = []
var shout_log: Array = []
var events: Array = []
var recipients: Array = []
var paused := false
var t_op := 0.0
var phase := "op"                 # op, report
var outcome := ""
var wheel_open := false
var wheel_c := Vector2.ZERO
var wheel_hover := -1
var pending := -1                 # shout waiting for its target click
var hover_target: Dictionary = {}
var _esc_t := -10.0
var _restart_r := Rect2()
var _title_r := Rect2()
var _env: Environment
var _look_drag := false
var board: Control
var op: RefCounted = null          # the depot raid layer (v2/combat/depot_op.gd) when sent from the garage
var target: Dictionary = {}       # M4 V4: the place you hit, when sent from the Targets app (v2/sim/targets.gd)
var burn := false                 # burn it on the way out (a door charge)
var cuffs0 := 99
const OpsBoard := preload("res://v2/combat/ops_board.gd")
const Overview := preload("res://v2/combat/overview.gd")
const Orders := preload("res://v2/combat/orders.gd")
const LeaveCard := preload("res://v2/combat/leave_card.gd")
var leave                         # the leave card (v2/combat/leave_card.gd)
var leave_choice := ""            # freight, vault, everyone: how this op ended (the report says it)
var orders                        # orders on the overview (v2/combat/orders.gd)
var overview                      # the main view (v2/combat/overview.gd): raised cutaway or HQ drone
var show_board := false           # M: the paper ops board over the overview (orders move onto the overview in C2)
var _pan_drag := false
var _pan_last := Vector2.ZERO
var line                          # the line (v2/combat/line.gd): sectors, pairs, nerve, hold fire
var squads = null                 # A2: their squads (v2/combat/enemy_squads.gd): the NCO's orders
var nades = null                  # A2: grenades in the air and on the ground (v2/combat/grenades.gd)
var kit = null                    # A3: our frags, smoke, SUPPRESS (v2/combat/kit.gd)
var _exfil_wait := 0.0
# the face-lift (docs/FACELIFT.md): fights in beats, the picture-in-picture, feedback
const BEAT := 4.0                 # one beat: the world runs this long, then freezes for your next plan
var beats := true                 # off in headless runs (the bots drive real time)
var beat_n := 1
var beat_t := 0.0
var beat_notes := {}              # fighter -> what happened to them last beat
var beat_start := {}
var t_real := 0.0                 # wall time (UI animation runs while paused)
var go_pressed := -9.0
var pip_pinned := false
var pip_until := -1.0
var floaters: Array = []
var flash_t := -9.0
var flash_col := Color.WHITE
var card_hit := {}
var rescue = null                 # A5: people of ours in their cells (v2/combat/rescue_op.gd)
var sab = null                    # A1: a sabotage op (v2/combat/sabotage.gd): charges, the fuse, their waves
var mark_mode := false            # the next click on the overview puts the mark down
var _deploy_btns: Array = []      # [Rect2, id]
var _drag_kind := ""              # move (deploy), plan (paused), select, sector
var _drag_fighter = null
var _drag_start := Vector2.ZERO
var _drag_ground := Vector3.INF


func _ready() -> void:
	game = get_node_or_null("/root/Game")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var lv_id := "combat/depot"
	if game and not game.has_meta("op_team"):
		lv_id = str(game.get_meta("fight_level", lv_id))
	if game and game.state != null and game.has_meta("op_team") and game.has_meta("fight_target"):
		target = Targets.find(game.state, str(game.get_meta("fight_target")))
	if not target.is_empty():
		data = Targets.level_for(game.state, target)          # M4 V4: a target from the Targets app
		burn = bool((game.get_meta("fight_plan", {}) as Dictionary).get("burn", false))
	else:
		data = BuildingGen.level(lv_id)         # a data file, or "gen:<type>:<seed>" (M4 V3)
	if data.has("plan"):
		data = _apply_plan(data)
	if game and game.state != null and game.has_meta("op_team") and target.is_empty():
		op = DepotOp.new()
		data = op.prepare(self, data)
	view = PixelView.new()
	add_child(view)
	world = Node3D.new()
	view.vp.add_child(world)
	view.vp.audio_listener_enable_3d = false
	_environment()
	level = Level.new()
	world.add_child(level)
	data = data.duplicate(true)          # never edit the cached level (Content.get_file): A2 marks up its guards
	level.build(data)
	if game and game.has_meta("fight_squad"):
		_swap_squad(str(game.get_meta("fight_squad")))      # title screen / bots: their guards swapped for a real squad
	Army.watch(data)                 # A2: the old guards are "the watch", the first one their senior
	_spawn()
	en = EnemyAI.new()
	en.setup(enemies, squad, level)
	if not civilians.is_empty():
		civ = CivAI.new()
		civ.setup(civilians, level)
		level.civ = civ
	level.window_broken.connect(func(at: Vector3) -> void:
		en.noise(at, 14.0)          # A8: breaking glass: everyone near hears it
		if civ:
			civ.noise(at, 10.0))
	level.boomed.connect(func(at: Vector3, energy: float) -> void:
		if overview:
			overview.shake = minf(1.0, overview.shake + clampf(energy / 30.0, 0.2, 0.9))
		_flash(Color(1.0, 0.9, 0.75))
		_floater(at, "BOOM" if energy >= 20.0 else "BANG", UI_AMBER, true))
	beats = DisplayServer.get_name() != "headless"          # the bots drive real time; a person plays in beats
	sq = SquadAI.new()
	var sp: Array = data["start"]["pos"]
	sq.setup(squad, enemies, level, en, Vector3(sp[0], 0, sp[1]))
	if game and game.state != null and game.has_meta("op_team"):
		cuffs0 = int(game.state.supplies.get("cuffs", 0))         # zip cuffs are rare: only what's in the stash
		sq.cuffs = cuffs0
		for a in squad:
			a.set_meta("carry", _carry_of(a))
	var set_up: bool = data.get("deploy", not bool(data.get("doctrine", true)))
	line = Line.new()
	line.setup(squad, enemies, level, _toward(), set_up)
	en.line = line
	line.said.connect(_event)
	nades = Grenades.new()
	nades.setup(self)
	nades.said.connect(_event)
	kit = Kit.new()
	kit.setup(self)
	kit.said.connect(_event)
	squads = EnemySquads.new()
	squads.setup(self, nades)
	squads.said.connect(_event)
	var okind := str(data.get("objective", {}).get("kind", ""))
	if okind == "sabotage" or okind == "propaganda":
		sab = Sabotage.new() if okind == "sabotage" else Propaganda.new()          # A4: the square op extends A1's
		sab.setup(self)
		sab.said.connect(_event)
	if civilians.any(func(c) -> bool: return c.has_meta("prisoner")):
		rescue = RescueOp.new()
		rescue.setup(self)
		rescue.said.connect(_event)
	if set_up:
		phase = "deploy"              # an open place: set your people up first (V6-2)
		paused = true
	elif beats:
		paused = true                 # face-lift: every fight starts frozen on your first plan
	sq.log_line.connect(func(t: String) -> void:
		_event(t)
		if t.begins_with("YOU overruled"):
			shout_log.append({"t": t_op, "text": t}))
	sq.objective_done.connect(func() -> void: _event("OBJECTIVE COMPLETE: get out"))
	sq.exfil_done.connect(func() -> void:
		if rescue and rescue.coming():
			_exfil_wait = 30.0          # A5: the people we let out are still on their way to us: wait for them
			_event("Waiting for the ones we let out")
		else:
			_end("withdrew" if not sq.have_objective else "success"))
	_cameras()
	hud = Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR          # face-lift: the 3D views scale smoothly
	view.ui.add_child(hud)
	hud.draw.connect(_draw_hud)
	if op:
		hud.draw.connect(func() -> void: op.draw(hud))
	board = OpsBoard.new()
	view.ui.add_child(board)
	board.setup(self, _have_blueprint())
	if op:
		op.start()
	if phase == "deploy":
		overview.focus = _start_pos().lerp(_toward(), 0.25)        # look at where you set up, the enemy beyond
		overview.dist = 24.0
		_event("Set up: drag your people, drag out what each one watches, then GO.")
	else:
		_event("In position. %s." % str(data.get("objective", {}).get("text", "")))


func _environment() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.25, 0.32, 0.36)
	e.ambient_light_energy = 0.3
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.45
	e.volumetric_fog_enabled = true
	e.volumetric_fog_density = 0.022
	e.volumetric_fog_albedo = Color(0.7, 0.75, 0.8)
	e.volumetric_fog_anisotropy = 0.55
	e.volumetric_fog_length = 32.0
	e.glow_enabled = true
	e.glow_intensity = 0.5
	we.environment = e
	_env = e
	world.add_child(we)
	if data.get("daylight", false):
		# outside in the day (M4): a low grey sun, sky light, thin haze
		e.background_color = Color(0.55, 0.58, 0.6)
		e.ambient_light_color = Color(0.62, 0.64, 0.66)
		e.ambient_light_energy = 0.9
		e.tonemap_exposure = 1.0
		e.volumetric_fog_density = 0.006
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(-0.75, 0.6, 0)
		sun.light_color = Color(1.0, 0.93, 0.82)
		sun.light_energy = 1.4
		sun.shadow_enabled = true
		world.add_child(sun)


## The level's guards (not the deputy) replaced by a squad of the army at the same spots (A2's test fight).
func _swap_squad(sid: String) -> void:
	var keep: Array = []
	var spots: Array = []
	for e in data["enemies"]:
		if e.get("vip", false):
			keep.append(e)
		else:
			spots.append([float(e["pos"][0]), float(e["pos"][1]), float(e.get("yaw", 0.0))])
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var c := Vector2(float(spots[0][0]), float(spots[0][1])) if not spots.is_empty() else Vector2.ZERO
	var men: Array = Army.make_squad(sid, rng, 77, "test", spots, c)
	data["enemies"] = keep + men


func _spawn() -> void:
	var sp: Array = data["start"]["pos"]
	var i := 0
	for d in _squad_defs():
		var a: Node3D = Actor.new()
		world.add_child(a)
		var def: Dictionary = (d as Dictionary).duplicate()
		if not def.has("id"):
			def["id"] = "f%d" % i
		a.setup_actor(def, "us", level)
		a.set_meta("head", str(def.get("head", "helmet")))
		a.set_meta("face", str(def.get("face", def.get("name", ""))))
		a.position = Vector3(float(sp[0]) + (i % 2) * 0.8 - 0.4, 0, float(sp[1]) + 0.3 - int(i / 2) * 0.9)
		a.face_yaw = 0.0
		_wire(a)
		squad.append(a)
		i += 1
	for d in data.get("enemies", []):
		var a: Node3D = Actor.new()
		world.add_child(a)
		a.setup_actor(d, "them", level)
		a.set_meta("def", d)
		var p: Array = d["pos"]
		a.position = Vector3(p[0], 0, p[1])
		a.face_yaw = float(d.get("yaw", 0.0))
		a.rotation.y = a.face_yaw
		_wire(a)
		enemies.append(a)
	for d in data.get("civilians", []):
		var c: Node3D = Actor.new()
		world.add_child(c)
		var cd: Dictionary = (d as Dictionary).duplicate()
		cd.merge({"kind": "civilian", "head": "none", "rig_mesh": "", "weapon_mesh": "", "knees": false, "gear": {"weapon": "pistol", "mags": 0, "meds": 0}})
		c.setup_actor(cd, "civ", level)
		var cp: Array = d["pos"]
		c.position = Vector3(cp[0], 0, cp[1])
		c.face_yaw = float(d.get("yaw", 0.0))
		c.rotation.y = c.face_yaw
		c.said.connect(_on_said)
		if d.has("prisoner"):
			c.set_meta("prisoner", int(d["prisoner"]))
			if d.get("hurt", false):
				c.set_meta("hurt", true)          # one of ours, beaten: they can't run
		civilians.append(c)


## Someone who turns up mid-fight (A1: the reaction waves): an actor, a mind, the same signals.
func spawn_enemy(d: Dictionary) -> Node3D:
	var a: Node3D = Actor.new()
	world.add_child(a)
	a.setup_actor(d, "them", level)
	a.set_meta("def", d)
	var p: Array = d["pos"]
	a.position = Vector3(float(p[0]), 0, float(p[1]))
	a.face_yaw = float(d.get("yaw", 0.0))
	a.rotation.y = a.face_yaw
	_wire(a)
	enemies.append(a)
	en.add(a)
	if squads:
		squads.add(a)
	a.set_process(not paused)
	return a


func _wire(a: Node3D) -> void:
	a.said.connect(_on_said)
	a.hit_taken.connect(func(who, info: Dictionary) -> void:
		if who.team == "us" or (overview and overview.seen(who)):
			_floater(who.global_position, "BLOCKED" if info.get("blocked", false) else "HIT", UI_DIM if info.get("blocked", false) else (UI_RED if who.team == "us" else UI_AMBER))
		if who.team == "us":
			card_hit[who] = t_real
			if not info.get("blocked", false):
				_flash(UI_RED)
				for k in feeds.size():
					if feeds[k]["kind"] == "helmet" and feeds[k]["actor"] == who and not pip_pinned:
						main_i = k
				pip_until = t_real + 4.0
			who.bark("hit", {}, not info["blocked"])
			if line:
				line.on_hit(who, info.get("from"))
			if who == _main_actor():
				main_post.set_shader_parameter("hit_flash", 1.0)
		else:
			en.shaken(who, 0.35))
	a.went_down.connect(func(who) -> void:
		_floater(who.global_position, "DOWN", UI_RED if who.team == "us" else UI_AMBER, true)
		var by = who.get_meta("hit_by", null)
		if by != null and is_instance_valid(by) and by.team != who.team:
			by.set_meta("downs", int(by.get_meta("downs", 0)) + 1)
		if who.team == "us":
			if line:
				line.on_down(who)
			var other = _someone_else(who)
			if other:
				other.bark("down", {"name": _first(who)}, true)
			_event("%s is down" % _first(who))
		else:
			en.ally_down(who.global_position)
			var f = _nearest_fighter(who.global_position)
			if f:
				f.bark("enemy_down", {}, true)
			_event("%s down" % who.fighter_name))
	a.died.connect(func(who) -> void:
		if who.team == "us":
			_event("%s is dead" % _first(who))
		else:
			_event("%s dead" % who.fighter_name))
	a.fired.connect(func(who, _t) -> void:
		if who.team == "them" and line:
			line.on_enemy_fired()
		en.noise(who.global_position, 45.0 if level.is_outdoor(who.global_position) else 13.0))     # gunfire carries outside


# ------------------------------------------------------------------ cameras and feeds

func _post_for(cam: Camera3D, layer: int) -> ShaderMaterial:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	q.mesh = qm
	var m := ShaderMaterial.new()
	m.shader = FEED
	q.material_override = m
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.layers = 1 << (layer - 1)
	q.position = Vector3(0, 0, -0.5)
	cam.add_child(q)
	cam.cull_mask = 1 | (1 << (layer - 1)) | Level.LAYER_FULL | Level.LAYER_ENEMY
	return m


func _cameras() -> void:
	main_cam = Camera3D.new()
	main_cam.near = 0.05
	main_vp = SubViewport.new()
	main_vp.size = Vector2i(350, 165)
	main_vp.world_3d = view.vp.find_world_3d()
	main_vp.audio_listener_enable_3d = true
	main_vp.msaa_3d = Viewport.MSAA_4X
	add_child(main_vp)
	main_vp.add_child(main_cam)
	main_cam.keep_aspect = Camera3D.KEEP_WIDTH
	main_cam.current = true
	main_post = _post_for(main_cam, 2)
	for a in squad:
		feeds.append({"kind": "helmet", "actor": a, "label": "CAM %02d  %s" % [feeds.size() + 1, a.fighter_name]})
	for c in data.get("cctv", []):
		if op and not _has_eyes():
			continue            # no EYES on this depot: no cameras
		feeds.append({"kind": "cctv", "def": c, "label": "%s  %s" % [c["id"], c["label"]]})
	main_i = clampi(main_i, 0, mini(squad.size(), feeds.size()) - 1)   # the last fighter's helmet (a crew of 3 has no CAM 04)
	for f in feeds:
		# no picture of its own any more (one chosen feed only): a marker that keeps the
		# camera's place, so CCTV spotting still works off screen
		var cam := Node3D.new()
		main_vp.add_child(cam)
		f["cam"] = cam
		f["dead_t"] = 0.0
	overview = Overview.new()
	add_child(overview)
	overview.setup(self)
	orders = Orders.new()
	add_child(orders)
	orders.setup(self)
	leave = LeaveCard.new()
	add_child(leave)
	leave.setup(self)
	leave.chosen.connect(_on_leave_chosen)


func _feed_xform(f: Dictionary) -> Transform3D:
	if f["kind"] == "helmet":
		var a = f["actor"]
		var m: Node3D = a.cam_mount
		var tilt := -0.2 if a.state != "down" and a.state != "dead" else 0.0
		return Transform3D(m.global_basis * Basis(Vector3.RIGHT, tilt), m.global_position)
	var c: Dictionary = f["def"]
	var p: Array = c["pos"]
	var l: Array = c["look"]
	return Transform3D.IDENTITY.translated(Vector3(p[0], p[1], p[2])).looking_at(Vector3(l[0], l[1], l[2]), Vector3.UP)


func _apply_feed_look(m: ShaderMaterial, f: Dictionary) -> void:
	var cctv: bool = f["kind"] == "cctv"
	m.set_shader_parameter("mono", 1.0 if cctv else 0.0)
	m.set_shader_parameter("barrel", 0.12 if cctv else 0.28)
	m.set_shader_parameter("round_vignette", 0.35 if cctv else 1.0)
	m.set_shader_parameter("time_s", t_op)
	m.set_shader_parameter("lost", clampf((float(f["dead_t"]) - 2.0) / 1.0, 0.0, 1.0))


func _update_cameras(delta: float) -> void:
	for f in feeds:
		if f["kind"] == "helmet" and f["actor"].state == "dead":
			f["dead_t"] = float(f["dead_t"]) + delta
		(f["cam"] as Node3D).global_transform = _feed_xform(f)
	var mf: Dictionary = feeds[main_i]
	main_cam.global_transform = _feed_xform(mf)
	main_cam.fov = 80.0 if mf["kind"] == "cctv" else 100.0
	_apply_feed_look(main_post, mf)
	var hfv = main_post.get_shader_parameter("hit_flash")
	var hf: float = hfv if hfv != null else 0.0
	main_post.set_shader_parameter("hit_flash", maxf(0.0, hf - delta * 3.0))


func _main_actor():
	var f: Dictionary = feeds[main_i]
	return f["actor"] if f["kind"] == "helmet" else null


# ------------------------------------------------------------------ the loop

func _process(delta: float) -> void:
	t_real += delta
	for f in floaters:
		f["t"] = float(f["t"]) + delta
	floaters = floaters.filter(func(f: Dictionary) -> bool: return float(f["t"]) < 1.4)
	if phase == "op" and beats and not paused:
		beat_t += delta
		if beat_t >= BEAT:
			_end_beat()
	for a in squad + enemies + civilians:
		a.set_process(not paused)
	if not paused and phase == "op":
		t_op += delta
		if civ:
			for n in en.noises:
				civ.noise(n["pos"], float(n["r"]))
			civ.tick(delta)
		en.tick(delta)
		squads.tick(delta)
		nades.tick(delta)
		kit.tick(delta)
		line.tick(delta)
		sq.tick(delta)
		if sab:
			sab.tick(delta)
		if rescue:
			rescue.tick(delta)
			if _exfil_wait > 0.0:
				_exfil_wait -= delta
				if _exfil_wait <= 0.0 or not rescue.coming():
					_exfil_wait = 0.0
					_end("withdrew" if not sq.have_objective else "success")
		if op:
			op.tick(delta)
		_separate()
		if squad.all(func(a) -> bool: return a.state != "ok"):
			_end("failed")
	for b in barks:
		b["t"] = float(b["t"]) + (0.0 if paused else delta)
	barks = barks.filter(func(b: Dictionary) -> bool: return float(b["t"]) < 6.0)
	_update_cameras(delta)
	if overview:
		overview.tick(delta)
	if orders and phase == "op":
		orders.tick(delta)
	if board:
		var oi := _ov_img()
		board.position = oi.position + Vector2(oi.size.x * 0.5, 0)
		board.size = Vector2(oi.size.x * 0.5, oi.size.y)
		board.visible = show_board and phase != "report"
	_fit_main_vp()
	if not paused and phase == "op":
		_cctv_spot()
	if pending >= 0:
		hover_target = _pick_target(SHOUTS[pending]["needs"])
	hud.queue_redraw()


## Nobody stands inside anybody: people closer than a shoulder-width push apart.
## Moving as one ("hive mind"): someone walking has right of way, and a teammate standing in the path
## steps aside; two of ours both on the move just flow past each other; standing people keep a
## shoulder's width apart. Enemies and ours always push apart.
func _separate() -> void:
	var people: Array = (squad + enemies).filter(func(a) -> bool: return a.state == "ok" or a.state == "surrendered")
	for i in people.size():
		for j in range(i + 1, people.size()):
			var a = people[i]
			var b = people[j]
			var d: Vector3 = b.global_position - a.global_position
			d.y = 0.0
			var dist := d.length()
			if dist >= 0.6:
				continue
			var dirn := d.normalized() if dist > 0.001 else Vector3(1, 0, 0)
			if a.team == b.team:
				var am: bool = a.moving()
				var bm: bool = b.moving()
				if am and bm:
					continue
				if am != bm:
					# the one standing still makes room, sideways to the walker's line
					var walker = a if am else b
					var stander = b if am else a
					var wdir: Vector3 = (walker.path[0] as Vector3) - walker.global_position
					wdir.y = 0.0
					var side := Vector3(-wdir.z, 0, wdir.x).normalized()
					if side.dot(stander.global_position - walker.global_position) < 0.0:
						side = -side
					stander.nudge(side * 0.04)
					continue
			var push := dirn * (0.55 - dist) * 0.5
			a.nudge(-push)
			b.nudge(push)


func _end(how: String) -> void:
	if phase != "op":
		return
	phase = "report"
	outcome = how
	_event("OP OVER: %s" % how.to_upper())


# ------------------------------------------------------------------ shouting

func _on_said(who, text: String) -> void:
	var col := Color(0.6, 0.6, 0.6)
	var nm := "?"
	if who.team == "us":
		var i: int = squad.find(who)
		col = NAME_COL[i % NAME_COL.size()]
		nm = _first(who).to_upper()
	elif who.team == "civ":
		nm = _first(who).to_upper() if who.has_meta("prisoner") else "CIVILIAN"          # A5: the people we came for have names
		col = Color(0.95, 0.72, 0.3) if who.has_meta("prisoner") else Color(0.7, 0.7, 0.62)
	else:
		nm = "BUREAU" if who.kind == "bureau" else str({"police": "POLICE", "army": "SOLDIER", "conscript": "CONSCRIPT"}.get(str(who.get_meta("def", {}).get("force", "")), "GUARD"))
		if who.has_meta("nco"):
			nm = "NCO" if nm in ["SOLDIER", "CONSCRIPT"] else nm + " LEAD"
	barks.append({"name": nm, "text": text, "t": 0.0, "col": col})
	if barks.size() > 6:
		barks.pop_front()
	if who.team == "us":
		Audio.play_at(world, "squelch", main_cam.global_position, -14.0, 1.4)


func _shout(i: int, target = null) -> void:
	var s: Dictionary = SHOUTS[i]
	issue(s["id"], s["label"], s["say"], target)


## Give an order (from the shout wheel or the ops board): log it, say it on the radio, pass it on.
func issue(id: String, label: String, say_line: String, target = null, who_override = null) -> void:
	var who: Array = recipients.duplicate() if who_override == null else who_override
	var to_txt := "ALL" if who.is_empty() else ", ".join(PackedStringArray(who.map(func(a) -> String: return _first(a).to_upper())))
	var what := ""
	if target is Dictionary:
		what = str(target.get("name", "")).to_lower()
	elif target is String:
		what = str(level.room(target).get("name", target)).to_lower()
	elif target is Vector3:
		what = "that spot"
	elif target != null:
		what = _first(target) if target.team == "us" else str(target.fighter_name)
	var line := "%s %s" % [label, what]
	shout_log.append({"t": t_op, "text": "YOU > %s: %s" % [to_txt, line.strip_edges()]})
	barks.append({"name": "YOU", "text": say_line, "t": 0.0, "col": Color(1, 1, 1)})
	Audio.play_at(world, "squelch", main_cam.global_position, -10.0)
	if self.line:
		self.line.rally(who)            # your voice steadies them
	match id:                           # A3: the kit orders don't go through the squad's doctrine
		"frag", "smoke":
			if target is Vector3:
				kit.throw_at(id, target, who)
			return
		"suppress":
			if target is Vector3:
				kit.suppress(target, who)
			return
		"fallback":
			kit.smoke_cover()
	sq.order(id, target, who)


## What's under the mouse on the main feed, for the shout that's waiting.
func _pick_target(needs: String) -> Dictionary:
	var mp := view.ui.get_local_mouse_position() as Vector2
	var m3 := _ui_to_main(mp)
	if m3.x < 0.0:
		return {}
	var o := main_cam.project_ray_origin(m3)
	var dir := main_cam.project_ray_normal(m3)
	var q := PhysicsRayQueryParameters3D.create(o, o + dir * 40.0)
	q.collision_mask = 1
	var hit := level.get_world_3d().direct_space_state.intersect_ray(q)
	var p: Vector3
	if not hit.is_empty():
		p = hit["position"]
	elif absf(dir.y) > 0.01:
		p = o + dir * maxf(0.0, -o.y / dir.y)
	else:
		return {}
	match needs:
		"door":
			var best := {}
			var bd := 2.0
			for d in level.doors:
				var dd: float = Vector2(p.x, p.z).distance_to(d["pos"])
				if dd < bd:
					bd = dd
					best = d
			return {"door": best} if not best.is_empty() else {}
		"enemy", "fighter":
			var pool: Array = enemies if needs == "enemy" else squad
			var best = null
			var bd := 1.6
			for a in pool:
				if a.state in ["dead", "cuffed", "fled"] and needs == "enemy":
					continue
				var dd: float = Vector2(p.x, p.z).distance_to(a.pos2())
				if dd < bd:
					bd = dd
					best = a
			return {"actor": best} if best != null else {}
		"room":
			var r: String = level.room_at(p - dir * 0.2)
			return {"room": r} if r != "" else {}
		"point":
			return {"point": p}
	return {}


func _input(e: InputEvent) -> void:
	if phase == "report":
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			var mp := view.ui.get_local_mouse_position() as Vector2
			if _restart_r.has_point(mp):
				get_tree().reload_current_scene()
			elif _title_r.has_point(mp):
				_leave()
		elif e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			_leave()
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _hud_free() and _hud_click(view.ui.get_local_mouse_position()):
		get_viewport().set_input_as_handled()
		return
	if _line_input(e):
		get_viewport().set_input_as_handled()
		return
	if op and op.input(e, view.ui.get_local_mouse_position()):
		return
	if leave and leave.input(e, view.ui.get_local_mouse_position()):
		get_viewport().set_input_as_handled()
		return
	if orders and orders.input(e, view.ui.get_local_mouse_position()):
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseButton:
		if board and board.visible and Rect2(board.position, board.size).has_point(view.ui.get_local_mouse_position()) and not wheel_open:
			return          # the ops board handles its own clicks
		var mp := view.ui.get_local_mouse_position() as Vector2
		if e.button_index == MOUSE_BUTTON_RIGHT and e.pressed and orders and _ov_img().has_point(mp) and not (pip_shown() and _main_img().has_point(mp)):
			pending = -1
			orders.open_menu(mp)          # orders on the overview (C2); the shout wheel stays on the helmet feed
			get_viewport().set_input_as_handled()
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			if e.pressed:
				pending = -1
				wheel_open = true
				wheel_c = mp
				wheel_hover = -1
			elif wheel_open:
				wheel_open = false
				if wheel_hover >= 0:
					var s: Dictionary = SHOUTS[wheel_hover]
					if s["needs"] == "":
						_shout(wheel_hover)
					else:
						pending = wheel_hover
			get_viewport().set_input_as_handled()
		elif (e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN) and e.pressed and overview and _ov_img().has_point(mp):
			overview.zoom(1.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
			get_viewport().set_input_as_handled()
		elif e.button_index == MOUSE_BUTTON_LEFT and e.pressed and pending < 0 and overview and _ov_img().has_point(mp) and not (pip_shown() and _main_img().has_point(mp)):
			if e.double_click:
				overview.reset()
			else:
				_pan_drag = true
				_pan_last = mp
			get_viewport().set_input_as_handled()
		elif e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and _pan_drag:
			_pan_drag = false
		elif e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			# a squad row? (their cam goes big)
			for i in squad.size():
				if _squad_row(i).has_point(mp):
					for k in feeds.size():
						if feeds[k]["kind"] == "helmet" and feeds[k]["actor"] == squad[i]:
							main_i = k
					if game:
						game.sfx.play("switch_002", 1.0 + i * 0.05, -10.0)
					get_viewport().set_input_as_handled()
					return
			# a camera row?
			var cams := _cctv_feeds()
			for j in cams.size():
				if _cam_row(j).has_point(mp):
					main_i = cams[j]
					if game:
						game.sfx.play("switch_002", 1.1 + j * 0.05, -10.0)
					get_viewport().set_input_as_handled()
					return
			if pending >= 0:
				var t := _pick_target(SHOUTS[pending]["needs"])
				if not t.is_empty():
					var target = t.values()[0]
					_shout(pending, target)
					pending = -1
				get_viewport().set_input_as_handled()
			else:
				# no shout waiting: press on the feed, drag, let go = ask the wearer to look there
				_look_drag = true
				get_viewport().set_input_as_handled()
		elif e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and _look_drag:
			_look_drag = false
			var wearer = _main_actor()
			if wearer != null and wearer.alive():
				var lt := _pick_target("point")
				if not lt.is_empty():
					wearer.order_look(lt["point"])
					shout_log.append({"t": t_op, "text": "YOU > %s: LOOK there" % _first(wearer).to_upper()})
	elif e is InputEventMouseMotion and _pan_drag:
		var mp2 := view.ui.get_local_mouse_position() as Vector2
		overview.pan(mp2 - _pan_last, _ov_img().size)
		_pan_last = mp2
	elif e is InputEventMouseMotion and wheel_open:
		var v: Vector2 = view.ui.get_local_mouse_position() - wheel_c
		if v.length() < 10.0:
			wheel_hover = -1
		else:
			var a := fposmod(atan2(v.y, v.x) + PI * 0.5 + PI / SHOUTS.size(), TAU)
			wheel_hover = int(a / (TAU / SHOUTS.size())) % SHOUTS.size()
	elif e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.keycode
		if k >= KEY_1 and k <= KEY_4:
			var a = squad[k - KEY_1]
			if recipients == [a]:
				recipients.clear()
			else:
				recipients = [a]
		elif k == KEY_0 or k == KEY_QUOTELEFT:
			recipients.clear()
		elif k == KEY_Q or k == KEY_E:             # face-lift: turn the model, like the garage
			overview.turn(-1.0 if k == KEY_Q else 1.0)
		elif k == KEY_TAB:
			if not pip_shown():
				pip_pinned = true
			else:
				main_i = (main_i + 1) % feeds.size()
				pip_pinned = true
		elif k == KEY_SPACE or k == KEY_P:
			if beats and phase == "op":
				if paused:
					_start_beat()          # GO: the world runs one beat
				else:
					_end_beat()            # stop now and plan
			else:
				paused = not paused
				if not paused and orders:
					orders.flush_plans()          # the plan pause: every planned move goes at once
		elif k == KEY_B:
			if not sq.objection.is_empty():
				orders.their_way()
		elif k == KEY_V and overview:
			overview.mode = "drone" if overview.mode == "overview" else "overview"
		elif k == KEY_M:
			show_board = not show_board
		elif k == KEY_G:
			_shout(9)
		elif k == KEY_H:
			_shout(4)
		elif k == KEY_ESCAPE:
			if pending >= 0 or wheel_open:
				pending = -1
				wheel_open = false
			elif orders and not orders.menu.is_empty():
				orders.menu.clear()            # Esc closes the orders menu first
			elif t_real - _esc_t < 2.0 or (paused and not beats):   # beats sit paused all plan long: always ask twice
				_leave()
			else:
				_esc_t = t_real
				_event("Esc again to abort the op")
		else:
			return
		get_viewport().set_input_as_handled()


func _leave() -> void:
	if from_garage:
		_return_home()
		return
	if game:
		game.goto("res://v2/title.tscn")
	else:
		get_tree().quit()


# ------------------------------------------------------------------ helpers

func _event(t: String) -> void:
	events.append({"t": t_op, "text": t})


func _first(a) -> String:
	return str(a.fighter_name).split(" ")[0].capitalize()


func _someone_else(who):
	for a in squad:
		if a != who and a.alive():
			return a
	return null


func _nearest_fighter(p: Vector3):
	var best = null
	var bd := 1e9
	for a in squad:
		if a.alive():
			var d: float = a.global_position.distance_to(p)
			if d < bd:
				bd = d
				best = a
	return best


func _clock(t: float) -> String:
	var s := int(t) + 23 * 3600 + 41 * 60
	return "%02d:%02d:%02d" % [(s / 3600) % 24, (s / 60) % 60, s % 60]


# ------------------------------------------------------------------ FIELD LINK layout (mission face-lift)
# User 2026-11-22: the "UPRISING / FIELD LINK" sheet: one big helmet cam, the map as paper recon,
# a squad list, a strip of feeds; every fighter has a face, and when their cam dies the face stays.

## The face-lift's five colours (docs/FACELIFT.md): night petrol, ivory, copper (ours, anything you can click),
## signal red (them, danger), a muted green only for "done / fine".
const INK := Color(0.12, 0.13, 0.14)
const INK_DIM := Color(0.36, 0.36, 0.34)
const INK_HEAD := Color(0.62, 0.33, 0.12)
const UI_BG := Pal.NIGHT
const UI_PANEL := Color(Pal.NIGHT, 0.9)
const UI_LINE := Pal.IVORY
const UI_TEXT := Pal.IVORY
const UI_DIM := Pal.IVORY_DIM
const UI_AMBER := Pal.COPPER
const UI_TEAL := Pal.OK
const UI_GREEN := Pal.OK
const UI_RED := Pal.SIGNAL
const CAM_ROW := 15.0
const Face := preload("res://v2/ui/face.gd")


func _top_rect() -> Rect2:
	return Rect2(0, 0, hud.size.x, 22)


## Face-lift (docs/FACELIFT.md): the 3D view is the whole screen; everything else floats over it.
func _main_rect() -> Rect2:
	return Rect2(Vector2.ZERO, hud.size)


## The helmet / CCTV picture-in-picture (top right), shown on events or when pinned (Tab).
func _main_img() -> Rect2:
	var m := _map_rect()
	return Rect2(m.position + Vector2(2, 14), m.size - Vector2(4, 16))


## The overview image: the whole screen.
func _ov_img() -> Rect2:
	return Rect2(Vector2.ZERO, hud.size)


func _side_x() -> float:
	return _map_rect().position.x


func _map_rect() -> Rect2:
	var pw := clampf(hud.size.x * 0.24, 120.0, 190.0)
	return Rect2(hud.size.x - pw - 6, 28, pw, pw * 0.62 + 16)


func pip_shown() -> bool:
	return pip_pinned or pip_until > t_real


## The roster: one card per fighter along the bottom middle.
const CARD_W := 112.0
const CARD_H := 40.0


func _card_w() -> float:
	var n := maxi(1, squad.size())
	var avail := hud.size.x - 104 - 18
	return minf(CARD_W, (avail - (n - 1) * 4.0) / n)


func _squad_rect() -> Rect2:
	var n := maxi(1, squad.size())
	var tw := n * _card_w() + (n - 1) * 4.0
	var avail := hud.size.x - 104 - 18
	return Rect2(floorf(6 + (avail - tw) * 0.5), hud.size.y - CARD_H - 6, tw, CARD_H)


func _squad_row(i: int) -> Rect2:
	var r := _squad_rect()
	return Rect2(r.position.x + i * (_card_w() + 4.0), r.position.y, _card_w(), CARD_H)


## The big button at the bottom right: GO in a plan, the beat's progress while it plays.
func _go_rect() -> Rect2:
	return Rect2(hud.size.x - 104, hud.size.y - CARD_H - 6, 98, CARD_H)


## Feed indexes of the CCTV cameras (EYES), listed under the squad.
func _cctv_feeds() -> Array:
	var out: Array = []
	for k in feeds.size():
		if feeds[k]["kind"] == "cctv":
			out.append(k)
	return out


func _cam_header_y() -> float:
	return _map_rect().end.y + 4 if pip_shown() else 28.0


func _cam_row(j: int) -> Rect2:
	var m := _map_rect()
	return Rect2(m.position.x, _cam_header_y() + j * (CAM_ROW + 2), m.size.x, CAM_ROW)


## Mouse (UI units) -> the main feed's viewport pixels, or (-1,-1) if off the feed.
func _ui_to_main(p: Vector2) -> Vector2:
	var img := _main_img()
	if not img.has_point(p) or main_vp == null:
		return Vector2(-1, -1)
	return (p - img.position) * Vector2(main_vp.size) / img.size


func _main_to_ui(p: Vector2) -> Vector2:
	var img := _main_img()
	return img.position + p * img.size / Vector2(main_vp.size)


func _fit_main_vp() -> void:
	if main_vp == null or hud == null or hud.size.x < 10:
		return
	var px := 3.0
	if game:
		px = 1.0 if PixelView.SHARP else float(game.settings.get_v("pixel"))
	var want := Vector2i((_main_img().size * PixelView.UI_SCALE / px).round())
	if want.x > 8 and want.y > 8 and main_vp.size != want:
		main_vp.size = want
	if overview:
		overview.fit(Vector2i((_ov_img().size * PixelView.UI_SCALE / px).round()))


func _elapsed() -> String:
	var s := int(t_op)
	return "%02d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]


func _bars(p: Vector2, level_: int, col: Color) -> void:
	for k in 4:
		var hh := 3.0 + k * 2.0
		hud.draw_rect(Rect2(p + Vector2(k * 3.5, 9 - hh), Vector2(2.5, hh)), col if k < level_ else Color(col, 0.2))


func _signal(a) -> int:
	if a == null:
		return 4
	if a.state == "dead":
		return 0
	if a.state == "down":
		return 1
	return 3 if a.wounds > 0 else 4


func _face(a, r: Rect2) -> void:
	Face.draw(hud, r, str(a.get_meta("face", a.fighter_name)), str(a.get_meta("head", "helmet")), a.state == "dead")
	hud.draw_rect(r, UI_LINE, false, 1.0)


func _state_word(a) -> Array:
	match a.state:
		"dead":
			return ["KIA", UI_DIM]
		"down":
			return ["DOWN", UI_RED]
	if a.wounds > 0:
		var wp: String = a.wound_parts[-1] if not a.wound_parts.is_empty() else ""
		return ["BLEEDING" + ((": " + a.part_name(wp).to_upper()) if wp != "" else ""), UI_RED]
	if a.leg_hits > 0:
		return ["LIMPING", UI_AMBER]
	if a.arm_hits > 0:
		return ["BAD ARM", UI_AMBER]
	if a.cowering:
		return ["BROKEN", UI_RED]
	if a.reloading > 0.0:
		return ["RELOADING", UI_AMBER]
	if a.nerve < Line.SHAKY:
		return ["SHAKY", UI_AMBER]
	if a.hold_fire and a.target != null:
		return ["HOLDING FIRE", UI_AMBER]
	if a.target != null:
		return ["ENGAGING", UI_AMBER]
	if orders and orders.is_holding(a):
		return ["HOLDING", UI_AMBER]
	return ["STEADY", UI_TEAL]


func _panel(r: Rect2, title := "", hot := false) -> void:
	hud.draw_rect(r, UI_PANEL)
	hud.draw_rect(r, UI_AMBER if hot else Color(UI_LINE, 0.35), false, 1.5 if hot else 1.0)
	if title != "":
		Pal.text(hud, r.position + Vector2(5, 2), title, 9, UI_TEXT)
		hud.draw_line(r.position + Vector2(3, 13.5), Vector2(r.end.x - 3, r.position.y + 13.5), Color(UI_LINE, 0.25), 1.0)


## A rounded-ish chip: a filled rect with a darker edge (the face-lift's one button shape).
func _chip(r: Rect2, fill: Color, edge: Color) -> void:
	hud.draw_rect(r, fill)
	hud.draw_rect(r, edge, false, 1.0)


func _draw_hud() -> void:
	var w := hud.size.x
	var h := hud.size.y
	var mp := hud.get_local_mouse_position()
	hud.draw_rect(Rect2(Vector2.ZERO, hud.size), UI_BG)
	# ---- the world: the whole screen
	_draw_overview()
	_draw_intent()
	_draw_floaters()
	# ---- the top bar: what we came for (left), the phase (middle), the clock (right)
	var tb := _top_rect()
	hud.draw_rect(tb, Color(UI_BG, 0.82))
	hud.draw_line(Vector2(0, tb.end.y), Vector2(w, tb.end.y), Color(UI_AMBER, 0.35), 1.0)
	var dc := Vector2(10, tb.get_center().y)
	hud.draw_colored_polygon(PackedVector2Array([dc + Vector2(0, -5), dc + Vector2(5, 0), dc + Vector2(0, 5), dc + Vector2(-5, 0)]), UI_GREEN if sq.have_objective else UI_AMBER)
	var obj := str(data.get("objective", {}).get("text", "")).to_upper() + ("  - DONE" if sq.have_objective else "")
	Pal.text(hud, Vector2(20, 2), obj, 8, UI_TEXT, HORIZONTAL_ALIGNMENT_LEFT, w * 0.5 - 116)
	var sub: String = sab.hud_line() if sab else _task_text()
	Pal.text(hud, Vector2(20, 12), sub, 7, UI_RED if sab and (sab.fuse >= 0.0 or sab.call_t >= 0.0) else UI_DIM, HORIZONTAL_ALIGNMENT_LEFT, w * 0.5 - 116)
	_draw_phase(Rect2(w * 0.5 - 90, 2, 180, 18))
	Pal.text(hud, Vector2(w - 70, 6), _elapsed(), 9, UI_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 64)
	# ---- the picture-in-picture: a helmet cam or a CCTV feed, only when something happens (or pinned)
	var mf: Dictionary = feeds[main_i]
	if pip_shown() and phase == "op":
		var fr := _map_rect()
		_panel(fr, "", true)
		if main_vp:
			hud.draw_texture_rect(main_vp.get_texture(), _main_img(), false)
		var label := ""
		if mf["kind"] == "helmet":
			var a = mf["actor"]
			label = "%s  -  HELMET CAM" % _first(a).to_upper()
			if a.state == "dead":
				Pal.text(hud, Vector2(fr.position.x, _main_img().get_center().y - 6), "SIGNAL LOST", 10, UI_RED, HORIZONTAL_ALIGNMENT_CENTER, fr.size.x)
		else:
			label = "%s  -  %s" % [str(mf["def"]["id"]).to_upper(), str(mf["def"]["label"]).to_upper()]
		Pal.text(hud, fr.position + Vector2(5, 2), label, 7, UI_TEXT, HORIZONTAL_ALIGNMENT_LEFT, fr.size.x - 30)
		if fmod(t_op, 1.0) < 0.6:
			hud.draw_circle(Vector2(fr.end.x - 8, fr.position.y + 7), 2.5, UI_RED)
		Pal.text(hud, Vector2(fr.end.x - 40, fr.position.y + 2), "PIN" if pip_pinned else "", 7, UI_AMBER)
	# ---- the cameras you hacked: small chips, click one to watch it
	var cams := _cctv_feeds()
	if phase == "op":
		for j in cams.size():
			var f: Dictionary = feeds[cams[j]]
			var r := _cam_row(j)
			var on: bool = cams[j] == main_i and pip_shown()
			_chip(r, Color(UI_BG, 0.85) if not r.has_point(mp) else Color(UI_AMBER, 0.25), UI_AMBER if on else Color(UI_LINE, 0.3))
			_cam_icon(r.position + Vector2(4, (r.size.y - 7) * 0.5))
			Pal.text(hud, r.position + Vector2(20, (r.size.y - 9) * 0.5), "%s  %s" % [str(f["def"]["id"]).to_upper(), _title(str(f["def"]["label"]))], 7, UI_TEXT, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24)
	# ---- the radio: the last few lines, bottom left, over the world
	var y := _squad_rect().position.y - 16
	var shown := 0
	for k in range(barks.size() - 1, -1, -1):
		if shown >= 3:
			break
		var b: Dictionary = barks[k]
		var al := clampf(1.0 - (float(b["t"]) - 4.5) / 1.5, 0.0, 1.0)
		var who = _by_name(str(b["name"]))
		var line_s := "%s: %s" % [b["name"], b["text"]]
		var tw := minf(w * 0.45, line_s.length() * 5.6 + 8)
		hud.draw_rect(Rect2(6, y - 2, tw + 18, 14), Color(UI_BG, 0.75 * al))
		hud.draw_rect(Rect2(6, y - 2, 2, 14), Color(b["col"], al))
		if who != null:
			Face.draw(hud, Rect2(10, y - 1, 12, 12), str(who.get_meta("face", who.fighter_name)), str(who.get_meta("head", "helmet")), who.state == "dead")
		Pal.text(hud, Vector2(25, y), line_s, 8, Color(b["col"], al), HORIZONTAL_ALIGNMENT_LEFT, tw)
		y -= 16
		shown += 1
	if phase == "deploy":
		_draw_deploy(Rect2(0, 0, w, _squad_rect().position.y - 4))
	# ---- the roster: a card for each of yours
	for i in squad.size():
		_draw_card(i, squad[i], mp)
	# ---- the big button
	_draw_go(mp)
	# ---- one quiet line of keys, bottom left
	var keys := ["drag one: plan a move", "R-click: orders", "1-4 pick   Tab cams", "Q/E turn   Esc back"]
	if phase == "deploy":
		keys = ["drag one: place", "R-drag: where they watch", "Enter GO   Esc back"]
	var ky := _go_rect().position.y - 8.0 * keys.size() - 4.0
	for k in (0 if phase == "deploy" else keys.size()):       # the set-up panel carries its own hints
		Pal.text(hud, Vector2(_go_rect().position.x, ky + k * 8.0), keys[k], 6, Color(UI_DIM, 0.8), HORIZONTAL_ALIGNMENT_RIGHT, _go_rect().size.x)
	# ---- shouts, the target marker, orders, the leave card, the report
	if wheel_open:
		_draw_wheel()
	if pending >= 0:
		var s: Dictionary = SHOUTS[pending]
		var tag := "%s: click %s" % [s["label"], {"door": "a door", "room": "a room", "enemy": "an enemy", "fighter": "one of yours", "point": "a spot"}[s["needs"]]]
		hud.draw_rect(Rect2(mp + Vector2(10, -6), Vector2(tag.length() * 5.5 + 6, 12)), Color(UI_BG, 0.85))
		Pal.text(hud, mp + Vector2(13, -5), tag, 8, UI_AMBER)
	if orders:
		orders.draw(hud)
	if leave:
		leave.draw(hud)
	_draw_flash()
	if phase == "report":
		_draw_report()


## The phase in the top middle: SET UP / PLAN - BEAT n / BEAT n with its clock / LIVE.
func _draw_phase(r: Rect2) -> void:
	var word := ""
	var col := UI_AMBER
	var k := 0.0
	if phase == "deploy":
		word = "SET UP"
	elif phase == "op" and beats and paused:
		word = "PLAN  BEAT %d" % beat_n
	elif phase == "op" and beats:
		word = "BEAT %d" % beat_n
		col = UI_TEXT
		k = clampf(beat_t / BEAT, 0.0, 1.0)
	elif phase == "op":
		word = "PAUSED" if paused else "LIVE"
		col = UI_AMBER if paused else UI_TEXT
	else:
		return
	var pulse := 0.0
	if beats and paused and phase == "op":
		pulse = 0.5 + 0.5 * sin(t_real * 4.0)
	hud.draw_rect(r, Color(UI_BG, 0.9))
	hud.draw_rect(r, Color(col, 0.45 + 0.4 * pulse), false, 1.0)
	if k > 0.0:
		hud.draw_rect(Rect2(r.position + Vector2(1, r.size.y - 3), Vector2((r.size.x - 2) * k, 2)), UI_AMBER)
	Pal.text(hud, r.position + Vector2(0, 3), word, 9, col, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


## One of yours, as a card: number, face, name, what they're doing, health and nerve, ammo.
func _draw_card(i: int, a, mp: Vector2) -> void:
	var r := _squad_row(i)
	var sel: bool = recipients.has(a)
	var hover := r.has_point(mp)
	var col: Color = NAME_COL[i % NAME_COL.size()]
	var pop := clampf(1.0 - (t_real - float(card_hit.get(a, -9.0))) / 0.35, 0.0, 1.0)          # a jolt when they get hit
	var rr := r.grow(pop * 1.5)
	hud.draw_rect(rr, Color(UI_BG, 0.92))
	if pop > 0.0:
		hud.draw_rect(rr, Color(UI_RED, 0.35 * pop))
	hud.draw_rect(Rect2(rr.position, Vector2(rr.size.x, 2)), col if a.state != "dead" else UI_DIM)
	hud.draw_rect(rr, UI_AMBER if sel else (Color(UI_LINE, 0.6) if hover else Color(UI_LINE, 0.25)), false, 1.5 if sel else 1.0)
	var narrow := rr.size.x < 96.0           # small windows / big squads: drop the face, keep name, bars, ammo
	var fr := Rect2(rr.position + Vector2(3, 5), Vector2(0 if narrow else 28, 30))
	if not narrow:
		Face.draw(hud, fr, str(a.get_meta("face", a.fighter_name)), str(a.get_meta("head", "helmet")), a.state == "dead")
	hud.draw_rect(Rect2(fr.position + Vector2(-1, -1), Vector2(10, 9)), Color(UI_BG, 0.9))
	Pal.text(hud, fr.position + Vector2(1, -1), str(i + 1), 7, col)
	var x := fr.end.x + (12.0 if narrow else 4.0)
	Pal.text(hud, Vector2(x, rr.position.y + 4), _first(a).to_upper(), 9, UI_TEXT if a.state != "dead" else UI_DIM, HORIZONTAL_ALIGNMENT_LEFT, rr.end.x - x - 2)
	var sw: Array = _state_word(a)
	Pal.text(hud, Vector2(x, rr.position.y + 16), sw[0], 7, sw[1], HORIZONTAL_ALIGNMENT_LEFT, rr.end.x - x - 4)
	if a.state != "dead":
		var bw := maxf(0.0, rr.end.x - x - 30)
		hud.draw_rect(Rect2(x, rr.end.y - 9, bw, 3), Color(UI_LINE, 0.15))
		hud.draw_rect(Rect2(x, rr.end.y - 9, bw * clampf(a.hp / 100.0, 0, 1), 3), UI_GREEN if a.wounds == 0 else UI_RED)
		hud.draw_rect(Rect2(x, rr.end.y - 5, bw, 2), Color(UI_LINE, 0.15))
		hud.draw_rect(Rect2(x, rr.end.y - 5, bw * clampf(a.nerve, 0, 1), 2), UI_AMBER if a.nerve >= Line.SHAKY else UI_RED)
		Pal.text(hud, Vector2(rr.end.x - 28, rr.end.y - 12), "%d|%d" % [a.mag_rounds, a.mags], 7, UI_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 25)
	var note := str(beat_notes.get(a, ""))
	if note != "" and beats and paused and phase == "op":
		var nw := note.length() * 4.6 + 8
		var nr := Rect2(Vector2(rr.get_center().x - nw * 0.5, rr.position.y - 13), Vector2(nw, 11))
		hud.draw_rect(nr, Color(UI_BG, 0.92))
		hud.draw_rect(nr, Color(col, 0.6), false, 1.0)
		Pal.text(hud, nr.position + Vector2(0, 1), note, 7, UI_TEXT, HORIZONTAL_ALIGNMENT_CENTER, nw)


func _draw_go(mp: Vector2) -> void:
	var r := _go_rect()
	if phase == "deploy":
		return          # the set-up panel has its own GO
	if phase != "op":
		return
	var hover := r.has_point(mp)
	if beats and paused:
		var press := clampf(1.0 - (t_real - go_pressed) / 0.15, 0.0, 1.0)
		var rr := r.grow(-press * 2.0)
		var glow := 0.5 + 0.5 * sin(t_real * 3.0)                # it breathes while it waits for you
		for g in 3:
			hud.draw_rect(rr.grow(2.0 + g * 2.0), Color(UI_AMBER, (0.12 - g * 0.035) * glow), false, 2.0)
		hud.draw_rect(rr, UI_AMBER.lightened(0.15 if hover else 0.0))
		hud.draw_rect(rr, UI_AMBER.lightened(0.4), false, 1.0)
		Pal.text(hud, rr.position + Vector2(0, 7), "GO", 16, UI_BG, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x)
		Pal.text(hud, rr.position + Vector2(0, 27), "Space: run %d s" % int(BEAT), 7, Color(UI_BG, 0.8), HORIZONTAL_ALIGNMENT_CENTER, rr.size.x)
	else:
		hud.draw_rect(r, Color(UI_BG, 0.9))
		hud.draw_rect(r, Color(UI_LINE, 0.3), false, 1.0)
		var k := clampf(beat_t / BEAT, 0.0, 1.0) if beats else 0.0
		if beats:
			hud.draw_rect(Rect2(r.position, Vector2(r.size.x * k, r.size.y)), Color(UI_AMBER, 0.18))
		Pal.text(hud, r.position + Vector2(0, 9), "RUNNING" if beats else ("PAUSED" if paused else "LIVE"), 9, UI_TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		Pal.text(hud, r.position + Vector2(0, 24), "Space: stop now" if beats else "Space: pause", 7, UI_DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


## "B2 CORRIDOR" -> "B2 Corridor".
func _title(s: String) -> String:
	var out: Array = []
	for wd in s.to_lower().split(" "):
		out.append(wd.substr(0, 1).to_upper() + wd.substr(1))
	return " ".join(PackedStringArray(out))


func _by_name(n: String):
	for a in squad:
		if _first(a).to_upper() == n.to_upper() or str(a.fighter_name).to_upper() == n.to_upper():
			return a
	return null


func _warn(c: Vector2) -> void:
	hud.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -5), c + Vector2(5, 4), c + Vector2(-5, 4)]), UI_RED)
	hud.draw_rect(Rect2(c + Vector2(-0.5, -2), Vector2(1.2, 3)), UI_PANEL)


func _cam_icon(p: Vector2) -> void:
	hud.draw_rect(Rect2(p, Vector2(10, 6)), UI_TEXT)
	hud.draw_colored_polygon(PackedVector2Array([p + Vector2(10, 1), p + Vector2(14, -1), p + Vector2(14, 7), p + Vector2(10, 5)]), UI_TEXT)
	hud.draw_line(p + Vector2(3, 6), p + Vector2(1, 10), UI_TEXT, 1.0)


func _status(a) -> String:
	match a.state:
		"down":
			return "DOWN (stable)" if a.stable else "DOWN %ds" % int(a.bleed_out)
		"dead":
			return "KIA"
	if a.reloading > 0.0:
		return "RELOADING"
	if a.bandaging > 0.0:
		return "BANDAGING"
	if a.wounds > 0:
		return "BLEEDING"
	if a.target != null:
		return "ENGAGING"
	return "OK"


func _task_text() -> String:
	var t: Dictionary = sq.task
	match t.get("type", ""):
		"stack":
			return "stacking on the %s" % str(t["door"]["name"]).to_lower()
		"stacked":
			return "stacked on the %s: waiting for your call (breach, bang, push)" % str(t["door"]["name"]).to_lower()
		"breach":
			return "breaching the %s (%s)" % [str(t["door"]["name"]).to_lower(), t["how"]]
		"flow":
			return "entering the %s" % str(level.room(t["into"])["name"]).to_lower()
		"clear":
			return "clearing the %s" % str(level.room(t["into"])["name"]).to_lower()
		"grab":
			return "taking the manifests"
		"hold":
			return "holding: waiting for your call (G = carry on)"
		"fallback":
			return "falling back"
		"exfil":
			return "heading out"
	return ""


func _draw_wheel() -> void:
	var n := SHOUTS.size()
	var r_in := 14.0
	var r_out := 84.0                # 13 shouts since A3
	hud.draw_circle(wheel_c, r_out + 6.0, Color(0, 0, 0, 0.55))
	for i in n:
		var a0 := -PI * 0.5 + (i - 0.5) * TAU / n
		var a1 := a0 + TAU / n
		var mid := (a0 + a1) * 0.5
		var c := Color(1, 0.3, 0.85) if i == wheel_hover else Color(0.85, 0.9, 0.85)
		hud.draw_line(wheel_c + Vector2(cos(a0), sin(a0)) * r_in, wheel_c + Vector2(cos(a0), sin(a0)) * r_out, Color(1, 1, 1, 0.15))
		var lp := wheel_c + Vector2(cos(mid), sin(mid)) * (r_out - 18.0)
		var lab: String = SHOUTS[i]["label"]
		Pal.text(hud, lp - Vector2(lab.length() * 2.5, 4), lab, 8, c)
	Pal.text(hud, wheel_c - Vector2(20, 4), "SHOUT", 8, Color(1, 1, 1, 0.5))


func _draw_report() -> void:
	var w := hud.size.x
	var h := hud.size.y
	# face-lift (F8): the report is a sheet of ivory paper laid on the darkened fight, ink on paper, a stamp
	hud.draw_rect(Rect2(Vector2.ZERO, hud.size), Color(Pal.NIGHT, 0.72))
	var rw := minf(w - 60.0, 520.0)
	var r := Rect2(Vector2((w - rw) * 0.5, 22), Vector2(rw, h - 40))
	hud.draw_rect(Rect2(r.position + Vector2(4, 5), r.size), Color(0, 0, 0, 0.45))
	hud.draw_rect(r, Pal.IVORY)
	hud.draw_rect(Rect2(r.position, Vector2(r.size.x, 3)), INK_HEAD)
	var good := outcome == "success"
	Pal.text(hud, r.position + Vector2(12, 10), "OP REPORT", 7, INK_DIM)
	Pal.text(hud, r.position + Vector2(12, 19), _leave_headline().to_upper(), 12, INK, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 120)
	Pal.text(hud, r.position + Vector2(12, 35), "%s   elapsed %s" % [data.get("name", ""), _elapsed()], 8, INK_DIM)
	var stamp_c := Color(0.3, 0.55, 0.35) if good else Pal.SIGNAL
	var sr := Rect2(r.position + Vector2(r.size.x - 98, 12), Vector2(86, 26))
	hud.draw_rect(sr, Color(stamp_c, 0.85), false, 2.0)
	Pal.text(hud, sr.position + Vector2(0, 6), "DONE" if good else "FAILED", 12, stamp_c, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x)
	# your people: a card each, with their face (greyed if they didn't come home)
	var cw := minf(120.0, (r.size.x - 20 - (squad.size() - 1) * 6) / maxf(1, squad.size()))
	for i in squad.size():
		var a = squad[i]
		var cr := Rect2(r.position + Vector2(12 + i * (cw + 6), 50), Vector2(cw, 62))
		hud.draw_rect(cr, Color(0.0, 0.0, 0.0, 0.06))
		hud.draw_rect(cr, Pal.SIGNAL if a.state == "dead" else Color(INK, 0.35), false, 1.0)
		Face.draw(hud, Rect2(cr.position + Vector2(4, 4), Vector2(30, 34)), str(a.get_meta("face", a.fighter_name)), str(a.get_meta("head", "helmet")), a.state == "dead")
		Pal.text(hud, cr.position + Vector2(38, 4), _first(a).to_upper(), 9, INK, HORIZONTAL_ALIGNMENT_LEFT, cw - 40)
		var sw: Array = _state_word(a)
		Pal.text(hud, cr.position + Vector2(38, 16), "KIA" if a.state == "dead" else ("HOME" if a.state == "ok" else sw[0]), 8, Pal.SIGNAL if a.state != "ok" else Color(0.3, 0.55, 0.35))
		Pal.text(hud, cr.position + Vector2(38, 27), str(a.role), 8, INK_DIM)
		Pal.text(hud, cr.position + Vector2(4, 42), "shots %d  hits %d" % [a.shots, a.hits], 8, INK_DIM, HORIZONTAL_ALIGNMENT_LEFT, cw - 8)
		Pal.text(hud, cr.position + Vector2(4, 51), "meds left %d" % a.meds, 8, INK_DIM)
	var y := r.position.y + 122
	var tally := {"dead": 0, "down": 0, "cuffed": 0, "surrendered": 0, "fled": 0, "ok": 0}
	for e in enemies:
		tally[e.state] = int(tally.get(e.state, 0)) + 1
	Pal.text(hud, Vector2(r.position.x + 10, y), "THEM: %d dead, %d down, %d zip-tied, %d gave up, %d ran, %d still standing" % [tally["dead"], tally["down"], tally["cuffed"], tally["surrendered"], tally["fled"], tally["ok"]], 8, INK)
	y += 12
	if squads:
		for l in squads.summary().slice(0, 4):          # A2: who they were and who led them
			Pal.text(hud, Vector2(r.position.x + 18, y), str(l), 8, INK_DIM, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 30)
			y += 10
	if rescue:
		Pal.text(hud, Vector2(r.position.x + 10, y), "OUT OF THE CELLS: %d of %d" % [rescue.out_ids(outcome).size(), rescue.prisoners.size()], 8, INK_HEAD)
		y += 10
		for l in rescue.report_lines(outcome).slice(0, 5):          # A5: each of them by name
			Pal.text(hud, Vector2(r.position.x + 18, y), str(l), 8, INK_DIM, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 30)
			y += 10
	if sab and sab.get("reel") != null:
		Pal.text(hud, Vector2(r.position.x + 10, y), "THE REEL: %d points" % int(sab.score), 8, INK_HEAD)
		y += 10
		var big: Array = (sab.reel as Array).duplicate()
		big.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absi(int(a["points"])) > absi(int(b["points"])))
		for s in big.slice(0, 7):          # A4: the shots that mattered most
			Pal.text(hud, Vector2(r.position.x + 18, y), "%+d  %s  (%s)" % [int(s["points"]), str(s["what"]), {"camera": "our camera", "phones": "the crowd's phones", "lost": "nobody filmed it"}.get(str(s["how"]), "")], 8, INK_DIM, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 30)
			y += 10
	if kit:
		for l in kit.summary():         # A3: what we threw
			Pal.text(hud, Vector2(r.position.x + 18, y), str(l), 8, INK_DIM, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 30)
			y += 10
	y += 4
	if not civilians.is_empty():
		var hurt: int = civ.hurt.filter(func(c) -> bool: return not c.has_meta("prisoner")).size()
		var fled: int = civilians.filter(func(c) -> bool: return c.state == "fled").size()
		var held_n: int = civilians.filter(func(c) -> bool: return c.has_meta("prisoner")).size()
		Pal.text(hud, Vector2(r.position.x + 10, y), "THE PEOPLE THERE: %d hurt by stray rounds, %d ran, %d hid it out%s" % [hurt, fled, maxi(0, civilians.size() - fled - hurt - held_n), "  (the district will remember)" if hurt > 0 else ""], 8, Pal.SIGNAL if hurt > 0 else INK)
		y += 16
	Pal.text(hud, Vector2(r.position.x + 10, y), "YOUR SHOUTS", 8, INK_HEAD)
	y += 11
	for s in shout_log.slice(maxi(0, shout_log.size() - 7)):
		Pal.text(hud, Vector2(r.position.x + 10, y), "%s  %s" % [_clock(s["t"]), s["text"]], 8, INK, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20)
		y += 10
	if shout_log.is_empty():
		Pal.text(hud, Vector2(r.position.x + 10, y), "(none: they ran it on their own)", 8, INK_DIM)
	_restart_r = Rect2(r.end - Vector2(196, 24), Vector2(90, 16))
	_title_r = Rect2(r.end - Vector2(100, 24), Vector2(90, 16))
	for b in [[_restart_r, "Run it again", false], [_title_r, "Back home" if from_garage else "Title", true]]:
		var br: Rect2 = b[0]
		var hot: bool = br.has_point(hud.get_local_mouse_position())
		hud.draw_rect(br, Color(Pal.COPPER, 1.0 if hot else 0.9) if b[2] else Color(INK, 0.1 if hot else 0.0))
		hud.draw_rect(br, Color(INK, 0.6), false, 1.0)
		Pal.text(hud, br.position + Vector2(0, 3), b[1], 8, Pal.NIGHT if b[2] else INK, HORIZONTAL_ALIGNMENT_CENTER, br.size.x)


## The plan on the board: the depot's blueprint comes with the hack (the Jobs app). Run from the title
## screen (no save), it's there for testing.
func _have_blueprint() -> bool:
	if game == null or game.state == null:
		return true
	return (game.state.os.get("jobs_done", []) as Array).has("freight_depot")


## Hacked cameras see too: anyone in a camera's view gets marked for the team (and the board).
func _cctv_spot() -> void:
	for f in feeds:
		if f["kind"] != "cctv":
			continue
		var cam: Node3D = f["cam"]
		var fwd := -cam.global_basis.z
		for e in enemies:
			if e.state != "ok":
				continue
			var to: Vector3 = e.chest_pos() - cam.global_position
			if to.length() < 16.0 and to.normalized().dot(fwd) > 0.8 and level.clear_line(cam.global_position, e.chest_pos()):
				e.set_meta("seen_t", sq._t)
				e.set_meta("seen_pos", e.global_position)


func _draw_objection() -> void:
	var o: Dictionary = sq.objection
	if o.is_empty() or sq._t - float(o["t"]) > 12.0:
		return
	var w := hud.size.x
	var by = o["by"]
	var t1 := "%s OBJECTS: %s" % [_first(by).to_upper(), o["reason"]]
	var t2 := "[B] their way: %s      [same order again] do it anyway" % o["suggest_label"]
	var bw := maxf(t1.length(), t2.length()) * 5.0 + 12.0
	var r := Rect2(Vector2((w - bw) * 0.5, 52), Vector2(bw, 26))
	hud.draw_rect(r, Color(0.048, 0.063, 0.069, 0.88))
	hud.draw_rect(r, Color(1, 0.6, 0.2), false, 1.0)
	Pal.text(hud, r.position + Vector2(6, 3), t1, 8, Color(1, 0.8, 0.5))
	Pal.text(hud, r.position + Vector2(6, 14), t2, 8, Color(0.9, 0.9, 0.9))


## Who goes: your people in their kit when sent from the gear cage; the test squad otherwise.
var from_garage := false

func _squad_defs() -> Array:
	if game and game.state != null and game.has_meta("op_team"):
		from_garage = true
		var out: Array = []
		for pid in game.get_meta("op_team"):
			var p := Loadout.person(game.state, pid)
			if not p.is_empty() and p.get("alive", true):
				out.append(Loadout.to_fighter(game.state, p))
		if not out.is_empty():
			return out
	return data.get("squad", [])


## Free rig cells (plus hands and pockets): what this fighter can carry out.
func _carry_of(a) -> int:
	var p := Loadout.person(game.state, a.id)
	if p.is_empty():
		return 4
	var gs := Loadout.grid_size(game.state, p)
	var used := 0
	for e in p["grid"]:
		var c := Loadout.cells(e["gear"])
		used += c.x * c.y
	return maxi(0, gs.x * gs.y - used) + 2


## M4 V4: what a target hit brings home: the crates your people carried out, the people you cuffed, and what
## happens to the place (shut, more guards, burned), the street's mood, the group who wanted it.
func _target_results() -> Array:
	var st = game.state
	var notes: Array = []
	var got: Array = []
	for a in squad:
		if a.state == "dead":
			continue           # what the dead carried stays behind
		for c in a.get_meta("crates", []):
			for it in c["items"]:
				got.append(Targets.grant(st, it, str(target.get("name", ""))))
	if not got.is_empty():
		notes.append("Looted: " + ", ".join(PackedStringArray(got)) + ".")
	for c in level.loots:
		if c.get("good", false) and not c["done"] and int(target.get("know", 0)) >= 3:
			notes.append("The good crate (%s) stayed behind." % c["label"])
	# the people you cuffed, walked out (one per fighter still standing)
	var walkers := squad.filter(func(a) -> bool: return a.state == "ok").size()
	var prisoners: Array = []
	if outcome != "failed":
		for e in enemies:
			if e.state != "cuffed" or prisoners.size() >= walkers:
				continue
			var d: Dictionary = e.get_meta("def")
			var p: Dictionary = load("res://v2/sim/people_gen.gd").make(hash(str(d.get("name", "")) + str(target.get("id", ""))), "guard")
			p["name"] = str(d.get("name", p.get("name", "?"))).to_upper()
			p["kind"] = "official" if d.get("vip", false) else "guard"
			p["offense"] = "Worked at %s" % str(target.get("name", "")).capitalize()
			p["from_target"] = str(target.get("id", ""))
			prisoners.append(p)
	notes.append_array(Targets.bring_prisoners(st, prisoners))
	# burn it on the way out
	var burned := false
	if burn and outcome == "success" and int(st.supplies.get("charge", 0)) > 0:
		st.supplies["charge"] = int(st.supplies["charge"]) - 1
		burned = true
	var hurt := civilians.filter(func(c) -> bool: return c.state in ["dead", "down"] and not c.has_meta("prisoner")).size()
	var res := {"outcome": outcome, "burned": burned, "civ_hurt": hurt}
	if sab:
		res.merge(sab.result())          # A1: what went off decides what the town gets
	if rescue:
		res["freed"] = rescue.out_ids(outcome)          # A5: who got out of the cells
		res["held_hit"] = rescue.prisoners.filter(func(c) -> bool: return c.state in ["dead", "down"]).map(func(c) -> int: return int(c.get_meta("prisoner")))
	res["officers"] = squads.results()    # A2: the men who led them: written down if they lived
	notes.append_array(Targets.after_hit(st, target, res))
	return notes


## Back to the garage with what happened: the dead, what got used, the loot, the night spent.
func _return_home() -> void:
	var st = game.state
	var results: Array = []
	for a in squad:
		var start_mags := int(a.st["mags"])
		var used_mags := maxi(0, start_mags - 1 - a.mags)
		var start_meds := int(a.st["meds"])
		results.append({"id": a.id, "state": a.state,
			"used": {"mags": used_mags, "meds": maxi(0, start_meds - a.meds), "flash": maxi(0, int(a.st["flash"]) - a.flashes), "charges": maxi(0, int(a.st["charges"]) - a.charges),
				"frags": maxi(0, int(a.st["frags"]) - a.frags), "smokes": maxi(0, int(a.st["smokes"]) - a.smokes),
				"paints": maxi(0, int(a.st["paints"]) - a.paints)}})
		if op:
			results[-1].merge(op.fighter_result(a))
		if a.state == "down" and outcome != "success" and a.global_position.distance_to(_start_pos()) > float(Content.get_file("rescue").get("left_dist", 8.0)):
			results[-1].merge({"left_behind": true, "did": str(target.get("district", "")), "op": str(target.get("name", data.get("name", "the op"))).capitalize()})
	var loot: Array = []
	var extra_loot: Array = []
	var loot_map := {"smg": "guard_smg", "carbine": "bureau_carbine", "pistol": "service_pistol", "lmg": "section_mg"}
	for a in squad:
		# a guard's gun taken mid-fight comes home in their hands, whatever the outcome
		if a.has_meta("swapped") and a.state != "dead":
			loot.append(str(a.get_meta("swapped")))
	for e in (enemies if outcome == "success" else []):          # you only strip the fallen if you held the field
		if e.has_meta("stripped"):
			continue
		if e.state in ["dead", "down", "cuffed", "surrendered"]:
			var left := int(e.get_meta("def").get("grenades", 0)) - int(e.get_meta("thrown", 0))
			if left > 0:
				st.supplies["frag"] = int(st.supplies.get("frag", 0)) + left        # A3: a grenadier's unthrown frags
				extra_loot.append("%d frag grenade%s" % [left, "" if left == 1 else "s"])
			var wid: String = (e.get_meta("def") as Dictionary).get("gear", {}).get("weapon", "")
			if loot_map.has(wid):
				loot.append(loot_map[wid])
				if wid == "lmg":
					st.supplies["belt"] = int(st.supplies.get("belt", 0)) + 1          # A3: the gun comes with its belt
					extra_loot.append("an ammo belt")
				elif wid != "pistol":
					st.supplies["mag_30"] = int(st.supplies.get("mag_30", 0)) + 1
				else:
					st.supplies["mag_pistol"] = int(st.supplies.get("mag_pistol", 0)) + 1
	var notes := Loadout.apply_op(st, results, loot)
	for x in extra_loot:
		notes.append("Looted: %s" % x)
	if op:
		notes.append_array(op.results(outcome))
	if not target.is_empty():
		notes.append_array(_target_results())
	# coming home (D): who your meds helped, the files off the PCs, and the haul waiting under a garage lamp
	for a in squad:
		for t in a.treated:
			if str(t.get("by", "")) != "self" and str(t.get("by", "")) != "":
				notes.append("%s used %s on %s's %s." % [t["by"], t["item"], _first(a), a.part_name(str(t["part"]))])
	var haul: Array = []
	for n in notes:
		var s := str(n)
		if s.begins_with("Carried out") or s.begins_with("From the vault") or s.begins_with("Looted"):
			haul.append(s)
	for pf in sq.pc_files:
		st.items.append({"id": st.next_item_id, "name": "Files: %s" % pf, "type": "intel", "tag": "files",
			"worth": "Pulled off a depot PC. Sell it or read it.", "source": data.get("name", ""), "day": st.day, "stars": 0, "quality": 0.0, "hand": true, "perks": []})
		st.next_item_id += 1
		haul.append("Files off the %s (on the stick)." % pf)
	if not haul.is_empty() and outcome != "failed":
		st.flags["haul"] = {"title": "THE DOBREV CARTON" if target.is_empty() else "FROM %s" % str(target.get("name", "")).to_upper(), "lines": haul, "day": st.day}
	if sq.have_objective and op == null and target.is_empty():
		st.items.append({"id": st.next_item_id, "name": "Shipping manifests", "type": "intel", "tag": "plan",
			"worth": "Which trucks carry what, and when.", "source": data.get("name", ""), "day": st.day, "stars": 0, "quality": 0.0, "hand": true, "perks": []})
		st.next_item_id += 1
	if not target.is_empty() and str(Targets.kind(str(target["type"])).get("time", "night")) == "action":
		st.actions = maxi(0, int(st.actions) - 1)          # a small job: one night action, three hours
		st.minute = mini(st.end_minute, st.minute + 180)
	else:
		st.minute = st.end_minute          # an op takes the night
		st.actions = 0
	if cuffs0 < 99:
		st.supplies["cuffs"] = maxi(0, int(st.supplies.get("cuffs", 0)) - maxi(0, cuffs0 - sq.cuffs))
	game.remove_meta("op_team")
	game.remove_meta("fight_target")
	game.set_meta("op_notes", notes)
	game.autosave()
	game.goto("res://v2/garage.tscn")


## EYES: did you link this depot's cameras from the PC (the EYES program on a depot target)?
func _has_eyes() -> bool:
	if game == null or game.state == null:
		return true
	for id in game.state.os.get("cameras", []):
		if "depot" in str(id):
			return true
	return false


## The overview panel: the raised cutaway (or the HQ drone), what's been seen, the controls in its title.
func _draw_overview() -> void:
	var oi := _ov_img()
	hud.draw_rect(oi, Color(0, 0, 0))
	if overview:
		hud.draw_texture_rect(overview.texture(), oi, false)
		overview.draw_marks(hud, oi)
		if line:
			line.draw(hud, overview, oi, NAME_COL)
			_draw_line_extras(oi)
		if sab:
			sab.draw(hud, overview, oi)
		if rescue:
			rescue.draw(hud, overview, oi)
		if squads:
			squads.draw(hud, overview, oi)
		overview.draw_squad(hud, oi, NAME_COL, _main_actor())


## The leave card's answer (C5).
func _on_leave_chosen(id: String) -> void:
	match id:
		"stay":
			return
		"vault":
			leave_choice = "vault"
			shout_log.append({"t": t_op, "text": "YOU: STAY FOR THE VAULT"})
			if op:
				op.choose("plug")
		"freight":
			leave_choice = "freight" if leave_choice != "vault" else "vault"
			shout_log.append({"t": t_op, "text": "YOU: OUT WITH THE FREIGHT"})
			barks.append({"name": "YOU", "text": "That's enough. Out, with what we've got.", "t": 0.0, "col": Color(1, 1, 1)})
			if op:
				op.choose("leave")
			elif sab:
				if not sab.boomed:
					sab.abort()
					sq.bound_out(true)
				# after the blast the sabotage brain is already running everyone home
			else:
				sq.order("go", null, [], true)
		"everyone":
			leave_choice = "everyone"
			shout_log.append({"t": t_op, "text": "YOU: GET EVERYONE OUT NOW"})
			barks.append({"name": "YOU", "text": "Drop it. Everybody out, now!", "t": 0.0, "col": Color(1, 1, 1)})
			if op:
				op.choose("everyone")
			kit.smoke_cover()                # under fire: smoke between us and them first (A3)
			if rescue:
				rescue.abort()
			if sab:
				sab.abort()
				sq.bound_out(true)           # open ground: straight back to where we came in
			else:
				sq.order("fallback", null, [], true)
		"light":
			shout_log.append({"t": t_op, "text": "YOU: LIGHT WHAT'S ON"})
			barks.append({"name": "YOU", "text": "Light what you've got and get clear!", "t": 0.0, "col": Color(1, 1, 1)})
			if sab:
				sab.light_now()


## The headline of the report: the three ways out the game recognises.
func _leave_headline() -> String:
	if outcome == "failed":
		return "FAILED"
	match leave_choice:
		"vault":
			return "STAYED FOR THE VAULT"
		"everyone":
			return "GOT EVERYONE OUT" + ("" if sq.have_objective else "  (job not done)")
		_:
			if sab and sab.has_method("headline"):
				return sab.headline() + ("" if outcome == "success" else "  (and we got out)")
			if sab:
				return (str(data.get("objective", {}).get("done_line", "IT'S DOWN")) if sab.blown >= sab.need else ("ONLY DAMAGED" if sab.blown > 0 else "NOTHING WENT OFF")) + ("" if outcome == "success" else "  (and we got out)")
			if sq.vip_outcome != "":
				return ("WE HAVE THE DEPUTY" if sq.vip_outcome == "taken" else "THE DEPUTY IS DEAD") + ("" if outcome == "success" else "  (but we didn't get out clean)")
			if not target.is_empty():
				return "WE GOT WHAT WE CAME FOR" if outcome == "success" else "WE GOT OUT"
			return "OUT WITH THE FREIGHT" if op else ("THE MANIFESTS ARE OURS" if outcome == "success" else "WE GOT OUT")


# ------------------------------------------------------------------ the plan (M4 V2: pick the hour and the way in)

## What you picked on the plan screen (Game meta "fight_plan" = {hour, entry}) shapes the level before it's
## built: who is where at that hour, where you start, which doors a friend left open.
func _apply_plan(src: Dictionary) -> Dictionary:
	var d := src.duplicate(true)
	var pl: Dictionary = d["plan"]
	plan = (game.get_meta("fight_plan", {}) as Dictionary).duplicate() if game else {}
	var hour: String = plan.get("hour", str(pl["hours"][0]["id"]))
	var entry: String = plan.get("entry", str(pl["entries"][0]["id"]))
	plan = {"hour": hour, "entry": entry}
	for key in ["enemies", "civilians"]:
		var keep: Array = []
		for it in d.get(key, []):
			var hs: Array = it.get("hours", [])
			if not hs.is_empty() and not hs.has(hour):
				continue
			var at: Dictionary = it.get("at", {}).get(hour, {})
			for k in at:
				it[k] = at[k]
			keep.append(it)
		d[key] = keep
	for dr in d.get("doors", []):
		var dat: Dictionary = dr.get("at", {}).get(hour, {})
		for k in dat:
			dr[k] = dat[k]          # e.g. the front door is locked at night
	for h in pl["hours"]:
		if h["id"] == hour and h.has("daylight"):
			d["daylight"] = h["daylight"]
	for en_ in pl["entries"]:
		if en_["id"] == entry:
			d["start"] = {"pos": en_["pos"], "facing": 0.0}
			var cuts: Array = en_.get("cut", [])          # A1: a way in through the wire takes that fence piece out
			if not cuts.is_empty():
				d["cover"] = (d.get("cover", []) as Array).filter(func(c: Dictionary) -> bool: return not cuts.has(str(c.get("id", ""))))
			for dr in d["doors"]:
				if (en_.get("unlock", []) as Array).has(dr["id"]):
					dr["locked"] = false
	return d


# ------------------------------------------------------------------ the line: setting up and the plan pause (M4 V6.0)

## Which way the line faces at the start: what we came for, else where they are.
func _toward() -> Vector3:
	var ob: Array = data.get("objective", {}).get("pos", [])
	if ob.size() == 2:
		return Vector3(float(ob[0]), 0, float(ob[1]))
	var c := Vector3.ZERO
	for e in enemies:
		c += e.global_position
	return c / enemies.size() if not enemies.is_empty() else Vector3(0, 0, -10)


func _start_pos() -> Vector3:
	var sp: Array = data["start"]["pos"]
	return Vector3(float(sp[0]), 0, float(sp[1]))


## Overview mouse (UI units) -> the ground under it, or Vector3.INF.
func _ground_ui(mp: Vector2) -> Vector3:
	var oi := _ov_img()
	if overview == null or not oi.has_point(mp):
		return Vector3.INF
	return overview.ground_at((mp - oi.position) * Vector2(overview.vp.size) / oi.size)


## One of yours under the mouse on the overview (their feet), or null.
func _fighter_at(mp: Vector2):
	var oi := _ov_img()
	var sc := oi.size / Vector2(overview.vp.size)
	var best = null
	var bd := 10.0
	for a in squad:
		if a.state != "ok":
			continue
		var px: Vector2 = overview.to_px(a.global_position + Vector3(0, 0.3, 0))
		if px.x < 0:
			continue
		var d := (oi.position + px * sc).distance_to(mp)
		if d < bd:
			bd = d
			best = a
	return best


## True if it used the event.
func _line_input(e: InputEvent) -> bool:
	if line == null or overview == null or phase == "report":
		return false
	if _drag_kind == "" and ((orders and not orders.menu.is_empty()) or (leave and leave.has_method("is_open") and leave.is_open())):
		return false              # an open menu or the leave card gets the click first
	var mp := view.ui.get_local_mouse_position() as Vector2
	var oi := _ov_img()
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if phase == "deploy" and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			for b in _deploy_btns:
				if (b[0] as Rect2).has_point(mp):
					_deploy_button(str(b[1]))
					return true
		if _drag_kind != "":
			if mb.pressed and _drag_kind == "sector" and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
				line.widen(_drag_fighter, 0.08 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -0.08)
				return true
			var lmb := mb.button_index == MOUSE_BUTTON_LEFT and _drag_kind in ["move", "plan", "select"]
			var rmb := mb.button_index == MOUSE_BUTTON_RIGHT and _drag_kind == "sector"
			if not mb.pressed and (lmb or rmb):
				_end_drag(mp)
				return true
			return true
		if not mb.pressed or not oi.has_point(mp):
			return false
		var f = _fighter_at(mp)
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if f != null:
				_drag_fighter = f
				_drag_start = mp
				_drag_ground = Vector3.INF
				_drag_kind = "move" if phase == "deploy" else ("plan" if paused else "select")
				return true
			if phase == "deploy" and mark_mode:
				var g := _ground_ui(mp)
				if g != Vector3.INF:
					line.mark = g
					mark_mode = false
					_event("The mark is down: nobody fires until one of them reaches it.")
				return true
			return false
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if f != null:
				_drag_fighter = f
				_drag_start = mp
				_drag_kind = "sector"
				return true
			return phase == "deploy"          # no orders before it starts
	elif e is InputEventMouseMotion and _drag_kind != "":
		var g := _ground_ui(mp)
		if g != Vector3.INF:
			_drag_ground = g
			if _drag_kind == "move":
				_deploy_move(_drag_fighter, g)
			elif _drag_kind == "sector" and mp.distance_to(_drag_start) > 6.0:
				line.aim_sector(_drag_fighter, g)
		return true
	elif e is InputEventKey and e.pressed and not e.echo:
		var k: int = (e as InputEventKey).keycode
		if phase == "deploy" and (k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE):
			_deploy_go()
			return true
		if phase == "op" and k == KEY_F:
			if not line.firing:
				shout_log.append({"t": t_op, "text": "YOU: OPEN FIRE"})
				barks.append({"name": "YOU", "text": "Now! Fire!", "t": 0.0, "col": Color(1, 1, 1)})
			line.call_fire()
			return true
	return false


func _end_drag(mp: Vector2) -> void:
	var f = _drag_fighter
	var kind := _drag_kind
	_drag_kind = ""
	_drag_fighter = null
	if f == null or not is_instance_valid(f):
		return
	match kind:
		"select":
			if mp.distance_to(_drag_start) < 6.0:
				recipients = [] if recipients == [f] else [f]
		"plan":
			if _drag_ground != Vector3.INF and mp.distance_to(_drag_start) > 6.0 and level.walkable(_drag_ground):
				orders.plan(f, _drag_ground)
		"sector":
			if mp.distance_to(_drag_start) <= 6.0 and phase == "op":
				orders.open_menu(_drag_start)          # a plain right click on them: their orders
			elif mp.distance_to(_drag_start) > 6.0:
				shout_log.append({"t": t_op, "text": "YOU > %s: WATCH THAT WAY" % _first(f).to_upper()})


## Deploy: put them down where you drop them (inside the ring, on open floor).
func _deploy_move(f, g: Vector3) -> void:
	var c := _start_pos()
	var v := g - c
	v.y = 0.0
	if v.length() > DEPLOY_R:
		g = c + v.normalized() * DEPLOY_R
	g.y = 0.0
	if not level.walkable(g):
		return
	for o in squad:
		if o != f and o.global_position.distance_to(g) < 0.6:
			return
	var fwd := Vector3(-sin(f.sector_yaw), 0, -cos(f.sector_yaw))
	f.global_position = g
	line.aim_sector(f, g + fwd * 6.0)


func _deploy_button(id: String) -> void:
	if game:
		game.click()
	match id:
		"pairs":
			line.set_pairs(line.pair_scheme + 1)
		"go":
			_deploy_go()
		_:
			if Line.TRIGGERS.has(id):
				line.set_trigger(id)
				mark_mode = id == "mark"


func _deploy_go() -> void:
	if line.trigger == "mark" and not (line.mark is Vector3):
		line.set_trigger("call")
		_event("No mark was put down: holding fire until your call (F).")
	line.set_trigger(line.trigger)
	mark_mode = false
	phase = "op"
	paused = false
	if beats:
		_start_beat()          # the set-up was the first plan: GO runs the first beat
	for a in squad:
		a.set_meta("post", a.global_position)
	if not sq.auto:
		sq.task = {"type": "hold"}
	shout_log.append({"t": t_op, "text": "YOU: GO. %s." % Line.TRIGGER_LABEL[line.trigger].capitalize()})
	_event("GO. %s." % ("Fire at will" if line.trigger == "free" else "Holding fire " + Line.TRIGGER_LABEL[line.trigger].to_lower()))


## The deploy ring, planned moves, the drag in progress.
func _draw_line_extras(oi: Rect2) -> void:
	var sc := oi.size / Vector2(overview.vp.size)
	var to := func(p: Vector3) -> Vector2:
		var px: Vector2 = overview.to_px(p)
		return Vector2(-9999, -9999) if px.x < 0 else oi.position + px * sc
	if phase == "deploy":
		var c := _start_pos()
		var ring := PackedVector2Array()
		for k in 41:
			var ang := TAU * k / 40.0
			ring.append(to.call(c + Vector3(cos(ang), 0.05, sin(ang)) * DEPLOY_R))
		if not Array(ring).any(func(p: Vector2) -> bool: return p.x < -9000):
			for k in range(0, 40, 2):
				hud.draw_line(ring[k], ring[k + 1], Color(0.95, 0.85, 0.6, 0.7), 1.0)
	if orders:
		for f in orders.plans:
			if not is_instance_valid(f) or f.state != "ok":
				continue
			var a: Vector2 = to.call(f.global_position + Vector3(0, 0.1, 0))
			var b: Vector2 = to.call((orders.plans[f] as Vector3) + Vector3(0, 0.1, 0))
			if a.x > -9000 and b.x > -9000:
				var col: Color = NAME_COL[squad.find(f) % NAME_COL.size()]
				hud.draw_dashed_line(a, b, col, 1.5, 4.0)
				hud.draw_circle(b, 4.0, col)
	if _drag_kind == "plan" and _drag_fighter != null and _drag_ground != Vector3.INF:
		var a2: Vector2 = to.call(_drag_fighter.global_position + Vector3(0, 0.1, 0))
		var b2: Vector2 = to.call(_drag_ground + Vector3(0, 0.1, 0))
		if a2.x > -9000 and b2.x > -9000:
			hud.draw_dashed_line(a2, b2, Color(1, 1, 1, 0.8), 1.0, 3.0)
	if not line.firing and phase == "op":
		Pal.text(hud, oi.position + Vector2(6, oi.size.y - 30), "HOLDING FIRE %s" % Line.TRIGGER_LABEL[line.trigger].replace("UNTIL", "until").to_upper(), 9, UI_AMBER)


## The set-up panel along the bottom of the overview.
func _draw_deploy(oi: Rect2) -> void:
	_deploy_btns.clear()
	var r := Rect2(oi.position + Vector2(4, oi.size.y - 52), Vector2(oi.size.x - 8, 48))
	hud.draw_rect(r, Color(0.06, 0.07, 0.07, 0.93))
	hud.draw_rect(r, UI_AMBER, false, 1.0)
	Pal.text(hud, r.position + Vector2(6, 3), "SET UP", 8, UI_AMBER)
	Pal.text(hud, r.position + Vector2(44, 3), "drag them inside the ring   right-drag one: the way they watch", 7, UI_DIM, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 50)
	var mp := hud.get_local_mouse_position()
	var y := r.position.y + 14
	Pal.text(hud, Vector2(r.position.x + 6, y + 2), "FIRE", 7, UI_TEAL)
	var x := r.position.x + 44
	for t in Line.TRIGGERS:
		var label: String = Line.TRIGGER_SHORT[t]
		var bw := label.length() * 4.6 + 8.0
		var br := Rect2(Vector2(x, y), Vector2(bw, 12))
		var on: bool = line.trigger == t
		hud.draw_rect(br, Color(UI_AMBER, 0.3 if on else (0.14 if br.has_point(mp) else 0.04)))
		hud.draw_rect(br, UI_AMBER if on else Color(UI_LINE, 0.5), false, 1.0)
		Pal.text(hud, br.position + Vector2(0, 2), label, 7, UI_TEXT, HORIZONTAL_ALIGNMENT_CENTER, bw)
		_deploy_btns.append([br, t])
		x += bw + 4
	if mark_mode:
		Pal.text(hud, Vector2(x + 2, y + 2), "click the map for the mark", 7, Color(1.0, 0.45, 0.35))
	y += 16
	Pal.text(hud, Vector2(r.position.x + 6, y + 2), "PAIRS", 7, UI_TEAL)
	var pt: String = line.pairs_text(_first)
	Pal.text(hud, Vector2(r.position.x + 44, y + 2), pt, 7, UI_TEXT)
	var cr := Rect2(Vector2(r.position.x + 50 + pt.length() * 4.6, y), Vector2(46, 12))
	hud.draw_rect(cr, Color(UI_AMBER, 0.14 if cr.has_point(mp) else 0.04))
	hud.draw_rect(cr, Color(UI_LINE, 0.5), false, 1.0)
	Pal.text(hud, cr.position + Vector2(0, 2), "CHANGE", 7, UI_TEXT, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
	_deploy_btns.append([cr, "pairs"])
	var gr := Rect2(Vector2(r.end.x - 74, r.end.y - 20), Vector2(68, 16))
	hud.draw_rect(gr, Color(0.78, 0.45, 0.2).lightened(0.15 if gr.has_point(mp) else 0.0))
	Pal.text(hud, gr.position + Vector2(0, 3), "GO (Enter)", 8, UI_TEXT, HORIZONTAL_ALIGNMENT_CENTER, gr.size.x)
	_deploy_btns.append([gr, "go"])
	if line.gaps().size() > 0:
		Pal.text(hud, Vector2(r.position.x + 6, r.end.y - 10), "red on the ring = nobody watches that way: they will find it", 7, Color(1.0, 0.45, 0.35))


# ------------------------------------------------------------------ the face-lift: beats, intent, feedback (docs/FACELIFT.md)

## Into the Breach's lesson: show what they're about to do. While you plan, every guard you can see draws a red
## line to the one of yours he's aiming at (or a short cone the way he's facing).
func _draw_intent() -> void:
	if phase != "op" or overview == null:
		return
	var oi := _ov_img()
	var sc := oi.size / Vector2(overview.vp.size)
	var strong := beats and paused
	for e in enemies:
		if e.state != "ok" or not overview.seen(e):
			continue
		var ep: Vector2 = overview.to_px(e.global_position + Vector3(0, 1.2, 0))
		if ep.x < 0:
			continue
		var a := oi.position + ep * sc
		hud.draw_arc(oi.position + overview.to_px(e.global_position) * sc, 6.0, 0, TAU, 16, Color(UI_RED, 0.9), 1.5)
		var tgt = e.target
		if tgt != null and is_instance_valid(tgt) and tgt.team == "us" and tgt.alive():
			var tp: Vector2 = overview.to_px(tgt.global_position + Vector3(0, 1.2, 0))
			if tp.x >= 0:
				var b := oi.position + tp * sc
				var n := int(a.distance_to(b) / 6.0)
				for k in n:
					if k % 2 == 0:
						hud.draw_line(a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n), Color(UI_RED, 0.85 if strong else 0.45), 1.5 if strong else 1.0)
				if strong:
					var tag := "%s AIMS AT %s" % ["SOLDIER" if str(e.get_meta("def", {}).get("force", "")) == "army" else "GUARD", _first(tgt).to_upper()]
					Pal.text(hud, a + Vector2(8, -12), tag, 6, UI_RED)
		elif strong:
			var fwd := Vector3(-sin(e.rotation.y), 0, -cos(e.rotation.y))
			var f2: Vector2 = overview.to_px(e.global_position + fwd * 3.0 + Vector3(0, 1.2, 0))
			if f2.x >= 0:
				hud.draw_line(a, oi.position + f2 * sc, Color(UI_RED, 0.5), 1.0)


## Words that pop up where things happen (HIT, DOWN, a kill) and float away: the fight's "juice".
func _floater(at: Vector3, text: String, col: Color, big := false) -> void:
	floaters.append({"pos": at, "text": text, "col": col, "t": 0.0, "big": big})
	if floaters.size() > 24:
		floaters.pop_front()


func _draw_floaters() -> void:
	if overview == null:
		return
	var oi := _ov_img()
	var sc := oi.size / Vector2(overview.vp.size)
	for f in floaters:
		var k := float(f["t"]) / 1.4
		var px: Vector2 = overview.to_px((f["pos"] as Vector3) + Vector3(0, 2.0 + k * 1.2, 0))
		if px.x < 0:
			continue
		var p := oi.position + px * sc
		var al := clampf(1.0 - (k - 0.6) / 0.4, 0.0, 1.0)
		var pop := 1.0 + maxf(0.0, 0.35 - float(f["t"])) * 1.6          # starts big, settles
		var sz := int(round((10.0 if f["big"] else 8.0) * pop))
		var tw := str(f["text"]).length() * sz * 0.62
		Pal.text(hud, p + Vector2(-tw * 0.5 + 1, 1), f["text"], sz, Color(0, 0, 0, al * 0.8))
		Pal.text(hud, p - Vector2(tw * 0.5, 0), f["text"], sz, Color(f["col"], al))


## A red edge on the screen when one of ours is hit; white when something blows.
func _draw_flash() -> void:
	var k := clampf(1.0 - (t_real - flash_t) / 0.45, 0.0, 1.0)
	if k <= 0.0:
		return
	var w := hud.size.x
	var h := hud.size.y
	var c := Color(flash_col, 0.35 * k)
	for i in 6:
		var d := float(i) * 3.0
		var cc := Color(c, c.a * (1.0 - i / 6.0))
		hud.draw_rect(Rect2(d, d, w - d * 2, h - d * 2), cc, false, 3.0)


func _flash(col: Color) -> void:
	flash_t = t_real
	flash_col = col


## The beat ends: freeze, and pin a line over each of yours saying what happened to them.
func _end_beat() -> void:
	overview.follow = true
	paused = true
	beat_n += 1
	beat_notes.clear()
	for a in squad:
		var was: Dictionary = beat_start.get(a, {})
		var bits: Array = []
		if a.state == "dead" and str(was.get("state", "")) != "dead":
			bits.append("KILLED")
		elif a.state == "down" and str(was.get("state", "")) != "down":
			bits.append("DOWN")
		elif int(a.wounds) > int(was.get("wounds", 0)) and not a.wound_parts.is_empty():
			bits.append("HIT: " + a.part_name(str(a.wound_parts[-1])).to_upper())
		var downs := int(a.get_meta("downs", 0)) - int(was.get("downs", 0))
		if downs > 0:
			bits.append("%d DOWN" % downs if downs > 1 else "GOT ONE")
		elif a.shots > int(was.get("shots", 0)):
			bits.append("FIRING")
		if a.reloading > 0.0:
			bits.append("RELOADING")
		beat_notes[a] = " - ".join(PackedStringArray(bits))
	if game:
		game.sfx.play("switch_002", 0.8, -12.0)


func _start_beat() -> void:
	overview.follow = true
	paused = false
	beat_t = 0.0
	go_pressed = t_real
	beat_start.clear()
	for a in squad:
		beat_start[a] = {"state": a.state, "wounds": a.wounds, "shots": a.shots, "downs": int(a.get_meta("downs", 0))}
	if orders:
		orders.flush_plans()          # every move you planned goes at once
	if game:
		game.sfx.play("switch_002", 1.3, -8.0)


## The face-lift's buttons over the world (cards, GO, camera chips): handled before anything on the map.
## The bottom cards, GO and the PiP take clicks only when no menu, leave card, board or wheel is open.
func _hud_free() -> bool:
	if leave and leave.is_open():
		return false
	if orders and not orders.menu.is_empty():
		return false
	if wheel_open or (board and board.visible):
		return false
	return true


func _hud_click(mp: Vector2) -> bool:
	if phase == "op" and _go_rect().has_point(mp):
		if beats:
			if paused:
				_start_beat()
			else:
				_end_beat()
		else:
			paused = not paused
		return true
	for i in squad.size():
		if _squad_row(i).has_point(mp):
			var a = squad[i]
			recipients = [] if recipients == [a] else [a]
			for k in feeds.size():
				if feeds[k]["kind"] == "helmet" and feeds[k]["actor"] == a:
					main_i = k
			pip_until = t_real + 5.0
			if game:
				game.sfx.play("switch_002", 1.0 + i * 0.05, -10.0)
			return true
	if phase == "op":
		var cams := _cctv_feeds()
		for j in cams.size():
			if _cam_row(j).has_point(mp):
				main_i = cams[j]
				pip_pinned = true
				return true
		var pip_head := Rect2(_map_rect().position, Vector2(_map_rect().size.x, 14))
		if pip_shown() and pip_head.has_point(mp) and pending < 0:     # the title strip pins it; the picture itself is for looking     # a waiting shout aims on the PiP instead
			pip_pinned = not pip_pinned
			if not pip_pinned:
				pip_until = -1.0
			return true
	return false
