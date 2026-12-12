extends Control
## The main game scene: the garage hub, walked in first person (docs/CONNECTED_LOOP.md section 7).
## WASD + mouse look, the centre dot picks a station within reach, left click or E uses it (the view glides in and
## the station's screen opens), Esc or right-click steps back, Esc while walking pauses. The TONIGHT board hangs
## by the roller door (v2/world/garage_boards.gd): aim at a card and press E to be turned to that station.
## Every station has its status sign beside it. The day runs on hours.

const Kit := preload("res://v2/ui/kit.gd")
const Pal := preload("res://v2/ui/pal.gd")
const Menus := preload("res://v2/ui/menus.gd")
const Overlays := preload("res://v2/ui/overlays.gd")
const PixelView := preload("res://v2/ui/pixel_view.gd")
const GarageWorld := preload("res://v2/world/garage_world.gd")
const Hud := preload("res://v2/ui/hud.gd")
const Hands := preload("res://v2/ui/hands.gd")
const DebugPanel := preload("res://v2/ui/debug_panel.gd")
const Tonight := preload("res://v2/sim/tonight.gd")
const GameState := preload("res://v2/sim/game_state.gd")
const Content := preload("res://v2/sim/content.gd")

const SCREENS := {
	"pc": preload("res://v2/stations/pc.gd"), "box": preload("res://v2/stations/box.gd"),
	"phone": preload("res://v2/stations/phone.gd"), "bench": preload("res://v2/stations/bench.gd"),
	"corkboard": preload("res://v2/stations/corkboard.gd"), "clipboard": preload("res://v2/stations/clipboard.gd"),
	"warroom": preload("res://v2/stations/warroom.gd"), "outside": preload("res://v2/stations/outside.gd"),
	"sleep": preload("res://v2/stations/sleep.gd"), "stash": preload("res://v2/stations/stash.gd"),
	"cage": preload("res://v2/stations/cage.gd"),
	"interrogation": preload("res://v2/stations/interrogation.gd"),
	"board": preload("res://v2/stations/board.gd"),
	"haul": preload("res://v2/stations/haul.gd"),
}

var game: Node
var view
var world
var hud
var hands
var debug_panel
var screen: Control            # the open station screen, or null
var _catcher: Control
var _stations_layer: Control
var _overlay_layer: Control
var _pending := ""             # station id waiting for the lean to finish
var _alarm := false
var _card := -1                # the TONIGHT card under the centre dot, or -1
var _t := 0.0


func _ready() -> void:
	game = get_node("/root/Game")
	if game.state == null:     # running this scene directly from the editor
		game.state = GameState.new_game(randi())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view = PixelView.new()
	add_child(view)
	world = GarageWorld.new()
	view.vp.add_child(world)
	world.setup()
	world.lean_finished.connect(_on_lean_finished)
	world.refresh_stages(game.state)
	var ui: Control = view.ui
	_catcher = Control.new()
	_catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	_catcher.gui_input.connect(_on_catcher_input)
	ui.add_child(_catcher)
	hands = Hands.new()
	ui.add_child(hands)
	hud = Hud.new()
	hud.game = game
	ui.add_child(hud)
	_stations_layer = Control.new()
	_stations_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stations_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_stations_layer)
	debug_panel = DebugPanel.new()
	ui.add_child(debug_panel)
	debug_panel.setup(self)
	debug_panel.visible = false
	_overlay_layer = Control.new()
	_overlay_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_overlay_layer)
	game.settings_changed.connect(_apply_settings)
	_apply_settings()
	game.ambience.volume_db = -12.0
	if game.has_meta("op_notes"):
		world.place([0.2, 2.3, 0.0], [0.85, 3.75, 0.4])      # back in through the roller door, facing what you brought home
		var notes: Array = game.get_meta("op_notes")
		game.remove_meta("op_notes")
		var txt := "You're back. The night is gone.
" + "
".join(PackedStringArray(notes))
		var after := func() -> void:
			if game.state.flags.has("prisoner"):
				open_station("prisoner")
		Menus.message.call_deferred(_overlay_layer, game, txt, after, "AFTER THE OP")
	refresh()
	if not game.state.morning_seen:
		Overlays.day_card(_overlay_layer, game, func() -> void: game.state.morning_seen = true)


func _apply_settings() -> void:
	world.base_fov = float(game.settings.get_v("fov"))
	world.look_sensitivity = float(game.settings.get_v("sensitivity"))
	hud.show_hints = bool(game.settings.get_v("hints"))


# ------------------------------------------------------------------ state shortcuts

