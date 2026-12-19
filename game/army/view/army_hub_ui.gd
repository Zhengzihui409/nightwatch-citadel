extends RefCounted
## The parked citadel is a view over the profile. It owns no city resources.
const C = preload("res://army/data/config.gd")
const Starters = preload("res://army/data/starters.gd")
const Units = preload("res://army/data/units.gd")
const Organs = preload("res://army/data/organs.gd")
const Lords = preload("res://army/data/lords.gd")
const Forge = preload("res://army/sim/army_forge.gd")
const City = preload("res://army/sim/army_city.gd")
const ArmyTheme = preload("res://army/view/army_theme.gd")
const Relics = preload("res://army/data/relics.gd")
const NIGHT := Color("080f1d")
const BRASS := Color("c69458")
const FROST := Color("64bcd7")
const FIRE := Color("ff9347")
const ATLAS := {"units":"兵种", "organs":"器官", "enemies":"敌军", "relics":"遗物"}
const PER_PAGE := 8
const RECORDS := 3
const ATLAS_PAGE := 10
var hall_tab := "lords"
var page := ""
var category := "units"
var sheet := 0
var detail := {}
var recipe := {}


func back() -> bool:
	if detail:
		detail = {}
	elif page:
		page = ""
		sheet = 0
	else:
		return false
	return true


func act(u, action: String) -> void:
	var id := action.get_slice("/",1)
	match action.get_slice("/",0):
		"close","dismiss": back()
		"stats": u.workshop.stats_tab = int(id)
		"trait":
			u.workshop.part_focus = id
			u.workshop.stats_tab = 0
		"creations","atlas","monument","hall":
			page = action
			sheet = 0
		"atlas_tab":
			category = id
			sheet = 0
		"hall_tab": hall_tab = id
		"organs": u.workshop.organ_page = int(id)
		"sheet": sheet = int(id)
		"entry":
			u.workshop.stats_tab = 0
			u.workshop.part_focus = ""
			detail = _catalog(u)[category][int(id)]
			if category=="units":
				detail = _guide_card(u,Units.card("",detail.kind))
		"creation":
			u.workshop.stats_tab = 0
			u.workshop.part_focus = ""
			var found: Dictionary = u.profile.d.creations[id]
			var card := Units.card("",found.kind)
			for part in found.grafts_list:
				card.grafts[part] = ""
			detail = _guide_card(u,card)
			detail.first_seed = found.first_seed
			recipe = match_recipe(u,found)
		"remake":
			if recipe:
				u.in_hub = false
				u.workshop.city.back()
				u.workshop.page = "forge"
				u.workshop.base = recipe.base
				u.workshop.mat = recipe.mat
				u.workshop.pool = int(recipe.mat in u.prep.materials)
				u.workshop.offset = 0
				u.workshop.host_page = 0
				u.rogue.expanded = false
				u.rogue.detail = ""
				back()
		"lord":
			var old: String = u.profile.d.selected_lord
			if not u.archive_error and u.profile.select_lord(id):
				if not u.profile.save(u.profile_slot):
					u.profile.select_lord(old)
					u.tell("领主未能保存")
				else:
					u.sound.play("relic")
		"starter":
			var old: String = u.profile.d.selected_starter
			if u.profile.has_starter_choice() and not u.archive_error and u.profile.select_starter(id):
				if not u.profile.save(u.profile_slot):
					u.profile.select_starter(old)
					u.tell("起始编组未能保存")
				else:
					u.sound.play("forge")


func _guide_card(u,card: Dictionary) -> Dictionary:
	var state := City.initial_state("default",u.profile.d.selected_lord,true)
	City.prepare_supply(state)
	return City.resolve_card(state,card)


