extends RefCounted
## A press owns its target until release. Only issue() can cross the simulation boundary.
const M = preload("res://army/data/field_map.gd")
const COMMAND_DOUBLE_MS := 360
const RECEIPT_SECONDS := .7
var command_mode := false
var last_ground := Vector2.INF
var last_ground_ms := -1000
var last_touch := OS.has_feature("mobile")
const HOLD := 0.36
const DOUBLE_MS := 330
const STEP_PX := 23.0
const TOUCH_SLOP := 15.0
const AIM_LOCK := .18
const NO_MEMBERS := "暂无现役兵"
var repeat_time := 0.0
var repeat_count := 0
var ids := []
var pool := []
var named := []
var desktop = preload("res://army/view/army_field_desktop.gd").new()
var roster = preload("res://army/view/army_roster_ui.gd").new()
var group := 0
var page := 0
var confirm := {}
var aim := {}
var order := {}
var stock_press := {}
var receipt := {}
var receipt_left := 0.0
var quote := {}
var mode := ""
var elapsed := 0.0
var target := {}
var site := {}
var locate := Vector2.ZERO
var last_id := ""
var last_ms := -1000
var old_ids := []
var adjust_ids := []
var original_count := 0
var midpoint := Vector2.ZERO
var points := {}
var by_id := {}
var from_camp := {}


static func shape(row: Dictionary) -> String:
	var parts: Array = row.get("organs",[]).duplicate()
	parts.sort()
	return row.kind+"|"+",".join(parts)


static func position(row: Dictionary) -> Vector2:
	return Vector2(row.x,row.y)


static func screen(u,pos: Vector2) -> Vector2:
	return u.stage.to_global(u.stage.world_to_screen(pos))


func foot(u,row: Dictionary) -> Vector2:
	if u.stage.has_method("unit_feet"):
		return u.stage.to_global(u.stage.unit_feet(row.uid))
	return screen(u,position(row))


func sync(u) -> void:
	by_id.clear()
	from_camp.clear()
	var batches: Array = u.view.get("batches",[])
	for row in u.view.units:
		# Assembly members have real feet, but have not been released yet.
		if row.get("hp",1)>0 and not row.has("assembly"):
			by_id[row.uid] = row
			# Only departures create active units. Children share the parent's batch.
			var batch: int = row.get("batch_id",-1)
			if row.enemy or row.get("is_summoned_minion",false) or row.get("parent_uid",-1)>=0 or batch<0 or batch>=batches.size():
				continue
			var source: String = batches[batch].get("instance_id","")
			if source:
				from_camp.get_or_add(source,[]).append(row.uid)
	for list in [ids,pool,named]:
		for i in range(list.size()-1,-1,-1):
			if not by_id.has(list[i]):
				list.remove_at(i)
	if not ids and mode!="count":
		pool.clear()
	if receipt and receipt.get("field_target",-1)>0 and receipt.field_target not in by_id:
		receipt = {}
	if group and not team(u,group):
		group = 0
	if order and not u.battle.paused:
		quote = preview(u,order)


func team(u,id: int) -> Dictionary:
	if u.phase==u.PREP:
		return roster.lookup(u,id)
	for t in u.view.field.get("teams",[]):
		if t.id==id:
			return t
	return {}


func groups() -> Dictionary:
	var result := {}
	for uid in pool:
		if by_id.has(uid):
			var row: Dictionary = by_id[uid]
			var k := shape(row)
			if not result.has(k):
				result[k] = []
			result[k].append(uid)
	return result


func restore_selection(saved: Variant, units: Array) -> void:
	if not saved is Dictionary or not saved.get("ids") is Array or not saved.get("team") is int:
		return
	var live := {}
	for row in units:
		if not row.enemy and row.hp>0 and not row.has("assembly"):
			live[row.uid] = true
	for uid in saved.ids:
		if uid is int and live.erase(uid):
			ids.append(uid)
	pool = ids.duplicate()
	group = saved.team


func replace(chosen: Array, squad := 0) -> void:
	ids = chosen.filter(func(uid): return by_id.has(uid) and not by_id[uid].enemy)
	pool = ids.duplicate()
	named.clear()
	group = squad
	page = 0
	confirm.clear()