func refresh() -> void:
	world.boards.refresh(game.state)
	world.show_prop("haul", game.state.flags.has("haul"))      # the carton under the lamp (D)
	hud.compact = screen != null
	if screen:
		hud.hint_line = "Esc or right-click: step back"
	elif game.state.hours_left() <= 0.01:
		hud.hint_line = "It's late. Go inside and sleep (the house door, where you came in)."
	elif world.marked != "":
		hud.hint_line = "Click the glowing %s." % str(Content.station(world.marked).get("name", "")).to_lower()
	else:
		hud.hint_line = "What's next: the TONIGHT board by the roller door.   Click: use   Q/E or A/D: turn   Wheel: zoom   Esc: pause"


func toast(s: String) -> void:
	hud.toast(s)


func shake(amount: float) -> void:
	if game.settings.get_v("shake"):
		world.shake(amount)


## Spend hours on an action. Says no (and why) if there isn't enough night left.
func spend(hours: float) -> bool:
	if hours <= 0.0:
		return true
	if not game.state.can_spend(hours):
		game.deny()
		toast("No night actions left. Small things are still free; go to bed when you're done.")
		return false
	game.state.spend(hours)
	refresh()
	return true


func _overlay_open() -> bool:
	for c in _overlay_layer.get_children():
		if not c.is_queued_for_deletion():
			return true
	return false


# ------------------------------------------------------------------ input

## Walking: the mouse is captured and turns the view; the centre dot picks.
func _walking() -> bool:
	return screen == null and not _overlay_open() and not debug_panel.visible and _pending == ""


