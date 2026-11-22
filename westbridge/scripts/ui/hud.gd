class_name HUD
extends CanvasLayer
## In-game HUD: clock/weather/money, need bars, interaction prompt, toasts, FPS,
## touch controls and the physics debug overlay (F3).

var player: PlayerController
var touch: TouchControls
var debug_target: HumanoidBody
var root: Control
var _clock: Label
var _money: Label
var _bars: Dictionary = {}
var _prompt: Label
var _toast_box: VBoxContainer
var _fps: Label
var _debug: Label
var _debug_on: bool = false
var pause_menu: PauseMenu
var extra_info: Callable = Callable()
var _status_panel: PanelContainer
var _hurt: ColorRect                    ## red vignette when badly hurt / bleeding
var _stars: Label
var _weapon: Label
var _cross: Control
var _cross_on: bool = false
var _hit_flash: float = 0.0
var _cross_spread: float = 8.0
var _side_buttons: Array = []           ## MAP / BAG: kept just below the status panel
var _area: Label                        ## district name, bottom right, when you enter it
var _area_sub: Label
var _area_t: float = 0.0
var _last_area: String = ""
var _area_check: float = 0.0
var _banner: Label                      ## big centre banner (knocked out, arrested, mission passed)
var _banner_sub: Label
var _banner_band: ColorRect
var _banner_t: float = 0.0


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIKit.theme()
	add_child(root)
	_build_top_left()
	_prompt = UIKit.label("", 26)
	UIKit.anchor(_prompt, Control.PRESET_CENTER_BOTTOM, Vector2(-300, -170), Vector2(600, 40))
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 6)
	root.add_child(_prompt)
	_toast_box = VBoxContainer.new()
	UIKit.anchor(_toast_box, Control.PRESET_CENTER_TOP, Vector2(-280, 90), Vector2(560, 10))
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toast_box)
	_fps = UIKit.label("", 18, UIKit.MUTED)
	UIKit.anchor(_fps, Control.PRESET_TOP_RIGHT, Vector2(-260, 8), Vector2(180, 30))
	root.add_child(_fps)
	_debug = UIKit.label("", 17)
	_debug.position = Vector2(16, 230)
	_debug.add_theme_color_override("font_outline_color", Color.BLACK)
	_debug.add_theme_constant_override("outline_size", 5)
	_debug.visible = false
	root.add_child(_debug)
	touch = TouchControls.new()
	touch.name = "TouchControls"
	root.add_child(touch)
	touch.visible = Settings.touch_controls_enabled()
	touch.pause_requested.connect(open_pause)
	pause_menu = PauseMenu.new()
	pause_menu.hud = self
	add_child(pause_menu)
	EventBus.interaction_prompt_changed.connect(_on_prompt)
	EventBus.toast.connect(show_toast)
	EventBus.money_changed.connect(func(_a: int, d: int, r: String) -> void:
		_update_money()
		if d != 0:
			show_toast(("+$%d" % d if d > 0 else "-$%d" % -d) + ("  " + r if r != "" else "")))
	EventBus.stats_changed.connect(_on_stats)
	EventBus.settings_applied.connect(func() -> void: touch.visible = Settings.touch_controls_enabled())
	EventBus.save_finished.connect(func(_s: int, ok: bool, msg: String) -> void: show_toast(msg if ok else "Save failed!"))
	_debug_on = bool(Settings.get_value("physics_debug", false))
	_debug.visible = _debug_on
	_update_money()


func _build_top_left() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(Color(0.05, 0.07, 0.1, 0.55), 14))
	panel.position = Vector2(14, 12)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	_status_panel = panel
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	panel.add_child(vb)
	var row := HBoxContainer.new()
	vb.add_child(row)
	_clock = UIKit.label("--:--", 24)
	row.add_child(_clock)
	_money = UIKit.label("$0", 24, Color(0.55, 0.95, 0.55))
	row.add_child(_money)
	for k in [["health", Color(0.9, 0.3, 0.3)], ["stamina", Color(0.95, 0.8, 0.3)], ["hunger", Color(0.9, 0.55, 0.25)], ["energy", Color(0.4, 0.7, 0.95)], ["armor", Color(0.7, 0.75, 0.85)]]:
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(230, 10)
		bar.show_percentage = false
		bar.max_value = 100
		var fill := StyleBoxFlat.new()
		fill.bg_color = k[1]
		fill.set_corner_radius_all(4)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0.4)
		bg.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("fill", fill)
		bar.add_theme_stylebox_override("background", bg)
		vb.add_child(bar)
		_bars[k[0]] = bar


func _on_prompt(text: String, available: bool) -> void:
	if touch.visible:
		_prompt.text = text if available else ""
	else:
		_prompt.text = ("[E] " + text) if available else ""


func _on_stats(s: Dictionary) -> void:
	for k in _bars.keys():
		_bars[k].value = float(s.get(k, 0.0))


