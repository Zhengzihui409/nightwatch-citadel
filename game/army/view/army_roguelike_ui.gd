extends RefCounted
## Only display state lives here. Campaign owns locked offers, prices and usage.
const ArmyTheme = preload("res://army/view/army_theme.gd")
const Relics = preload("res://army/data/relics.gd")
const Lords = preload("res://army/data/lords.gd")
const Organs = preload("res://army/data/organs.gd")
const Buildings = preload("res://army/data/buildings.gd")
const City = preload("res://army/sim/army_city.gd")
const Forge = preload("res://army/sim/army_forge.gd")
const C = preload("res://army/data/config.gd")
const CATEGORIES := {"fusion":"缝合","tactics":"调度","economy":"经营"}
const COLORS := {"fusion":Color("90ddbf"),"tactics":Color("90daf5"),"economy":Color("efbe77")}
const QUOTES := {
	"fog_lantern":"「灯油只够照一路。」",
	"blind_bonesmith":"「哪枚还在跳？」",
	"gatekeeper_bet":"「天亮时，门可无恙？」",
	"mine_iou":"「先垫金，后还债。」",
}
const DECLINE := {"fog_lantern":"离开","blind_bonesmith":"留下原件","gatekeeper_bet":"不下注","mine_iou":"拒签"}
const PAGE := 5
var expanded := false
var target := ""
var offset := 0
var detail := ""
var case_open := false


static func lord(record: Dictionary) -> String:
	var id: String = record.get("lord_id",Lords.DEFAULT)
	return id if Lords.DEFS.has(id) else Lords.DEFAULT


static func price(p: Dictionary, currency: String) -> String:
	return "%d%s"%[p.cost,currency] + (" (-%d)"%p.discount if p.get("discount",0) else "")


static func discounts(u) -> Array:
	var result := []
	var s: Dictionary = u.prep
	if Relics.has_relic(s,"blank_deed"):
		for id in s.plots:
			var p := City.preview_upgrade(s,id)
			if p.get("discount",0):
				result.append("升级 -%d金"%p.discount)
				break
	if Relics.has_relic(s,"stitch_needle"):
		for id in s.cards:
			if s.cards[id].grafts:
				var p := Forge.preview_detach(s,id,s.cards[id].grafts.keys()[0])
				if p.get("discount",0):
					result.append("拆件 -%d灵"%p.discount)
				break
	if Relics.has_relic(s,"vigil_candle"):
		for item in s.morgue:
			var p: Dictionary = u.run.preview_remains(item.id,"revive")
			if p.get("discount",0):
				result.append("复活 -%d灵"%p.discount)
				break
	return result


func pending(u) -> bool:
	var offer: Dictionary = u.run.extra_choice()
	return offer.kind != "" and not offer.resolved


func back() -> bool:
	if detail:
		detail = ""
	elif expanded:
		expanded = false
	else:
		return false
	return true


func act(u, action: String) -> bool:
	var key := action.get_slice("/",1)
	var id := action.get_slice("/",2)
	if key=="case":
		case_open = not case_open
		return false
	case_open = false
	if key == "info":
		if u.phase == u.BATTLE:
			# Reuse the transient order hint. Never pause or change the active command.
			var text := description(u,id)
			u.tell(text if text.length()>17 else Relics.DEFS[id].name+"  "+text)
		else:
			detail = id
		return false
	if u.phase != u.PREP:
		return false
	var p := {}
	match key:
		"close": back()
		"show": expanded = pending(u)
		"page":
			offset = int(id)
			target = ""
		"part": target = id
		"keep": p = u.run.choose_enemy("standard")
		"enemy": p = u.run.choose_enemy(id)
		"pick": p = u.run.choose_relic(id)
		"event": p = u.run.resolve_event(id,target if id == "trade" else "")
	if not p:
		return false
	if not p.ok:
		u.tell(p.reason)
		return false
	if p.has("organ") and id!="skip":
		# The exchanged stock item may still be in a preview slot.
		if u.workshop.mat == target:
			u.workshop.mat = ""
			u.workshop.clear_draft()
		u.tell(("已入库  " if id=="take" else "换得 ")+Organs.DEFS[p.organ].name)
	if id and id != "skip":
		u.sound.play("relic")
	expanded = false
	target = ""
	return true


