extends RefCounted
const ArmyTheme = preload("res://army/view/army_theme.gd")
const Ink = preload("res://army/view/army_ink.gd")
const C = preload("res://army/data/config.gd")
const Battle = preload("res://army/sim/army_battle.gd")
const Units = preload("res://army/data/units.gd")
const BRONZE := ArmyTheme.HAIRLINE
const RIM := ArmyTheme.CREAM
const BLACK := ArmyTheme.INK
const STEEL := ArmyTheme.HAIRLINE
const CYAN := ArmyTheme.ICE
const CRIMSON := ArmyTheme.DANGER
const TRAY_Y := 618
const LANES := ["上路", "下路"]
const HEALTH := {"smart":"智能","always":"常显","minimal":"极简"}
const SupplyUI = preload("res://army/view/army_supply_ui.gd")
var supply := SupplyUI.new()
const FieldHud = preload("res://army/view/army_field_hud.gd")
var field_ui := FieldHud.new()
var inspected := {}
const ORDERS := {Battle.ATTACK: "进攻", Battle.HOLD: "驻守", Battle.RETREAT: "撤退"}
const RATIOS := {"third": "1/3", "half": "1/2", "all": "全部"}
var lane := -1
var mode := ""
var summon := ""
var menu := false
var legend := false
var was_paused := false
var transfer_rect := Rect2()
var pulse := 0.0
const ENRAGE_SECONDS := 2.2
var enrage_left := 0.0
var top_plate: Sprite2D
var _cache: SubViewport
var _canvas: Node2D
var _controls := {}
var _appearance := []


# Keep the plate under the live numbers and modal UI at native pixel density.
func attach_top(u) -> void:
	top_plate = Sprite2D.new()
	top_plate.show_behind_parent = true
	top_plate.centered = false
	top_plate.hide()
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	top_plate.material = blend
	u.add_child(top_plate)
	_cache = SubViewport.new()
	_cache.disable_3d = true
	_cache.gui_disable_input = true
	_cache.transparent_bg = true
	_cache.render_target_update_mode = SubViewport.UPDATE_DISABLED
	top_plate.add_child(_cache)
	top_plate.texture = _cache.get_texture()
	_canvas = Node2D.new()
	_canvas.texture_filter = u.texture_filter
	_cache.add_child(_canvas)
	_canvas.draw.connect(_paint_top.bind(u))


func close_legend(battle: Battle) -> void:
	legend = false
	battle.paused = was_paused


func cancel() -> void:
	supply.slot = -1
	mode = ""
	summon = ""


func overlay(u) -> Dictionary:
	var data := {"precision":"precision" in u and u.precision!="","show_world_bars":false,"tray_height":0.0, "selected_lane": lane, "summon_card_id": summon, "hold_flag_mode": mode == "flag",
		"selected_city_id": u.city.id, "selected_city_plot": u.city.plot,
		"hover_world": u.stage.screen_to_world(u._local(u.pointer))}
	if u.view.has("field"):
		return u.field.overlay(u,data)
	if mode == "summon" and supply.slot >= 0:
		data.dispatch_slot = supply.slot
		data.dispatch_count = supply.count
		if supply.target >= 0:
			data.hover_world = Vector2(supply.drop,C.LANE_Y[supply.target])
	if lane>=0 and mode=="":
		var key: String = u.hit(u.pointer)
		if key.begins_with("ratio/"):
			data.transfer_preview = u.battle.preview_transfer(lane, key.get_slice("/", 1))
	return data