func clear_command() -> void:
	replace([])
	command_mode = false
	last_id = ""
	last_ground_ms = -1000
	receipt = {}


func camp_slot(u) -> int:
	if aim.get("op")=="rally_point":
		return aim.slot
	if u.phase==u.PREP:
		return u.workshop.camp if u.workshop.modal=="camp" else -1
	return u.city._slot(u.view.city)


func on_camp(u,at: Vector2) -> bool:
	var delta := at-screen(u,M.CAMP)
	return delta.length()<=58 or u.stage.camp_hit(u._local(at))


func rally_order(u,slot: int,at: Vector2) -> Dictionary:
	return {"op":"rally_point","slot":slot,"target":0 if on_camp(u,at) else -1,
		"pos":u.stage.screen_to_world(u._local(at))}


# Lock UID and destination on press. Only a successful march arms double tap.
func command_tap(u) -> void:
	var draft := {"ids":ids.duplicate()}
	if target and target.enemy:
		draft.merge({"op":"focus","target":target.uid})
	elif on_camp(u,u.origin):
		draft.merge({"op":"focus","target":0})
	else:
		var pos: Vector2 = u.stage.screen_to_world(u._local(u.origin))
		var twice: bool = Time.get_ticks_msec()-last_ground_ms<=COMMAND_DOUBLE_MS and screen(u,last_ground).distance_to(u.origin)<=60
		draft.merge({"op":"retreat" if pos.x<M.GATE.x else ("rush" if twice else "move"),"pos":pos})
	_draft(u,draft)


func cancel(u) -> void:
	last_ground_ms = -1000
	desktop.reset()
	roster.close()
	if mode=="count":
		ids = old_ids.filter(func(uid): return by_id.has(uid))
	mode = ""
	aim = {}
	order = {}
	quote = {}
	target = {}
	site = {}
	receipt = {}
	confirm = {}
	last_id = ""
	u.end_precision()


func preview(u,o: Dictionary) -> Dictionary:
	if o.get("target",0)>0 and not by_id.has(o.target):
		return {"ok":false,"reason":"目标已离场"}
	if u.phase in [u.PREP,u.BATTLE] and u.run.has_method("field_preview"):
		return u.run.call("field_preview",o)
	return {"ok":false,"reason":"当前战场无法下令"}


func issue(u,o: Dictionary) -> bool:
	if u.phase==u.BATTLE and (u.battle.paused or u.hud.menu or u.hud.legend):
		return false
	var p := preview(u,o)
	if o.op in ["dispatch","team_reinforce"] and o.get("ticket",-1)!=p.get("ticket",-1) and p.ok:
		u.tell("请重新选择储兵")
		return false
	if not p.ok:
		u.tell(p.reason)
		return false
	var sent := o.duplicate(true)
	if o.op=="dispatch":
		sent.ticket = o.get("ticket",p.ticket)
	var r: Dictionary = u.run.call("field_issue",sent)
	if not r.ok:
		u.tell(r.reason)
		return false
	if OS.is_debug_build() and OS.has_feature("android"):
		print("ARMY_ISSUED tick=",u.view.get("tick",0)," order=",sent)
	if u.command_rules():
		last_ground_ms = Time.get_ticks_msec() if o.op=="move" else -1000
		if o.op=="move":
			last_ground = r.pos
	if o.op in ["move","attack_move","retreat","focus","follow","rush","hold","rally_point"]:
		receipt = {"field_marker":r.pos,"field_mode":o.op,"field_path":r.path.duplicate(),
			"field_target":o.get("target",-1),"field_ok":true}
		receipt_left = RECEIPT_SECONDS if u.command_rules() else .8
		if o.op=="rally_point":
			receipt.field_slot = o.slot
			u.sound.play("rally_horn")
		else:
			u.sound.play("command_focus" if o.op=="focus" else "command_move")
	if u.phase==u.PREP:
		u.checkpoint()
	else:
		u.save_run()
	u.refresh()
	return true


