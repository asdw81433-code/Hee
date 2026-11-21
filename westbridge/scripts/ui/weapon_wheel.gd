class_name WeaponWheel
extends Control
## Radial weapon picker (Q / WPN). Time slows down while it's open.

var arsenal: Arsenal


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	PlayerInput.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.time_scale = 0.25
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.35)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var vs := get_viewport_rect().size
	var center := vs * 0.5
	var ids: Array = WeaponDB.ORDER
	var r := minf(vs.x, vs.y) * 0.3
	for k in ids.size():
		var id: String = ids[k]
		var a := -PI * 0.5 + TAU * k / ids.size()
		var owned := arsenal.has(id)
		var d := WeaponDB.get_def(id)
		var text := String(d.name)
		if owned and String(d.kind) == "gun":
			text += "\n%d / %d" % [int(arsenal.mag.get(id, 0)), int(arsenal.owned.get(id, 0))]
		elif not owned:
			text += "\n(not owned)"
		var b := UIKit.button(text, func() -> void:
			arsenal.equip(id)
			_close(), Vector2(230, 96))
		b.disabled = not owned
		if id == arsenal.current:
			b.add_theme_color_override("font_color", UIKit.ACCENT)
		b.position = center + Vector2(cos(a), sin(a)) * r - Vector2(115, 48)
		add_child(b)
	var close := UIKit.button("Close", _close, Vector2(160, 60))
	close.position = center - Vector2(80, 30)
	add_child(close)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("weapon_wheel") or event.is_action_pressed("pause"):
		_close()
		get_viewport().set_input_as_handled()


func _close() -> void:
	Engine.time_scale = 1.0
	PlayerInput.enabled = true
	queue_free()