func act(u, key: String, pos: Vector2) -> void:
	var b: Battle = u.battle
	if legend:
		if key in ["help", "ground", "dismiss"]:
			close_legend(b)
		return
	var parts := key.split("/")
	var id := parts[1] if parts.size() > 1 else ""
	if u.view.has("supply") and (parts[0] in ["supply","floor","policy","priority","stock_card","stock_count","reinforce","walk","aim","land","recall"] or (parts[0]=="ground" and supply.slot>=0)):
		supply.act(u,key,pos)
		return
	if lane < 0 and parts[0] in ["command", "flag", "ratio"]:
		u.tell("先选军旗")
		return
	match parts[0]:
		"help":
			was_paused = b.paused
			b.paused = true
			legend = true
			u.message_time = 0
		"city_view","front","danger":
			cancel()
			lane = -1
			u.travel(key=="city_view")
		"zoom_reset": u.reset_zoom()
		"health":
			var current: String = u.stage.hp_bar_mode() if u.stage.has_method("hp_bar_mode") else u.hp_mode
			u.hp_mode = HEALTH.keys()[(HEALTH.keys().find(current)+1)%HEALTH.size()]
			if u.stage.has_method("set_hp_bar_mode"):
				u.stage.set_hp_bar_mode(u.hp_mode)
		"shake":
			u.shaking = not (u.stage.shake_enabled() if u.stage.has_method("shake_enabled") else u.shaking)
			if u.stage.has_method("set_shake_enabled"):
				u.stage.set_shake_enabled(u.shaking)
		"speed":
			u.speed = 3 - u.speed
			if u.is_in_city() and not u.continuous_field():
				u.tell("回防 %d×" % u.speed)
		"pause":
			u.inspect({})
			lane = -1
			cancel()
			u.message_time = 0
			b.paused = true
			menu = true
		"resume":
			u.inspect({})
			b.paused = false
			menu = false
		"observe": menu = false
		"mute": u.sound.toggle()
		"cancel":
			cancel()
			lane = -1
		"lane":
			cancel()
			lane = -1 if lane == int(id) else int(id)
		"command":
			cancel()
			b.set_lane_command(lane, id)
			lane = -1
		"flag":
			cancel()
			mode = "flag"
		"ratio":
			var p := b.issue_transfer(lane, id)
			if p.ok:
				u.tell("调往%s %d 只 · 留下 %d 只" % [u.LANES[p.to_lane], p.count, p.left])
				lane = -1
				cancel()
			else:
				u.tell(p.reason)
		"summon":
			lane = -1
			if summon == id:
				cancel()
				return
			cancel()
			var p := b.preview_summon(id, 0, C.NEAR_END)
			if not p.ok:
				u.tell(p.reason)
				return
			mode = "summon"
			summon = id
			u.message_time = 0
		"ground":
			if menu:
				return
			var target: int = u.pick(pos)
			var x: float = u.world_x(pos)
			if target < 0:
				lane = -1
				cancel()
			elif mode == "summon":
				var p := b.issue_summon(summon, target, x)
				if p.ok:
					u.message_time = 0
					cancel()
				else:
					u.tell(p.reason)
			elif mode == "flag":
				if target == lane and b.set_lane_hold_x(lane, x):
					b.set_lane_command(lane, Battle.HOLD)
					u.tell(u.LANES[lane] + "已设旗驻守")
					lane = -1
					cancel()
				else:
					u.tell("请在%s己控区设旗" % u.LANES[lane])
			else:
				lane = -1


const BANNERS := {
	"boss_alpha_wolf":"噬月狼王 · 破雾来袭",
	"boss_broodmother":"毒巢蛛后 · 垂丝降临",
	"boss_iron_colossus":"黑铁巨像 · 撼地而来",
	"boss_crypt_lich":"墓园巫妖 · 幽灯聚魂",
	"boss_monarch":"无冕骨王 · 血月临城",
}


# Painted directly over the field. This never registers an input region.
func _banner(u, w: float) -> void:
	var row: Dictionary = u.stage.boss_banner()
	if not row or menu or legend or u.view.paused:
		return
	var t: float = row.phase
	var a := smoothstep(0.,.09,t)*(1.-smoothstep(.73,1.,t))
	var y := 151. if u.message_time>0 or not u.view.has("field") else 102.
	var center := Vector2(w*.5,y-19.*(1.-smoothstep(0.,.12,t)))
	var ink := Color("110f1c",.94*a)
	var gold := Color("e6bd78",a)
	var tint := Color(row.tint,a)
	for side in [-1.,1.]:
		var tip := center+Vector2(side*199.,0.)
		var upper := center+Vector2(0,-25)
		var lower := center+Vector2(0,25)
		var shoulder := Vector2(159.*side,0)
		u.draw_primitive([upper,upper+shoulder,lower+shoulder,lower],[ink],[])
		Ink.fill(u,[upper+shoulder,tip,lower+shoulder],ink)
		Ink.polyline(u,[upper,upper+shoulder,tip,lower+shoulder,lower],gold,1.5,true)
		Ink.line(u,tip,tip+Vector2(side*57.,0),tint,1.7,true)
		u.diamond(tip,12.,gold)
		u.diamond(tip,8.,ink)
		u.diamond(tip,5.,tint)
		var fin := center+Vector2(151.*side,0)
		Ink.polyline(u,[fin+Vector2(0,-31),fin+Vector2(side*9.,0),fin+Vector2(0,31)],tint,2.,true)
	u.label(BANNERS[row.kind],center.x,center.y,24,Color(tint.lightened(.44),a),true)


func draw(u) -> void:
	var v: Dictionary = u.view
	var w: float = u.width
	transfer_rect = Rect2()
	_top(u, v, w)
	_banner(u,w)
	if v.has("field"):
		field_ui.draw(u)
		return
	if not menu:
		_tray(u,v,w)
		if supply.slot >= 0:
			supply.draw(u)
			if mode == "summon":
				_guidance(u)
		elif mode:
			_guidance(u)
		elif lane>=0:
			_commands(u,v,w)
		u.city.draw(u)
		_edges(u,v,w)
		if v.paused:
			u.button("resume",Rect2(22,78,151,51),"继续战斗","primary",20)
			if inspected:
				_inspector(u)
	if legend:
		_legend(u)
	elif menu:
		_pause(u)