func start_aim(u,o: Dictionary) -> void:
	cancel(u)
	u.message_time = 0
	u.city.close()
	u.hud.cancel()
	if o.op=="stance" and o.behavior=="attack":
		issue(u,o)
		return
	aim = o.duplicate(true)
	if u.is_in_city() and u.phase==u.PREP and not u.continuous_field():
		u.travel(false)
	redraw(u)


func locate_at(u,key: String,pos: Vector2) -> void:
	if u.continuous_field() and (key=="field/locate/gate" or key.begins_with("field/locate/wall")):
		u.pan_elapsed = u.PAN_SECONDS
		u.stage.browse_world(pos,true)
		redraw(u)
	else:
		focus(u,pos)


func focus(u,pos: Vector2) -> void:
	u.city.close()
	u.pan_elapsed = u.PAN_SECONDS
	if u.stage.has_method("focus_world"):
		u.stage.focus_world(pos)
	redraw(u)


func overlay(u,data: Dictionary) -> Dictionary:
	data.field_selected = ids.duplicate()
	if u.command_rules():
		data.command = true
		if receipt and not aim and not order:
			data.pulse = receipt_left/RECEIPT_SECONDS
			data.pulse_pos = receipt.field_marker
			data.pulse_target = receipt.field_target
		var slot := camp_slot(u)
		if slot<0 and data.has("pulse"):
			slot = receipt.get("field_slot",-1)
		if slot>=0:
			var city: Dictionary = u.prep if u.phase==u.PREP else u.view.city
			var b: Dictionary = city.barracks[slot]
			data.flag_from = city.field.origins[slot]
			data.flag_pos = b.pos
			data.flag_attack = b.rally_target==0
			if order.get("op")=="rally_point":
				data.flag_pos = quote.get("pos",order.pos)
				data.flag_attack = order.target==0
				data.flag_path = quote.get("path",[])
				data.flag_ok = quote.get("ok",false)
			return data
		if not order:
			return data
	if not order and aim.get("op")=="stance":
		var barracks: Array = u.prep.barracks if u.phase==u.PREP else u.view.city.barracks
		var camp: Dictionary = barracks[aim.slot]
		var current := preview(u,{"op":"stance","slot":aim.slot,"behavior":camp.behavior,"pos":camp.pos})
		if current.ok:
			data.field_marker = camp.pos
			data.field_path = current.path
	if aim.get("teleport",false):
		var f: Dictionary = u.view.field
		data.field_zones = [{"pos":f.gate,"radius":f.gate_radius}]
		for post in f.posts:
			if post.active:
				data.field_zones.append({"pos":post.pos,"radius":post.radius})
	if not order:
		if receipt and ids and not aim:
			data.merge(receipt)
		return data
	data.field_mode = order.op
	data.field_target = order.get("target",-1)
	data.field_ok = quote.get("ok",false)
	data.field_path = quote.get("path",[])
	if order.has("pos"):
		data.field_marker = order.pos
	elif data.field_target>0 and by_id.has(data.field_target):
		data.field_marker = position(by_id[data.field_target])
	elif data.field_target==0:
		data.field_marker = u.view.field.camp
	elif data.field_path:
		data.field_marker = data.field_path.back()
	if order.op=="skill":
		data.field_radius = quote.get("radius",u.tactics.field_radius())
	return data


func redraw(u) -> void:
	if u.phase==u.BATTLE:
		u.stage.set_overlay(u.hud.overlay(u))
	elif u.phase==u.PREP:
		u.stage.set_overlay(overlay(u,{"show_world_bars":false,"tray_height":0}))
		if mode=="pan" or u.pinching or u.pressed=="ground":
			u.redraw_camera()
			return
	u.queue_redraw()


func _draft(u,o: Dictionary) -> void:
	order = o
	quote = preview(u,o) if o else {}
	redraw(u)


func _double(key: String) -> bool:
	var now := Time.get_ticks_msec()
	if last_id==key and now-last_ms<=DOUBLE_MS:
		last_id = ""
		return true
	last_id = key
	last_ms = now
	return false


