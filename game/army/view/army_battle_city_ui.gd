extends RefCounted
## A non-modal inspector. Quotes and production clocks always come from Battle.
const ArmyTheme = preload("res://army/view/army_theme.gd")
const Buildings = preload("res://army/data/buildings.gd")
const Units = preload("res://army/data/units.gd")
const C = preload("res://army/data/config.gd")
const WIDTH := 508
const PAGE := 3
var id := ""
var plot := -1
var choice := ""
var offset := 0
var bounds := Rect2()
var selected_x := 0.0
var quick := false


func open() -> bool:
	return id != "" or plot >= 0


func close() -> void:
	quick = false
	id = ""
	plot = -1
	choice = ""
	offset = 0
	bounds = Rect2()


func select(item: Dictionary) -> void:
	close()
	selected_x = item.screen_rect.get_center().x
	if item.type == "plot":
		plot = item.plot
	else:
		id = item.id


func _slot(city: Dictionary) -> int:
	for i in city.barracks.size():
		if city.barracks[i].instance_id == id:
			return i
	return -1


func act(u, key: String) -> bool:
	var action := key.get_slice("/",1)
	var arg := key.get_slice("/",2)
	var slot := _slot(u.view.city)
	var p := {}
	match action:
		"close": close()
		"details": quick = false
		"build":
			p = u.battle.confirm_build(plot,arg)
			if p.ok:
				id = p.after.instance_id
				plot = -1
		"upgrade": p = u.battle.confirm_upgrade(id)
		"repair": p = u.battle.confirm_repair()
		"lane":
			if slot >= 0:
				return u.battle.set_barrack_lane(slot,1-u.view.city.barracks[slot].lane)
		"page":
			offset = int(arg)
			choice = ""
		"pick": choice = "" if choice == arg else arg
		"cancel","assign":
			if slot >= 0 and (action == "cancel" or choice):
				p = u.battle.confirm_assign_barrack(slot,"" if action == "cancel" else choice,u.view.city.barracks[slot].lane)
				if p.ok:
					choice = ""
					offset = 0
	if p.is_empty():
		return false
	if not p.ok:
		u.tell(p.reason)
		return false
	u.sound.play("build" if action in ["build","upgrade","repair"] else "summon")
	return true


func _balance(p: Dictionary, gold: int) -> String:
	return "余%d金"%p.gold_after if p.ok else "差%d金"%(p.cost-gold)