func _edges(u,v: Dictionary,w: float) -> void:
	if u.is_in_city():
		u.button("front",Rect2(w-108,302,104,55),"战场 →")
		u.icon("gold",Vector2(w-76,385),34)
		u.label(str(v.city.gold),w-31,385,20,u.GOLD)
	else:
		u.button("city_view",Rect2(4,302,104,55),"← 城内")
	for i in 2:
		var d: Dictionary = v.lanes[i].danger
		if not d.level:
			continue
		var r := Rect2(w-122,179 if not i else 438,116,52)
		var critical: bool = d.level==2
		var tint: Color = CRIMSON.lightened(.22+.18*sin(pulse*7)) if critical else u.GOLD
		u.regions["danger/%d"%i] = r
		ArmyTheme.thin_plate(u,r,Color("36161de3"),tint)
		u.label(u.LANES[i]+(" 攻门" if critical else "  %d"%d.enemy_count),r.get_center().x,r.get_center().y,19,tint,true)


func _plate(u,r: Rect2,fill: Color,rim: Color,cut := 9.0) -> void:
	ArmyTheme.thin_plate(u,r,Color(fill,.88),Color(rim,.62),roundi(cut*.65))


func _gem(u, p: Vector2, radius: float, tint: Color) -> void:
	u.diamond(p, radius + 2, BLACK)
	u.diamond(p, radius, tint.darkened(0.5))
	Ink.fill(u, [p + Vector2.LEFT * radius, p + Vector2.UP * radius,
		p + Vector2.RIGHT * radius, p], tint)
	Ink.fill(u, [p + Vector2.LEFT * radius, p, p + Vector2.DOWN * radius], tint.darkened(0.22))
	u.diamond(p, radius * 0.48, tint.lightened(0.52))


# Unit-size heraldry in a 36 px local coordinate system, independent of font glyphs.
func _mark(u, p: Vector2, action: String, color: Color, scale := 1.0) -> void:
	u.draw_set_transform(p, 0, Vector2.ONE * scale)
	match action:
		Battle.ATTACK:
			for side in [-1, 1]:
				u.draw_set_transform(p, side * PI * 0.25, Vector2.ONE * scale)
				Ink.fill(u, [Vector2(0,-23),Vector2(3,-16),Vector2(3,8),Vector2(-3,8),Vector2(-3,-16)], color)
				Ink.line(u, Vector2(0,-15), Vector2(0,7), color.darkened(0.45), 1.5)
				Ink.line(u, Vector2(-8,9), Vector2(8,9), color, 3)
				Ink.line(u, Vector2(0,10), Vector2(0,17), color, 3)
				u.diamond(Vector2(0,18), 3, color)
		Battle.HOLD:
			var shield := PackedVector2Array([Vector2(0,-18),Vector2(16,-12),Vector2(13,5),
				Vector2(8,13),Vector2(0,19),Vector2(-8,13),Vector2(-13,5),Vector2(-16,-12),Vector2(0,-18)])
			Ink.fill(u, shield.slice(0,8), color.darkened(0.65))
			Ink.polyline(u, shield, color, 2.5, true)
			Ink.line(u, Vector2(0,-12),Vector2(0,12),color,2.5)
			Ink.line(u, Vector2(-10,-4),Vector2(10,-4),color,2.5)
		"flag":
			Ink.line(u, Vector2(-10,-16), Vector2(-10,17), color, 3)
			u.diamond(Vector2(-10,-17), 4, color)
			Ink.fill(u, [Vector2(-7,-14),Vector2(1,-16),Vector2(10,-11),Vector2(18,-12),
				Vector2(13,-4),Vector2(17,4),Vector2(9,5),Vector2(0,1),Vector2(-7,3)], color)
			u.diamond(Vector2(4,-6), 4, color.darkened(0.6))
			Ink.line(u, Vector2(-17,17),Vector2(-3,17),color,2)
		Battle.RETREAT:
			Ink.arc(u, Vector2(4,3), 11, -PI * 0.5, PI * 0.5, 18, color, 5, true)
			Ink.line(u, Vector2(4,14),Vector2(-8,14),color,5)
			Ink.line(u, Vector2(5,-8),Vector2(-9,-8),color,5)
			Ink.fill(u, [Vector2(-19,-8), Vector2(-5,-18), Vector2(-5,2)], color)
		"transfer":
			for d in [-1, 1]:
				Ink.line(u, Vector2(-16*d,-6*d),Vector2(12*d,-6*d),color,4)
				Ink.fill(u, [Vector2(20*d,-6*d),Vector2(9*d,-14*d),Vector2(9*d,2*d)],color)
		"skull":
			Ink.circle(u, Vector2(0,-4), 15, color, true, -1, true)
			u.draw_rect(Rect2(-9,2,18,13), color)
			for side in [-1,1]:
				Ink.circle(u, Vector2(side*6,-3), 4.5, BLACK)
				Ink.line(u, Vector2(side*3,10),Vector2(side*3,16),BLACK,2)
				Ink.fill(u, [Vector2(11*side,-11), Vector2(21*side,-19),
					Vector2(18*side,-7),Vector2(11*side,-2)],color)
			Ink.fill(u, [Vector2(0,1),Vector2(3,7),Vector2(-3,7)],BLACK)
		"pause":
			for side in [-1,1]:
				u.draw_rect(Rect2(7*side-3,-12,6,24),color)
		"menu":
			for y in [-9,0,9]:
				Ink.line(u, Vector2(-13,y),Vector2(13,y),color,3)
		"mute", "silent":
			Ink.fill(u, [Vector2(-15,-5),Vector2(-9,-5),Vector2(0,-13),
				Vector2(0,13),Vector2(-9,5),Vector2(-15,5)],color)
			if action == "mute":
				for radius in [8,14]:
					Ink.arc(u, Vector2.ZERO,radius,-0.83,0.83,18,color,2.5,true)
			else:
				for side in [-1,1]:
					Ink.line(u, Vector2(4,side*6),Vector2(16,-side*6),color,3)
	u.draw_set_transform(Vector2.ZERO)


