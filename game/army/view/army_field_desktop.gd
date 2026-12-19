extends RefCounted
## Own only desktop ground gestures. HUD buttons, aim and touchscreen stay in
## FieldTouch. Mouse input generated from a touch must never issue twice.
const PAN_SPEED := 680.0
const PAN_KEYS := {KEY_W:Vector2.UP,KEY_A:Vector2.LEFT,KEY_S:Vector2.DOWN,KEY_D:Vector2.RIGHT}
const POINTER := -3
var keys := {}
var button := 0
var shift := false
var double_click := false


func reset() -> void:
	keys.clear()
	button = 0
	shift = false


func _blocked(u) -> bool:
	if u.minimap.captured() or u.field.roster.active:
		return true
	if u.phase==u.PREP:
		return not u.workshop.can_pan(u) and u.workshop.modal!="camp"
	return (u.city.open() and not u.command_rules()) or u.battle.paused or u.hud.legend or u.hud.menu


func tick(u,delta: float) -> void:
	if not keys:
		return
	if _blocked(u):
		keys.clear()
		return
	if u.finger!=-1 or u.pinching:
		return
	var direction := Vector2.ZERO
	for code in keys:
		direction += PAN_KEYS[code]
	if direction:
		u.pan_elapsed = u.PAN_SECONDS
		u.stage.pan_view(direction.normalized()*PAN_SPEED*delta)
		u.field.redraw(u)


func _key(u,e: InputEventKey) -> bool:
	var code := e.keycode
	if code in PAN_KEYS:
		if not e.pressed:
			keys.erase(code)
		elif not e.echo and not _blocked(u):
			keys[code] = true
		return true
	if u.command_rules() or code<KEY_1 or code>KEY_4:
		return false
	if e.pressed and not e.echo and not _blocked(u) and u.finger==-1 and not u.pinching and not u.field.aim:
		var index := code-KEY_1
		if index<u.view.field.teams.size():
			var t: Dictionary = u.view.field.teams[index]
			var again: bool = u.field.group==t.id and u.field.ids==t.ids
			u.field.replace(t.ids,t.id)
			u.field.last_id = ""
			if again:
				u.field.focus(u,t.pos)
			else:
				u.field.redraw(u)
	return true


func _right(u,ctrl: bool) -> void:
	var f = u.field
	if u.command_rules():
		var slot: int = f.camp_slot(u)
		if slot>=0:
			f._draft(u,f.rally_order(u,slot,u.origin))
		elif f.ids:
			f.command_tap(u)
		return
	if not f.ids:
		return
	var draft := {"ids":f.ids.duplicate()}
	if f.target and f.target.enemy:
		draft.merge({"op":"focus","target":f.target.uid})
	elif f.screen(u,u.view.field.camp).distance_to(u.origin)<57:
		draft.merge({"op":"focus","target":0})
	else:
		draft.merge({"op":"attack_move" if ctrl else "move","pos":u.stage.screen_to_world(u._local(u.origin))})
	f._draft(u,draft)


func _start(u,e: InputEventMouseButton) -> void:
	var f = u.field
	button = e.button_index
	shift = e.shift_pressed
	double_click = e.double_click
	u.finger = POINTER
	u.pan_elapsed = u.PAN_SECONDS
	u.origin = e.position
	u.pointer = e.position
	u.pressed = "ground"
	f.confirm = {}
	f.mode = "mouse"
	if button==MOUSE_BUTTON_MIDDLE:
		f.mode = "pan"
		return
	f.target = u.unit_at(e.position) if u.phase==u.BATTLE else {}
	f.site = f.pick_site(u,e.position)
	f.receipt = {}
	if button==MOUSE_BUTTON_RIGHT and (u.command_rules() or not f.site):
		_right(u,e.ctrl_pressed)


func _drag(u,pos: Vector2) -> void:
	var f = u.field
	var previous: Vector2 = u.pointer
	u.pointer = pos
	if button==MOUSE_BUTTON_MIDDLE:
		u.stage.pan_view(pos-previous)
	elif button==MOUSE_BUTTON_LEFT and u.origin.distance_to(pos)>6:
		f.mode = "box"
	elif button==MOUSE_BUTTON_RIGHT and u.origin.distance_to(pos)>f.TOUCH_SLOP:
		f._draft(u,{})
	f.redraw(u)