func draw(u) -> void:
	if not open():
		return
	var v: Dictionary = u.view
	var slot := _slot(v.city)
	if slot>=0 and v.has("field"):
		if u.command_rules():
			bounds = u.hud.supply.command_panel(u,slot)
		else:
			bounds = u.hud.supply.quick_draw(u,slot) if quick else u.hud.supply.field_draw(u,slot,selected_x)
		return
	var b: Dictionary = v.city.buildings.get(id,{})
	var upgrade: Dictionary = u.battle.preview_upgrade(id) if b and b.kind != "workshop" else {}
	var assign := {}
	# Shared 92px header, then only visible actions and their 8px gutters.
	var height := 104 + (56 if upgrade.has("cost") else 0)
	if plot >= 0:
		height = 284
	elif slot >= 0:
		var camp: Dictionary = v.city.barracks[slot]
		if v.has("supply"):
			height += 56
		if camp.pending_card_id:
			height += 56
		if offset >= v.idle_cards.size():
			offset = 0
		if not v.idle_cards.is_empty():
			height += 112
			if choice in v.idle_cards:
				assign = u.battle.preview_assign_barrack(slot,choice,camp.lane)
				if assign.ok:
					height += 56
	elif b.kind == "workshop":
		height = 92
	elif b.kind == "hall":
		height += 56
	# Use the live projection after camera motion. The HUD reserves the
	# eastern 122px for alerts and y=78..129 for the pause control.
	var box: Rect2 = u.stage.city_slot_screen_rect(id if id else "plot_%d"%plot)
	if box.has_area():
		selected_x = box.get_center().x
	var x: float = 16 if selected_x > (u.width-122)/2 else u.width-WIDTH-132
	var y := 520-height
	bounds = Rect2(x,y,WIDTH,height)
	ArmyTheme.thin_plate(u,bounds,Color("0c1420ee"))
	u.button("city/close",Rect2(x+448,y+12,48,48),"×","",23)
	if plot >= 0:
		_build(u,x,y)
	elif slot >= 0:
		_barrack(u,x,y,b,slot,upgrade,assign)
	else:
		u.workshop.city._crest(u,b.kind,Vector2(x+58,y+46),b.level)
		var title := "%s  Lv%d"%[b.name,b.level]
		if b.kind != "workshop" and not upgrade.has("cost"):
			title += " · 已满级"
		u.label(title,x+112,y+29,21,u.GOLD,true,true)
		if b.kind == "workshop":
			u.label("整备期缝魂",x+112,y+64,19,u.MUTED,false,true)
			return
		var effect: String = u.workshop.city._effect(b,upgrade.get("after",{}))
		if b.kind == "morgue":
			effect = "寄存 %d/%d"%[v.city.morgue.size(),v.city.morgue_capacity] + " · 战后处理"
			if upgrade.has("after"):
				effect += "   %d → %d"%[b.capacity,upgrade.after.capacity]
		if b.kind == "furnace" and upgrade.has("cost"):
			u.label("地契不减免",x+371,y+29,18,u.MUTED)
		u.label(effect,x+112,y+65,19,u.ICE,false,true)
		var row := _upgrade(u,x,y+92,upgrade)
		if b.kind == "hall":
			var p: Dictionary = u.battle.preview_repair()
			var text := "城墙完好" if u.continuous_field() else "城门完好"
			if p.has("cost"):
				text = ("修墙" if u.continuous_field() else "修门")+" +%d    %d金    %s"%[p.repair,p.cost,_balance(p,v.city.gold)]
			u.button("city/repair",Rect2(x+14,row,480,48),text,"ice" if p.ok else "off",19)


func _upgrade(u,x: float,y: float,p: Dictionary,effect := "") -> float:
	if not p.has("cost"):
		return y
	var text := "升级 %d金    %s"%[p.cost,_balance(p,u.view.city.gold)]
	if effect:
		text += "     "+effect
	u.button("city/upgrade",Rect2(x+14,y,480,48),text,"" if p.ok else "off",19)
	return y+56


func _build(u,x: float,y: float) -> void:
	u.label("空地 %d     %d 金"%[plot+1,u.view.city.gold],x+23,y+32,22,u.GOLD,true,true)
	for i in u.workshop.city.OPTIONS.size():
		var kind: String = u.workshop.city.OPTIONS[i]
		var p: Dictionary = u.battle.preview_build(plot,kind)
		var locked := not p.has("after")
		var price: String = p.reason if locked else "%d金 %s"%[p.cost,_balance(p,u.view.city.gold)]
		var special := kind in Buildings.SPECIAL
		var r := Rect2(x+14,y+200,480,70) if special else Rect2(x+14+i*122,y+65,114,127)
		var active: bool = p.ok and r.has_point(u.pointer)
		u.hud._plate(u,r,Color("17354a") if active else u.INK,u.ICE if active else u.hud.BRONZE)
		if special:
			ArmyTheme.draw_building_wc(u,kind,Rect2(x+18,y+203,75,64))
			if locked:
				u.draw_rect(r.grow(-3),Color("060c1eb8"))
				u.hub._lock(u,Vector2(x+56,y+234))
				u.label(Buildings.NAMES[kind],x+162,y+235,20,u.MUTED,true)
				u.label(p.reason,x+380,y+235,19,u.MUTED)
			else:
				u.label(Buildings.NAMES[kind],x+161,y+219,20,u.GOLD,true)
				u.label(u.workshop.city._effect(p.after),x+194,y+249,18,u.ICE)
				u.button("city/build/"+kind,Rect2(x+306,y+211,176,48),price,"gold" if p.ok else "off",19)
		else:
			var cx := r.get_center().x
			ArmyTheme.draw_building_wc(u,kind,Rect2(cx-43,y+69,86,60),locked)
			u.label(Buildings.NAMES[kind],cx,y+144,19,u.CREAM,true)
			u.label(price,cx,y+176,18,u.GOLD if p.ok else u.RED)
		if p.ok:
			u.regions["city/build/"+kind] = r