static func hold_seconds(v: Dictionary) -> int:
	return ceili(maxi(0,v.wave.time_limit_ticks-v.tick)/float(C.TICK_HZ))


func _meter(u,left: float,w: float,text: String,value: float,cap: float,tint: Color) -> void:
	u.label(text,left+w/2,25,19,u.CREAM)
	u.draw_rect(Rect2(left,45,w,4),Color("314252"))
	u.draw_rect(Rect2(left,45,w*clampf(value/maxf(cap,1),0,1),4),tint)


static func objective_label(v: Dictionary) -> String:
	return _objective_state(v).text


static func _objective_state(v: Dictionary) -> Dictionary:
	if v.wave.wave_type=="timed_hold":
		var secs := hold_seconds(v)
		return {"text":"坚守   %d 秒"%secs,"seconds":secs}
	if v.wave.wave_type=="boss_hunt":
		var title: String = v.wave.get("boss_name","无冕骨王")
		for unit in v.units:
			if not unit.is_boss:
				continue
			var lead := C.COLOSSUS_WARNING if unit.kind=="boss_iron_colossus" else C.SLAM_WARNING
			var warning: bool = unit.kind in C.SLAM_BOSSES and unit.slam_tick-v.tick<=lead
			var rage: bool = unit.get("enraged",false)
			if rage:
				title += " · 狂怒"
			if warning:
				title += " · 重击"
			return {"text":"%s   %d / %d"%[title,unit.hp,unit.initial_max_hp],
				"value":unit.hp,"cap":unit.initial_max_hp}
		for row in v.wave.plan:
			if row.kind in Units.BOSSES:
				if v.has("field"):
					return {"text":"%s  %ds"%[title,ceili((row.due_tick-v.tick)*C.STEP)]}
				return {"text":"%s  %ds · %s"%[title,ceili((row.due_tick-v.tick)*C.STEP),LANES[v.wave.boss_lane]]}
	var objective := "敌营"
	if v.wave.wave_type=="timed_siege":
		objective = "破垒  %.1fs"%maxf(0,(v.wave.time_limit_ticks-v.tick)*C.STEP)
	elif v.wave.wave_type=="normal":
		# The last dispatch ends breach victory even while the production window is open.
		var summary: Dictionary = v.get("summary",{})
		var pending: int = summary.get("pending",1 if v.window_open else 0)
		if pending==0:
			var alive := 0
			for unit in v.units:
				if unit.enemy:
					alive += 1
			var label := "剩余 %d 名敌人" if v.get("field",{}).has("wall_x") else "清场 · 剩余 %d 敌"
			return {"text":label%alive,"value":alive,"cap":maxi(1,summary.get("plan_total",alive))}
	return {"text":"%s    %d / %d"%[objective,v.camp_hp,v.wave.camp_hp],"value":v.camp_hp,"cap":v.wave.camp_hp}