# A recipe only opens the live preview. Never mint a card from the profile.
func match_recipe(u,found: Dictionary) -> Dictionary:
	if not u.unfinished or u.run.d.phase!=u.PREP or u.run.opening_pending() or u.archive_error or u.sync_pending:
		return {}
	var s: Dictionary = u.prep
	for host in s.cards:
		if s.cards[host].kind!=found.kind:
			continue
		for material in s.materials.keys()+s.cards.keys():
			var p := Forge.preview_fusion(s,host,material)
			if p.ok and not p.conflicts and u.Profile.creation_key(p.after.kind,p.after.organs)==found.key:
				return {"base":host,"mat":material}
	return {}


func draw(u) -> void:
	ArmyTheme.draw_scene(u,"hub",Rect2(0,0,u.width,720),u.width>1440)
	if page == "":
		_district(u)
		return
	var x: float = u.width/2
	u.draw_rect(Rect2(0,0,u.width,720),Color("030810bd"))
	ArmyTheme.action(u,"close",Rect2(x+533,47,54,54),"close")
	match page:
		"monument": _monument(u,x)
		"hall": _hall(u,x)
		_: _book(u,x)
	if detail:
		if page == "creations" or category == "units":
			u.workshop._details(u,x,detail)

		else:
			_info(u,x,detail)


func _frame(u, r: Rect2, tint: Color, fill := NIGHT) -> void:
	ArmyTheme.thin_plate(u,r,Color(fill,0.83),Color(tint,0.58))


func _rule(u, x: float, y: float, half: float, color: Color) -> void:
	for side in [-1,1]:
		u.draw_line(Vector2(x+10*side,y),Vector2(x+half*side,y),Color(color,0.54),1)
		u.diamond(Vector2(x+half*side,y),3,color)
	u.hud._gem(u,Vector2(x,y),5,color)


func _district(u) -> void:
	var w: float = u.width
	var wide := w>1440
	var x := w*(0.5065 if wide else 0.511)
	var active: bool = u.unfinished
	var gate := "continue" if active else "depart"
	u.draw_arc(Vector2(54,53),20,0.6,4.9,32,u.CREAM,3,true)
	u.draw_arc(Vector2(66,46),20,1.54,4.35,28,u.CREAM,3,true)
	u.diamond(Vector2(67,51),5,u.GOLD)
	u.label("长 夜 孤 城",193,54,39,u.CREAM,true)
	u.button("mute",Rect2(w-155,22,52,52),"")
	u.hud._mark(u,Vector2(w-129,48),"silent" if u.sound.muted else "mute",u.CREAM,0.87)
	u.button("exit",Rect2(w-92,22,70,52),"退出")
	var forge := w*(0.276 if wide else 0.196)
	var stone := w*(0.619 if wide else 0.659)
	var hall := w*(0.772 if wide else 0.848)
	_plaque(u,"creations","缝魂录","stitch_needle",forge-56,566)
	_plaque(u,"atlas","图鉴","map",forge+74,566)
	_plaque(u,"monument","战绩碑","shield",stone,598)
	_plaque(u,"hall","领主大厅","hall",hall,569)
	# Building hit areas stay separate from the small signs and the travellers.
	u.regions["landmark/creations"] = Rect2(forge-143,245,286,294)
	u.regions["landmark/monument"] = Rect2(stone-72,438,144,134)
	u.regions["landmark/hall"] = Rect2(hall-123,222,246,320)
	if u.archive_error:
		u.panel(Rect2(w/2-238,86,476,46),NIGHT,u.RED)
		u.label(u.archive_error,w/2,109,20,u.RED)
		return
	if active:
		var d: Dictionary = u.run.d
		var stop: String = "选路" if d.phase==u.Campaign.MAP else "第 %d 波"%d.wave_index
		u.panel(Rect2(x-116,422,232,42))
		u.label(d.wave.get("node_name","雾谷")+"   "+stop,x,443,19)
		u.button("restart",Rect2(w-149,640,124,52),"另开新局")
	u.button(gate,Rect2(x-94,475,188,59),"继续远征" if active else "出 征","primary",25)
	u.regions["landmark/"+gate] = Rect2(x-86,213,172,258)