func visible_kind(u,row: Dictionary) -> Array:
	var chosen := []
	var visible := Rect2(0,62,u.width,658)
	for ally in by_id.values():
		if not ally.enemy and shape(ally)==shape(row) and visible.has_point(foot(u,ally)):
			chosen.append(ally.uid)
	return chosen


func _tap_ally(u,row: Dictionary) -> void:
	var uid: int = row.uid
	if _double("unit/%d"%uid):
		replace(visible_kind(u,row))
	elif uid in ids:
		ids.erase(uid)
		pool.erase(uid)
		named.erase(uid)
	else:
		ids.append(uid)
		if uid not in pool:
			pool.append(uid)
		named.append(uid)


func _prefer(a: int,b: int) -> bool:
	if (a in old_ids)!=(b in old_ids):
		return a in old_ids
	if (a in named)!=(b in named):
		return a in named
	var x: Dictionary = by_id[a]
	var y: Dictionary = by_id[b]
	if x.engaged!=y.engaged:
		return not x.engaged
	return float(x.hp)/maxi(x.initial_max_hp,1)>float(y.hp)/maxi(y.initial_max_hp,1)


func _count(u) -> void:
	var n := clampi(original_count-repeat_count+roundi((u.origin.y-u.pointer.y)/STEP_PX),0,adjust_ids.size())
	ids = old_ids.filter(func(uid): return uid not in adjust_ids and by_id.has(uid))
	for uid in adjust_ids.slice(0,n):
		if by_id.has(uid):
			ids.append(uid)
	redraw(u)


func tick(u,dt: float) -> void:
	desktop.tick(u,dt)
	if receipt:
		receipt_left -= dt
		if receipt_left<=0:
			receipt = {}
			redraw(u)
		elif u.command_rules():
			redraw(u)
	if u.finger==-1:
		return
	if u.command_rules() and mode!="aim":
		return
	if mode=="count":
		if u.pointer.y>=704:
			repeat_time += dt
			if repeat_time>.22:
				repeat_time = 0
				repeat_count += 1
				_count(u)
		else:
			repeat_time = 0
		return
	if mode=="aim":
		elapsed += dt
		return
	if mode not in ["ground","portrait","ally"]:
		return
	elapsed += dt
	if elapsed<HOLD:
		return
	last_id = ""
	if mode=="portrait":
		mode = "count"
		repeat_count = 0
		repeat_time = 0
		old_ids = ids.duplicate()
		adjust_ids = groups().get(u.pressed.trim_prefix("field/face/"),[]).duplicate()
		adjust_ids.sort_custom(_prefer)
		original_count = adjust_ids.filter(func(uid): return uid in ids).size()
		u.begin_precision("count")
		_count(u)
	elif mode=="ground":
		mode = "long"
		u.begin_precision("box")
		if ids:
			_draft(u,{"op":"attack_move","ids":ids.duplicate(),"pos":u.stage.screen_to_world(u._local(u.origin))})
	elif target and ids and target.uid not in ids:
		mode = "follow"
		u.begin_precision("follow")
		_draft(u,{"op":"follow","ids":ids.duplicate(),"target":target.uid})


# Lock the actual site at press time. A unit in front of the building
# remains selectable, and the panel never shares a release with an order.
func pick_site(u,pos: Vector2) -> Dictionary:
	if not u.continuous_field() or target:
		return {}
	return u.pick_city_slot(pos)


func open_site(u,pos: Vector2) -> void:
	var item: Dictionary = u.pick_city_slot(pos)
	if item and item.get("id")==site.get("id") and item.get("plot")==site.get("plot"):
		if u.command_rules():
			clear_command()
		u.city.select(item)
	site = {}


func ground_allowed(u) -> bool:
	return not u.is_in_city() or u.continuous_field()