func _input(event: InputEvent) -> void:
	if world.diorama:
		_diorama_input(event)
		return
	if not _walking() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		world.look(event.relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			use()
		get_viewport().set_input_as_handled()


## Face-lift F5: the diorama. The mouse points, a click uses, Q/E turn the model, the wheel zooms.
func _diorama_input(event: InputEvent) -> void:
	if not _walking():
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and world.hovered != "":
			use()
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			world.zoom_view(0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			world.zoom_view(1.1)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_Q:
			world.turn_view(-1)
		elif event.physical_keycode == KEY_E:
			world.turn_view(1)               # E turns, as in fights; a click uses
			get_viewport().set_input_as_handled()


func _mouse_3d() -> Vector2:
	var mp := view.ui.get_local_mouse_position() as Vector2
	return PixelView.to_3d(view.ui, world.camera, mp)


func _on_catcher_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_back()


## Use what the centre dot is on. On a TONIGHT card: turn to that card's station instead.
func use() -> void:
	if screen != null or world.is_moving() or world.hovered == "":
		return
	hands.reach(hud.size * 0.5)
	if world.hovered == "board" and _card >= 0 and _card < world.boards.board_cards.size():
		guide(str(world.boards.board_cards[_card]["go"]))
		return
	open_station(world.hovered)


func _hover(id: String) -> void:
	if id != world.hovered and id != "":
		game.hover()
	world.set_hover(id)
	hud.dot_on = id != ""
	if id == "":
		hud.hover_title = ""
		return
	var s := Content.station(id)
	hud.hover_title = s.get("name", id)
	hud.hover_hint = s.get("hint", "") + "   [E]"
	hud.hover_sign = Tonight.signs(game.state, id)
	if not game.state.is_unlocked(s):
		hud.hover_cost = "LOCKED"
	elif float(s.get("hours", 0.0)) > 0.0:
		hud.hover_cost = "%sh" % str(s["hours"])
	else:
		hud.hover_cost = ""


## On the TONIGHT board: which card the dot is on; the tag says what E does.
func _hover_card() -> void:
	var c := -1
	if world.hovered == "board":
		c = world.boards.card_at(world.aim_point)
	if c != _card:
		_card = c
		world.boards.set_board_hover(c)
		if c >= 0:
			game.hover()
	if world.hovered != "board":
		return
	hud.hover_sign = []
	if _card >= 0 and _card < world.boards.board_cards.size():
		var card: Dictionary = world.boards.board_cards[_card]
		hud.hover_title = "TONIGHT: " + str(card["title"])
		hud.hover_hint = "%s   [E] show me" % str(Content.station(str(card["go"])).get("name", ""))
	elif _card == -2:
		var bu: Dictionary = Tonight.bureau(game.state)
		hud.hover_title = "BUREAU: " + str(bu["clock"]).replace("KRALL: ", "KRALL ")
		hud.hover_hint = str(bu["note"]) if str(bu["note"]) != "" else "Nothing on you. Yet."
	else:
		hud.hover_hint = "Aim at a card and press E. Or E here: read it close."


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("v2_debug"):
		debug_panel.visible = not debug_panel.visible
		game.click()
	elif event.is_action_pressed("v2_quicksave"):
		quicksave()
	elif event.is_action_pressed("v2_pause"):
		_back(true)
	elif _overlay_open():
		return
	elif event.is_action_pressed("v2_back") and screen:
		_back()
	elif screen == null and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_E and _walking() and not world.diorama:
			use()
		elif event.physical_keycode == KEY_P and game.state.flags.has("prisoner"):
			open_station("prisoner")


## A TONIGHT card: turn the view to that station and make it glow until you use it.
func guide(id: String) -> void:
	var s := Content.station(id)
	if s.is_empty():
		return
	world.guide_to(id)
	toast("%s: it's glowing. Click it." % s.get("name", id))
	game.sfx.play("tick_004", 0.6, -12.0)
	refresh()


## Esc / right-click: close the top overlay, then the station's inner window, then the station, then pause.
func _back(from_esc := false) -> void:
	if Menus.back_top(_overlay_layer):
		return
	if screen:
		if screen.has_method("back") and screen.back():
			return
		close_station()
		return
	if from_esc:
		Overlays.pause(_overlay_layer, game, self)


# ------------------------------------------------------------------ stations

func open_station(id: String) -> void:
	var s := Content.station(id)
	if s.is_empty():
		return
	_hover("")
	hands.set_shown(false)
	world.lean(id)
	_pending = id
	game.sfx.play("tick_004", 0.5, -10.0)
	if s.has("touch"):
		game.sfx.play(str(s["touch"]), randf_range(0.95, 1.05), -12.0)    # a knock on wood or metal as you reach in


func _on_lean_finished() -> void:
	if _pending == "":
		return
	var id := _pending
	_pending = ""
	_show_screen(Content.station(id))


func _show_screen(s: Dictionary) -> void:
	if screen:
		screen.queue_free()
	var script: Script = SCREENS.get(s.get("screen", ""))
	if script == null:
		return
	screen = script.new()
	_stations_layer.add_child(screen)
	screen.size = _stations_layer.size
	screen.setup(self, s)
	refresh()


## Open a screen without leaning (e.g. the war room from the PC).
func open_screen(screen_id: String) -> void:
	for s in Content.stations().get("stations", []):
		if s.get("screen", "") == screen_id:
			_show_screen(s)
			return


func close_station() -> void:
	if screen:
		screen.queue_free()
		screen = null
	_pending = ""
	world.unlean()
	world.refresh_stages(game.state)
	hands.set_shown(true)
	game.sfx.play("close_001", 0.8, -12.0)
	refresh()


# ------------------------------------------------------------------ the day

func sleep() -> void:
	if screen:
		screen.queue_free()
		screen = null
	world.unlean()
	hands.set_shown(true)
	var lines: Array = []
	var saved := [false]
	game.blink(func() -> void:
		lines.append_array(game.state.end_day())
		saved[0] = game.autosave()
		refresh(), 0.4)
	await get_tree().create_timer(0.45).timeout
	game.sfx.play("close_001", 0.5, -6.0)
	Overlays.ledger(_overlay_layer, game, lines, saved[0], func() -> void:
		Overlays.day_card(_overlay_layer, game, func() -> void: game.state.morning_seen = true))


func quicksave() -> void:
	var ok: bool = game.save_slot("auto")
	toast("Quicksaved." if ok else "Quicksave failed.")
	game.sfx.play("confirmation_002" if ok else "error_004", 1.0, -8.0)


func raid() -> void:
	if screen:
		close_station()
	Overlays.raid(_overlay_layer, game, self)


func arrest(reason: String) -> void:
	if screen:
		close_station()
	set_alarm(false)
	Overlays.game_over(_overlay_layer, game, reason)


func set_alarm(on: bool) -> void:
	_alarm = on
	if not on:
		world.set_flash(0.0)


func _process(delta: float) -> void:
	_t += delta
	if _alarm:
		world.set_flash(0.5 + 0.5 * sin(_t * 9.0))
	world.set_darken(0.35 if _overlay_open() else 0.0)
	hud.visible = not _overlay_open() or debug_panel.visible
	var walking := _walking()
	world.walk_enabled = walking
	hud.dot = screen == null and not _overlay_open() and _pending == ""
	var want := Input.MOUSE_MODE_CAPTURED if walking and get_window().has_focus() and not world.diorama else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want and DisplayServer.get_name() != "headless":
		Input.mouse_mode = want
	if world.diorama:
		hud.dot = false
		hands.visible = screen != null       # the first-person hands only belong at a bench
	if walking and not world.is_moving():
		_hover(world.mouse_aim(_mouse_3d()) if world.diorama else world.aim())
		_hover_card()
	elif world.hovered != "" and screen == null and _pending == "":
		_hover("")
	if world.hovered != "":
		if world.diorama:
			hud.hover_pos = (view.ui.get_local_mouse_position() as Vector2).floor() + Vector2(8, 0)
		else:
			hud.hover_pos = (hud.size * 0.5).floor() + Vector2(6, 0)    # the tag sits beside the centre dot


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