func _plaque(u,key: String,title: String,icon: String,x: float,y: float) -> void:
	var r := Rect2(x-31-title.length()*11,y-25,62+title.length()*22,50)
	u.button(key,r,"")
	var box := Rect2(r.position+Vector2(8,7),Vector2(36,36))
	if icon=="hall":
		ArmyTheme.draw_building_wc(u,icon,box)
	elif icon=="stitch_needle":
		ArmyTheme.draw_relic_wc(u,icon,box)
	else:
		ArmyTheme.draw_resource_wc(u,icon,box)
	u.label(title,x+18,y,20,u.CREAM,true)


func _catalog(u) -> Dictionary:
	# Relics are a field guide. Only the 35 actual discoveries count in the profile.
	var entries: Dictionary = u.profile.codex_summary()
	entries.relics = []
	for id in Relics.DEFS:
		entries.relics.append({"id":id,"name":Relics.DEFS[id].name,"discovered":true})
	return entries


func _book(u,x: float) -> void:
	for i in 2:
		var key: String = ["creations","atlas"][i]
		u.button(key,Rect2(x-580+i*188,49,178,50),["缝魂录","万灵图鉴"][i],"ice" if page == key else "",22)
	if page == "creations":
		var entries: Array = u.profile.d.creations.values()
		entries.reverse()
		u.label("造物  %d"%entries.size(),x-122,74,20,u.ICE)
		if not entries:
			u.sigil(Vector2(x,320),91,FROST)
			u.icon("soul",Vector2(x,320),111)
			u.label("缝魂后，造物将留在这里",x,474,23,u.MUTED,true)
		for i in range(sheet*PER_PAGE,mini((sheet+1)*PER_PAGE,entries.size())):
			var n := i%PER_PAGE
			var r := Rect2(x-580+(n%4)*293,118+floori(n/4.0)*248,279,235)
			_creation(u,r,entries[i])
		_pager(u,x,645,entries.size(),PER_PAGE)
	else:
		var entries := _catalog(u)
		var index := 0
		for id in ATLAS:
			u.button("atlas_tab/"+id,Rect2(x-108+index*143,49,133,50),"%s  %d"%[ATLAS[id],entries[id].size()],
				"ice" if category == id else "",19)
			index += 1
		var count: int = entries[category].size()
		# Keep the four stage bosses together on the second sheet.
		var limit := Units.ENEMIES.size()-Units.STAGE_BOSSES.size() if category=="enemies" else ATLAS_PAGE
		var start := sheet*limit
		var end := mini(count,start+limit)
		if category=="enemies" and sheet==1:
			_rule(u,x,200,229,BRASS)
			u.label("阶段首领",x,158,26,u.GOLD,true)
		var stride := 1168.0/5
		for i in range(start,end):
			var n := i-start
			var row := floori(n/5.0)
			var slots := mini(5,end-start-row*5)
			var y := 120+row*247 if count-start>5 else 236
			var r := Rect2(x+(n%5-slots*0.5)*stride+7,y,stride-14,232)
			_specimen(u,r,entries[category][i],i)
		_pager(u,x,644,count,limit)


func _pager(u,x: float,y: float,count: int,limit: int) -> void:
	var pages := ceili(float(count)/limit)
	if pages < 2:
		return
	u.label("%d / %d"%[sheet+1,pages],x,y,19,u.MUTED)
	for side in [-1,1]:
		var n: int = sheet+side
		u.button("sheet/%d"%n,Rect2(x+side*105-42,y-24,84,48),"<" if side<0 else ">",
			"" if n>=0 and n<pages else "off",22)


func _creation(u,r: Rect2,c: Dictionary) -> void:
	var x := r.get_center().x
	var y := r.position.y
	u.regions["creation/"+c.key] = r
	ArmyTheme.parchment_card(u,r,r.has_point(u.pointer))
	u.portrait(c,Rect2(x-97,y+10,194,124))
	u.label(c.name,x,y+148,21,ArmyTheme.PARCHMENT_INK,true)
	var step := minf(34,245.0/c.organs.size())
	for j in c.organs.size():
		u._draw_organ_badge(u,c.organs[j],Rect2(x+(j-c.organs.size()*0.5)*step,y+179-step/2,step,step))
	u.label("初见  第%d波     造出 %d 次"%[c.first_wave,c.created_count],x,y+209,18,ArmyTheme.PARCHMENT_INK)


