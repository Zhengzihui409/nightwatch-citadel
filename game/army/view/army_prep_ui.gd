extends RefCounted
const ArmyTheme = preload("res://army/view/army_theme.gd")
const Forge = preload("res://army/sim/army_forge.gd")
const Units = preload("res://army/data/units.gd")
const Organs = preload("res://army/data/organs.gd")
const CityUI = preload("res://army/view/army_city_ui.gd")
const City = preload("res://army/sim/army_city.gd")
const Lords = preload("res://army/data/lords.gd")
const Relics = preload("res://army/data/relics.gd")
const SupplyUI = preload("res://army/view/army_supply_ui.gd")
const C = preload("res://army/data/config.gd")
const FieldMap = preload("res://army/data/field_map.gd")
const STAT_NAMES := {"hp":"生命","damage":"攻击","speed":"移速","cooldown":"攻击间隔","reach":"射程","stable_ticks":"稳定"}
const EFFECT := {
	"bone_marrow":"阵亡后变成两只短命的小骷髅", "web_silk":"首次命中困住敌人2秒，随后减速3秒",
	"wolf_fang":"敌人生命剩40%以下时多造成50%伤害", "bat_wing":"移动速度提高25%",
	"venom_sac":"命中后每秒造成7点毒伤，持续3秒", "iron_plate":"受到的普攻和重击伤害减少25%",
	"soul_siphon":"每命中3次，为附近伤兵恢复18点生命", "frost_touch":"敌人移动和攻击变慢，持续2.5秒",
	"volatile_core":"阵亡时对附近敌人造成42点伤害", "keen_eye":"攻击加快15%，射程增加45",
	"giant_heart":"生命提高40%，衰败推迟8秒", "leech_fang":"回复相当于普攻伤害30%的生命",
	"thorn_shell":"反弹所受近战伤害的25%",
}
const STANCES := ["attack","defend","rally"]
const POLICY_LABELS := ["出门","入仓","停产"]
const HOLD_SECONDS := 0.45
const HINT_SECONDS := 1.9
var candidate := ""
var held_setting := ""
var held_since := 0.0
var setting_note := ""
var note_until := 0.0
var origin := Vector2.ZERO
var stats_tab := 0
var part_focus := ""
const STITCH_SECONDS := 0.85
var stitch_left := 0.0
var stitch_organs := []
var stitch_recorded := false
var picker := preload("res://army/view/army_opening_ui.gd").new()
var city := CityUI.new()
var page := "city"
var host_page := 0
var base := ""
var mat := ""
var draft_variants := {}
var draft_creation := ""
var modal := ""
var detail := ""
var camp := 0
var offset := 0
var pool := 0
const PICKER_PAGE := 14
var picker_start := 0
var organ_page := 0


func clear_draft() -> void:
	draft_variants = {}
	draft_creation = ""


func back() -> bool:
	if modal=="camp" and candidate:
		candidate = ""
	elif modal != "":
		modal = ""
	elif city.back():
		pass
	elif page=="forge":
		clear_draft()
		stitch_left = 0
		if mat:
			mat = ""
		else:
			page = "city"
			base = ""
	else:
		return false
	return true


func act(u, key: String) -> bool:
	if picker.active(u):
		return picker.act(u,key)
	var s: Dictionary = u.prep
	var id := key.get_slice("/",1)
	var action := key.get_slice("/",0)
	if u.command_rules() and action in ["stance","prep_policy","prep_priority"]:
		return false
	if held_setting and key==held_setting and u.visual_time-held_since>=HOLD_SECONDS:
		held_setting = ""
		return false
	if action in ["page","host","select","fill_card","swap","cancel","detach"]:
		organ_page = 0
		clear_draft()
		stitch_left = 0
	match action:
		"regroup":
			modal = "camp"
			picker_start = 0
			origin = Vector2(92,604)
			camp = 0
			setting_note = ""
			held_setting = ""
			candidate = ""
		"workshop":
			modal = ""
			city.back()
			page = "forge"
			if not base and s.cards:
				base = s.cards.keys()[0]
		"page":
			city.back()
			if id=="forge" and not base and s.cards:
				base = s.cards.keys()[0]
			if id!="forge":
				base = ""
				mat = ""
				u.travel(id=="city")
			page = id
		"host":
			base = id
			if mat==base:
				mat = ""
		"hosts": host_page = int(id)
		"close","dismiss":
			candidate = ""
			back()
		"stats": stats_tab = int(id)
		"trait":
			part_focus = id
			stats_tab = 0
		"stance":
			if s.has("field") and id in STANCES and u.has_method("begin_field_aim"):
				modal = ""
				city.back()
				u.call("begin_field_aim",{"op":"stance","slot":camp,"behavior":id})
		"upgrade":
			if modal=="camp" and id==s.barracks[camp].instance_id:
				var quote := City.confirm_upgrade(s,id)
				if quote.ok:
					setting_note = ""
					u.sound.play("build")
				else:
					u.tell(quote.reason)
				return quote.ok
			return city.act(u,key)
		"menu","help": modal = key
		"pool":
			pool = int(id)
			offset = 0
		"more": offset = int(id)
		"prep_policy":
			s.barracks[camp].policy = id
			if s.has("field"):
				_note(u,_policy_hint(id))
			return true
		"prep_priority":
			s.barracks[camp].priority = int(id)
			_note(u,_priority_hint(int(id)))
			return true
		"lane": return not s.has("field") and Forge.set_main_lane(s,int(id),1-s.barracks[int(id)].lane)
		"picker":
			picker_start = int(id)
			candidate = ""
		"change":
			candidate = "" if candidate==id else id
		"organs": organ_page = int(id)
		"camp","fill":
			city.back()
			picker_start = 0
			camp = int(id)
			setting_note = ""
			held_setting = ""
			candidate = ""
			origin = u.pointer
			modal = key.get_slice("/",0)
		"assign":
			var old := Forge.slot_of(s,id)
			if old>=0 and old!=camp and candidate!=id:
				candidate = id
				return false
			candidate = ""
			modal = ""
			return Forge.assign(s,camp,id)
		"fill_card":
			if camp == 0:
				base = id
			else:
				mat = id
			modal = ""
		"select":
			if id == base:
				return false
			elif id == mat:
				mat = ""
			elif base == "" and id in s.cards:
				base = id
			else:
				mat = id
		"swap":
			var old := base
			base = mat
			mat = old
		"cancel":
			base = ""
			mat = ""
		"variant": return _cycle_variant(u,id)
		"enemy","info","part","remove":
			origin = u.pointer
			stats_tab = 0
			part_focus = ""
			organ_page = 0
			modal = key.get_slice("/",0)
			detail = id
		"detach":
			var host := _resolved(s,base)
			var result := Forge.detach(s,base,detail)
			if result.ok:
				_commit_look(u,host,result.after)
				modal = ""
				mat = ""
				pool = 1
				offset = 0
				u.sound.play("forge")
			else:
				u.tell(result.reason)
			return result.ok
		"fuse","discard":
			var p := Forge.preview_fusion(s,base,mat)
			if p.ok and p.conflicts and key == "fuse":
				modal = "conflict"
				return false
			var result: Dictionary = u.run.confirm_fusion(base,mat,key == "discard" and modal == "conflict")
			if not result.ok:
				u.tell(result.reason)
				return false
			modal = ""
			base = result.product.id
			var creation: String = u.Profile.creation_key(result.after.kind,result.after.organs)
			_commit_look(u,result.before,result.after)
			clear_draft()
			stitch_left = STITCH_SECONDS
			stitch_organs = []
			for organ in result.after.organs:
				if organ not in result.before.organs:
					stitch_organs.append(str(organ))
			stitch_recorded = creation != "" and creation not in u.profile.d.creations
			mat = ""
			host_page = floori(s.cards.keys().find(base)/4.0)
			offset = 0
			pool = 0
			u.sound.play("forge")
			return true
		_: return city.act(u,key)
	return false