static func description(u,id: String,full := false) -> String:
	var rules: int = u.run.d.rules_version
	if rules==C.COMMAND_RULES:
		return Relics.effect(id,rules)
	if u.prep.has("field") and id in ["soul_bell","lantern_path"]:
		return guide_rule(id,rules)
	return Relics.effect(id,rules) if full else short_rule(id,rules)


static func guide_rule(id: String,rules := 14) -> String:
	if rules==C.COMMAND_RULES:
		return Relics.effect(id,rules)
	match id:
		"soul_bell": return "首次行军或撤退加速50%，到达或改令后结束"
		"lantern_path": return "每波首次传送到引魂台，引导时间缩短25%"
	return Relics.effect(id,rules)


static func short_rule(id: String,rules := 14) -> String:
	match id:
		"blank_deed": return "上波留空地，首升普通建筑省2金"
		"vigil_candle": return "首次复活旧寄存遗骸省3灵"
		"empty_coffin_drum": return "只用一营且有移植，第二批最多早2秒"
	return Relics.effect(id,rules)


static func used(r: Dictionary, id: String, combat: bool) -> bool:
	# battle_used still describes the previous wave until the next deployment.
	return id in r.prep_used or (combat and id in r.battle_used)


func strip(u, r: Dictionary, start: Vector2, combat := false) -> void:
	if u.prep.has("field") and r.relics:
		if u.field.aim or u.field.roster.active or (combat and (u.hud.menu or u.hud.legend or u.city.open())):
			case_open = false
			return
		var box := Rect2(u.width-85 if combat else u.width-212,72 if combat else 10,68,48)
		var p := box.position+Vector2(23,24)
		var tint: Color = u.ICE if case_open else u.GOLD
		u.regions["rogue/case"] = box
		u.hud._plate(u,box,u.INK,tint if case_open else u.EDGE)
		u.draw_polyline([p+Vector2(-13,11),p+Vector2(-13,-6),p+Vector2(-9,-11),p+Vector2(9,-11),
			p+Vector2(13,-6),p+Vector2(13,11),p+Vector2(-13,11)],tint,2,true)
		u.draw_line(p+Vector2(-13,-2),p+Vector2(13,-2),tint,2,true)
		u.diamond(p,4,tint)
		u.label(str(r.relics.size()),box.end.x-15,p.y,18,tint)
		if not case_open:
			return
		start = Vector2(u.width-(368 if combat else 232)-55*r.relics.size(),130 if combat else 74)
	for i in r.relics.size():
		var id: String = r.relics[i]
		var size := 48.0
		var rect := Rect2(start+Vector2(i*(size+7),0),Vector2.ONE*size)
		var dim := used(r,id,combat)
		var tint: Color = COLORS[Relics.DEFS[id].category]
		u.regions["rogue/info/"+id] = rect
		u.hud._plate(u,rect,u.INK,u.EDGE if dim else (u.CREAM if rect.has_point(u.pointer) else tint))
		ArmyTheme.draw_relic_wc(u,id,rect.grow(-3))
		if dim:
			u.hud._plate(u,rect.grow(-1),Color("050b17b8"),u.EDGE)


func _title(offer: Dictionary) -> String:
	match offer.kind:
		"enemy_choice": return "选择敌情"
		"relic": return "选择遗物"
	return Relics.EVENTS[offer.event_id].name


func header(u,_x: float) -> void:
	var r: Dictionary = u.run.d.roguelike
	strip(u,r,Vector2(u.width-352,10))
	var x: float = u.width-442
	if pending(u):
		var offer: Dictionary = u.run.extra_choice()
		u.button("rogue/show",Rect2(x-79,9,158,50),_title(offer),"ice",19)
	elif r.pending:
		var e: Dictionary = r.pending
		match e.event_id:
			"gatekeeper_bet": u.label("城防无损获胜返 %d金"%e.return_gold,x,34,18,u.GOLD)
			"mine_iou": u.label("大厅 -%d金"%e.debt,x,34,18,u.GOLD)
			"fog_lantern": u.label(("照亮北侧" if e.lane==0 else "照亮南侧") if u.prep.has("field") else "提灯   "+u.LANES[e.lane],x,34,18,u.ICE)