func _objective(u,v: Dictionary,x: float) -> void:
	var goal := _objective_state(v)
	if v.wave.wave_type=="timed_hold":
		u.icon("hourglass",Vector2(x-100,30),40)
		u.label(goal.text,x+8,30,24,u.RED if goal.seconds<=10 else u.ICE,true)
	elif v.wave.wave_type=="boss_hunt":
		if not goal.has("value"):
			u.label(goal.text,x,30,21,u.RED,true)
			return
		_meter(u,x-163,326,goal.text,goal.value,goal.cap,CRIMSON)
		if enrage_left>0:
			u.panel(Rect2(x-138,75,276,47),Color("411824de"),u.RED)
			u.label("血月狂怒" if v.has("field") else "血月狂怒 · 双路禁卫",x,98,21,u.RED,true)
	else:
		_meter(u,x-136,272,goal.text,goal.value,goal.cap,CRIMSON)


func _paint_top(u) -> void:
	if not _appearance:
		return
	var w: float = _appearance[0]
	var hover: String = _appearance[5]
	# Leave the painted crescent clear between the objective and buttons.
	var cuts := [0.0,w*0.48+165,w*0.661,w*0.726,w-250,w]
	var shade := [0.89,0.89,0.21,0.21,0.89,0.89]
	for i in range(1,cuts.size()):
		var a := Color("091422",shade[i-1])
		var b := Color("091422",shade[i])
		var x: float = cuts[i-1]
		var end: float = cuts[i]
		_canvas.draw_primitive([Vector2(x,0),Vector2(end,0),Vector2(end,44),Vector2(x,44)],
			[a,b,Color(b,b.a*0.82),Color(a,a.a*0.82)],[])
		_canvas.draw_primitive([Vector2(x,44),Vector2(end,44),Vector2(end,78),Vector2(x,78)],
			[Color(a,a.a*0.82),Color(b,b.a*0.82),Color(b,0),Color(a,0)],[])
	ArmyTheme.draw_resource_wc(_canvas,"shield",Rect2(9,8,46,46))
	ArmyTheme.draw_resource_wc(_canvas,"soul",Rect2(229,7,46,46))
	for key in _controls:
		var r: Rect2 = _controls[key]
		var text: String = {"speed":"%d×"%_appearance[2],"zoom_reset":"复位","help":"?"}.get(key,"")
		var style := "ice" if key=="speed" and _appearance[2]==2 else "thin"
		ArmyTheme.btn(_canvas,r,text,u.SANS,style,18 if key=="zoom_reset" else 21,hover==key)
		if key=="mute":
			_mark(_canvas,r.get_center(),"silent" if _appearance[3] else "mute",u.CREAM,.78)
		elif key=="pause":
			_mark(_canvas,r.get_center(),"menu" if _appearance[4] else "pause",u.CREAM,.78)


func _top(u,v: Dictionary,w: float) -> void:
	_meter(u,62,146,"%d / %d"%[v.city.gate_hp,C.GATE_HP],v.city.gate_hp,C.GATE_HP,Color("c98d64"))
	_meter(u,279,128,"%d / %d"%[v.available_mana,v.city.mana_cap],v.available_mana,v.city.mana_cap,u.ICE)
	if v.has("supply") and not u.command_rules():
		SupplyUI.meter(u,v)
	elif v.reserved and not u.command_rules():
		u.panel(Rect2(268,66,146,34))
		u.label("预留 %d 灵"%v.reserved,341,83,18,u.ICE)
	_objective(u,v,w*.48)
	var slow_x := w-(450 if u.continuous_field() else 400)
	if u.city_slow():
		u.label("0.25×" if u.continuous_field() else "城内 0.25×",slow_x,31,19,u.ICE,true)
	elif not u.command_rules() and u.get("precision") and u.playback_speed()==C.PRECISE_SPEED:
		u.label("0.35×",slow_x,31,19,u.GOLD,true)
	var reset := not is_equal_approx(u.zoom_level(),1)
	if not _appearance or w!=_appearance[0] or reset!=_appearance[1]:
		_controls.clear()
		if u.command_rules():
			if reset:
				_controls.zoom_reset = Rect2(w-221,6,74,50)
			_controls.speed = Rect2(w-137,6,58,50)
			_controls.pause = Rect2(w-69,6,54,50)
		else:
			if reset:
				_controls.zoom_reset = Rect2(w-328,6,74,50)
			for i in 4:
				_controls[["speed","mute","pause","help"][i]] = Rect2(w-245+i*60,6,54,50)
	var hover := ""
	for key in _controls:
		u.regions[key] = _controls[key]
		if _controls[key].has_point(u.pointer):
			hover = key
	# canvas_items stretch is applied by the root viewport after CanvasItem
	# transforms. Include it when allocating the offscreen texture.
	var density := maxf(1.,float(u.get_viewport().size.y)/u.get_viewport_rect().size.y)
	var pixels := Vector2i((Vector2(w,78)*density).ceil())
	var appearance := [w,reset,u.speed,u.sound.muted,v.paused,hover,pixels]
	if _appearance!=appearance:
		_appearance = appearance
		_cache.size = pixels
		_canvas.scale = Vector2(pixels)/Vector2(w,78)
		top_plate.scale = Vector2.ONE/_canvas.scale
		_cache.render_target_update_mode = SubViewport.UPDATE_ONCE
		_canvas.queue_redraw()
	u.rogue.strip(u,v.roguelike,Vector2(w-224,70),true)