func can_pan(u) -> bool:
	return not picker.active(u) and page!="forge" and not (city.modal or modal or u.rogue.expanded or u.rogue.detail)


func draw(u) -> void:
	if picker.active(u):
		picker.draw(u)
		return
	var x: float = u.width/2
	if page=="forge":
		_forge(u,x)
	else:
		if not u.stage.has_method("set_preview_state"):
			city.courtyard(u)
		page = "city" if u.is_in_city() else "scout"
		u.draw_rect(Rect2(0,0,u.width,68),Color("0a1321ce"))
		var d: Dictionary = u.run.d
		var total: int = d.chapter_map.total_waves if d.mode==u.Campaign.CHAPTER else u.Campaign.Waves.NAMES.size()
		var objective := {"normal":"守城","timed_hold":"坚守","timed_siege":"攻城","boss_hunt":"首领"}
		u.label("第 %d/%d 波   %s"%[d.wave_index,total,objective.get(d.wave.wave_type,"守城")],120,33,22,u.CREAM,true)
		if d.mode==u.Campaign.CHAPTER:
			u.regions.journey = Rect2(13,7,208,54)
		if d.get("difficulty","normal")=="blood_moon":
			u.blood_tag(Vector2(260,34))
		u.resources(311 if d.get("difficulty","normal")=="blood_moon" else 259,34)
		if u.prep.has("field") and u.get("field") and u.field.aim:
			return
		_lineup(u)
		var travel := Rect2(u.width-294,3,64,62)
		if not u.continuous_field():
			travel = Rect2(u.width-74 if u.is_in_city() else 10,316,64,62)
		if u.is_in_city():
			ArmyTheme.action(u,"page/scout",travel,"next")
		else:
			ArmyTheme.action(u,"page/city",travel,"gate")
			_scout(u,x)
	u.rogue.header(u,x)
	u.button("help",Rect2(u.width-132,9,52,50),"?","",23)
	ArmyTheme.action(u,"menu",Rect2(u.width-69,9,52,50),"menu")
	if city.modal=="site" and u.prep.has("mana_floor") and city.selected in u.prep.buildings and u.prep.buildings[city.selected].kind=="barrack":
		var slot: int = u.prep.barracks.find_custom(func(b): return b.instance_id==city.selected)
		var anchor: Vector2 = u.stage.to_global(u.stage.city_slot_screen_rect(city.selected).get_center())
		act(u,"camp/%d"%slot)
		origin = anchor
		if u.command_rules():
			u.stage.set_overlay(u.field.overlay(u,{"show_world_bars":false,"tray_height":0}))
	if city.modal:
		city.draw(u)
	if modal:
		_dialog(u,x)
	u.rogue.draw(u,x)
	if not u.command_rules() and u.prep.has("field") and u.prep.field.teams and can_pan(u) and not u.rogue.pending(u):
		if u.field.roster.active:
			u.field.roster.draw(u)
		else:
			ArmyTheme.action(u,"field/roster/open/%d"%u.prep.field.teams[0].id,Rect2(u.width-292,626,72,72),"team")


func _resolved(s: Dictionary,id: String) -> Dictionary:
	var index := Forge.slot_of(s,id)
	var pct: int = s.buildings[s.barracks[index].instance_id].interval_pct if index >= 0 else 100
	return City.resolve_card(s,s.cards[id],pct)


func _lineup(u) -> void:
	var s: Dictionary = u.prep
	var opening: Dictionary = u.run.preview_opening()
	var speeds := {}
	for row in opening.lineup:
		if row.has("speed"):
			speeds[row.instance_id] = row.speed
	if s.has("field"):
		u.camp_art.sync(u,false)
	for i in s.barracks.size():
		var b: Dictionary = s.barracks[i]
		var x: int = 18+i*137
		var r := Rect2(x,618,129,86)
		if u.command_rules():
			x = 18+i*(u.camp_art.COMMAND_WIDTH+7)
			r = Rect2(x,618,u.camp_art.COMMAND_WIDTH,86)
		u.regions["camp/%d"%i] = r if s.has("field") else Rect2(x,618,75,86)
		if not s.has("field"):
			ArmyTheme.thin_plate(u,r)
			if b.card_id:
				u.portrait(_resolved(s,b.card_id),Rect2(x+4,624,66,68))
			else:
				ArmyTheme.action_icon(u,"plus",Rect2(x+20,645,32,32),u.MUTED)
		if b.instance_id in speeds:
			u.panel(Rect2(x+10,577,109,37))
			u.label("首批 %+d%%"%roundi((speeds[b.instance_id]-1)*100),x+64,595,18,u.ICE)
		if not s.has("field"):
			u.button("lane/%d"%i,Rect2(x+75,635,49,52),"上" if not b.lane else "下","ice",20)
	var x: float = u.width-454
	var skip := ""
	if u.rogue.pending(u):
		match u.run.extra_choice().kind:
			"enemy_choice": skip = "跳过选敌，常规出征"
			"relic": skip = "跳过遗物出征"
			_: skip = "跳过事件出征"
	var start_width := 265 if skip else 93
	ArmyTheme.action(u,"page/forge",Rect2(u.width-start_width-113,626,76,72),"forge")
	var button := Rect2(u.width-start_width-20,622,start_width,80)
	if skip:
		u.button("start",button,skip,"primary",22)
	else:
		ArmyTheme.action(u,"start",button,"horn","primary")
	if u.run.d.wave.wave_type!="normal" and (s.has("field") or u.is_in_city()):
		var goal: String = u.route._goal(u.run.d.wave)
		ArmyTheme.thin_plate(u,Rect2(u.width-342,562,322,48))
		u.label(goal,u.width-181,586,21,u.RED,true)
	if Relics.has_relic(s,"empty_coffin_drum"):
		var effect: String = opening.reason if not opening.drum_id else "第2批提前 %ss"%str(opening.advance_ticks*C.STEP).trim_suffix(".0")
		if s.has("field") and opening.lineup.size()!=1:
			effect = "只让一座营出兵才能生效"
		u.panel(Rect2(x,511,430,41))
		u.label("空棺鼓   "+effect,x+215,532,18,u.ICE)