func _specimen(u,r: Rect2,c: Dictionary,index: int) -> void:
	var p := r.get_center()-Vector2(0,19)
	var known: bool = c.discovered
	var tone: Color = u.RED if category == "enemies" else FROST
	var rim: Color = u.GOLD if r.has_point(u.pointer) else tone
	_frame(u,r,rim if known else u.EDGE,Color("0e1c2e") if known else Color("111c2a"))

	var box := Rect2(p-Vector2(95,78),Vector2(190,156))
	if category=="relics":
		ArmyTheme.draw_relic_wc(u,c.id,box.grow(-11))
	elif category == "organs":
		u._draw_organ_badge(u,c.id,box.grow(-11),not known)
	else:
		ArmyTheme.draw_unit_wc(u,c.kind,box,category=="enemies",false,not known)
	if known:
		u.regions["entry/%d"%index] = r
		u.label(c.name,p.x,p.y+98,23,u.CREAM,true)
	else:
		u.label("?",p.x,p.y+98,27,u.MUTED,true)


func _info(u,x: float,c: Dictionary) -> void:
	if category in ["organs","relics"]:
		var rules: int = u.run.d.rules_version if u.has_run else C.COMMAND_RULES
		var lines: Array = u.workshop.effect_lines(c.id) if category=="organs" else [u.RogueUI.guide_rule(c.id,rules)]
		if category=="relics" and u.SANS.get_string_size(lines[0],HORIZONTAL_ALIGNMENT_LEFT,-1,19).x>450:
			lines = [lines[0].left(18),lines[0].substr(18)]
		var size := Vector2(624,136+33*lines.size() if category=="organs" else 146+26*(lines.size()-1))
		var at: Vector2 = u.workshop._popup(u,size,Vector2(x,360))
		var rect := Rect2(at+Vector2(18,21),Vector2(104,104))
		u.label(c.name,at.x+140,at.y+39,25,u.GOLD,true,true)
		if category=="organs":
			u._draw_organ_badge(u,c.id,rect)
			u.label("负荷 %d"%c.load,at.x+471,at.y+39,19,u.MUTED)
			var names := []
			for kind in c.sources:
				names.append(Units.DEFS[kind].name)
			if names:
				u.label("可从以下遗骸提取    "+"、".join(names),x,at.y+size.y-32,19,u.ICE)
		else:
			ArmyTheme.draw_relic_wc(u,c.id,rect)
		for i in lines.size():
			u.label(lines[i],at.x+140,at.y+88+i*33,19,u.CREAM,false,true)
		return
	u.dialog(824,476)
	u.label(c.name,x,183,32,u.GOLD,true)
	var box := Rect2(x-340,234,218,206)
	u.glow(box.get_center(),359,Color(FROST,0.22))
	if c.is_boss:
		ArmyTheme.draw_boss_splash(u,c.kind,Rect2(x-397,242,319,180))
	else:
		ArmyTheme.draw_unit_wc(u,c.kind,box,true)
	u.label("遭遇 %d    击杀 %d"%[c.seen,c.kills],x+124,246,22,u.RED)
	u.label("生命 %s    攻击 %s    射程 %s"%[c.hp,c.damage,c.reach],x+124,296,20)
	u.label("每%s秒攻击一次    移速 %s"%[c.cooldown*C.STEP,c.speed],x+124,337,20)
	if c.is_boss:
		u.label(u.workshop.boss_trait(c.kind,14),x+124,379,19,u.RED)
	if c.pool:
		u.label("复活    "+Units.DEFS[c.revive_kind].name,x+124,416 if c.is_boss else 387,20,u.GOLD)
		u.label("提取",x-81,459,19,u.MUTED)
		for i in c.pool.size():
			u._draw_organ_badge(u,c.pool[i],Rect2(x-46+143*i,437,44,44))
			u.label(Organs.DEFS[c.pool[i]].name,x+42+143*i,459,19,u.ICE)
	else:
		u.label("首领    无遗骸",x+124,434,20,u.GOLD)
	ArmyTheme.action(u,"close",Rect2(x+343,139,52,52),"close")