func _begin(u) -> void:
	receipt = {}
	if u.pressed!="ground":
		last_ground_ms = -1000
	elapsed = 0
	target = {}
	var key: String = u.pressed
	if not key.begins_with("field/team/") and key!="ground":
		last_id = ""
	mode = "button"
	if key!=confirm.get("key",""):
		confirm = {}
	if key!="ground":
		if key.begins_with("field/locate/") and points.has(key):
			locate = points[key]
		if key.begins_with("field/supply/"):
			var supply = u.hud.supply
			stock_press = {"card_id":supply.id,"count":supply.count,"slot":supply.slot}
		if key.begins_with("field/face/"):
			mode = "portrait"
		elif key=="field/retreat":
			_draft(u,{"op":"retreat","ids":ids.duplicate()})
		return
	u.pan_elapsed = u.PAN_SECONDS
	if u.phase==u.BATTLE and (u.hud.menu or u.hud.legend or roster.active):
		return
	mode = "map"
	if not ground_allowed(u) or u.phase==u.BATTLE and u.battle.paused:
		return
	if aim:
		mode = "aim"
		u.begin_precision(aim.op)
		_aim_point(u)
		return
	if u.phase==u.BATTLE and u.command_rules():
		target = u.unit_at(u.origin)
		site = {} if command_mode and ids else pick_site(u,u.origin)
		if site:
			mode = "site"
		elif target and not target.enemy:
			mode = "ally"
		else:
			last_id = ""
			mode = "ground"
			if ids:
				command_tap(u)
		return
	if u.phase==u.PREP and u.command_rules() and u.workshop.modal=="camp":
		mode = "dismiss_camp"
		return
	if u.phase==u.PREP or u.city.open():
		return
	target = u.unit_at(u.origin)
	site = pick_site(u,u.origin)
	if site:
		last_id = ""
		mode = "site"
		return
	if not target or target.enemy:
		last_id = ""
	if target:
		if target.has("assembly"):
			mode = "waiting"
			return
		mode = "enemy" if target.enemy else "ally"
		if target.enemy and ids:
			_draft(u,{"op":"focus","ids":ids.duplicate(),"target":target.uid})
		return
	var pos: Vector2 = u.stage.screen_to_world(u._local(u.origin))
	if ids and screen(u,u.view.field.camp).distance_to(u.origin)<57:
		mode = "enemy"
		_draft(u,{"op":"focus","ids":ids.duplicate(),"target":0})
		return
	mode = "ground"
	if ids:
		_draft(u,{"op":"move","ids":ids.duplicate(),"pos":pos})


func _aim_point(u) -> void:
	if aim.op=="rally_point":
		_draft(u,rally_order(u,aim.slot,u.pointer) if u.hit(u.pointer)=="ground" else {})
		return
	if u.hit(u.pointer)!="ground" or not ground_allowed(u) or (u.continuous_field() and u.pick_city_slot(u.pointer)):
		_draft(u,{})
		return
	var draft := aim.duplicate()
	draft.pos = u.stage.screen_to_world(u._local(u.pointer))
	_draft(u,draft)


func _drag(u,previous: Vector2) -> void:
	if mode=="count":
		_count(u)
	elif mode=="aim":
		if aim.op!="rally_point" and elapsed<AIM_LOCK and u.origin.distance_to(u.pointer)>TOUCH_SLOP:
			mode = "pan"
			u.end_precision()
			_draft(u,{})
			u.stage.pan_view(u.pointer-u.origin)
		else:
			_aim_point(u)
	elif mode=="pan":
		u.stage.pan_view(u.pointer-previous)
	elif mode=="box":
		u.queue_redraw()
	elif u.origin.distance_to(u.pointer)>TOUCH_SLOP:
		if mode=="long" or (command_mode and mode in ["ground","ally","site"]):
			mode = "box"
			_draft(u,{})
		elif mode in ["map","site","waiting","ground","ally","enemy"]:
			mode = "pan"
			last_id = ""
			u.city.close()
			_draft(u,{})
			u.stage.pan_view(u.pointer-u.origin)
		elif mode!="button" or u.pressed!="floor":
			cancel(u)
	redraw(u)


func in_box(u) -> Array:
	var box := Rect2(u.origin,u.pointer-u.origin).abs()
	var selected := []
	for unit in by_id.values():
		if not unit.enemy and box.has_point(foot(u,unit)):
			selected.append(unit.uid)
	return selected