func _scout(u,x: float) -> void:
	var wave: Dictionary = u.run.d.wave
	if u.prep.has("field"):
		u.tactics.scout(u,wave)
		return
	var goal: String = u.route._goal(wave)
	if not u.teams.flag:
		u.panel(Rect2(x-222,86,444,54))
		u.label(wave.name+"    "+goal,x,112,22,u.CREAM,true)
		if wave.get("rules_version",0)>=C.TACTICS_RULES:
			u.tactics.scout(u,wave)
	for lane in 2:
		var counts := {}
		var arrival := 0
		for row in wave.plan:
			if row.lane==lane:
				counts[row.kind] = counts.get(row.kind,0)+row.count
				if row.kind in Units.BOSSES:
					arrival = ceili(row.plan_tick*C.STEP)
		var y := 209+lane*239
		var stride := minf(110,705.0/maxi(1,counts.size()))
		var left: float = u.width-32-stride*counts.size()
		u.panel(Rect2(left-73,y+19,69,46))
		u.label(u.LANES[lane],left-39,y+42,19,u.CREAM,true)
		for i in counts.size():
			var k: String = counts.keys()[i]
			var r := Rect2(left+i*stride,y,stride-6,99)
			var boss: bool = k in Units.BOSSES
			u.regions["enemy/%s/%d"%[k,lane]] = r
			ArmyTheme.thin_plate(u,r,ArmyTheme.SLATE_GLASS,u.RED if boss else u.EDGE)
			ArmyTheme.draw_unit_wc(u,k,Rect2(r.position+Vector2(5,4),Vector2(r.size.x-10,65)),true)
			u.label("%ds"%arrival if boss else "× %d"%counts[k],r.get_center().x,y+82,19,u.RED if boss else u.CREAM)


static func preview_ability_text(p: Dictionary) -> String:
	if not p.ok:
		return ""
	var gained: Array = p.after.organs.filter(func(id): return id not in p.before.organs)
	if gained.size()==1:
		var id: String = gained[0]
		return "新增能力："+EFFECT.get(id,Organs.DEFS[id].effect)
	# Three full names fit the narrow workbench. The product detail lists every effect.
	var names := PackedStringArray()
	for id in gained.slice(0,3):
		names.append(Organs.DEFS[id].name)
	return "新增 %d 项："%gained.size()+"、".join(names)+("等" if gained.size()>3 else "")


static func _fusion_cost(p: Dictionary,material: String) -> String:
	var empty := "，%d号营将空"%(p.empty_slot+1) if p.empty_slot>=0 else ""
	return "消耗 "+material+"，不花灵力"+empty


func _stitch(u,frame: Rect2,t: float) -> void:
	var center := frame.get_center()
	var pull := smoothstep(0,.63,t)
	var thread := Color(u.ICE,1-smoothstep(.42,.73,t))
	for side in [-1,1]:
		for i in 3:
			var eye := center+Vector2(side*lerpf(166,31,pull),(i-1)*lerpf(95,29,pull))
			var knot := center+Vector2(side*17,(1.5-i)*24)
			var bend := (eye+knot)*.5+Vector2(0,(1-pull)*38)
			u.draw_polyline(PackedVector2Array([eye,bend,knot]),thread,1.7,true)
			u.glow(eye,36,thread)
			u.diamond(eye,3,thread)
	var alpha := 1-smoothstep(.82,1,t)
	ArmyTheme.thin_plate(u,Rect2(center.x-114,422,228,40),Color(u.INK,.91*alpha),Color(u.ICE,.65*alpha),20)
	u.label("已收录到缝魂录" if stitch_recorded else "缝魂完成",center.x,442,20,Color(u.ICE,alpha),true)


static func _variant_index(group: Dictionary, choices: Dictionary) -> int:
	var current: String = choices.get(group.organ,"")
	return maxi(0,group.options.find_custom(func(option): return option.id==current))


# A recipe may have an explicit default. Only a missing recipe inherits.
func _look(u,host: Dictionary,product: Dictionary) -> Dictionary:
	var key: String = u.Profile.creation_key(product.kind,product.organs)
	if not key:
		return {}
	if key==draft_creation:
		return draft_variants.duplicate()
	if u.visual_variants.has(key):
		return u.creation_variants(product.kind,product.organs).duplicate()
	var source: Dictionary = u.creation_variants(host.kind,host.organs)
	var inherited := {}
	if source and host.kind==product.kind:
		for group in u.variant_options(product.kind,product.organs):
			if group.organ in host.organs:
				for option in group.options:
					if source.get(group.organ)==option.id:
						inherited[group.organ] = option.id
	return inherited


func _commit_look(u,host: Dictionary,product: Dictionary) -> void:
	var choices := _look(u,host,product)
	var key: String = u.Profile.creation_key(product.kind,product.organs)
	if choices and (draft_creation==key or not u.visual_variants.has(key)):
		u.visual_variants[key] = choices


func _cycle_variant(u,organ: String) -> bool:
	if page!="forge" or not base or modal:
		return false
	var p := Forge.preview_fusion(u.prep,base,mat)
	var c: Dictionary = p.after if p.ok else _resolved(u.prep,base)
	var creation: String = u.Profile.creation_key(c.kind,c.organs)
	if not creation:
		return false
	for group in u.variant_options(c.kind,c.organs):
		if group.organ!=organ or group.options.size()<2:
			continue
		var choices := _look(u,p.before if p.ok else c,c)
		var index: int = (_variant_index(group,choices)+1)%group.options.size()
		choices[organ] = group.options[index].id
		if p.ok:
			draft_creation = creation
			draft_variants = choices
			return false
		u.visual_variants[creation] = choices
		return true # Main checkpoints only committed choices.
	return false


func _variant_buttons(u,x: float,c: Dictionary,choices: Dictionary) -> void:
	var groups: Array = u.variant_options(c.kind,c.organs)
	if not groups:
		return
	# Keep the full portrait scale. Only its circular backdrop needs to be tappable.
	u.regions["info/face"] = Rect2(x-141,80,282,282)
	if not choices:
		choices = u.creation_variants(c.kind,c.organs)
	for i in groups.size():
		var group: Dictionary = groups[i]
		if group.options.size()<2:
			continue
		var option: Dictionary = group.options[_variant_index(group,choices)]
		var row := floori(i/2.0)
		var y := 72+49*row if groups.size()>8 else 127+59*row
		var r := Rect2(x+148 if i%2==0 else x-276,y,128,48)
		u.regions["variant/"+group.organ] = r
		ArmyTheme.thin_plate(u,r,Color("153142ee") if r.has_point(u.pointer) else Color("10232aee"),u.ICE,24)
		var center := r.get_center()
		if groups.size()>1:
			u._draw_organ_badge(u,group.organ,Rect2(r.position+Vector2(6,7),Vector2(34,34)))
			u.label(option.label,center.x+16,center.y,17,u.ICE)
		else:
			u.label("外形  "+option.label,center.x,center.y,17,u.ICE)