func _tray(u,v: Dictionary,w: float) -> void:
	var x := 22.0
	if v.has("supply"):
		SupplyUI.tray(u,v)
	for b in [] if v.has("supply") else v.city.barracks:
		if not b.card:
			continue
		var card: Dictionary = b.card
		var r := Rect2(x,TRAY_Y,107,86)
		var chosen: bool = summon==card.id
		var ready: bool = u.battle.preview_summon(card.id,b.lane,C.NEAR_END).ok
		if not card.over_mana_cap:
			u.regions["summon/"+card.id] = r
		ArmyTheme.thin_plate(u,r,Color("163847ec") if chosen else Color("0c1420dd"),u.ICE if chosen else u.EDGE)
		u.portrait(card,Rect2(x+5,TRAY_Y+4,69,72),chosen)
		u.icon("soul",Vector2(x+85,TRAY_Y+23),26)
		u.label(str(card.cost),x+85,TRAY_Y+50,20,u.ICE if ready else u.RED)
		if card.over_mana_cap:
			u.panel(Rect2(x+3,TRAY_Y+49,101,33))
			u.label("超上限",x+54,TRAY_Y+65,18,u.RED)
		elif v.window_open and b.next_tick<v.wave.time_limit_ticks:
			u.draw_rect(Rect2(x+6,TRAY_Y+78,95,3),u.EDGE)
			u.draw_rect(Rect2(x+6,TRAY_Y+78,95*b.progress,3),u.ICE)
		x += 117
	for i in 2:
		var line: Dictionary = v.lanes[i]
		var r := Rect2(w-304+i*145,TRAY_Y,132,86)
		u.regions["lane/%d"%i] = r
		var p := r.get_center()
		var color: Color = {Battle.ATTACK:Color("87404a"),Battle.HOLD:Color("295577"),Battle.RETREAT:Color("63567b")}[line.command]
		ArmyTheme.thin_plate(u,r,Color("0c1420e0"),u.ICE if lane==i else u.EDGE)
		var cloth := PackedVector2Array([p+Vector2(-52,-30),p+Vector2(-7,-30),p+Vector2(-7,29),
			p+Vector2(-29,16),p+Vector2(-52,29)])
		Ink.fill(u,cloth,color.lightened(.15) if lane==i else color)
		Ink.line(u,p+Vector2(-56,-31),p+Vector2(-3,-31),u.MUTED,2)
		_mark(u,p-Vector2(29,7),"flag" if line.command==Battle.HOLD and line.hold_x!=C.NEAR_END else line.command,u.CREAM,.79)
		u.label(u.LANES[i],p.x+29,p.y-15,19,u.ICE if lane==i else u.CREAM,true)
		u.label(str(line.count),p.x+29,p.y+15,21,u.CREAM)


func _commands(u,v: Dictionary,w: float) -> void:
	var x := w-789
	if v.city.has("flags"):
		var names := []
		for f in v.city.flags:
			if f.lane==lane or v.units.any(func(row): return row.get("flag",0)==f.id and row.lane==lane):
				names.append(f.name)
		u.panel(Rect2(x,465,378,48))
		u.label("整路改令 · "+"、".join(names),x+189,489,18,u.GOLD)
	transfer_rect = Rect2(x,515,762,92)
	ArmyTheme.thin_plate(u,transfer_rect,Color("0a1523f2"))
	for i in 4:
		var cmd: String = [Battle.ATTACK,Battle.HOLD,Battle.RETREAT,"flag"][i]
		var key := "command/"+cmd if cmd in ORDERS else cmd
		var r := Rect2(x+10+i*90,525,82,72)
		var active: bool = cmd==v.lanes[lane].command
		u.button(key,r,"","ice" if active else "")
		_mark(u,r.get_center()-Vector2(0,13),cmd,u.ICE if active else u.CREAM,.61)
		u.label(ORDERS.get(cmd,"集结旗"),r.get_center().x,578,18,u.CREAM)
	for i in RATIOS.size():
		var k: String = RATIOS.keys()[i]
		var p: Dictionary = u.battle.preview_transfer(lane,k)
		var cx := x+430+i*128
		u.button("ratio/"+k,Rect2(cx-58,548,116,49),"%s  ·  %d"%[RATIOS[k],p.count] if p.ok else RATIOS[k],"ice" if p.ok else "off")
		if i==2:
			var bell := "渡魂铃 · " if p.get("soul_bell",false) else ""
			var info: String = "调往%s    %s%.1fs   ·   受限 %d"%[u.LANES[1-lane],bell,p.eta_sec,p.blocked_count] if p.ok else p.reason
			u.label(info,x+560,531,18,u.MUTED)


