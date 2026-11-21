class_name Phone
extends Control
## The player's phone (UP / PHONE): contacts (call to get missions or a taxi),
## messages, map, bank, jobs, camera (saves a photo). The character holds the phone.

var world: Node
var _screen: VBoxContainer
var _title: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	mouse_filter = Control.MOUSE_FILTER_PASS
	var body := PanelContainer.new()
	body.add_theme_stylebox_override("panel", UIKit.panel_style(Color(0.07, 0.08, 0.1, 0.96), 26))
	UIKit.anchor(body, Control.PRESET_CENTER_RIGHT, Vector2(-470, -330), Vector2(420, 660))
	add_child(body)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	body.add_child(vb)
	var top := HBoxContainer.new()
	vb.add_child(top)
	_title = UIKit.label("Westphone", 26, UIKit.ACCENT)
	_title.custom_minimum_size = Vector2(250, 0)
	top.add_child(_title)
	top.add_child(UIKit.button("Home", func() -> void: _home(), Vector2(70, 44)))
	top.add_child(UIKit.button("X", _close, Vector2(50, 44)))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(390, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_screen = VBoxContainer.new()
	_screen.add_theme_constant_override("separation", 6)
	_screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_screen)
	world.player.model.animator.set_hold("hold_phone")
	_home()


func _close() -> void:
	if world.player and world.player.vehicle == null:
		world.player.model.animator.set_hold("none")
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("phone") or event.is_action_pressed("pause"):
		_close()
		get_viewport().set_input_as_handled()


func _clear(t: String) -> void:
	_title.text = t
	for c in _screen.get_children():
		c.queue_free()


func _home() -> void:
	_clear("%s   %s" % [GameTime.get_clock_string(), "$%d" % Game.get_money()])
	var grid := GridContainer.new()
	grid.columns = 2
	_screen.add_child(grid)
	for app in [["Contacts", _contacts], ["Messages", _messages], ["Map", func() -> void:
			_close()
			world.map_screen.open()], ["Bank", _bank], ["Jobs", _jobs], ["Camera", _camera]]:
		grid.add_child(UIKit.button(app[0], app[1], Vector2(185, 90)))


func _contacts() -> void:
	_clear("Contacts")
	var mm: MissionManager = world.missions
	for c in ["Ray", "Marta", "Dex", "Hale"]:
		var m := mm.next_for(c)
		var t := "%s  -  %s" % [c, String(m.title) if not m.is_empty() else "no work right now"]
		var b := UIKit.button(t, func() -> void:
			if not m.is_empty() and mm.active == "" and mm.job == "":
				_close()
				mm.start(String(m.id))
			else:
				EventBus.toast.emit("%s: \"Not now.\"" % c), Vector2(380, 56))
		_screen.add_child(b)
	_screen.add_child(UIKit.button("Downtown Cabs (send me a taxi)", func() -> void:
		_close()
		_send_taxi(), Vector2(380, 56)))


func _send_taxi() -> void:
	var mm: MissionManager = world.missions
	var at := mm.curb_near(world.player.global_position, 25.0)
	if at.is_empty():
		return
	world.vehicles.spawn({"key": "cab_%d" % Time.get_ticks_msec(), "vid": "taxi", "pos": at.pos, "yaw": at.yaw, "owner": "player", "node": null, "moved": true, "paint": Color(0.98, 0.78, 0.12)})
	world.map_screen.set_waypoint(at.pos)
	EventBus.toast.emit("A cab is waiting for you nearby (it's yours to drive)")


func _messages() -> void:
	_clear("Messages")
	var msgs: Array = world.missions.messages
	if msgs.is_empty():
		_screen.add_child(UIKit.label("No messages", 20, UIKit.MUTED))
	for m in msgs.slice(0, 20):
		var l := UIKit.label("%s  %s\n%s" % [m.from, m.time, m.text], 19)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.custom_minimum_size = Vector2(370, 0)
		_screen.add_child(l)


func _bank() -> void:
	_clear("Bank")
	var eco: Economy = world.economy
	_screen.add_child(UIKit.label("Cash $%d\nAccount $%d\nRent $%d in %d day(s)%s" % [Game.get_money(), eco.bank, Economy.RENT, eco.days_until_rent(), ("\nDEBT $%d" % eco.debt) if eco.debt > 0 else ""], 24))


func _jobs() -> void:
	_clear("Jobs")
	var eco: Economy = world.economy
	var js: Dictionary = world.missions.job_stats
	_screen.add_child(UIKit.label(("Job: %s at %s" % [eco.job_title(), eco.job.place_name]) if not eco.job.is_empty() else "No regular job", 20))
	_screen.add_child(UIKit.label("Taxi fares: %d ($%d)\nVigilante takedowns: %d\nStory missions done: %d / %d" % [int(js.fares), int(js.earned), int(js.takedowns), world.missions.passed.size(), MissionManager.STORY.size()], 20))
	_screen.add_child(UIKit.label("Tip: get in a taxi or a police car and press USE (E) for side jobs.", 18, UIKit.MUTED))


func _camera() -> void:
	_close()
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("user://photos")
	var path := "user://photos/photo_%d.png" % Time.get_unix_time_from_system()
	img.save_png(path)
	EventBus.toast.emit("Photo saved")