func _release(u) -> void:
	var pos: Vector2 = u.pointer
	var key: String = u.pressed
	var hit: String = u.hit(pos)
	var before := mode
	mode = ""
	u.end_precision()
	if before=="box":
		last_ground_ms = -1000
		last_id = ""
		replace(in_box(u))
		if ids:
			u.sound.play("command_select")
	elif before=="aim":
		_aim_point(u)
		if aim.op=="rally_point" and order and issue(u,order):
			aim = {}
	elif before=="count" or before=="pan":
		last_ground_ms = -1000
		if not ground_allowed(u) and aim and aim.op=="skill":
			cancel(u)
	elif before=="button" and key=="floor":
		u.activate(key,pos)
	elif key==hit and hit!="blocked" and u.origin.distance_to(pos)<=TOUCH_SLOP:
		if before=="dismiss_camp":
			u.workshop.modal = ""
		elif before=="portrait":
			var members: Array = groups().get(key.trim_prefix("field/face/"),[])
			replace(members.filter(func(uid): return uid in ids))
		elif before=="ally" and target and by_id.has(target.uid):
			if u.command_rules():
				u.city.close()
				command_mode = true
				last_ground_ms = -1000
			_tap_ally(u,target)
			if target.uid in ids:
				u.sound.play("command_select")
		elif before=="ground" and not order and u.command_rules():
			u.city.close()
		elif before=="waiting":
			u.tell("编队集结中")
		elif before=="site":
			open_site(u,pos)
		elif before in ["enemy","ground","long","follow"] and order and ground_allowed(u):
			issue(u,order)
		elif before in ["map","button"]:
			if not key.begins_with("field/team/"):
				last_id = ""
			if aim and key=="ground" and not ground_allowed(u):
				return
			if aim and key=="front":
				u.travel(false)
				redraw(u)
				return
			if aim and not key.begins_with("field/"):
				cancel(u)
			if key=="field/retreat":
				issue(u,order)
			elif key.begins_with("field/locate/") and points.has(key):
				locate_at(u,key,locate)
			else:
				u.activate(key,pos)
	if not aim:
		order = {}
		quote = {}
	redraw(u)


func input(u,e: InputEvent) -> bool:
	if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if e.pressed and u.hit(e.position)=="ground":
			u._cancel_press()
			u.zoom_to(u.zoom_level()*(1.16 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.16),e.position)
		return true
	var motion := e is InputEventScreenDrag or e is InputEventMouseMotion
	if not motion and not e is InputEventScreenTouch and not (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT):
		return false
	var touch := e is InputEventScreenDrag or e is InputEventScreenTouch
	var id: int = e.index if touch else -2
	if touch:
		if not motion and not e.pressed:
			u.touches.erase(id)
			if u.pinching:
				if not u.touches:
					var preserved := aim if aim.get("op")=="rally_point" else {}
					u._cancel_press()
					aim = preserved
					redraw(u)
				return true
		elif not motion or u.touches.has(id):
			u.touches[id] = e.position
		if u.touches.size()>=2:
			var pair: Array = u.touches.values()
			var mid: Vector2 = (pair[0]+pair[1])*.5
			var span: float = pair[0].distance_to(pair[1])
			if not u.pinching:
				var preserved := aim if aim.get("op")=="rally_point" else {}
				cancel(u)
				aim = preserved
				u.pinching = true
				u.finger = -1
				u.pressed = ""
				redraw(u)
			elif motion and not u.hud.menu and not u.hud.legend and span>10 and u.pinch_span>10:
				u.zoom_to(u.zoom_level()*span/u.pinch_span,mid)
				u.stage.pan_view(midpoint-mid)
			midpoint = mid
			u.pinch_span = span
			return true
	if u.pinching:
		return true
	if motion:
		if u.finger==id:
			var prev: Vector2 = u.pointer
			u.pointer = e.position
			_drag(u,prev)
	elif e.pressed and u.finger==-1:
		u.finger = id
		u.origin = e.position
		u.pointer = e.position
		u.pressed = u.hit(e.position)
		_begin(u)
		if u.phase==u.PREP and mode=="map":
			u.redraw_camera()
		else:
			u.queue_redraw()
	elif not e.pressed and u.finger==id:
		u.finger = -1
		u.pointer = e.position
		if e.canceled or (u.phase==u.BATTLE and u.battle.paused and mode not in ["button","map","pan"]):
			cancel(u)
			redraw(u)
		else:
			_release(u)
		u.pressed = ""
	return true