func _monument(u,x: float) -> void:
	var d: Dictionary = u.profile.d
	u.label("纪 念 碑",x-497,72,29,u.GOLD,true)
	u.label("胜 %d    败 %d    最远通过 %d 波"%[d.stats.wins,d.stats.losses,d.stats.best_wave],x-214,74,20,u.CREAM)
	var medals := Starters.medals()
	u.label("探索勋章    %d / %d"%[d.medals.size(),medals.size()],x+312,73,23,u.GOLD,true)
	_rule(u,x-250,111,326,BRASS)
	_rule(u,x+344,111,233,BRASS)
	if d.runs.is_empty():
		u.sigil(Vector2(x-211,315),92,BRASS)
		u.hud._mark(u,Vector2(x-211,315),"flag",u.GOLD,2.4)
		u.label("远征结束后在此留名",x-211,463,23,u.MUTED,true)
	for i in range(sheet*RECORDS,mini((sheet+1)*RECORDS,d.runs.size())):
		var r: Dictionary = d.runs[i]
		var y := 130.0+i%RECORDS*160
		var won: bool = r.outcome == "win"
		var tone: Color = u.GOLD if won else u.RED
		_frame(u,Rect2(x-584,y,664,149),BRASS if won else Color("884955"),Color("101c2b"))
		var medal := Vector2(x-534,y+51)
		u.glow(medal,96,Color(tone,0.22))
		u.draw_arc(medal,29,0,TAU,40,tone,1.4,true)
		u.hud._mark(u,medal,"HOLD" if won else "skull",tone,1.12)
		u.label("胜" if won else "败",x-534,y+106,23,tone,true)
		u.label(Starters.DEF[r.starter_id].name,x-428,y+30,20,u.CREAM,true)
		var progress: String = r.stages_cleared+("关" if r.route else "波")
		u.label("%s  %.1fs  %d杀  门血%d"%[progress,r.total_ticks*C.STEP,r.kills,r.gate_hp],x-238,y+30,18,u.MUTED)
		if r.get("difficulty","normal")=="blood_moon":
			u.blood_tag(Vector2(x-57,y+30))
		if r.route:
			u.label(u.route_text(r),x-315,y+63,18,u.GOLD)
		if not r.lineup:
			u.label("空营",x-441,y+108,20,u.MUTED)
		for j in r.lineup.size():
			var card: Dictionary = r.lineup[j]
			var p := Vector2(x-474+j*49,y+110)
			u.glow(p,87,Color(FROST,0.18))
			u.portrait(card,Rect2(p-Vector2(25,27),Vector2(50,54)))
		var new_lords: Array = r.get("new_lords",[])
		u.label(Lords.DEFS[u.RogueUI.lord(r)].name,x-181,y+94 if new_lords else y+110,18,u.GOLD,true)
		if new_lords:
			u.label("新",x-226,y+121,18,u.ICE)
			for j in new_lords.size():
				ArmyTheme.draw_lord_art(u,new_lords[j],Rect2(x-208+j*36,y+105,32,32))
		var unlocked: bool = "blood_moon" in r.get("new_difficulties",[])
		if unlocked:
			u.label("新解锁：血月试炼",x-33,y+68,18,u.RED,true)
		else:
			u.label("种子 %d"%r.seed,x-33,y+68,18,u.MUTED)
		u.button("replay/%d"%i,Rect2(x-104,y+90,165,48),"再战 %d"%r.seed if unlocked else "同种子再战","ice",18)
		if u.has_run and not u.unfinished and r.run_id == u.run.d.run_id:
			u.button("recap",Rect2(x-12,y+10,76,48),"战报")
	_pager(u,x-251,640,d.runs.size(),RECORDS)
	var short := {"archer_fusion":["骨弓主体","首次缝魂"],"collector_3":["三种造物"],
		"first_graft":["首次缝魂"],"flawless_gate":["满门通关"],"third_barrack":["战中增营"],
		"stage_hunter":["猎两种首领","雾谷通关"],"furnace_master":["建造熔炉","雾谷通关"]}
	for i in medals.size():
		var id: String = medals.keys()[i]
		var p := Vector2(x+154+122*(i%4),210+floori(i/4.0)*248)
		var earned: bool = id in d.medals
		badge(u,p,id,earned)
		u.label(medals[id].name,p.x,p.y+70,21,u.GOLD if earned else u.MUTED,true)
		var lines: Array = short.get(id,[medals[id].condition])
		for j in lines.size():
			u.label(lines[j],p.x,p.y+107+j*25,18,u.ICE if earned else Color("8998ad"))