func _forge(u,x: float) -> void:
	var s: Dictionary = u.prep
	ArmyTheme.draw_scene(u,"forge_room",Rect2(0,0,u.width,720))
	ArmyTheme.action(u,"page/city",Rect2(25,15,61,51),"back")
	u.label("缝魂工坊",187,40,31,u.CREAM,true)
	u.label("Lv%d"%s.buildings.workshop.level,299,40,19,u.MUTED)
	u.icon("soul",Vector2(367,41),42)
	u.label(str(s.mana),410,41,22,u.ICE)
	var p := Forge.preview_fusion(s,base,mat)
	var before: Dictionary = p.before if p.ok else (_resolved(s,base) if base else {})
	var c: Dictionary = p.after if p.ok else before
	var left := maxf(22,x-718)
	_hosts(u,left,before,p)
	_inventory(u,u.width-left-337)
	if base and mat in s.cards:
		ArmyTheme.action(u,"swap",Rect2(x-48,16,96,50),"swap","ice")
	# The idle figure suggests the first host. It never changes the selection.
	if not c and s.cards:
		c = _resolved(s,s.cards.keys()[0])
	var frame := Rect2(x-178,80,356,282)
	var changes: Array = p.get("team_changes",[])
	if changes:
		frame = Rect2(x-136,80,272,211)
		var start := x-changes.size()*68
		for row in changes:
			u.panel(Rect2(start,296,134,64))
			u.label("%d队"%row.team,start+30,312,17,u.GOLD)
			if row.changed:
				u.portrait(c,Rect2(start+56,298,40,38))
				u.label("×%d"%row.changed,start+113,317,18,u.ICE)
			if row.emptied:
				u.label("空出 %d 人"%row.emptied,start+66,344,18,u.RED)
			start += 136
	if c:
		var choices := _look(u,p.before,c) if p.ok else {}
		u.draw_circle(frame.get_center(),frame.size.y*.5,Color("0b1724bf"),true,-1,true)
		var t := 1-stitch_left/STITCH_SECONDS
		var flash := sin(t*PI)
		if stitch_left>0:
			u.glow(frame.get_center(),345,Color(u.ICE,.38*flash))
			var stitch_strength := 1.0-smoothstep(.46,.86,t)
			u.portrait(c,frame,true,stitch_organs,stitch_strength,{},flash*.45)
			_stitch(u,frame,t)
		else:
			u.portrait(c,frame,true,[],0.0,choices)
		var half_name: float = u.SERIF.get_string_size(c.name,HORIZONTAL_ALIGNMENT_LEFT,-1,27).x*.5
		var baseline: float = 390+(u.SERIF.get_ascent(27)-u.SERIF.get_descent(27))*.5
		u.draw_string_outline(u.SERIF,Vector2(x-half_name,baseline).round(),c.name,HORIZONTAL_ALIGNMENT_LEFT,-1,27,4,u.INK)
		u.label(c.name,x,390,27,u.CREAM,true)
		if base:
			u.regions["info/face"] = frame
			_variant_buttons(u,x,c,choices)
			ArmyTheme.action(u,"info/product",Rect2(x+half_name+12,366,48,48),"eye")
			if p.ok:
				u.panel(Rect2(x-236,421,472,43),Color("10232aee"),u.ICE)
				u.label(preview_ability_text(p),x,443,20,u.ICE)
			var paged: bool = c.organs.size()>10
			var start := 9 if paged and organ_page else 0
			var columns := mini(9 if paged else 10,c.organs.size()-start)
			var step := 48 if paged else mini(56,floori(520.0/maxi(1,columns)))
			if paged:
				ArmyTheme.action(u,"organs/%d"%(1 if not start else 0),Rect2(x+224,473,49,50),"next" if not start else "back")
			for i in columns:
				var id: String = c.organs[start+i]
				var r := Rect2(x+(i-columns*.5)*step,473,step,50)
				var remove: bool = id in s.cards[base].grafts
				u.regions[("remove/" if remove else "part/")+id] = r
				var lit := stitch_left>0 and id in stitch_organs
				var rim: Color = u.ICE if p.ok and id not in p.before.organs else u.EDGE
				if lit:
					u.glow(r.get_center(),step*2.3,Color(u.ICE,.88*flash))
					rim = rim.lerp(Color("e6ffff"),flash)
				ArmyTheme.thin_plate(u,r.grow(-1),ArmyTheme.SLATE_GLASS,rim)
				if lit:
					u.glow(r.get_center(),step*1.4,Color(u.ICE,.58*flash))
				u._draw_organ_badge(u,id,r.grow(-4))
	if not base:
		u.button("fill/0",Rect2(x-104,463,208,54),"选择主体","ice",21)
	if not mat:
		u.button("fill/1",Rect2(x-96,536,192,54),"选择副材")
	else:
		var cost: String = p.reason
		if p.ok:
			cost = _fusion_cost(p,p.lost.name if p.lost else Organs.DEFS[s.materials[mat].organ].name)
		elif not base:
			cost = "消耗 "+(_resolved(s,mat).name if mat in s.cards else Organs.DEFS[s.materials[mat].organ].name)
		var conflict: bool = p.ok and not p.conflicts.is_empty()
		u.panel(Rect2(x-252,536,504,82 if conflict else 53),Color("211720ee"),u.EDGE)
		u.label(cost,x,562,20,u.RED,true)
		if conflict:
			u.label("丢弃重复器官 × %d"%p.conflicts.size(),x,596,18,u.RED)
	ArmyTheme.action(u,"cancel",Rect2(x-154,634,64,60),"close","" if base or mat else "off")
	u.button("fuse",Rect2(x-76,634,230,60),"确认缝魂","primary" if p.ok else "off",23)