static func transfer_text(p: Dictionary) -> String:
	if not p.ok:
		return p.reason
	var bell := "渡魂铃 · " if p.get("soul_bell",false) else ""
	return "调 %d   留 %d     %s%.1fs 抵达" % [p.count, p.left, bell, p.eta_sec]


func lantern_hint(u) -> String:
	var to: int = u.pick(u.pointer)
	if mode != "summon" or to < 0 or supply.slot>=0:
		return ""
	var p: Dictionary = u.battle.preview_summon(summon,to,u.world_x(u.pointer))
	if not p.get("lantern_path",false):
		return ""
	return "异路灯 · %.1fs   失控退灵不返灯"%[p.channel_ticks*C.STEP]


func _guidance(u) -> void:
	var hint: String = "控区落点" if mode == "summon" else u.LANES[lane] + "插旗"
	u.button("cancel", Rect2(u.width / 2 - 91, 81, 182, 50), hint + " · 取消", "ice")
	var lamp := lantern_hint(u)
	if lamp:
		_plate(u,Rect2(u.width/2-412,136,313,42),BLACK,RIM)
		u.label(lamp,u.width/2-256,157,18,RIM)


func _legend(u) -> void:
	var x: float = u.width / 2
	var help: Rect2 = u.regions.help
	u.regions.clear()
	u.draw_rect(Rect2(0, 0, u.width, 720), Color("030916c9"))
	u.regions.help = help
	_plate(u, help, BLACK, STEEL)
	u.label("?", help.get_center().x, 35, 26, RIM, true)
	var panel := Rect2(x - 411, 69, 822, 582)
	u.panel(panel, Color("0c1b2dfc"), RIM, true)
	u.label("战场图例与机制速查", x, 117, 29, RIM, true)
	var rows := [
		["控制区", "近门即时 · 中段 2 秒 · 远端 4 秒。引导中失控会退灵。"],
		["生命与衰败", "亮绿是余血，暗绿可治疗，紫纹是衰败损失的上限。"],
		["封锁兵营", "攻击敌兵营可推迟该路出兵，每路累计最多 12 秒。"],
		["跨路调兵", "接敌、定身或在途受限。抵达后听目标路命令。"],
		["普通波", "提前破营，或守住城门并清掉全部来敌。"],
	]
	for i in rows.size():
		var p := Vector2(x - 339, 178 + i * 69)
		Ink.line(u, Vector2(x - 372, p.y - 34), Vector2(x + 372, p.y - 34), STEEL)
		match i:
			0:
				for j in 3:
					_gem(u, p + Vector2(22 * (j - 1), 0), 9, [Color("7de9b6"), CYAN, Color("4884ff")][j])
			1:
				for j in 3:
					u.draw_rect(Rect2(p.x - 33 + 22 * j, p.y - 6, 22, 12),
						[Color("49f2be"), Color("12504e"), Color("59376e")][j])
				for j in 4:
					Ink.line(u, p + Vector2(11 + 5*j, 5), p + Vector2(15 + 5*j, -5), Color("b088cc"), 2)
			2:
				for j in range(-2, 3):
					u.draw_set_transform(p + Vector2(12*j, 0), 0.0, Vector2(1, 0.5 if j%2 else 0.9))
					Ink.arc(u, Vector2.ZERO, 9, 0, TAU, 24, CYAN if j%2 else RIM, 3, true)
				u.draw_set_transform(Vector2.ZERO)
			3: _mark(u, p, "transfer", CYAN)
			4:
				_mark(u, p + Vector2(-17, 0), Battle.ATTACK, RIM, 0.78)
				_mark(u, p + Vector2(17, 0), Battle.HOLD, CYAN, 0.78)
		u.label(rows[i][0], x - 284, p.y, 19, u.ICE, true, true)
		u.label(rows[i][1], x - 165, p.y, 18, u.CREAM, false, true)
	u.label("攻城须限时破垒   ·   坚守须守到计时结束   ·   讨伐须击杀首领", x, 491, 19, u.RED)
	u.label("点营调派储兵，拖灵力条调保留。军旗下令" if u.view.has("supply") else "头像旁为增援费，蓝条为出兵进度。点军旗下令",x,519,18,u.MUTED)
	u.label("左划入城 · 点告警回防 · 暂停点兵 · 双指缩放 · 双击空地复位",x,550,18,u.ICE)
	for i in 4:
		var cx := x-280+i*160
		_mark(u,Vector2(cx,578),[Battle.ATTACK,Battle.HOLD,"flag",Battle.RETREAT][i],RIM,0.69)
		u.label(["进攻","驻守","插旗","撤退"][i],cx+53,578,18,u.CREAM)
	u.button("dismiss", Rect2(x - 112, 597, 224, 48), "返回战场", "gold", 20)
	u.regions["legend_panel"] = panel