func _seconds(ticks: int) -> String:
	return ("%.2f"%(ticks*C.STEP)).trim_suffix("0")+"s"


func _barrack(u,x: float,y: float,b: Dictionary,slot: int,upgrade: Dictionary,assign: Dictionary) -> void:
	var v: Dictionary = u.view
	var camp: Dictionary = v.city.barracks[slot]
	var limit: int = v.wave.time_limit_ticks
	var rank := "Lv%d"%b.level if upgrade.has("cost") else "已满级"
	u.label("%d号营  %s"%[slot+1,rank],x+102,y+31,21,u.GOLD,true,true)
	u.button("city/lane",Rect2(x+385,y+12,53,48),"下" if camp.lane else "上","ice",21)
	if camp.card:
		u.face(camp.card,x+54,y+47,69)
		u.label(camp.card.name,x+309,y+31,19,u.CREAM,true)
		var producing: bool = v.window_open and camp.next_tick < limit
		u.draw_rect(Rect2(x+102,y+65,186,9),u.EDGE)
		if producing:
			u.draw_rect(Rect2(x+102,y+65,186*camp.progress,9),u.ICE)
		u.label(_seconds(camp.remaining_ticks) if producing else "本波停产",x+339,y+69,18,u.ICE)
	else:
		u.workshop.city._crest(u,"barrack",Vector2(x+54,y+47))
		u.label("空营 · 停产",x+104,y+68,19,u.MUTED,false,true)
	y = _upgrade(u,x,y+92,upgrade,u.workshop.city._effect(b,upgrade.get("after",{})))
	if v.has("supply"):
		var policy: String = u.hud.SupplyUI.NAMES[u.hud.SupplyUI.POLICIES.find(camp.policy)]
		var state: String = camp.status if camp.status else "优先级 "+u.hud.SupplyUI.GRADES[camp.priority]
		var price: String = "%d灵/批"%camp.card.cost if camp.card else "空营"
		u.button("supply/%d/city"%slot,Rect2(x+14,y,480,48),"调度  ·  %s  %s  ·  储 %d人  ·  %s"%[policy,price,camp.total,state],"ice",19)
		y += 56
	if camp.pending_card_id:
		u.face(camp.pending_card,x+46,y+23,36)
		var when := "下批" if v.window_open and camp.next_tick < limit else "下波"
		u.label(when+" → "+camp.pending_card.name,x+84,y+23,19,u.ICE,false,true)
		u.button("city/cancel",Rect2(x+372,y,122,48),"取消")
		y += 56
	if v.idle_cards.is_empty():
		return
	for i in range(offset,mini(offset+PAGE,v.idle_cards.size())):
		var key: String = v.idle_cards[i]
		var card := Units.resolve_card(v.city.cards[key])
		var cx := x+82+(i-offset)*144
		var r := Rect2(cx-68,y,136,104)
		u.regions["city/pick/"+key] = r
		u.hud._plate(u,r,Color("12344a") if key == choice else u.INK,u.ICE if key == choice else u.EDGE)
		u.face(card,cx,y+26,44)
		u.label(card.name,cx,y+60,18,u.CREAM,true)
		u.label(_seconds(u.battle.barrack_interval_ticks(slot,key)),cx,y+89,18,u.ICE)
	if v.idle_cards.size() > PAGE:
		var next := offset+PAGE if offset+PAGE < v.idle_cards.size() else 0
		u.button("city/page/%d"%next,Rect2(x+446,y+21,48,62),">")
	if assign.get("ok",false):
		var text := "下批换产" if assign.mode == "queued" else "编入 · 首批 "+_seconds(assign.eta_ticks)
		if not v.window_open or assign.get("due_tick",camp.next_tick) >= limit:
			text = "下波换产" if assign.mode == "queued" else "编入 · 下波出兵"
		if v.has("supply"):
			var price: int = u.battle.City.resolve_card(v.city,v.city.cards[choice]).cost
			text = "换产 · 重计间隔 · %d灵/批 · 原储兵保留"%price
		if camp.pending_card_id:
			text += " · 替换预约"
		u.button("city/assign",Rect2(x+14,y+112,480,48),text,"gold",20)