func _hosts(u,left: float,before: Dictionary,p: Dictionary) -> void:
	var s: Dictionary = u.prep
	var after: Dictionary = p.after if p.ok else before
	var changes := STAT_NAMES.keys().filter(func(k): return p.ok and before[k]!=after[k])
	var warnings := []
	if after and after.overload:
		warnings.append(burden(after))
	if after and after.over_mana_cap:
		warnings.append("生产费超过灵力上限" if u.prep.has("mana_floor") else "召援费超过灵力上限")
	var production_y := 347+changes.size()*29
	var footer_y := production_y+102
	var bottom := footer_y+31*warnings.size()+9
	ArmyTheme.wood_plate(u,Rect2(left,106,337,(bottom if before else 286)-106))
	u.label("主体",left+61,142,22,u.CREAM,true)
	var ids: Array = s.cards.keys()
	var offset_host := host_page*4
	if ids.size()>4:
		u.button("hosts/%d"%((host_page+1)%ceili(ids.size()/4.0)),Rect2(left+215,119,99,48),"换一组")
	for i in mini(4,ids.size()-offset_host):
		var id: String = ids[i+offset_host]
		var r := Rect2(left+16+77*i,178,73,89)
		u.regions["host/"+id] = r
		ArmyTheme.thin_plate(u,r,Color("101821b0"),u.ICE if base==id else u.EDGE)
		if stitch_left>0 and base==id:
			var t := smoothstep(.0,.48,stitch_left)
			var end := r.get_center()
			var start := Vector2(u.width*.5,221)
			var spark := end.lerp(start,t)-Vector2(0,83*sin(t*PI))
			u.glow(spark,76,Color(u.ICE,sin(t*PI)))
			u.glow(end,114,Color(u.ICE,.74*sin(t*PI)))
		u.portrait(_resolved(s,id),Rect2(r.position+Vector2(4,4),Vector2(65,60)),base==id)
		var slot := Forge.slot_of(s,id)
		u.label("%d营"%(slot+1) if slot>=0 else "库存",r.get_center().x,251,18,u.MUTED)
	if not before:
		return
	u.label(before.name,left+169,297,23,u.CREAM,true)
	var y := 332
	for key in changes:
		if key in ["hp","damage"]:
			u.hud._mark(u,Vector2(left+38,y),"HOLD" if key=="hp" else "ATTACK",u.MUTED,.52)
		var timed: bool = key in ["cooldown","stable_ticks"]
		var scale := C.STEP if timed else 1.0
		_host_row(u,left,y,STAT_NAMES[key],before[key]*scale,after[key]*scale,"秒" if timed else "",key=="cooldown")
		y += 29
	y = production_y
	u.draw_line(Vector2(left+25,y-23),Vector2(left+312,y-23),ArmyTheme.WOOD_EDGE)
	u.icon("hourglass",Vector2(left+38,y),27)
	u.icon("soul",Vector2(left+38,y+32),27)
	var interval := "训练时间" if p.ok else "每批 %d 人"%before.batch
	_host_row(u,left,y,interval,before.interval_sec,after.interval_sec,"秒",true)
	_host_row(u,left,y+32,"每批生产" if u.prep.has("mana_floor") else ("每批增援" if p.ok else "增援"),before.cost,after.cost," 灵",true)
	_host_row(u,left,y+64,"负荷",before.load,after.load," / %d"%after.capacity,true)
	for warning in warnings:
		u.label(warning,left+168,footer_y,19,u.RED,true)
		footer_y += 31


func _host_row(u,left: float,y: float,title: String,a: float,b: float,unit: String,lower_better: bool) -> void:
	var value := str(b).trim_suffix(".0")+unit
	var color: Color = u.CREAM
	if a!=b:
		value = str(a).trim_suffix(".0")+" → "+value
		color = Color("91dbad") if (b<a)==lower_better else u.RED
	u.label(title,left+61,y,18,u.MUTED,false,true)
	var length: float = u.SANS.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x
	u.label(value,left+309-length*.5,y,19,color)


static func burden(card: Dictionary) -> String:
	if not card.overload:
		return ""
	return "超载%d点"%card.overload


func reveal_card(u,c: Dictionary) -> void:
	var x: float = u.width/2
	var screen := Rect2(0,0,u.width,720)
	ArmyTheme.draw_scene(u,"forge_room",screen)
	u.draw_rect(screen,Color("050b17c9"))
	u.portrait(c,Rect2(x-242,117,484,359),true)
	u.label("初次缝魂",x,102,23,u.ICE,true)
	u.label(c.name,x,514,36,u.CREAM,true)
	u.label("已收录到缝魂录",x,579,20,u.MUTED)
	u.regions.skip_reveal = screen


func _item(u,id: String,x: float,y: float,size: float) -> void:
	if id in u.prep.cards:
		u.face(_resolved(u.prep,id),x,y,size)
	else:
		u._draw_organ_badge(u,u.prep.materials[id].organ,Rect2(x-size/2,y-size/2,size,size))


func _inventory(u,left: float) -> void:
	var s: Dictionary = u.prep
	var ids: Array = s.cards.keys() if not pool else s.materials.keys()
	var rows := clampi(ceili(ids.size()/2.0),1,3)
	var footer := 70 if ids.size()>6 or Relics.has_relic(s,"stitch_needle") else 0
	var bottom := 190+132*rows
	ArmyTheme.wood_plate(u,Rect2(left,106,337,bottom-106+footer))
	for i in 2:
		u.button("pool/%d"%i,Rect2(left+15+i*155,123,149,50),["兵种 %d"%s.cards.size(),"器官 %d"%s.materials.size()][i],"ice" if pool==i else "")
	if offset>=ids.size():
		offset = 0
	if not ids:
		u.label("暂无器官",left+168,249,21,u.MUTED,true)
	for index in range(offset,mini(offset+6,ids.size())):
		var i := index-offset
		var id: String = ids[index]
		var cx: float = left+91+(i%2)*155
		var y: float = 249+floori(i/2.0)*132
		var r := Rect2(cx-73,y-64,146,125)
		var tint: Color = u.ICE if id==base or id==mat else u.EDGE
		ArmyTheme.thin_plate(u,r,Color("101821a9"),tint)
		_item(u,id,cx-22,y-15,74)
		var name: String = Units.DEFS[s.cards[id].kind].name if not pool else Organs.DEFS[s.materials[id].organ].name
		var slot := Forge.slot_of(s,id)
		if slot>=0:
			u.label("%d营"%(slot+1),cx+46,y+6,18,u.GOLD)
		if not pool and s.cards[id].grafts:
			name += "+%d"%s.cards[id].grafts.size()
		u.label(name,cx,y+38,18,u.CREAM,true)
		ArmyTheme.action(u,"info/"+id,Rect2(cx+22,y-60,48,48),"eye")
		u.regions["select/"+id] = Rect2(r.position,Vector2(95,r.size.y))
	if ids.size()>6:
		u.button("more/%d"%(offset-6),Rect2(left+20,602,80,50),"<","" if offset else "off")
		u.label("%d / %d"%[1+floori(offset/6.0),ceili(ids.size()/6.0)],left+168,627)
		u.button("more/%d"%(offset+6),Rect2(left+237,602,80,50),">","" if offset+6<ids.size() else "off")
	elif Relics.has_relic(s,"stitch_needle"):
		var used: bool = u.RogueUI.used(s.roguelike,"stitch_needle",false)
		u.label("银针已用" if used else "银针首次拆卸最多省2灵",left+168,bottom+28,19,u.ICE)


func interval_text(p: Dictionary) -> String:
	return "%s → %ss"%[("%.2f"%p.before.interval_sec).trim_suffix("0"),("%.2f"%p.after.interval_sec).trim_suffix("0")]