func _pause(u) -> void:
	u.regions.clear()
	if u.command_rules():
		_command_pause(u)
		return
	var x: float = u.width-329
	var panel := Rect2(x,77,309,580)
	ArmyTheme.thin_plate(u,panel,Color("0c1420f1"))
	u.label("暂停",x+78,117,26,u.CREAM,true)
	u.button("help",Rect2(x+230,92,52,50),"?","",23)
	var hp: String = u.stage.hp_bar_mode() if u.stage.has_method("hp_bar_mode") else u.hp_mode
	var shake: bool = u.stage.shake_enabled() if u.stage.has_method("shake_enabled") else u.shaking
	var actions := {"resume":"继续战斗","observe":"观察 · 点兵","health":"血条   "+HEALTH.get(hp,"智能"),
		"shake":"震屏   "+("开" if shake else "关"),"mute":"开声" if u.sound.muted else "静音",
		"home":"回主城","restart":"重开本局","exit":"保存退出"}
	if u.view.has("field"):
		var on: bool = u.prep.get("precise",true)
		u.button("field/assist",Rect2(x-236,91,218,54),"精确减速    "+("开" if on else "关"),"ice" if on else "")
	elif u.view.city.has("flags"):
		u.button("team/assist",Rect2(x-236,91,218,54),"精确减速    "+("开" if u.prep.precise else "关"),"ice" if u.prep.precise else "")
	var y := 155
	for key in actions:
		u.button(key,Rect2(x+23,y,263,51),actions[key],"primary" if key=="resume" else "",20)
		y += 60
	u.regions.pause_panel = panel


func _command_pause(u) -> void:
	var left: float = u.width*.5-264
	var box := Rect2(left,169,528,382)
	ArmyTheme.thin_plate(u,box,Color("0b1421fa"),u.EDGE)
	u.label("暂停",left+264,207,25,u.CREAM,true)
	u.button("resume",Rect2(left+20,240,488,62),"继续战斗","gold",23)
	for i in 4:
		var r := Rect2(left+20+i%2*248,314+floori(i*.5)*62,240,54)
		u.button(["observe","home","restart","exit"][i],r,["暂停点兵","回主城","重开本局","保存退出"][i],"ice" if i==0 else "",20)
	u.draw_line(Vector2(left+20,450),Vector2(left+508,450),u.EDGE)
	var labels := ["血条:"+HEALTH[u.stage.hp_bar_mode()],"震屏:"+("开" if u.stage.shake_enabled() else "关"),
		"声音:"+("关" if u.sound.muted else "开"),"速查 ?"]
	for i in 4:
		u.button(["health","shake","mute","help"][i],Rect2(left+20+i*124,472,116,54),labels[i])
	u.regions.pause_panel = box


func _inspector(u) -> void:
	var c := inspected
	var x: float = 20 if u.pointer.x>u.width/2 else u.width-437
	var r := Rect2(x,150,417,309)
	ArmyTheme.thin_plate(u,r,Color("0c1420f2"))
	u.regions.inspect_panel = r
	var portrait := Rect2(x+12,167,130,129)
	if c.enemy:
		ArmyTheme.draw_unit_wc(u,c.kind,portrait,true,c.get("enraged",false))
	else:
		u.portrait(c,portrait)
	var current: int = c.current_max_hp
	u.label(c.name,x+257,188,22,u.CREAM,true)
	u.label("生命  %d / %d"%[c.hp,c.initial_max_hp],x+257,225,19,u.ICE)
	u.label("可治 %d    衰败 %d"%[current-c.hp,c.initial_max_hp-current],x+257,261,18,u.MUTED)
	var tags := []
	var names := {"root_until":"定身","slow_until":"减速","poison_until":"中毒","frost_until":"寒霜"}
	for status in names:
		if c.get(status,0)>u.view.tick:
			tags.append(names[status])
	if c.get("enraged",false):
		tags.append("狂怒")
	if not tags:
		tags.append("交战" if c.engaged else "行军")
	var period: float = u.battle._cooldown(c)*C.STEP
	u.label("伤害 %d   每 %.2f 秒   稳定 %.1f 秒"%[c.damage,period,c.stable_ticks_left*C.STEP],x+208,310,18,u.CREAM)
	u.label(" · ".join(tags),x+208,347,18,u.ICE)
	var step := minf(60,379.0/maxi(1,c.organs.size()))
	for i in c.organs.size():
		u._draw_organ_badge(u,c.organs[i],Rect2(x+208+step*(i-c.organs.size()*.5),379,step,step))