func act(u,key: String) -> void:
	# A new selection or a team action supersedes the empty-camp hint.
	if u.message==NO_MEMBERS:
		u.message_time = 0
	var action := key.get_slice("/",1)
	var arg := key.get_slice("/",2)
	if u.command_rules() and (action in ["roster","assist","supply"] or action.begins_with("team")):
		return
	if not u.command_rules() and action in ["command","rally","production"]:
		return
	match action:
		"roster":
			roster.act(u,key)
		"assist":
			var on: bool = not u.prep.get("precise",true)
			u.prep.precise = on
			u.battle.d.city.precise = on
			u.profile.d.precise = on
			if not u.profile.save(u.profile_slot):
				u.tell("减速设置未保存")
			u.save_run()
		"command":
			var enable := not command_mode
			cancel(u)
			u.city.close()
			clear_command()
			command_mode = enable
		"rally":
			if u.phase==u.PREP:
				u.workshop.modal = ""
			start_aim(u,{"op":"rally_point","slot":int(arg)})
		"production":
			issue(u,{"op":"barrack_pause","slot":int(arg),"paused":key.get_slice("/",3)=="stop"})
		"clear":
			clear_command()
		"page":
			page = int(arg)
		"cancel":
			cancel(u)
		"cast":
			if order and quote.ok and issue(u,order):
				cancel(u)
		"skill":
			start_aim(u,{"op":"skill"})
		"locate":
			if points.has(key):
				locate_at(u,key,points[key])
		"team":
			var t := team(u,int(arg))
			if t:
				replace(t.ids,t.id)
				if _double(key):
					focus(u,t.get("pos",center(ids,u.view.field.gate)))
		"team_auto","team_star":
			var t := team(u,int(arg))
			var flag := "auto" if action=="team_auto" else "star"
			if t:
				issue(u,{"op":action,"team":t.id,"enabled":not t.get(flag,false)})
		"team_save":
			if ids and u.view.field.teams.size()<4:
				if issue(u,{"op":action,"ids":ids.duplicate()}) and u.view.field.teams:
					group = u.view.field.teams.back().id
		"team_depart":
			issue(u,{"op":action,"team":group})
		"team_update","team_disband":
			if confirm.get("key","")==key and confirm.get("ids",[])==ids:
				var o := {"op":action,"team":group}
				if action=="team_update":
					o.ids = ids.duplicate()
				if issue(u,o) and action=="team_disband":
					group = 0
				confirm = {}
			else:
				confirm = {"key":key,"ids":ids.duplicate()}
		"select_camp":
			var camp: Dictionary = u.view.city.barracks[int(arg)]
			var members: Array = from_camp.get(camp.instance_id,[])
			u.city.close()
			if u.command_rules():
				clear_command()
				command_mode = true
			if members:
				replace(members)
				u.sound.play("command_select")
			else:
				u.tell(NO_MEMBERS if u.continuous_field() else "已出城  0")
		"manage":
			if u.command_rules():
				clear_command()
			var camp: Dictionary = u.view.city.barracks[int(arg)]
			if u.city.id==camp.instance_id:
				u.city.close()
			else:
				u.city.select({"type":"building","id":camp.instance_id,"screen_rect":u.regions[key]})
				u.city.quick = not u.command_rules()
		"supply":
			var supply = u.hud.supply
			if arg in ["walk","teleport","count"] and stock_press!={"card_id":supply.id,"count":supply.count,"slot":supply.slot}:
				u.tell("储兵有变化，请重新选择")
			else:
				supply.field_act(u,key)
	redraw(u)


func center(members: Array,fallback: Vector2) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for uid in members:
		if by_id.has(uid):
			sum += position(by_id[uid])
			n += 1
	return sum/n if n else fallback