func _dialog(u,x: float) -> void:
	var s: Dictionary = u.prep
	if modal == "empty":
		u.dialog(600,250)
		u.label("所有兵营均为空",x,297,29,u.RED,true)
		u.label("没有免费新兵" if s.has("mana_floor") else "无法出兵与召援",x,348,21,u.CREAM)
		u.button("regroup",Rect2(x-251,393,235,58),"去选兵","gold",22)
		u.button("force_start",Rect2(x+16,393,235,58),"跳过选择并出征" if u.rogue.pending(u) else "仍要出征","",21)
		return
	if modal == "menu":
		ArmyTheme.expedition_menu(u)
		return
	if modal == "info":
		if detail in s.materials:
			_part(u,x,s.materials[detail].organ)
		else:
			var p := Forge.preview_fusion(s,base,mat)
			var c: Dictionary = _resolved(s,detail) if detail in s.cards else (p.after if p.ok else _resolved(s,base))
			var preview: bool = p.ok and detail in ["product","face"]
			_details(u,x,c,_look(u,p.before,c) if preview else {},p.before if preview else {})
		return
	if modal in ["part","remove"]:
		_part(u,x,detail)
		return
	if modal=="camp" and u.command_rules():
		u.regions.clear()
		u.regions.camp_panel = u.hud.supply.command_panel(u,camp)
		return
	if modal in ["camp","fill"]:
		var ids: Array = s.cards.keys()
		if modal == "fill":
			if camp:
				ids.append_array(s.materials.keys())
			ids.erase(base if camp else mat)
		_picker(u,ids)
		return
	if modal=="enemy":
		_enemy(u)
		return
	u.dialog(768,388)
	if modal == "conflict":
		var p := Forge.preview_fusion(s,base,mat)
		u.label("丢弃重复器官",x,227,29,u.RED,true)
		for i in p.conflicts.size():
			u.label(Organs.DEFS[p.conflicts[i]].name,x+(i%4-1.5)*145,291+floori(i/4.0)*43,20,u.GOLD)
		u.label(_fusion_cost(p,p.lost.name),x,414,21,u.RED)
		u.button("discard",Rect2(x+15,458,260,57),"丢弃并缝魂","danger",22)

	else:
		u.label("雾谷速查",x,217,29,u.GOLD,true)
		for i in 4:
			u.label(["大厅与矿场每波产金，祭坛提高回灵和上限。","点兵营改新兵去向，现役兵不受影响。" if s.has("field") else "兵营按主路自动出兵，空营不出兵。","缝魂会消耗副材，移植件可花灵力拆回。","限时破垒、坚守或斩杀首领，依本波目标而定。"][i],x,278+i*43,20,u.CREAM)
	u.button("close",Rect2(x-275 if modal=="conflict" else x-130,458,260,57),"返回")


func _enemy(u) -> void:
	var c := Units.stats(detail)
	var at := _popup(u,Vector2(618,242),origin,true)
	var x := at.x+387
	ArmyTheme.draw_unit_wc(u,detail,Rect2(at+Vector2(15,27),Vector2(163,186)),true)
	u.label(c.name,x,at.y+40,25,u.GOLD,true)
	var hp: int = c.hp
	if c.is_boss:
		hp = ceili(hp*C.DIFFICULTIES[u.run.d.get("difficulty","normal")].boss_hp/100.0)
	var field: bool = u.in_hub or u.prep.has("field")
	u.label("生命 %s    攻击 %s    射程 %s"%[hp,c.damage,FieldMap.reach(c.reach) if field else c.reach],x,at.y+91,20)
	u.label("每%s攻击一次    移速 %s"%[seconds(c.cooldown*C.STEP),c.speed*FieldMap.SPEED if field else c.speed],x,at.y+132,20,u.ICE)
	if c.is_boss:
		u.label(boss_trait(detail,u.run.d.get("rules_version",8)),x,at.y+190,20,u.RED)
	elif detail in Units.REMAINS:
		var parts: Array = Units.REMAINS[detail][1]
		for i in parts.size():
			var o: String = parts[i]
			u._draw_organ_badge(u,o,Rect2(x-178+i*190,at.y+167,44,44))
			u.label(Organs.DEFS[o].name,x-77+i*190,at.y+189)


static func boss_trait(kind: String,rules := 10) -> String:
	match kind:
		"boss_alpha_wolf": return "追击弱敌，每10秒召唤疾狼"
		"boss_broodmother": return "定身施毒，每11秒孵蛛"
		"boss_iron_colossus": return "反弹伤害，每5秒重击"
		"boss_crypt_lich": return "寒霜减速，每10秒群疗召骨"
	if rules>=14:
		return "半血后召来禁卫，重击范围扩大"
	if rules>=10:
		return "半血后两路增援，重击范围扩大"
	return "每%d秒重击   范围%d   伤害%d"%[C.SLAM_PERIOD*C.STEP,C.SLAM_RADIUS,C.SLAM_DAMAGE]


static func seconds(value: float) -> String:
	return ("%.2f"%value).trim_suffix("0").trim_suffix("0").trim_suffix(".")+"秒"


# Dismiss only on the four strips outside the card. No full-screen catch-all
# may mask the avatar or turn a tap between controls into a purchase.
func _popup(u,size: Vector2,anchor: Vector2,side := false) -> Vector2:
	var at := anchor-size*.5
	if side:
		at.x = anchor.x+92 if anchor.x<u.width*.5 else anchor.x-92-size.x
	var pos := at.clamp(Vector2(16,76),Vector2(u.width-16,704)-size).round()
	var r := Rect2(pos,size)
	u.regions.clear()
	u.draw_rect(Rect2(0,0,u.width,720),Color("050b174d"))
	ArmyTheme.thin_plate(u,r,Color("0c1724fb"),u.EDGE,15)
	u.regions["dismiss/top"] = Rect2(0,0,u.width,pos.y)
	u.regions["dismiss/bottom"] = Rect2(0,r.end.y,u.width,720-r.end.y)
	u.regions["dismiss/left"] = Rect2(0,pos.y,pos.x,size.y)
	u.regions["dismiss/right"] = Rect2(r.end.x,pos.y,u.width-r.end.x,size.y)
	ArmyTheme.action(u,"close",Rect2(r.end.x-60,pos.y+8,50,50),"close")
	return pos