func _finish(u,e: InputEventMouseButton) -> void:
	var f = u.field
	_drag(u,e.position)
	var box: bool = f.mode=="box"
	u.finger = -1
	u.pressed = ""
	f.mode = ""
	if not e.canceled and not _blocked(u):
		if button==MOUSE_BUTTON_LEFT and u.command_rules():
			_select(u,box)
		elif button==MOUSE_BUTTON_LEFT and not box and f.target.has("assembly"):
			u.tell("编队集结中")
		elif button==MOUSE_BUTTON_LEFT and f.site and not box:
			if u.hit(e.position)=="ground":
				f.open_site(u,e.position)
		elif button==MOUSE_BUTTON_LEFT:
			var selected := []
			if box:
				selected = f.in_box(u)
			elif f.target and not f.target.enemy and f.by_id.has(f.target.uid):
				selected = [f.target.uid]
			if shift:
				var changed: Array = f.ids.duplicate()
				for uid in selected:
					if uid in changed:
						changed.erase(uid)
					else:
						changed.append(uid)
				f.replace(changed,f.group)
			else:
				f.replace(selected)
		elif button==MOUSE_BUTTON_RIGHT and f.order and u.hit(e.position)=="ground":
			f.issue(u,f.order)
	if button!=MOUSE_BUTTON_MIDDLE:
		f.order = {}
		f.quote = {}
	button = 0
	f.redraw(u)


func _select(u,box: bool) -> void:
	var f = u.field
	f.last_ground_ms = -1000
	if not box and u.hit(u.pointer)!="ground":
		return
	if not box and f.site:
		f.open_site(u,u.pointer)
		return
	u.city.close()
	var members := []
	if box:
		f.last_id = ""
		members = f.in_box(u)
	elif f.target and not f.target.enemy:
		if not f.by_id.has(f.target.uid):
			return
		if shift:
			f.last_id = ""
			members = [f.target.uid]
		elif f._double("unit/%d"%f.target.uid) or double_click:
			members = f.visible_kind(u,f.target)
		else:
			members = [f.target.uid]
	else:
		f.last_id = ""
	if shift:
		var changed: Array = f.ids.duplicate()
		for uid in members:
			if uid in changed:
				changed.erase(uid)
			else:
				changed.append(uid)
		members = changed
	f.replace(members)
	if f.ids:
		u.sound.play("command_select")
	f.command_mode = not f.ids.is_empty()


func input(u,e: InputEvent) -> bool:
	if e is InputEventKey:
		return (u.phase==u.BATTLE or u.command_rules()) and _key(u,e)
	if not e is InputEventMouse:
		if e is InputEventScreenTouch:
			u.field.last_touch = true
		if button and e is InputEventScreenTouch:
			u._cancel_press()
			u.field.redraw(u)
			return true
		return false
	if e.device==InputEvent.DEVICE_ID_EMULATION:
		return true
	if e is InputEventMouseButton and e.pressed:
		u.field.last_touch = false
	if e is InputEventMouseMotion and u.field.aim.get("op")=="rally_point" and u.finger==-1:
		u.pointer = e.position
		u.field._aim_point(u)
		return true
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT and e.pressed and u.field.aim:
		u._cancel_press()
		u.field.redraw(u)
		return true
	if u.phase!=u.BATTLE and not u.command_rules():
		return false
	if button:
		if e is InputEventMouseMotion:
			_drag(u,e.position)
		elif e is InputEventMouseButton and e.button_index==button and not e.pressed:
			_finish(u,e)
		return true
	if not e is InputEventMouseButton:
		return false
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if e.pressed and u.finger==-1 and not u.pinching and not _blocked(u) and u.hit(e.position)=="ground":
			u.zoom_to(u.zoom_level()*(1.16 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.16),e.position)
		return true
	if e.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:
		return false
	if e.pressed and u.finger==-1 and not u.pinching and not _blocked(u) and u.hit(e.position)=="ground":
		if u.phase==u.PREP and e.button_index==MOUSE_BUTTON_LEFT:
			return false
		if e.button_index==MOUSE_BUTTON_MIDDLE or (u.field.ground_allowed(u) and not u.field.aim):
			_start(u,e)
			return true
	return e.button_index!=MOUSE_BUTTON_LEFT