static func badge(u,p: Vector2,id: String,earned := true,scale := 1.0) -> void:
	var edge: Color = u.GOLD if earned else u.EDGE
	var hue: Color = u.ICE if earned else Color("5b6b7d")
	if earned:
		u.glow(p,161*scale,Color(FROST,0.44))
	u.draw_circle(p,43*scale,NIGHT)
	for radius in [36,42]:
		u.draw_arc(p,radius*scale,0,TAU,60,edge,1.5,true)
	for i in 8:
		u.hud._gem(u,p+Vector2.from_angle(i*TAU/8)*41*scale,scale*(6 if i%2==0 else 3),hue)
	match id:
		"stage_hunter":
			for side in [-1,1]:
				var base := p+Vector2(19*side,20)*scale
				var tip := p-Vector2(23*side,24)*scale
				u.draw_line(base,tip,edge,3*scale,true)
				u.diamond(tip,5*scale,hue)
			u.hud._mark(u,p,"skull",hue,1.04*scale)
		"furnace_master":
			for i in 3:
				var q := p+Vector2((i-1)*13,5)*scale
				u.diamond(q,(23 if i==1 else 13)*scale,edge)
				u.diamond(q,(14 if i==1 else 7)*scale,hue)
			u.draw_arc(p,25*scale,0.12,PI-0.12,28,edge,4*scale,true)
		"third_barrack":
			ArmyTheme.draw_building_wc(u,"barrack",Rect2(p-Vector2.ONE*29*scale,Vector2.ONE*58*scale),not earned)
		"collector_3":
			for i in 3:
				u.hud._gem(u,p+Vector2.from_angle(i*TAU/3-PI/2)*16*scale,11*scale,hue)
		"archer_fusion":
			ArmyTheme.draw_organ_wc(u,"keen_eye",Rect2(p-Vector2.ONE*28*scale,Vector2.ONE*56*scale),not earned)
		_:
			var icon: String = {"first_graft":"skull","fog_clear":"flag","flawless_gate":"HOLD"}[id]
			u.hud._mark(u,p,icon,hue,1.28*scale)