func _picker(u,ids: Array) -> void:
	var s: Dictionary = u.prep
	var barrack := modal=="camp"
	var supply := barrack and s.has("mana_floor")
	var b: Dictionary = s.barracks[camp] if barrack else {}
	if candidate:
		var old := Forge.slot_of(s,candidate)
		var pos := _popup(u,Vector2(452,180),origin,barrack)
		_item(u,candidate,pos.x+63,pos.y+86,90)
		u.label("调走后，%d号营会空出来"%(old+1),pos.x+246,pos.y+57,20,u.RED)
		u.button("assign/"+candidate,Rect2(pos.x+134,pos.y+96,242,59),"调到%d号营"%(camp+1),"primary",21)
		return
	var count := mini(PICKER_PAGE,ids.size()-picker_start)
	var cols := clampi(count,1,7)
	var rows := maxi(1,ceili(count/7.0))
	var field := supply and s.has("field")
	var w := maxi(cols*123+28,490 if supply else 310)
	var h := 76+rows*120+(185 if field else (217 if supply else 0))+(58 if ids.size()>PICKER_PAGE else 0)
	var at := _popup(u,Vector2(w,h),origin,barrack)
	var x := at.x+w*.5
	var y := at.y+66
	var title := "%d号营   Lv%d"%[camp+1,s.buildings[b.instance_id].level] if barrack else ("选择副材" if camp else "选择主体")
	u.label(title,at.x+20,at.y+33,22,u.GOLD,true,true)
	if barrack and b.card_id:
		u.button("assign/",Rect2(at.x+w-151,at.y+8,80,50),"撤下")
	if not ids:
		u.label("没有可用的副材",x,y+56,20,u.MUTED)
	for i in count:
		var id: String = ids[picker_start+i]
		var cx := x+(i%7-(cols-1)*.5)*123
		var cy := y+55+floori(i/7.0)*120
		var r := Rect2(cx-57,cy-55,114,110)
		var current: bool = barrack and id==b.card_id
		ArmyTheme.thin_plate(u,r,Color("183445") if current else u.INK,u.ICE if current else u.EDGE)
		u.regions[("assign/" if barrack else "fill_card/")+id] = r
		_item(u,id,cx,cy-6,78)
		var slot := Forge.slot_of(s,id)
		if slot>=0:
			ArmyTheme.action_icon(u,"camp",Rect2(cx-52,cy-51,22,22),u.GOLD)
			u.label(str(slot+1),cx-40,cy-19,18,u.GOLD)
		if id in s.cards:
			var parts: Array = _resolved(s,id).organs
			for j in mini(4,parts.size()):
				u._draw_organ_badge(u,parts[j],Rect2(cx-48+j*24,cy+26,24,24))
			if parts.size()>4:
				u.label("+%d"%(parts.size()-4),cx+36,cy-37,18,u.ICE)
		else:
			u.label(Organs.DEFS[s.materials[id].organ].name,cx,cy+35,18,u.CREAM)
	y += rows*120
	if ids.size()>PICKER_PAGE:
		for side in [-1,1]:
			var start: int = picker_start+side*PICKER_PAGE
			ArmyTheme.action(u,"picker/%d"%start,Rect2(x+side*104-32,y,64,50),"back" if side<0 else "next",
				"" if start>=0 and start<ids.size() else "off")
		u.label("%d / %d"%[floori(picker_start/14.0)+1,ceili(ids.size()/14.0)],x,y+25)
		y += 58
	if supply:
		_training(u,at.x,w,y,b,field)


static func upgrade_text(s: Dictionary,b: Dictionary,p: Dictionary) -> String:
	var level: int = s.buildings[b.instance_id].level
	var capacity := "可存%d批"%C.STOCK_BATCHES[level-1]
	if p.has("after"):
		capacity += " → %d批"%C.STOCK_BATCHES[p.after.level-1]
	if not b.card_id:
		return capacity
	var c := City.resolve_card(s,s.cards[b.card_id],s.buildings[b.instance_id].interval_pct)
	var time := "每批"+seconds(c.interval_sec)
	if p.has("after"):
		time += " → "+seconds(City.resolve_card(s,s.cards[b.card_id],p.after.interval_pct).interval_sec)
	return time+"    "+capacity


func _note(u,text: String) -> void:
	setting_note = text
	note_until = u.visual_time+HINT_SECONDS


static func _policy_hint(policy: String) -> String:
	match policy:
		"advance": return "新兵练好就出门。"
		"stock": return "新兵留在营里，等你派遣。"
	return "首批入仓，之后暂停训练。"


static func _priority_hint(priority: int) -> String:
	return ["低优先级，最后用灵力。","普通优先级，同级轮流用灵力。","高优先级，先用灵力。"][priority]


# A cycle button's action names the NEXT value. While holding, describe
# the current setting, never the pending change. A long press consumes release.
func _setting_help(u,b: Dictionary) -> void:
	var key: String = u.pressed
	var group := key.get_slice("/",0)
	if group not in ["prep_policy","prep_priority","stance"] or not u.regions.has(key) or u.drag_started:
		held_setting = ""
		return
	if key!=held_setting:
		held_setting = key
		held_since = u.visual_time
	elif u.visual_time-held_since>=HOLD_SECONDS:
		match group:
			"prep_policy": _note(u,_policy_hint(b.policy))
			"prep_priority": _note(u,_priority_hint(b.priority))
			"stance":
				match key.get_slice("/",1):
					"attack": _note(u,"新兵向敌营推进，沿途迎敌。")
					"defend": _note(u,"新兵拦截敌人后，回到防守点。")
					"rally": _note(u,"新兵到指定位置等待，不追击。")


func _setting(u,key: String,icon: String,x: float,y: float,tint: Color) -> void:
	u.button(key,Rect2(x-47,y+36,94,54),"")
	ArmyTheme.action_icon(u,icon,Rect2(x-31,y+44,38,38),tint)
	ArmyTheme.action_icon(u,"next",Rect2(x+17,y+52,22,22),u.MUTED)


func _training(u,left: float,w: float,y: float,b: Dictionary,field: bool) -> void:
	var s: Dictionary = u.prep
	var p := City.preview_upgrade(s,b.instance_id)
	var x := left+w*.5
	if field:
		y -= 32
		var policy := SupplyUI.POLICIES.find(b.policy)
		var next: String = SupplyUI.POLICIES[(policy+1)%3]
		_setting(u,"prep_policy/"+next,b.policy,x-168,y,u.RED if b.policy=="stop" else u.ICE)
		_setting(u,"prep_priority/%d"%((b.priority+1)%3),"priority%d"%b.priority,x-61,y,u.GOLD)
		u.draw_line(Vector2(x+8,y+41),Vector2(x+8,y+85),u.EDGE,2)
		for i in 3:
			ArmyTheme.action(u,"stance/"+STANCES[i],Rect2(x+31+i*64,y+36,58,54),STANCES[i],"ice" if STANCES[i]==b.behavior else "")
		_setting_help(u,b)
	else:
		u.label("训练后  "+POLICY_LABELS[SupplyUI.POLICIES.find(b.policy)],x-121,y+15,18,u.CREAM)
		u.label("优先级  "+SupplyUI.GRADES[b.priority],x+121,y+15,18,u.CREAM)
		for i in 3:
			var policy: String = SupplyUI.POLICIES[i]
			ArmyTheme.action(u,"prep_policy/"+policy,Rect2(x-209+i*61,y+36,54,51),policy,"ice" if b.policy==policy else "")
			ArmyTheme.action(u,"prep_priority/%d"%i,Rect2(x+33+i*61,y+36,54,51),"priority%d"%i,"ice" if b.priority==i else "")
	if b.card_id:
		var c := _resolved(s,b.card_id)
		u.label("首批%d人免费"%c.batch,left+83,y+116,19,u.CREAM)
		u.label("之后每批%d灵"%c.cost,left+245,y+116,19,u.RED if c.over_mana_cap else u.ICE)
		if c.over_mana_cap:
			u.label("灵力上限不足",left+245,y+140,18,u.RED)
	else:
		u.label("空营不会出兵",left+105,y+116,19,u.MUTED)
	u.label(upgrade_text(s,b,p),left+19,y+166,19,u.ICE,false,true)
	if setting_note and u.visual_time<note_until:
		u.label(setting_note,left+166,y+196,18,u.MUTED)
	if p.has("cost"):
		var box := Rect2(left+w-144,y+103,128,62)
		u.button("upgrade/"+b.instance_id,box,"","" if p.ok else "off")
		ArmyTheme.action_icon(u,"upgrade",Rect2(box.position+Vector2(7,12),Vector2(36,36)),u.GOLD if p.ok else u.MUTED)
		u.icon("gold",box.position+Vector2(65,31),28)
		u.label(str(p.cost),box.position.x+99,y+134,21,u.GOLD)
		u.label("余%d金"%p.gold_after if p.ok else "差%d金"%(p.cost-s.gold),box.get_center().x,y+188,18,u.MUTED if p.ok else u.RED)
	else:
		u.label("已满级",left+w-78,y+132,19,u.GOLD)


