extends RefCounted
const C = preload("res://army/data/config.gd")
const ThemeArt = preload("res://army/view/army_theme.gd")
const Units = preload("res://army/data/units.gd")
const PAGE := 6
const DESKTOP := [
	["team","左键点选或拖框，Shift 增减。"],
	["move","右键点地移动、点敌集火。Ctrl 加右键沿途迎敌。"],
	["focus","中键拖动或 WASD 移镜头。1~4 选队，再按定位。"]
]
const GUIDE := [
	["move","点友军增减人数，双击选中同屏的相同造物。"],
	["team","长按空地后拖动选兵。长按头像上下拖动调人数。"],
	["attack_move","点空地直接前往，长按目的地沿途迎敌。"],
	["focus","点敌人集火，长按另一名友军跟随。"],
	["auto","保存编队后自动补员，点此图标开关。"],
	["star","点亮后优先补员，每次只选一队。"],
	["teleport","守住引魂台就能在附近传送，敌人靠近时暂停传送。"]
]
const COMMAND_PC := [
	["team","左键点选或拖框，Shift 增减，双击选同类。"],
	["move","右键移动，双击疾走，点城内撤回。"],
	["focus","右键点敌人集火，选兵营后右键设集结点。"],
	["eye","中键拖动或 WASD 移镜，滚轮缩放。"]
]
const COMMAND_TOUCH := [
	["team","点指挥后拖框，点友军增减，双击选同类。"],
	["move","点地移动，双击疾走，点城内撤回。"],
	["focus","点敌人集火，点兵营小旗改集结点。"],
	["eye","双指移镜或缩放，也可以拖小地图。"]
]
var art: Script = ThemeArt


func icon(u,id: String,p: Vector2,tint: Color,size := 36.0) -> void:
	if art.has_method("action_icon"):
		art.call("action_icon",u,id,Rect2(p-Vector2.ONE*size/2,Vector2.ONE*size),tint)
	elif id=="gate":
		u.icon("tower",p,size)
	elif id in ["attack","attack_move","focus","defend","retreat"]:
		u.hud._mark(u,p,{"defend":"HOLD","retreat":"RETREAT"}.get(id,"ATTACK"),tint,size/46)


func action(u,key: String,id: String,r: Rect2,on := false,enabled := true) -> void:
	var tint: Color = u.MUTED if not enabled else (u.ICE if on else u.CREAM)
	u.hud._plate(u,r,Color("1a3d50") if on else u.INK,tint if on else u.EDGE)
	icon(u,id,r.get_center(),tint)
	if enabled:
		u.regions[key] = r


func _travel(u,inside: bool) -> void:
	# Reserve the same full-size target on both sides of the wall.
	var slot := Rect2(u.width-400,0,64,62)
	if not u.continuous_field():
		slot = Rect2(u.width-69 if inside else 9,316,60,62)
	action(u,"front" if inside else "city_view","advance" if inside else "gate",slot)