func draw(u,x: float) -> void:
	if detail:
		var def: Dictionary = Relics.DEFS[detail]
		u.dialog(648,168)
		ArmyTheme.draw_relic_wc(u,detail,Rect2(x-298,304,104,104))
		u.label(def.name,x-166,327,25,u.GOLD,true,true)
		var text := description(u,detail,true)
		if u.SANS.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x>406:
			u.label(text.left(18),x-166,372,19,u.CREAM,false,true)
			u.label(text.substr(18),x-166,399,19,u.CREAM,false,true)
		else:
			u.label(text,x-166,387,19,u.CREAM,false,true)
		if used(u.run.d.roguelike,detail,false):
			u.label("已用",x+162,327,19,u.MUTED)
		ArmyTheme.action(u,"rogue/close",Rect2(x+256,290,53,53),"close")
		return
	if not expanded or not pending(u):
		return
	var offer: Dictionary = u.run.extra_choice()
	u.dialog(1176,610)
	var title := _title(offer)
	u.hub._rule(u,x-194,110,69,u.hub.BRASS)
	u.hub._rule(u,x+194,110,69,u.hub.BRASS)
	u.label(title,x,108,31,u.GOLD,true)
	u.button("rogue/close",Rect2(x+355,83,200,52),"收起","",20)
	if offer.kind=="enemy_choice":
		_dossiers(u,x,offer.options)
		return
	if offer.kind=="relic":
		_cards(u,x,offer.options)
		return
	if offer.has("organ"):
		u.label("「尚有余温。」",x,179,22,u.CREAM,true)
		ArmyTheme.parchment_card(u,Rect2(x-134,207,268,224))
		u._draw_organ_badge(u,offer.organ,Rect2(x-82,239,164,164))
		u.label(Organs.DEFS[offer.organ].name,x,462,29,u.GOLD,true)
		u.button("rogue/event/take",Rect2(x-149,509,298,61),"收下","gold",23)
		u.button("rogue/event/skip",Rect2(x-149,586,298,49),"离开","",20)
		return
	var id: String = offer.event_id
	u.label("「灯还亮着。」" if id=="fog_lantern" and u.prep.has("field") else QUOTES[id],x,172,22,u.CREAM,true)
	match id:
		"blind_bonesmith": _trade(u,x,offer)
		"mine_iou": _loan(u,x,offer)
		"fog_lantern": _lantern(u,x)
		"gatekeeper_bet":
			var p: Dictionary = u.run.preview_event("bet")
			ArmyTheme.parchment_card(u,Rect2(x-117,209,234,193))
			u.icon("tower",Vector2(x,305),165)
			u.label("修门不抵损伤" if p.ok else p.reason,x,427,20,u.MUTED if p.ok else u.RED)
			u.button("rogue/event/bet",Rect2(x-295,479,590,62),
				"押%d金，下波城防无损获胜返%d金"%[offer.stake,offer.return_gold],"gold" if p.ok else "off",22)
	u.button("rogue/event/skip",Rect2(x-133,577,266,54),DECLINE[id],"",20)


func _dossiers(u,x: float,options: Array) -> void:
	for dossier in options:
		var elite: bool = dossier.option_id=="elite"
		var cx := x+(281 if elite else -281)
		var tint := Color("85332f") if elite else Color("204654")
		var r := Rect2(cx-265,161,530,393)
		var key: String = "rogue/enemy/"+dossier.option_id
		ArmyTheme.parchment_card(u,r,r.has_point(u.pointer))
		u.glow(Vector2(cx,269),333,Color(tint,0.15))
		u.hud._mark(u,Vector2(cx-119,210),"ATTACK" if elite else "HOLD",tint,1.1)
		u.label(dossier.name,cx+15,209,30,tint,true)
		u.label("%s，共 %d"%[dossier.template_name,dossier.enemy_count],cx,260,22,ArmyTheme.PARCHMENT_INK)
		var kinds: Array = dossier.counts.keys()
		var step := minf(147.0,489.0/kinds.size())
		for i in kinds.size():
			var k: String = kinds[i]
			var px := cx+(i-(kinds.size()-1)*0.5)*step
			ArmyTheme.draw_unit_wc(u,k,Rect2(px-47,280,94,93),true)
			u.label("× %d"%dossier.counts[k],px,390,21,tint)
		if elite:
			u.hud._plate(u,Rect2(cx-186,412,372,42),Color("4a1821"),u.GOLD,15)
			u.label("+%d金 赏金，必得遗骸"%dossier.bounty_gold,cx,433,21,u.GOLD,true)
		else:
			u.hub._rule(u,cx,433,160,tint)
		u.button(key,Rect2(cx-153,471,306,58),"迎战强袭" if elite else "迎战前锋","gold" if elite else "ice",22)
		u.regions[key] = r
	u.button("rogue/keep",Rect2(x-144,576,288,55),"保留常规","",21)