static func effect_lines(id: String,legacy := false) -> Array:
	match id:
		"web_silk":
			return ["第一次命中时，敌人有2秒无法移动。","接下来3秒，它的移动速度减半。","被困住时仍能攻击。"]
		"bone_marrow": return ["阵亡时会变成两只小骷髅。","它们只能战斗一小会儿。"]
		"wolf_fang": return ["敌人生命不超过40%时，","对它造成的伤害提高50%。"]
		"frost_touch": return ["命中后，敌人移速降低35%，","攻击间隔延长20%，持续2.5秒。"]
		"soul_siphon": return ["每命中3次，为同路伤兵恢复18点生命" if legacy else EFFECT[id]]
	return [EFFECT[id]]


func _part(u,_x: float,id: String) -> void:
	var lines := effect_lines(id,not u.prep.has("field"))
	var remove := modal=="remove"
	var h := 84+lines.size()*32+(70 if remove else 0)
	var at := _popup(u,Vector2(520,h),origin,true)
	u._draw_organ_badge(u,id,Rect2(at+Vector2(16,18),Vector2(83,83)))
	u.label(Organs.DEFS[id].name,at.x+118,at.y+37,24,u.GOLD,true,true)
	for i in lines.size():
		u.label(lines[i],at.x+118,at.y+80+i*32,19,u.CREAM,false,true)
	if remove:
		var p := Forge.preview_detach(u.prep,base,id)
		if not p.ok:
			u.label(p.reason,at.x+151,at.y+h-43,19,u.RED)
		u.button("detach",Rect2(at.x+286,at.y+h-70,211,54),"拆回   "+u.RogueUI.price(p,"灵"),"danger" if p.ok else "off",22)


func _value(u,icon: String,text: String,center: Vector2,tint: Color) -> void:
	var width: float = u.SANS.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x
	u.icon(icon,center-Vector2(width*.5+6,0),30)
	u.label(text,center.x+18,center.y,20,tint)


func _details(u,_x: float,c: Dictionary,choices := {},before := {}) -> void:
	var focus: String = part_focus if part_focus in c.organs else c.native
	var legacy: bool = not u.in_hub and not u.prep.has("field")
	var lines := effect_lines(focus,legacy)
	var rows := ceili(c.organs.size()/8.0)
	var tab := mini(stats_tab,2)
	var explain: bool = stats_tab==3 and c.overload>0
	var h := 246+rows*60+lines.size()*30 if tab==0 else (301 if tab==1 else 347)
	if c.has("first_seed"):
		h += 70
	if explain:
		h += 47
	var at := _popup(u,Vector2(606,h),origin if not u.in_hub else Vector2(u.width*.5,360))
	var x := at.x+303
	var y := at.y
	if c.has("first_seed"):
		u.label("初见种子  %d"%c.first_seed,x-116,y+h-39,18,u.MUTED)
		if u.hub.recipe:
			u.button("remake",Rect2(x+76,y+h-65,199,52),"复刻试装","ice",21)
	u.face(c,x-211,y+105,149,choices)
	u.label(c.name,x+30,y+42,26,u.GOLD,true)
	for i in 3:
		var cx := x-85+i*117
		var rect := Rect2(cx-48,y+75,109,52)
		u.regions["stats/1/%d"%i] = rect
		var cy := y+(84 if tab==1 else 101)
		ArmyTheme.action_icon(u,["hp","attack","clock"][i],Rect2(cx-43,cy-16,32,32),[u.RED,u.CREAM,u.ICE][i])
		u.label([str(c.hp),str(c.damage),seconds(c.cooldown*C.STEP)][i],cx+28,cy,19,u.CREAM)
		if tab==1:
			u.label(["生命","伤害","攻击间隔"][i],cx+7,y+118,18,u.MUTED)
	for i in 3:
		u.button("stats/%d"%i,Rect2(x-117+i*123,y+143,114,50),["特性","属性","生产"][i],"ice" if tab==i else "")
	match tab:
		0:
			for i in c.organs.size():
				var id: String = c.organs[i]
				var rect := Rect2(x-271+i%8*68,y+212+floori(i/8.0)*60,60,54)
				u.regions["trait/"+id] = rect
				ArmyTheme.thin_plate(u,rect,u.INK,u.ICE if focus==id else u.EDGE)
				u._draw_organ_badge(u,id,rect.grow(-5))
			var row := y+232+rows*60
			u.label(Organs.DEFS[focus].name,x-211,row,20,u.GOLD,true)
			for i in lines.size():
				u.label(lines[i],x-138,row+i*30,19,u.CREAM,false,true)
		1:
			var reach: float = c.reach if legacy else FieldMap.reach(c.reach)
			var speed: float = c.speed if legacy else c.speed*FieldMap.SPEED
			u.label("射程 %s    移速 %s"%[str(reach).trim_suffix(".0"),str(speed).trim_suffix(".0")],x,y+227,20,u.ICE)
			u.label("出城%s后，生命上限每秒减少初始值的%d%%。"%[seconds(c.stable_ticks*C.STEP),roundi(c.decay_rate_per_sec*100)],x,y+266,19,u.MUTED)
		2:
			var supply: bool = u.in_hub or u.prep.has("mana_floor")
			var period := seconds(c.interval_sec)
			var price := "%d灵"%c.cost
			if before and before.interval_ticks!=c.interval_ticks:
				period = seconds(before.interval_sec)+" → "+period
			if before and before.cost!=c.cost:
				price = "%d灵 → "%before.cost+price
			u.label("每批%d人"%c.batch,x-135,y+228,20)
			u.label("首批免费" if supply else "每次增援",x+135,y+228,20)
			_value(u,"hourglass",period,Vector2(x-135,y+266),u.ICE)
			_value(u,"soul",price,Vector2(x+135,y+266),u.RED if c.over_mana_cap else u.ICE)
			u.label("负荷 %d / %d"%[c.load,c.capacity],x-135 if c.overload else x,y+308,19,u.MUTED)
			if c.overload:
				u.label("超载%d点"%c.overload,x+84,y+308,19,u.RED)
				u.button("stats/2" if explain else "stats/3",Rect2(x+173,y+283,54,50),"?","ice" if explain else "",22)
			if explain:
				var lord: String = u.profile.d.selected_lord if u.in_hub else u.prep.lord_id
				var percent: int = Lords.traits(lord).get("load_cost",C.LOAD_COST)
				u.label("每超载1点，训练时间增加%d%%，灵力花费增加%d%%。"%[C.LOAD_TIME,percent],x,y+360,19,u.MUTED)