func draw(u) -> void:
	var f = u.field
	f.points.clear()
	if u.hud.legend:
		var guide := GUIDE.filter(func(row): return row[0] not in ["auto","star"] or u.view.supply.has("assembly"))
		if not OS.has_feature("mobile"):
			guide = DESKTOP+guide.slice(4)
		guide.push_front(["advance","点兵营头像选本营现役兵，点右侧改新兵去向。"])
		if u.command_rules():
			guide = COMMAND_TOUCH if f.last_touch else COMMAND_PC
		var y := 360-(guide.size()*53+117)/2
		u.dialog(678,guide.size()*53+117)
		for row in guide:
			icon(u,row[0],Vector2(u.width/2-290,y+43),u.ICE)
			u.label(row[1],u.width/2-254,y+43,18,u.CREAM,false,true)
			y += 53
		u.button("dismiss",Rect2(u.width/2-85,y+38,170,54),"继续")
		return
	if u.hud.menu:
		u.hud._pause(u)
		return
	if u.view.paused:
		u.button("resume",Rect2(22,78,151,51),"继续战斗","primary",20)
		if u.hud.inspected:
			u.hud._inspector(u)
		return
	if f.roster.active:
		f.roster.draw(u)
		return
	u.hud.supply.field_camps(u)
	if f.aim:
		if u.is_in_city() and not u.command_rules():
			_travel(u,true)
		draw_aim(u)
		return
	if f.mode=="box":
		var rect := Rect2(u.origin,u.pointer-u.origin).abs()
		u.draw_rect(rect,Color(u.ICE,.13))
		u.draw_rect(rect,u.ICE,false,2.0,true)
	if f.order and f.mode not in ["","pan","box","button"]:
		var marker: Vector2 = (u.pointer+Vector2(0,-78)).clamp(Vector2(46,115),Vector2(u.width-46,601))
		u.glow(marker,64,Color(u.INK,.95))
		icon(u,f.order.op,marker,u.ICE if f.quote.ok else u.RED,42)
	if u.city.open():
		u.city.draw(u)
		return
	if u.command_rules():
		_alerts(u)
		return
	if u.is_in_city():
		var offset := 98 if u.continuous_field() else 0
		u.icon("gold",Vector2(38+offset,142),36)
		u.label(str(u.view.city.gold),95+offset,142,20,u.GOLD)
		_travel(u,true)
	else:
		_travel(u,false)
	_selection(u)
	if u.continuous_field():
		_squads(u)
		_alerts(u)
	else:
		_alerts(u)
		_squads(u)


# Keep input regions live, but cache only what the strip actually displays.
func command_selection(u) -> Dictionary:
	var f = u.field
	if not f.ids or f.aim or u.city.open():
		return {}
	var groups: Dictionary = f.groups()
	if f.page>=groups.size():
		f.page = 0
	var n := mini(PAGE,groups.size()-f.page)
	var width := n*71+170+(58 if groups.size()>PAGE else 0)
	var end_cards: float = u.camp_art.COMMAND_X+(u.camp_art.COMMAND_WIDTH+7)*u.view.city.barracks.size()
	var x := maxf(end_cards+10,(u.width-width)*.5)
	var strip := {"faces":[],"more":groups.size()>PAGE}
	for i in range(f.page,f.page+n):
		var kind: String = groups.keys()[i]
		var list: Array = groups[kind]
		var row: Dictionary = f.by_id[list[0]]
		strip.faces.append([x,row.kind,row.organs,u.creation_variants(row.kind,row.organs),list.size()])
		u.regions["field/face/"+kind] = Rect2(x,629,65,65)
		x += 71
	if strip.more:
		u.regions["field/page/%d"%((f.page+PAGE) if f.page+PAGE<groups.size() else 0)] = Rect2(x,631,51,60)
		x += 58
	strip.x = x
	u.regions["field/retreat"] = Rect2(x,630,103,62)
	u.regions["field/clear"] = Rect2(x+111,630,58,62)
	return strip


func _selection(u) -> void:
	var f = u.field
	if not f.pool and not f.group:
		return
	var groups: Dictionary = f.groups()
	if f.page>=groups.size():
		f.page = 0
	var x := 18
	for i in range(f.page,mini(f.page+PAGE,groups.size())):
		var kind: String = groups.keys()[i]
		var list: Array = groups[kind]
		var n := list.filter(func(uid): return uid in f.ids).size()
		var r := Rect2(x,535,74,74)
		u.draw_circle(r.get_center(),35,u.INK)
		u.draw_arc(r.get_center(),35,0,TAU,40,u.ICE if n else u.EDGE,2,true)
		u.camp_art.face(u,f.by_id[list[0]],Rect2(x+7,541,60,60))
		u.draw_circle(Vector2(x+60,595),15,u.INK)
		u.label(str(n),x+60,595,19,u.ICE if n else u.MUTED)
		u.regions["field/face/"+kind] = r
		x += 81
	if groups.size()>PAGE:
		action(u,"field/page/%d"%((f.page+PAGE) if f.page+PAGE<groups.size() else 0),"next",Rect2(x,544,51,58))
	# Fixed between the fourth barracks and four squad cards, even in town.
	var middle: float = u.width*.5+70
	if f.ids:
		u.draw_circle(Vector2(middle-106,661),25,u.INK)
		u.label(str(f.ids.size()),middle-106,661,21,u.ICE)
		u.regions["field/total"] = Rect2(middle-131,636,50,50)
		action(u,"field/retreat","retreat",Rect2(middle-74,631,60,60))
		if u.view.supply.has("assembly") and u.view.field.teams.size()<4 and not f.group:
			action(u,"field/team_save","team",Rect2(middle-7,631,60,60))
	action(u,"field/clear","close",Rect2(middle+60,631,60,60))