func _update_money() -> void:
	_money.text = "  $%d" % Game.get_money()


## Small MAP button under the status panel (works with touch and mouse).
func add_map_button(map: MapScreen) -> void:
	var btn := UIKit.button("MAP", func() -> void: map.toggle(), Vector2(110, 52))
	btn.position = Vector2(14, 168)
	root.add_child(btn)
	_side_buttons.append(btn)


## Weapon name + ammo (top right) and the crosshair (only while aiming / in first person).
func set_weapon(text: String, crosshair: bool, hit_recent: bool, spread: float) -> void:
	if _weapon == null:
		_weapon = UIKit.label("", 26, Color(1, 1, 1))
		_weapon.add_theme_color_override("font_outline_color", Color.BLACK)
		_weapon.add_theme_constant_override("outline_size", 6)
		_weapon.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UIKit.anchor(_weapon, Control.PRESET_TOP_RIGHT, Vector2(-520, 116), Vector2(430, 40))
		_weapon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(_weapon)
		_cross = Control.new()
		_cross.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cross.draw.connect(func() -> void:
			if not _cross_on:
				return
			var c := _cross.size * 0.5
			var col := Color(1.0, 0.3, 0.25) if _hit_flash > 0.0 else Color(1, 1, 1, 0.9)
			var g := _cross_spread
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				_cross.draw_line(c + d * g, c + d * (g + 12.0), Color(0, 0, 0, 0.6), 4.0)
				_cross.draw_line(c + d * g, c + d * (g + 12.0), col, 2.0)
			_cross.draw_circle(c, 2.5, col)
			if _hit_flash > 0.0:
				for d2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
					_cross.draw_line(c + d2 * 7.0, c + d2 * 15.0, col, 2.5))
		root.add_child(_cross)
	_weapon.text = text
	_weapon.visible = text != ""
	_cross_on = crosshair
	_hit_flash = 0.15 if hit_recent else maxf(0.0, _hit_flash - get_process_delta_time())
	_cross_spread = lerpf(_cross_spread, spread, 0.3)
	_cross.queue_redraw()


## Wanted stars (top right), flashing red/blue while the police can see you.
func set_wanted(n: int, seen: bool) -> void:
	if _stars == null:
		_stars = UIKit.label("", 40, Color(1, 0.85, 0.3))
		_stars.add_theme_color_override("font_outline_color", Color.BLACK)
		_stars.add_theme_constant_override("outline_size", 8)
		_stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UIKit.anchor(_stars, Control.PRESET_TOP_RIGHT, Vector2(-420, 58), Vector2(330, 56))
		_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(_stars)
	_stars.visible = n > 0
	if n > 0:
		_stars.text = "★".repeat(n) + "☆".repeat(5 - n)
		var flash := seen and int(Time.get_ticks_msec() / 250) % 2 == 0
		_stars.add_theme_color_override("font_color", (Color(1.0, 0.25, 0.25) if int(Time.get_ticks_msec() / 500) % 2 == 0 else Color(0.35, 0.5, 1.0)) if flash else Color(1, 0.85, 0.3))


## BAG button next to MAP: inventory, money, job.
func add_bag_button(cb: Callable) -> void:
	var btn := UIKit.button("BAG", cb, Vector2(110, 52))
	btn.position = Vector2(132, 168)
	root.add_child(btn)
	_side_buttons.append(btn)