func _hall(u,x: float) -> void:
	var d: Dictionary = u.profile.d
	u.label("领主大厅",x-493,73,29,u.GOLD,true)
	for i in 2:
		var tab: String = ["lords","starters"][i]
		u.button("hall_tab/"+tab,Rect2(x-196+i*202,49,190,50),["领主","起手编组"][i],"ice" if hall_tab==tab else "",22)
	_rule(u,x,120,416,BRASS)
	var lords := hall_tab=="lords"
	var catalog: Dictionary = Lords.DEFS if lords else Starters.DEF
	var owned_ids: Array = d.unlocked_lords if lords else d.unlocked_starters
	var selection: String = d.selected_lord if lords else d.selected_starter
	for i in catalog.size():
		var id: String = catalog.keys()[i]
		var cx := x+(i-1)*391
		var r := Rect2(cx-182,159,364,457)
		var owned := id in owned_ids
		var selected := selection == id
		var tint: Color = u.GOLD if selected else (FROST if owned else u.EDGE)
		_frame(u,r,tint,Color("142234") if selected else NIGHT)
		u.label(catalog[id].name,cx,211,26,tint if owned else u.MUTED,true)
		if lords:
			_lord(u,cx,id,owned,tint)
		else:
			_pair(u,cx,336,id,1)
			_resources(u,cx,461)
		_rule(u,cx,499,137,tint)
		if not owned:
			_lock(u,Vector2(cx-128,553))
			u.label(catalog[id].condition,cx+18,554,18,u.MUTED)
		elif selected:
			u.hud._gem(u,Vector2(cx,159),11,u.GOLD)
			u.label("已选",cx,551,23,u.GOLD,true)
		else:
			var key := ("lord/" if lords else "starter/")+id
			u.button(key,Rect2(cx-117,525,234,55),"选用","ice",21)
			u.regions[key] = r
	if lords:
		var skill: Dictionary = C.LORD_SKILLS[selection]
		var action := ""
		match selection:
			"warden":
				action = "圈内友军受到的伤害减少%d%%"%roundi(skill.reduction*100)
			"stitcher":
				action = "立即为友军恢复%d%%生命，暂停衰败"%roundi(skill.heal*100)
			"harbinger":
				action = "友军移动加快%d%%，攻击加快%d%%"%[roundi((skill.speed-1)*100),roundi((skill.frequency-1)*100)]
		ArmyTheme.action_icon(u,"skill",Rect2(x-334,638,32,32),u.GOLD)
		u.label(skill.name+"    "+action+"，持续%d秒"%(skill.ticks*C.STEP),x+12,654,20,u.ICE)
	else:
		u.label(Lords.DEFS[d.selected_lord].name,x,649,20,u.MUTED)


func _lord(u,x: float,id: String,owned: bool,tint: Color) -> void:
	var def := Lords.traits(id)
	var good := ""
	var trade := ""
	match id:
		"warden":
			good = "修门 +%d    迁城修复 %d%%损伤"%[C.REPAIR_HP+def.repair_bonus,roundi(def.migration_ratio*100)]
			trade = "开局 %d金"%C.START_GOLD
		"stitcher":
			good = "拆件 %d灵    超载每点多花 %d%%"%[C.REMOVE_COST-def.detach_discount,def.load_cost]
			trade = "开局 %d金"%[C.START_GOLD+def.start_gold]
		"harbinger":
			good = "灵力上限 %d    回灵 +%d%%"%[C.MANA_CAP+def.cap,def.regen_pct]
			trade = "大厅每波少收%d金"%(-def.hall_income)
	var art := Rect2(x-160,236,320,180)
	ArmyTheme.draw_lord_art(u,id,art)
	if not owned:
		u.draw_rect(art,Color("07132440"))
	u.label(good,x,432,20,u.ICE if owned else u.MUTED)
	u.label(trade,x,467,20,(u.GOLD if id=="warden" else u.RED) if owned else u.MUTED)


func _pair(u,x: float,y: float,id: String,scale: float) -> void:
	for i in 2:
		var kind: String = Starters.DEF[id].units[i]
		var p := Vector2(x+(i-0.5)*158*scale,y)
		u.sigil(p,69*scale,FROST)
		ArmyTheme.draw_unit_wc(u,kind,Rect2(p-Vector2(68,64)*scale,Vector2(136,128)*scale))
		u.label(Units.DEFS[kind].name,p.x,y+85*scale,19,u.CREAM)


func _resources(u,x: float,y: float) -> void:
	var gold: int = C.START_GOLD+Lords.traits(u.profile.d.selected_lord).get("start_gold",0)
	u.label("%d 金      %d 灵      %d 门血"%[gold,C.START_MANA,C.GATE_HP],x,y,20,u.ICE)


func _lock(u,p: Vector2) -> void:
	u.draw_arc(p+Vector2(0,-4),10,PI,TAU,20,u.MUTED,3,true)
	u.panel(Rect2(p-Vector2(15,3),Vector2(30,22)),u.EDGE,u.MUTED)
	u.diamond(p+Vector2(0,7),4,NIGHT)