func _squads(u) -> void:
	var teams: Array = u.view.field.teams
	if not teams:
		return
	var f = u.field
	var x: float = u.width-12-102*teams.size()
	for index in teams.size():
		var t: Dictionary = teams[index]
		var r := Rect2(x,611,94,94)
		u.hud._plate(u,r,Color("152338"),u.GOLD if t.id==f.group else u.EDGE)
		var portraits := []
		var kinds := []
		for uid in t.ids:
			if f.by_id.has(uid):
				var row: Dictionary = f.by_id[uid]
				if f.shape(row) not in kinds:
					kinds.append(f.shape(row))
					portraits.append(row)
		if not portraits:
			for row in t.get("cards",[]):
				if row is Dictionary and row.has("kind"):
					portraits.append(row)
				elif row is String and row in u.view.city.cards:
					portraits.append(u.view.city.cards[row])
		if portraits.size()>1:
			u.camp_art.face(u,portraits.back(),Rect2(x+34,612,54,59))
			u.camp_art.face(u,portraits.front(),Rect2(x+4,619,54,59))
		elif portraits:
			u.camp_art.face(u,portraits.front(),Rect2(x+17,612,60,63))
		else:
			icon(u,"team",Vector2(x+47,646),u.MUTED)
		u.label("%d/%d"%[t.arrived,t.total],x+47,687,19,u.CREAM)
		if t.star:
			icon(u,"star",Vector2(x+13,620),u.GOLD,24)
		if t.auto:
			icon(u,"auto",Vector2(x+81,620),u.ICE,24)
		u.label(str(index+1),x+12,685,16,u.GOLD)
		if t.get("unavailable",[]):
			u.label("!",x+83,685,20,u.RED)
		u.regions["field/team/%d"%t.id] = r
		x += 102
	var selected: Dictionary = f.team(u,f.group)
	if not selected:
		return
	var right: float = u.width
	var y := 543
	x = right-72
	action(u,"field/team_auto/%d"%f.group,"auto",Rect2(x,y,56,56),selected.auto)
	action(u,"field/team_star/%d"%f.group,"star",Rect2(x-64,y,56,56),selected.star)
	action(u,"field/team_disband","remove",Rect2(x-128,y,56,56),f.confirm.get("key")=="field/team_disband")
	x -= 192
	if f.ids and (selected.ids.size()!=f.ids.size() or f.ids.any(func(uid): return uid not in selected.ids)):
		action(u,"field/team_update","swap",Rect2(x,y,56,56),f.confirm.get("key")=="field/team_update")
		x -= 64
	if selected.waiting and selected.arrived>0:
		u.button("field/team_depart",Rect2(x-102,y,158,56),"提前派出 %d 人"%selected.arrived,"ice")
	if selected.has("targets"):
		action(u,"field/roster/open/%d"%selected.id,"team",Rect2(right-523,y,58,56))
		if not f.confirm:
			var status := "在途 %d"%selected.en_route if selected.en_route else ""
			if selected.unavailable:
				status += "   缺兵，点队伍图标换兵"
			if status:
				u.panel(Rect2(right-523,y-53,325,45))
				u.label(status,right-360,y-31,18,u.GOLD)
	if f.confirm:
		u.panel(Rect2(right-372,y-57,356,47))
		u.label("再点一次解散，士兵继续行动" if f.confirm.key=="field/team_disband" else "再点一次改为选中的 %d 人"%f.ids.size(),right-194,y-34,18,u.GOLD)