func show_toast(text: String) -> void:
	var l := UIKit.label(text, 22)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	_toast_box.add_child(l)
	if _toast_box.get_child_count() > 4:
		_toast_box.get_child(0).queue_free()
	var tw := create_tween()
	tw.tween_interval(2.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


func open_pause() -> void:
	pause_menu.open()


func toggle_debug() -> void:
	_debug_on = not _debug_on
	_debug.visible = _debug_on
	Settings.set_value("physics_debug", _debug_on)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if pause_menu.is_open():
			pause_menu.close()
		else:
			open_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_debug"):
		toggle_debug()
	elif event is InputEventMouseButton and event.pressed and not touch.visible and not pause_menu.is_open():
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and event.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Big centre-screen banner with a dark band, e.g. knocked out / arrested / mission passed.
func big_banner(text: String, color: Color, sub: String = "", seconds: float = 3.5) -> void:
	if _banner == null:
		_banner_band = ColorRect.new()
		_banner_band.color = Color(0, 0, 0, 0.55)
		_banner_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.anchor(_banner_band, Control.PRESET_CENTER, Vector2(-2000, -70), Vector2(4000, 150))
		root.add_child(_banner_band)
		_banner = UIKit.label("", 84, color)
		_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_banner.add_theme_color_override("font_outline_color", Color.BLACK)
		_banner.add_theme_constant_override("outline_size", 14)
		_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.anchor(_banner, Control.PRESET_CENTER, Vector2(-700, -72), Vector2(1400, 110))
		root.add_child(_banner)
		_banner_sub = UIKit.label("", 30, Color(1, 1, 1))
		_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_banner_sub.add_theme_color_override("font_outline_color", Color.BLACK)
		_banner_sub.add_theme_constant_override("outline_size", 8)
		_banner_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.anchor(_banner_sub, Control.PRESET_CENTER, Vector2(-700, 34), Vector2(1400, 44))
		root.add_child(_banner_sub)
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner_sub.text = sub
	_banner_t = seconds


func _show_area(name_text: String) -> void:
	if _area == null:
		_area = UIKit.label("", 52, Color(1, 1, 1))
		_area.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_area.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		_area.add_theme_constant_override("outline_size", 12)
		_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.anchor(_area, Control.PRESET_BOTTOM_RIGHT, Vector2(-760, -330), Vector2(720, 70))
		root.add_child(_area)
		_area_sub = UIKit.label("", 24, Color(0.85, 0.85, 0.85))
		_area_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_area_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		_area_sub.add_theme_constant_override("outline_size", 8)
		_area_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.anchor(_area_sub, Control.PRESET_BOTTOM_RIGHT, Vector2(-760, -266), Vector2(720, 34))
		root.add_child(_area_sub)
	_area.text = name_text.to_upper()
	var island := name_text in ["Ardent Heights", "Grand Park", "Parkside", "Midtown", "Neon Row", "Downtown", "Lantern Quarter", "Financial District", "Harbor Point"]
	_area_sub.text = "ARDENT ISLAND" if island else ("WESTBRIDGE" if name_text not in ["Sea", "Calder River"] else "")
	_area.add_theme_color_override("font_color", (CityMap.DISTRICT_COLORS.get(name_text, Color(1, 1, 1)) as Color).lightened(0.35))
	_area_t = 4.0


func _update_banners(delta: float) -> void:
	_area_check -= delta
	if _area_check <= 0.0 and player and is_instance_valid(player):
		_area_check = 0.6
		var dn := CityMap.district_at(player.global_position)
		if dn != _last_area:
			if _last_area != "":
				_show_area(dn)
			_last_area = dn
	if _area:
		_area_t -= delta
		var a := clampf(_area_t, 0.0, 1.0) * clampf((4.0 - _area_t) * 3.0, 0.0, 1.0)
		_area.modulate.a = a
		_area_sub.modulate.a = a
	if _banner:
		_banner_t -= delta
		var b2 := clampf(_banner_t * 2.0, 0.0, 1.0)
		_banner.modulate.a = b2
		_banner_sub.modulate.a = b2
		_banner_band.color.a = 0.55 * b2
		_banner.scale = Vector2.ONE * (1.0 + maxf(0.0, _banner_t - 3.0) * 0.4)


func _process(delta: float) -> void:
	_update_banners(delta)
	if _hurt == null:
		_hurt = ColorRect.new()
		_hurt.color = Color(0.6, 0.0, 0.0, 0.0)
		_hurt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(_hurt)
		root.move_child(_hurt, 0)
	if player:
		var hp := float(player.stats.health)
		var bleed := player.injuries.bleeding if player.injuries else 0.0
		var a := clampf((35.0 - hp) / 35.0, 0.0, 1.0) * 0.32 + (0.06 + 0.04 * sin(Time.get_ticks_msec() * 0.006) if bleed > 0.0 else 0.0)
		_hurt.color.a = lerpf(_hurt.color.a, a, 0.1)
	_clock.text = GameTime.get_clock_string()
	if extra_info.is_valid():
		_clock.text += "  " + str(extra_info.call())
	if _status_panel:
		for b in _side_buttons:
			(b as Control).position.y = _status_panel.position.y + _status_panel.size.y + 12.0
	_fps.visible = bool(Settings.get_value("show_fps", true))
	if _fps.visible:
		_fps.text = "%d FPS  %d dc" % [Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
	if _debug_on:
		var t := debug_target if debug_target else player
		if t and is_instance_valid(t):
			_debug.text = _format_debug(t)


func _format_debug(t: HumanoidBody) -> String:
	var d := t.phys.debug_info()
	var s := "PHYSICS DEBUG  (%s)\n" % t.name
	s += "State: %s   Recovery: %s\n" % [d.physics_state, d.recovery]
	s += "Balance: %.2f  COM off: %.3f m  capacity: %.1f\n" % [d.balance, d.com_offset, d.capacity]
	s += "Impact: %.1f N*s  dv %.2f m/s  part: %s  (%s)\n" % [d.impact_force, d.impact_dv, d.impact_part, d.severity]
	s += "Ragdoll: %s\n" % d.ragdoll
	s += "Animation: %s   hold: %s\n" % [d.animation, d.hold]
	s += "Joints: %s\n" % str(d.joints)
	s += "Injury %.2f  Stun %.2f  Speed %.1f m/s" % [d.injury, d.stun, t.ground_speed]
	return s