func _cards(u,x: float,options: Array) -> void:
	for i in options.size():
		var id: String = options[i]
		var def: Dictionary = Relics.DEFS[id]
		var cx := x+(i-(options.size()-1)*0.5)*375
		var tint: Color = COLORS[def.category]
		var ok: bool = u.Campaign.Rogue.can_offer(u.run.d,id)
		ArmyTheme.parchment_card(u,Rect2(cx-180,163,360,386))
		u.hud._plate(u,Rect2(cx-62,150,124,41),u.INK,tint,13)
		u.label(CATEGORIES[def.category],cx,170,19,tint,true)

		ArmyTheme.draw_relic_wc(u,id,Rect2(cx-69,213,138,138))
		u.label(def.name,cx,390,28,ArmyTheme.PARCHMENT_INK,true)
		var rule := description(u,id)
		if u.SANS.get_string_size(rule,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x>330:
			var split := ceili(rule.length()*.5)
			u.label(rule.left(split),cx,419,19,ArmyTheme.PARCHMENT_INK)
			u.label(rule.substr(split),cx,444,19,ArmyTheme.PARCHMENT_INK)
		else:
			u.label(rule,cx,431,19,ArmyTheme.PARCHMENT_INK)
		u.button("rogue/pick/"+id,Rect2(cx-123,466,246,56),"领取" if ok else "条件已变化","thin" if ok else "off",22)
	u.button("rogue/pick/",Rect2(x-142,577,284,54),"放弃遗物","",20)


func _lantern(u,x: float) -> void:
	var fog: Dictionary = Relics.EVENTS.fog_lantern
	var lineup: Array = u.run.preview_opening().lineup
	for i in 2:
		var cx := x+(i-0.5)*469
		var key: String = ["upper","lower"][i]
		var p: Dictionary = u.run.preview_event(key)
		ArmyTheme.parchment_card(u,Rect2(cx-216,226,432,298))
		if u.prep.has("field"):
			var zone: String = ["北侧和中线","南侧"][i]
			var lit := lineup.filter(func(b): return b.lane==i)
			u.label("前往"+zone+"的首批新兵",cx,261,22,ArmyTheme.PARCHMENT_INK,true)
			for j in lit.size():
				var card: Dictionary = u.prep.cards[lit[j].card_id]
				ArmyTheme.draw_unit_wc(u,card.kind,Rect2(cx+(j-lit.size()*.5)*68,288,66,63))
			u.label("移动加快%d%%，另一侧减慢%d%%"%[roundi((fog.light-1)*100),roundi((1-fog.dark)*100)],cx,391,21,ArmyTheme.PARCHMENT_INK)
			u.button("rogue/event/"+key,Rect2(cx-154,438,308,60),"照亮"+zone if p.ok else p.reason,"ice" if p.ok else "off",22)
			continue
		ArmyTheme.draw_relic_wc(u,"lantern_path",Rect2(cx-43,243,86,86))
		for lane in 2:
			var n := lineup.filter(func(b): return b.lane == lane).size()
			var speed: float = fog.light if i == lane else fog.dark
			u.label("%s首批，%d 营   %+d%%"%[u.LANES[lane],n,roundi((speed-1)*100)],cx,348+lane*37,
				21,Color("195466") if i == lane else Color("833632"))
		u.button("rogue/event/"+key,Rect2(cx-154,438,308,60),"照"+u.LANES[i] if p.ok else p.reason,"ice" if p.ok else "off",23)
	u.label("最多持续%d秒，接敌或调兵时结束"%(fog.ticks*C.STEP),x,548,18,u.MUTED)


func _trade(u,x: float,offer: Dictionary) -> void:
	var keys: Array = offer.targets.keys()
	var count := mini(PAGE,keys.size()-offset)
	for i in count:
		var id: String = keys[i+offset]
		var part: Dictionary = offer.targets[id]
		var cx := x+(i-(count-1)*0.5)*172
		var box := Rect2(cx-79,216,158,118)
		var selected := id == target
		var valid: bool = u.run.preview_event("trade",id).ok
		ArmyTheme.parchment_card(u,box,selected)
		if selected:
			u.diamond(Vector2(cx,216),9,u.ICE)
		u._draw_organ_badge(u,part.organ,Rect2(cx-34,222,68,68))
		u.label(Organs.DEFS[part.organ].name,cx,307,20,ArmyTheme.PARCHMENT_INK,true)
		if valid:
			u.regions["rogue/part/"+id] = box
		else:
			u.draw_rect(box.grow(-2),Color("060918ad"))
	if keys.size()>PAGE:
		for side in [-1,1]:
			var start: int = offset+PAGE*side
			u.button("rogue/page/%d"%start,Rect2(x+side*487-31,244,62,62),"<" if side<0 else ">",
				"" if start>=0 and start<keys.size() else "off",24)
	var chosen := target if target else str(keys[offset])
	var part: Dictionary = offer.targets[chosen]
	var p: Dictionary = u.run.preview_event("trade",chosen)
	var pool: Array = part.candidates
	u.label("等概率换取" if target else "可用"+Organs.DEFS[part.organ].name+"换取",x,365,19,u.ICE)
	for i in pool.size():
		var cx := x+(i-(pool.size()-1)*0.5)*88
		u._draw_organ_badge(u,pool[i],Rect2(cx-24,383,48,48))
		u.label(Organs.DEFS[pool[i]].name,cx,451,18,u.MUTED)
	var text := "交出 %s + %d灵，换取随机普通器官"%[Organs.DEFS[part.organ].name,offer.mana_cost]
	if not target:
		text = "选择散件，另付 %d灵"%offer.mana_cost
	u.button("rogue/event/trade",Rect2(x-303,487,606,60),text if p.ok else p.reason,"gold" if target and p.ok else "off",22)


func _loan(u,x: float,offer: Dictionary) -> void:
	var p: Dictionary = u.run.preview_event("borrow")
	if p.ok:
		ArmyTheme.parchment_card(u,Rect2(x-416,204,832,60))
		u.label("现有 %d金   →   %d金      下波大厅实收 %d金"%[u.prep.gold,p.gold_after,p.fixed_after],x,231,22,ArmyTheme.PARCHMENT_INK)
		# Identical build quotes share a line, retaining every eligible plot.
		var groups := {}
		for project in p.projects:
			var name: String = Buildings.NAMES[project.kind]
			if project.action == "build":
				var key := "建"+name+"  %d金"%project.cost
				groups.get_or_add(key,[]).append(str(project.plot+1))
			else:
				var b: Dictionary = u.prep.buildings[project.instance_id]
				if b.kind == "barrack":
					name = "%d号营"%(int(b.instance_id.get_slice("_",1))+1)
				elif b.plot_index>=0:
					name += " %d"%(b.plot_index+1)
				groups["升"+name+"  %d金"%project.cost] = []
		var columns := ceili(groups.size()/4.0)
		var stride := 1050.0/columns
		for i in groups.size():
			var key: String = groups.keys()[i]
			var slots: Array = groups[key]
			var cx := x+(i%columns-(columns-1)*0.5)*stride
			var y := 293+floori(float(i)/columns)*49
			u.hud._plate(u,Rect2(cx-minf(238,stride/2-6),y-21,minf(476,stride-12),42),u.INK,u.hub.BRASS)
			u.label(key+("    地块 "+"/".join(slots) if slots else ""),cx,y,19,u.CREAM)
	else:
		u.label(p.reason,x,356,23,u.RED)
	u.button("rogue/event/borrow",Rect2(x-282,487,564,60),"预支 %d金，下波获胜扣 %d金"%[offer.advance,offer.debt],
		"gold" if p.ok else "off",22)