# Slide along the edge, never inward. Side slots leave the door and
# crossing feet clear. The skill portrait is painted after these marks.
func _rim(u,p: Vector2) -> Rect2:
	var side: bool = p.x<0 or p.x>=u.width
	var reserved: Array = u.regions.values()
	reserved.append(Rect2(0,62,240,120))
	if u.message_time>0 or u.hud.enrage_left>0:
		reserved.append(Rect2(u.width*.5-218,70,436,110))
	if u.phase==u.PREP:
		reserved.append(Rect2(u.width-350,552,350,65))
	elif u.field.group:
		reserved.append(Rect2(u.width-530,486,530,120))
	var best := Rect2()
	var nearest := INF
	var slots := [218,282,412,476] if side else range(42,int(u.width)-32,66)
	for at in slots:
		var center: Vector2
		if side:
			center = Vector2(42 if p.x<0 else u.width-42,at)
		else:
			center = Vector2(at,106 if p.y<65 else 566)
		var delta := absf(at-p.y) if side else absf(at-p.x)
		if delta>=nearest:
			continue
		var box := Rect2(center-Vector2.ONE*28,Vector2.ONE*56)
		var padded := box.grow(5)
		if not reserved.any(func(other): return padded.intersects(other)):
			nearest = delta
			best = box
	return best


func _alert(u,key: String,id: String,world: Vector2,tint: Color,canvas: CanvasItem = null) -> void:
	if not canvas:
		canvas = u
	var area := Rect2(42,205,u.width-84,280)
	var p: Vector2 = u.field.screen(u,world)
	if Rect2(0,65,u.width,533).has_point(p):
		return
	var dir := (p-area.get_center()).normalized()
	var edge := area.get_center()+dir*minf(area.size.x*.5/maxf(absf(dir.x),.001),area.size.y*.5/maxf(absf(dir.y),.001))
	var r := Rect2(edge-Vector2.ONE*28,Vector2.ONE*56)
	if u.continuous_field():
		r = _rim(u,p)
		if not r.has_area():
			return
		dir = r.get_center().direction_to(p)
	else:
		for shift in [0,64,-64,128,-128,192,-192]:
			var center := Vector2(edge.x,clampf(edge.y+shift,205,485))
			var candidate := Rect2(center-Vector2.ONE*28,Vector2.ONE*56)
			if not u.regions.values().any(func(area_rect): return candidate.intersects(area_rect)):
				r = candidate
				break
	edge = r.get_center()
	u.hud._plate(canvas,r,u.INK,tint)
	icon(canvas,id,edge,tint,32)
	var front := edge+dir*39
	canvas.draw_colored_polygon([front,front-dir*10+dir.orthogonal()*7,front-dir*10-dir.orthogonal()*7],tint)
	u.regions[key] = r
	u.field.points[key] = world


func _alerts(u) -> void:
	var f: Dictionary = u.view.field
	if u.field.ids and not f.has("wall_x") and not u.is_in_city():
		_alert(u,"field/locate/allies","team",u.field.center(u.field.ids,f.gate),u.ICE)
	# Keep every exact hit on the overview. Group nearby edge beacons
	# so a crowded breach cannot cover the selection controls.
	var shown := []
	for danger in f.get("dangers",[f.get("danger",{})]):
		if danger.get("level",0)<=0:
			continue
		var world: Vector2 = danger.pos
		if shown.any(func(p): return p.distance_to(world)<120):
			continue
		var key := "field/locate/gate" if not shown else "field/locate/wall%d"%shown.size()
		_alert(u,key,"gate",world,u.RED if danger.level>1 else u.GOLD)
		if u.field.points.has(key):
			shown.append(world)
			if shown.size()>=3:
				break
	if u.field.ids and f.has("wall_x"):
		_alert(u,"field/locate/allies","team",u.field.center(u.field.ids,f.gate),u.ICE)
	# A detachment may already have spawned at tick zero. Follow its actual
	# destination until it dies, changes course or finishes gathering.
	for row in u.view.units:
		if row.enemy and row.intent.op=="capture":
			_alert(u,"field/locate/danger","attack",row.intent.pos,u.GOLD)
			return
	if f.has("wall_x"):
		for row in u.view.wave.plan:
			if row.get("post",0) and u.minimap.incoming_at(row,u.view.tick,true):
				for post in f.posts:
					if post.id==row.post:
						_alert(u,"field/locate/danger","attack",post.pos,u.GOLD)
						return
		return
	for threat in f.get("threats",[]):
		if threat.tick>=u.view.tick and threat.tick-u.view.tick<=C.SCOUT_LEAD:
			_alert(u,"field/locate/danger","attack",threat.pos,u.GOLD)
			break


func draw_aim(u) -> void:
	var f = u.field
	var x: float = u.width/2
	var p: Dictionary = f.quote
	var ok: bool = p.get("ok",false)
	var o: Dictionary = f.aim
	var text := ""
	var name := "确定"
	var hint := ""
	match o.op:
		"rally_point":
			var note: String = p.reason if f.order and not ok else "点地图设集结点，点敌营进攻"
			var left: float = maxf(x-178,630 if u.phase==u.BATTLE else 0)
			u.panel(Rect2(left,628,358,64))
			u.label(note,left+150,660,18,u.RED if f.order and not ok else u.ICE)
			action(u,"field/cancel","close",Rect2(left+296,633,54,54))
			u.regions["field/block"] = Rect2(left,628,358,64)
			return
		"stance":
			text = "%d 号营新兵"%[o.slot+1]+("在这里防守" if o.behavior=="defend" else "到这里集结")
		"dispatch":
			text = "选择传送位置" if o.teleport else "选择目的地"
			if ok:
				text = "%d 人    %d 灵    "%[o.count,p.cost]
				if o.teleport:
					text += "立即到达" if not p.ticks else "引导 %.1f 秒"%(p.ticks*C.STEP)
				else:
					text += ("%.1f 秒后出发" if u.continuous_field() else "%.1f 秒后出城")%(p.ticks*C.STEP)
				if p.get("lantern_path",false):
					hint = "消耗异路灯，失控时只退灵力"
			name = "传送" if o.teleport else "出发"
		"skill":
			var lord: String = u.view.city.lord_id
			text = C.LORD_SKILLS[lord].name
			if ok:
				text += "    %d 人"%p.ids.size()
			name = "施放 ×1"
			hint = {"warden":"圈内友军 4 秒内少受 40% 伤害，不保护城防",
				"stitcher":"恢复两成生命，延寿 5 秒，不含衍生兵",
				"harbinger":"5 秒内移动快 35%，攻击快 20%"}[lord]
			for uid in p.get("ids",[]):
				u.tactics._mark(u,uid,u.ICE)
	if u.phase==u.BATTLE:
		x += 242
	var r := Rect2(x-312,623,624,78)
	u.panel(r)
	if f.order and not ok:
		text = p.get("reason","落点无效")
	u.label(text,x-72,662,20,u.CREAM if ok or not f.order else u.RED)
	action(u,"field/cancel","close",Rect2(x-302,633,58,58))
	u.button("field/cast",Rect2(x+159,633,143,58),name,"gold" if ok else "off",21)
	u.regions["field/block"] = r
	if hint:
		u.panel(Rect2(x-240,570,480,45))
		u.label(hint,x,592,18,u.CREAM)
		u.regions["field/hint"] = Rect2(x-240,570,480,45)
