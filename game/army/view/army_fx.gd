extends RefCounted
const Ink = preload("res://army/view/army_ink.gd")
## Visual time only. A fixed ring bounds bursts and lets simultaneous hits share a frame.
const C = preload("res://army/data/config.gd")
const GLOW := preload("res://art/halo.svg")
const WEB := preload("res://art/web.svg")
const ICE := Color("a7ecff")
const RED := Color("ff5745")
const MINT := Color("60ffb2")
const FROST := Color("54eaff")
const FIRE := Color("ff5320")
const HOWL := Color("deefff")
const GOLD := Color("ffcc62")
const ACID := Color("afff38")
const HEAVIES := ["brute","enemy_brute","boss_iron_colossus","boss_monarch"]
const PLATED := ["iron_guard","armored"]
const SPIRITS := ["necromancer","enemy_mage","wraith","enemy_wraith"]
const BEASTS := ["wolf","spider","enemy_spider","bat"]
const OMEN := {
	"boss_alpha_wolf":Color("badbff"), "boss_broodmother":Color("abff87"),
	"boss_iron_colossus":Color("ffa34f"), "boss_crypt_lich":Color("63ffe6"),
	"boss_monarch":Color("ff5641"),
}
const OMEN_TIME := 2.4
const POPUP_LIMIT := 16
const POPUP_TIME := .83
const EXIT_LIMIT := 64
const ROUTINE := ["slash","spark","arrow","shot","altar_pulse"]
const RIM_SEGMENTS := 88
const LIMIT := 256
const Rampart = preload("res://army/view/army_rampart.gd")
const Citadel = preload("res://army/view/army_citadel.gd")
const HOME := Vector2(C.GATE_X-34,300)
var pool: Array[Dictionary] = []
# Preserve the ring's compositing order, including after overflow.
var _active: Array[int] = []
var cursor := 0
var clock := 0.0
const GRAFT_TRIGGERS := {
	"web_root":["web_silk",.42], "thorn_reflect":["thorn_shell",.38],
	"plate_block":["iron_plate",.36], "poison_apply":["venom_sac",.42],
	"siphon_heal":["soul_siphon",.48], "leech_heal":["leech_fang",.42],
	"frost_apply":["frost_touch",.38],
}
var graft_pulse := {}
var attack := {}
var slam := {}
var boss_summon_cast := {}
var boss_arrive := {}
var boss_omen := {}
var hitstop := {}
var enraged_uid := -1
var popups: Array[Dictionary] = []
var _popup_cursor := 0
var _quake := 0.
var _quake_start := 0.
var hurt := {}
var shakes := {}
var suppressed := [-1,-1]
var last_seen := {}
var warnings := {}
var exits := []


func _init() -> void:
	for i in LIMIT:
		pool.append({"end":0.0})


func advance(delta: float) -> void:
	clock += delta
	for i in range(_active.size()-1,-1,-1):
		if pool[_active[i]].end <= clock:
			_active.remove_at(i)
	if not graft_pulse.is_empty():
		for uid in graft_pulse.keys():
			if graft_pulse[uid].until <= clock:
				graft_pulse.erase(uid)
	for i in range(exits.size()-1,-1,-1):
		if clock >= exits[i].start+exits[i].duration:
			exits.remove_at(i)
	for uid in boss_omen.keys():
		if clock >= boss_omen[uid].start+OMEN_TIME:
			boss_omen.erase(uid)
	for i in range(popups.size()-1,-1,-1):
		if clock >= popups[i].start+POPUP_TIME:
			popups.remove_at(i)
			if i < _popup_cursor:
				_popup_cursor -= 1
	for table in [attack,slam,hurt,shakes,boss_summon_cast,boss_arrive,hitstop]:
		for id in table.keys():
			if table[id] <= clock:
				table.erase(id)


func shake(id: String) -> Vector2:
	var force := clampf((shakes.get(id,clock)-clock)/0.24,0,1)
	var amount := force*4.
	if id == "screen":
		amount = maxf(amount,_quake*maxf(0.,1.-(clock-_quake_start)/.19))
	return Vector2(sin(clock*113+1),cos(clock*94))*amount


func _jolt(force: float) -> void:
	if force >= _quake*(1.-(clock-_quake_start)/.19):
		_quake = force
		_quake_start = clock


func _popup(p: Vector2, text: String, tint: Color, uid := -1, heal := false) -> void:
	var height: float = last_seen.get(uid,{}).get("height",88.)
	var row := {"p":p,"text":text,"tint":tint,"start":clock,"heal":heal,"height":height}
	if popups.size() == POPUP_LIMIT:
		popups[_popup_cursor] = row
		_popup_cursor = (_popup_cursor+1)%POPUP_LIMIT
	else:
		popups.insert(_popup_cursor,row)
		_popup_cursor = (_popup_cursor+1)%POPUP_LIMIT


func _heal(e: Dictionary, recipient: int) -> void:
	if e.get("amount",0)>0 and last_seen.has(recipient):
		_popup(_at(recipient),"+%d"%e.amount,ICE if e.type=="altar_pulse" else MINT,recipient,true)


func latest_omen() -> Dictionary:
	return {} if boss_omen.is_empty() else boss_omen[boss_omen.keys().back()]


func blood_moon() -> bool:
	for row in boss_omen.values():
		if row.kind=="boss_monarch":
			return true
	return false


func remember(units: Array) -> void:
	for u in units:
		last_seen[u.uid] = u
		if u.get("enraged",false) and u.kind=="boss_monarch":
			enraged_uid = u.uid


func _at(id: int) -> Vector2:
	var u: Dictionary = last_seen[id]
	return u.get("display_pos",Vector2(u.x,u.y))


func _add(kind: String, p: Vector2, span: float, q := Vector2.ZERO, tint := ICE, seed_id := 0,
		source := -1, siege := "", impact_offset := Vector2.ZERO, style := "", power := 0.) -> void:
	# On overflow reuse a short-lived strike before a control or boss effect.
	var start := cursor
	while pool[cursor].end > clock and pool[cursor].type not in ROUTINE:
		cursor = (cursor+1)%LIMIT
		if cursor == start:
			if kind in ROUTINE:
				return
			break
	var f := pool[cursor]
	var index := _active.bsearch(cursor)
	if index == _active.size() or _active[index] != cursor:
		_active.insert(index,cursor)
	f.type = kind
	f.p = p
	f.q = q
	f.tint = tint
	f.start = clock
	f.end = clock+span
	f.seed_id = seed_id
	f.source = source
	f.siege = siege
	f.impact_offset = impact_offset
	f.style = style
	f.power = power
	cursor = (cursor+1)%LIMIT


func _city_point(city: Dictionary, point: Vector2) -> Vector2:
	return point+Vector2(0,275) if city.get("field",{}).has("wall_x") else point


func _home(city: Dictionary, kind := "altar") -> Vector2:
	for id in city.get("plots",[]):
		if city.buildings.get(id,{}).get("kind") == kind:
			return _city_point(city,Citadel.anchor(id,city))
	return _city_point(city,HOME)


static func siege_anchor(key: String, lane: int) -> Vector2:
	# Paint-space contacts expressed in world units. They project with the
	# same lane, zoom and pan as the sprite, independent of attack type.
	match key:
		"gate":
			return Vector2(C.GATE_X+15,C.LANE_Y[lane]-(32 if lane == 0 else 53))
		"post":
			return Vector2(C.BARRACKS_X-15,C.LANE_Y[lane]-30)
		"camp":
			return Vector2(C.CAMP_X-12,C.LANE_Y[lane]-(33 if lane == 0 else 39))
	return Vector2(C.CAMP_X-6,361) # Stone breach between approaches.


static func stop_span(kind: String) -> float:
	return .075 if kind.begins_with("boss_") else .06


func attack_phase(id: int, kind: String) -> float:
	if hitstop.has(id):
		return 1.
	var span := .28-stop_span(kind) if kind in HEAVIES else .28
	return clampf((attack.get(id,clock)-clock)/span,0.,1.)


func _strike(e: Dictionary, impact: Vector2, siege: String, offset: Vector2) -> void:
	var id: int = e.uid
	var victim: int = e.get("target",-1)
	var from_unit: Dictionary = last_seen.get(id,{})
	var to_unit: Dictionary = last_seen.get(victim,{})
	var kind: String = from_unit.get("kind",e.get("kind",""))
	var enemy: bool = from_unit.get("enemy",false)
	var amount: int = e.get("amount",0)
	# last_seen is the snapshot before this tick, so a hit taking the target
	# below threshold cannot retroactively trigger the fang.
	var fang: bool = "wolf_fang" in from_unit.get("organs",[]) and to_unit.has("initial_max_hp") \
		and to_unit.hp <= to_unit.initial_max_hp*C.FANG_THRESHOLD
	var boss := kind.begins_with("boss_")
	var heavy := kind in HEAVIES or boss or amount>=40 or fang
	if kind in HEAVIES:
		hitstop[id] = clock+stop_span(kind)
	if heavy:
		_jolt(2.7)
	if siege=="" and amount>0 and (amount>=42 or kind in HEAVIES or boss or fang):
		_popup(impact,("★" if fang else "")+"-%d!"%amount,RED if enemy else GOLD,victim)
	var origin := _at(id) if from_unit else impact
	if siege=="gate":
		origin = e.get("from",origin)
	var tint := RED if enemy else ICE
	var style := ""
	var width := 36.+float(id%3)*3.
	if kind in PLATED or kind in HEAVIES or boss:
		width = 88. if boss else (72. if kind in HEAVIES else 56.)
		tint = Color("ff7424") if enemy else GOLD
	match kind:
		"archer":
			style = "arrow"
			tint = GOLD
		"spider","enemy_spider","boss_broodmother":
			style = "venom"
			tint = ACID
		"necromancer","enemy_mage","boss_crypt_lich":
			style = "soul"
			tint = Color("cb87ff") if enemy else FROST
		"boss_monarch":
			if from_unit.get("enraged",false):
				style = "rage"
				tint = RED
	var ranged := style in ["arrow","venom","soul"]
	_add("spark",impact,.22,origin,tint,victim,id,siege,offset,style,float(heavy))
	if from_unit:
		var action := ("arrow" if style=="arrow" else "shot") if ranged else "slash"
		_add(action,origin,.18 if ranged else .14,impact,tint,victim,id,siege,offset,style,width)


func consume(events: Array, city := {}, contact := Callable()) -> void:
	# A casualty can also strike in this tick. Resolve all origins before releasing any.
	var split := {}
	var victims := {}
	for e in events:
		if e.type == "hit":
			victims[Vector2i(e.uid,e.tick)] = e.target
		if e.type == "spawn" or (e.type == "kill" and not last_seen.has(e.uid)):
			last_seen[e.uid] = e
	for e in events:
		var id: int = e.get("uid",-1)
		var lane: int = e.get("lane",0)
		if id >= 0 and GRAFT_TRIGGERS.has(e.type):
			var trigger: Array = GRAFT_TRIGGERS[e.type]
			graft_pulse[id] = {"organ":trigger[0],"until":clock+trigger[1],"span":trigger[1]}
		match e.type:
			"altar_pulse":
				_heal(e,id)
				_add("altar_pulse",e.pos,.82,Vector2.ZERO,Color("86ecff"),id)
			"spawn":
				if e.get("is_boss",false):
					boss_arrive[id] = clock+0.68
					if e.get("kind","") in OMEN:
						if boss_omen.size()>=OMEN.size():
							boss_omen.erase(boss_omen.keys().front())
						boss_omen[id] = {"uid":id,"kind":e.kind,"start":clock,"p":Vector2(e.x,e.y),"tint":OMEN[e.kind]}
						if e.kind=="boss_iron_colossus":
							_jolt(5.5)
					_add("arrival",Vector2(e.x,e.y),0.95,Vector2.ZERO,Color("be644e"),id)
			"city_build","city_upgrade","barrack_assign","barrack_switch","city_repair":
				if e.type == "city_repair" and city.get("field",{}).has("wall_x"):
					continue
				var pos := HOME
				var tint := Color("ffd38a")
				if e.type != "city_repair":
					if city.is_empty():
						continue
					var key: String = e.get("instance_id","")
					if e.has("slot"):
						key = city.barracks[e.slot].instance_id
						tint = ICE
					pos = Citadel.anchor(key,city)
					if not pos.is_finite():
						continue
				_add("construction",_city_point(city,pos),0.84,Vector2.ZERO,tint)
			"hit","gate_hit","post_hit","camp_hit":
				attack[id] = clock+0.28
				var impact: Vector2
				var siege := ""
				var offset := Vector2.ZERO
				if e.type == "hit":
					hurt[e.target] = clock+0.20
					if not last_seen.has(e.target):
						continue
					impact = _at(e.target)
				else:
					var key: String = e.type.trim_suffix("_hit")
					if key == "gate" and e.has("pos") and city.get("field",{}).has("wall_x"):
						impact = e.pos
						offset = Rampart.IMPACT_OFFSET
					else:
						impact = contact.call(key,lane) if contact.is_valid() else siege_anchor(key,lane)
					siege = key+str(lane) if key == "post" else key
					shakes[siege] = clock+0.24
				_strike(e,impact,siege,offset)
			"furnace_distill":
				_add(e.type,Vector2(e.x,e.y),1.1,_home(city,"furnace"),FROST)
			"boss_enrage":
				enraged_uid = id
				_jolt(6.)
				_add(e.type,Vector2(e.x,e.y),0.85,Vector2.ZERO,RED,id)
			"boss_summon":
				boss_summon_cast[id] = clock+0.78
				if not last_seen.has(id):
					continue
				# The event's lane is the destination. The monarch can call
				# into both lanes while standing in just one of them.
				var kind: String = last_seen[id].kind
				var tint: Color = {"boss_alpha_wolf":HOWL,"boss_broodmother":Color("a1ff50"),
					"boss_crypt_lich":FROST}.get(kind,RED)
				if not pool.any(func(f): return f.end > clock and f.type == e.type and f.seed_id == id):
					_add(e.type,_at(id),0.78,Vector2.ZERO,tint,id)
				if kind in ["boss_crypt_lich","boss_broodmother"]:
					attack[id] = clock+0.28
				for uid in e.uids:
					if last_seen.has(uid):
						_add("summon_link",_at(id),0.49,_at(uid),tint,uid,id)
			"boss_warning":
				if last_seen.has(id) and last_seen[id].kind in C.SLAM_BOSSES:
					warnings[id] = e.duplicate()
			"boss_slam":
				if not last_seen.has(id) or last_seen[id].kind not in C.SLAM_BOSSES:
					continue
				var locked: Dictionary = warnings.get(id,e)
				warnings.erase(id)
				attack[id] = clock+0.28
				slam[id] = attack[id]
				hitstop[id] = clock+stop_span(last_seen[id].kind)
				if e.targets and e.get("amount",0)>0:
					_popup(Vector2(locked.x,locked.y),"-%d!"%e.amount,RED,id)
				shakes.screen = clock+0.24
				_add(e.type,Vector2(locked.x,locked.y),0.62,Vector2(locked.radius,0),RED,id)
				for target in e.targets:
					hurt[target] = clock+0.2
			"poison_apply","poison_tick":
				if last_seen.has(e.target):
					_add(e.type,_at(e.target),0.65,Vector2.ZERO,Color("98fa29"),e.target,id if e.type == "poison_apply" else -1)
			"leech_heal":
				_heal(e,id)
				var source: int = victims.get(Vector2i(id,e.tick),-1)
				if last_seen.has(id) and last_seen.has(source):
					_add(e.type,_at(source),0.47,_at(id),RED,id,source)
			"siphon_heal":
				_heal(e,e.target)
				if last_seen.has(id) and last_seen.has(e.target):
					_add(e.type,_at(id),0.73,_at(e.target),MINT,e.target,id)
			"frost_apply":
				if last_seen.has(e.target):
					_add(e.type,_at(e.target),0.46,Vector2.ZERO,FROST,e.target)
			"volatile_blast":
				_jolt(8.)
				_popup(Vector2(e.x,e.y),"爆裂!",Color("ff942d"),id)
				_add(e.type,Vector2(e.x,e.y),0.56,Vector2(e.radius,0),FIRE,id)
				for target in e.targets:
					hurt[target] = clock+0.2
			"thorn_reflect","plate_block":
				if last_seen.has(id):
					_add(e.type,_at(id),0.35,Vector2.ZERO,ICE,id)
			"web_root":
				if last_seen.has(e.target):
					_add("net",_at(e.target),0.44,Vector2.ZERO,ICE,e.target)
					if last_seen.has(id):
						_add("thread",_at(id),0.38,_at(e.target),ICE,e.target,id)
			"suppress":
				suppressed[lane] = e.tick
			"summon_land","summon_cancel":
				_add("land" if e.type == "summon_land" else "cancel",Vector2(e.x,e.y if city.has("field") and e.has("y") else C.LANE_Y[lane]),0.83)
			"kill":
				var kind: String = last_seen[id].get("kind","")
				var style := "spirit" if kind in SPIRITS or kind=="boss_crypt_lich" else "bone"
				if kind in BEASTS or kind in ["boss_alpha_wolf","boss_broodmother"]:
					style = "beast"
				_add("death",_at(id),0.51,Vector2.ZERO,Color("d9c7ac"),id,-1,"",Vector2.ZERO,style)
				if kind in OMEN:
					_jolt(8.)
					boss_omen.erase(id)
					_add("finale",_at(id),1.05,Vector2.ZERO,GOLD,id)
			"split_spawn":
				if not split.has(e.parent_uid) and last_seen.has(id):
					split[e.parent_uid] = true
					_add("split",_at(id),0.62)
			"despawn":
				if last_seen.has(id):
					_add("mist",_at(id),1.15,Vector2.ZERO,Color("b39bdc"),id)
			"recycle":
				if last_seen.has(id):
					# Summoned minions withdraw too, without a mana return at the altar.
					if e.get("eligible",true):
						_add("return",_at(id),1.8,_home(city),ICE,id)
					else:
						_add("withdraw",_at(id),1.25,_city_point(city,HOME),ICE,id)
			"wave_end":
				if e.result in ["VICTORY_BREACH","VICTORY_SIEGE"]:
					_add("breach",city.field.camp if city.has("field") else siege_anchor("breach",0),1.3,Vector2.ZERO,RED,0,-1,"camp")
	for e in events:
		if e.type in ["kill","despawn","recycle"]:
			var actor: Dictionary = last_seen.get(e.uid,{})
			if actor.has("pose"):
				var mode := "dead" if e.type == "kill" else "decay"
				var duration := 0.84
				if mode == "dead":
					duration = 1.05 if actor.get("is_boss",false) else 0.53
				if exits.size()>=EXIT_LIMIT:
					exits.pop_front()
				exits.append({"pose":actor.pose.duplicate(),"mode":mode,"kind":actor.kind,
					"reason":e.type,"part":actor.part,"start":clock,"duration":duration})
			if e.uid==enraged_uid:
				enraged_uid = -1
			last_seen.erase(e.uid)
			graft_pulse.erase(e.uid)
		elif e.type == "wave_end":
			last_seen.clear()
			enraged_uid = -1
			graft_pulse.clear()


func _curve(a: Vector2, b: Vector2, t: float, height: float) -> Vector2:
	return a.lerp(b,t)-Vector2(0,4*t*(1-t)*height)


func sync_warnings(units: Array, tick: int) -> void:
	# tick counts completed steps. Rebuild a paused warning from the snapshot
	# without replaying the burst or expanding a pre-enrage telegraph.
	var active := {}
	for u in units:
		if not u.is_boss or u.kind not in C.SLAM_BOSSES:
			continue
		var duration := C.COLOSSUS_WARNING if u.kind == "boss_iron_colossus" else C.SLAM_WARNING
		if tick <= u.slam_tick-duration or tick > u.slam_tick:
			continue
		var locked: Dictionary = warnings.get(u.uid,{})
		if locked.get("due_tick",-1) != u.slam_tick:
			locked = {"x":u.x,"y":u.y,"due_tick":u.slam_tick}
		var stop = u.get("warning")
		if stop is Dictionary and stop.has("pos"):
			locked.x = stop.pos.x
			locked.y = stop.pos.y
		var radius := C.ENRAGE_RADIUS if u.get("enraged",false) else C.SLAM_RADIUS
		locked.radius = u.get("warned_radius",locked.get("radius",radius))
		locked.duration = duration
		active[u.uid] = locked
	warnings = active


func in_warning(point: Vector2) -> bool:
	for uid in warnings:
		var event: Dictionary = warnings[uid]
		if point.distance_to(Vector2(event.x,event.y)) <= event.radius:
			return true
	return false


func _strike_alpha(point: Vector2) -> float:
	return 0.55 if in_warning(point) else 1.0


func danger_marks(c: Node2D, units: Array, rims: Array) -> void:
	# Foreground crescents survive the shadow, foot and frost passes. Use
	# exact simulation membership even while feet are changing formation.
	if rims.is_empty():
		return
	# Trace the already projected rim over the crowd. Leave a gap over
	# the caster's head, where the painted ground edge stays behind it.
	for rim: PackedVector2Array in rims:
		Ink.polyline(c,rim.slice(0,ceili(RIM_SEGMENTS*0.70)),Color("ff364a",0.74),2.3,true)
		Ink.polyline(c,rim.slice(ceili(RIM_SEGMENTS*0.80)),Color("ff364a",0.74),2.3,true)
	for u in units:
		if not u.enemy and in_warning(Vector2(u.x,u.y)):
			var arc: Vector2 = u.feet-Vector2(0,13)
			Ink.arc(c,arc,23,0.73,PI-0.73,12,Color("621927"),4.5,true)
			Ink.arc(c,arc,23,0.73,PI-0.73,12,Color("ff6146"),2.4,true)


func _telegraph(c: Node2D, project: Callable, tick: int) -> Array:
	var rims := []
	for event in warnings.values():
		var t: float = 1.0-(event.due_tick-tick)/float(event.duration)
		var r: float = event.radius
		var origin := Vector2(event.x,event.y)
		var center: Vector2 = project.call(origin)
		var last: Vector2 = project.call(origin+Vector2(r,0))
		var rim := PackedVector2Array([last])
		var inner: Vector2 = project.call(origin+Vector2(r*t,0))
		for i in range(1,RIM_SEGMENTS+1):
			var dir := Vector2.from_angle(TAU*i/RIM_SEGMENTS)
			var next: Vector2 = project.call(origin+dir*r)
			rim.append(next)
			var beat: Vector2 = project.call(origin+dir*r*t)
			var light := Color("ce2239",0.24+0.21*t)
			c.draw_primitive([center,last,next,center],[Color(light,0.035),light,light,Color(light,0.035)],[])
			Ink.line(c,last,next,Color("571426"),7,true)
			Ink.line(c,last,next,Color("ff3447"),4,true)
			Ink.line(c,inner,beat,Color("ffd098",0.89),1.8,true)
			last = next
			inner = beat
		rims.append(rim)
	return rims


func ground(c: Node2D, project: Callable, units: Array, tick: int) -> Array:
	for u in units:
		if u.is_boss:
			var tint := Color("d5564b81") if u.get("enraged",false) else Color("d266573d")
			c.draw_texture_rect(GLOW,Rect2(u.feet-Vector2(112,165),Vector2(224,192)),false,tint)
	for slot in _active:
		var f := pool[slot]
		if f.end <= clock or f.type not in ["boss_slam","boss_enrage","boss_summon","arrival"]:
			continue
		var t: float = (clock-f.start)/(f.end-f.start)
		if f.type == "boss_summon":
			if f.tint == HOWL:
				_howl(c,project.call(f.p),t)
			else:
				_ritual(c,project.call(f.p),f.tint,t)
			continue
		if f.type in ["boss_enrage","arrival"]:
			var rage: bool = f.type == "boss_enrage"
			c.draw_set_transform(project.call(f.p),0,Vector2.ONE if rage else Vector2(1,0.42))
			for j in 2:
				var ring := (122-j*40)*(1-pow(1-t,3))
				var tint := Color("dc183a") if rage else Color("e4bd90")
				Ink.arc(c,Vector2.ZERO,ring,0,TAU,64,Color(tint,0.63*(1-t)),8-j*4,true)
				Ink.arc(c,Vector2.ZERO,ring+4,0,TAU,64,Color("ffe0b2",1-t),2,true)
			c.draw_set_transform(Vector2.ZERO)
			continue
		var r: float = f.q.x
		c.draw_set_transform(project.call(f.p))
		var radius: float = r*(1-pow(1-t,4))
		var center: Vector2 = project.call(f.p)
		var last: Vector2 = project.call(f.p+Vector2.RIGHT*radius)-center
		for j in range(1,65):
			var q: Vector2 = project.call(f.p+Vector2.from_angle(j*TAU/64)*radius)-center
			Ink.line(c,last,q,Color("af472d",0.65*(1-t)),12,true)
			Ink.line(c,last,q,Color("ffd399",1-t),3,true)
			last = q
		for j in 16:
			var puff: Vector2 = project.call(f.p+Vector2.from_angle(j*TAU/16)*radius)-center
			var size := Vector2(76,59)*(1+t)
			c.draw_texture_rect(GLOW,Rect2(puff-size*0.5,size),false,Color("e5c49a",0.68*(1-t)))
		for i in 14:
			var v := Vector2.from_angle(i*TAU/14)
			var a := v*(radius*0.33)
			var b := v.rotated(0.12)*(radius*0.54)
			var d := v.rotated(-0.05)*(radius*(0.7+i%4*0.1))
			Ink.polyline(c,[Vector2.ZERO,a,b,d],Color("472229",0.84*(1-t)),4,true)
			Ink.polyline(c,[Vector2.ZERO,a,b,d],Color("fb9860",0.82*(1-t)),1.3,true)
			var rock := b-Vector2(0,sin(t*PI)*(26+i%4*9))
			var normal := v.orthogonal()
			Ink.fill(c,[rock-v*7,rock+normal*6,rock+v*9,rock-normal*4],Color("33283d",1-t))
			Ink.fill(c,[rock-v*7,rock+normal*6,rock+v*9],Color("f8bd87",1-t))
		c.draw_set_transform(Vector2.ZERO)
	return _telegraph(c,project,tick)


func _howl(c: Node2D, feet: Vector2, t: float) -> void:
	# Two trailing silver sickles leave the raised muzzle unobscured.
	var center := feet+Vector2(-24,-67)
	for j in 2:
		var k := clampf(t*1.25-j*0.22,0,1)
		var r := 25+108*k*(2-k)
		var alpha := sin(PI*k)
		Ink.arc(c,center,r,0,TAU,52,Color("cc203d",0.66*alpha),3,true)
		for i in 24:
			var a := Vector2.from_angle(2.0+i*0.095)
			var b := a.rotated(0.095)
			var width := 8*sin(PI*(i+0.5)/24)
			c.draw_primitive([center+a*r,center+a*(r+width),center+b*(r+width),center+b*r],
				[Color(HOWL,alpha)],[])


func _ritual(c: Node2D, p: Vector2, tint: Color, t: float) -> void:
	c.draw_set_transform(p,0,Vector2(1,0.37))
	var r := 40+36*sin(t*PI*0.65)
	var light := Color(tint,1-t*t)
	for i in 2:
		Ink.arc(c,Vector2.ZERO,r-i*13,0,TAU,60,light,3-i,true)
	for i in 12:
		var axis := Vector2.from_angle(t*1.7+i*TAU/12)
		var side := axis.orthogonal()
		var q := axis*(r-6)
		Ink.polyline(c,[q-side*5,q+axis*7,q+side*5],light,2,true)
		Ink.line(c,q,q-axis*7,Color(Color.WHITE,1-t),2,true)
	c.draw_set_transform(Vector2.ZERO)


func _summon_link(c: Node2D, a: Vector2, b: Vector2, t: float, tint: Color, lights: Array) -> void:
	var height := 51+a.distance_to(b)*0.21
	var last := a
	var alpha := 1.0-t*t
	for i in range(1,19):
		var f := minf(t*3,1)*i/18.0
		var q := _curve(a,b,f,height)
		Ink.line(c,last,q,Color(tint,0.26*alpha),4,true)
		Ink.line(c,last,q,Color(tint.lightened(0.48),0.72*alpha),1.2,true)
		last = q
	lights.append([Rect2(last-Vector2(25,25),Vector2(50,50)),Color(tint,alpha)])
	Ink.circle(c,last,3.3,Color(Color.WHITE,alpha))


func _distill(c: Node2D, a: Vector2, b: Vector2, t: float, lights: Array) -> void:
	# One bead per casualty regardless of how many furnaces were aggregated.
	var time := minf(t/0.87,1)
	var fade := minf((1-t)/0.13,1)
	var lift := clampf(a.distance_to(b)*0.23,100,186)
	var head := _curve(a,b,time*(0.48+0.52*time),lift)
	var prev := head
	var amber := Color("ffae41")
	for i in range(1,21):
		var k := 1-i/21.0
		var f := maxf(0,time-0.19*(1-k))
		var q := _curve(a,b,f*(0.48+0.52*f),lift)
		Ink.line(c,prev,q,Color(amber.lerp(FROST,k),k*fade),7*k,true)
		Ink.line(c,prev,q,Color(Color.WHITE,k*fade),1.8*k,true)
		if i%4 == 0:
			Ink.circle(c,q+Vector2(0,sin(i+t*10)*8),1.8,Color(amber,k*fade))
		prev = q
	lights.append([Rect2(head-Vector2(40,40),Vector2(80,80)),Color(FROST,fade)])
	Ink.circle(c,head,7,Color(amber,fade),true,-1,true)
	Ink.circle(c,head,5,Color(Color.WHITE,fade),true,-1,true)
	if time >= 1:
		Ink.arc(c,b,5+24*(1-fade),0,TAU,32,Color(ICE,fade),3,true)


func _poison(c: Node2D, p: Vector2, t: float, seed_id: int) -> void:
	for i in 13:
		var q := p+Vector2(sin(seed_id+i*4+t*3)*38,-13-i*2-t*(31+i*4))
		var size := 2.8+i%4
		Ink.circle(c,q,size+3,Color("509026",0.4*(1-t)))
		Ink.circle(c,q,size,Color("adff39",1-t),false,1.5,true)
		Ink.circle(c,q-Vector2(1,1),1.1,Color("e8ff93",1-t))


static func _web(c: Node2D, p: Vector2, t: float, webs: Array, lights: Array) -> void:
	var r := 13.+50.*smoothstep(.02,.32,t)
	var shade := Color("acfff8",1.-t*t)
	for size in [r*1.36,r*2.14]:
		webs.append([Rect2(p-Vector2.ONE*size*.5,Vector2.ONE*size),shade])
	_halo(lights,p,r,Color(ICE,.68*shade.a))
	Ink.arc(c,p,r*.83,0,TAU,32,shade,2.,true)
	for i in 8:
		var v := Vector2.from_angle(i*PI*.25+.4)
		Ink.line(c,p,p+v*r,shade,1.7,true)
		if i%2==0:
			_star(c,p+v*r,14.*(1.-t),shade,4,v.angle())


func _stream(c: Node2D, start: Vector2, end: Vector2, t: float, blood: bool, lights: Array) -> void:
	var lead := minf(1.,t*2.6)
	var tail := clampf((t-.28)*2.6,0.,1.)
	var lift := 58.+minf(70.,start.distance_to(end)*.24)
	if lead>tail:
		for strand in 2:
			var prev := _curve(start,end,tail,lift)
			var tint := (Color("ff2046") if strand==0 else Color("ff715e")) if blood else (MINT if strand==0 else GOLD)
			for i in range(1,21):
				var k := lerpf(tail,lead,i/20.)
				var q := _curve(start,end,k,lift)
				var twist := sin(k*TAU*1.8-t*11.) if not blood else 1.
				q += Vector2(.36,1.)*(1-strand*2)*sin(k*PI)*twist*10.
				var pulse := .55+.45*cos(20.*k-23.*t)
				Ink.line(c,prev,q,Color(tint,.28),10.+pulse*4.)
				Ink.line(c,prev,q,tint,4.5+1.4*pulse,true)
				Ink.line(c,prev,q,Color(Color.WHITE,pulse),1.9,true)
				prev = q
			_halo(lights,prev,39.,tint)
			_star(c,prev,17.,tint)
	if t<.33:
		return
	var phase := (t-.33)/.67
	var strength := sin(phase*PI)
	var light := Color(MINT,strength)
	_halo(lights,end,78.,light)
	Ink.arc(c,end,18.+26.*phase,0,TAU,32,light,3.,true)
	for i in 3:
		var x := end+Vector2((i-1)*15.,18.)
		var tip := x-Vector2(0,84.+27.*(i%2)+30.*phase)
		var w := Vector2(6,0)
		c.draw_primitive([x-w,x+w,tip+w,tip-w],[light,light,Color(MINT,0.),Color(MINT,0.)],[])
	var cross := end-Vector2(0,53.*phase)
	for i in 2:
		var v := Vector2.from_angle(i*PI*.5+phase*PI*.5)*15.
		Ink.line(c,cross-v,cross+v,light,9.,true)
		Ink.line(c,cross-v,cross+v,Color("fffee4",strength),4.,true)


func _crystal(c: Node2D, p: Vector2, spine: Vector2, opacity: float) -> void:
	var side := spine.orthogonal()*0.29
	var a := p-spine*0.4
	var b := p+spine
	c.draw_primitive([a,p-side,b,p+side],[Color("1589dd",opacity),Color(FROST,opacity),
		Color(Color.WHITE,opacity),Color("34a8ee",opacity)],[])
	Ink.line(c,p,b,Color("efffff",opacity),1.5,true)


func _frost_shards(c: Node2D, p: Vector2, t: float, uid: int, lights: Array) -> void:
	_halo(lights,p,91.,Color(FROST,1-t))
	var rise := smoothstep(0.,.23,t)*(1.-smoothstep(.58,1.,t))
	var floor_at := p+Vector2.DOWN*27.
	c.draw_set_transform(floor_at,0,Vector2(1,.4))
	Ink.arc(c,Vector2.ZERO,28.+39.*t,0,TAU,36,Color(ICE,1.-t*t),4.,true)
	c.draw_set_transform(Vector2.ZERO)
	for i in 7:
		var a := floor_at+Vector2((i-3)*10.,sin(i*2.)*7.)
		var axis := Vector2((i-3)*7.,-39.-(i%2)*26.-21.*cos(i*2.))*rise
		_crystal(c,a+axis*.24,axis*.76,1.-t*t)
	for i in 12:
		var v := Vector2.from_angle(i*TAU/12+uid)
		var q := p+v*(14+(49+i%3*12)*t*(2-t))+Vector2(0,28*t*t-15*t)
		_crystal(c,q,v.rotated(t*0.46)*(8+i%4*3)*(1.0-t*0.67),1-t*t)


func frost_ring(c: Node2D, feet: Vector2, uid: int) -> void:
	var scale := Vector2(32,11)
	var prev := feet+Vector2(scale.x,0)
	for i in range(1,25):
		var p := feet+Vector2.from_angle(i*TAU/24)*scale
		Ink.line(c,prev,p,Color("0f5cbbbc"),5,true)
		Ink.line(c,prev,p,FROST,1.9,true)
		prev = p
	for i in 7:
		var dir := Vector2.from_angle(i*PI/6)
		var h := 6+3*cos(clock*3+uid+i*2)+4*absf(dir.x)
		_crystal(c,feet+dir*scale,Vector2(dir.x*6,-h),1)


func _blast(c: Node2D, project: Callable, origin: Vector2, radius: float, t: float, lights: Array) -> void:
	var p: Vector2 = project.call(origin)
	# Project the two radius vectors, including the battlefield shear. The
	# leading edge reaches the event radius, regardless of aspect ratio.
	var x: Vector2 = project.call(origin+Vector2.RIGHT*radius)-p
	var y: Vector2 = project.call(origin+Vector2.DOWN*radius)-p
	var scale := 1.0-pow(1-minf(1,t*1.8),3)
	var fade := 1-t*t
	var prev := p+x*scale
	var wave := scale*(.38+.44*t)
	var behind := p+x*wave
	for i in 12:
		var v := Vector2.from_angle(i*TAU/12.)
		var dust := p+(x*v.x+y*v.y)*scale*.8-Vector2(0,t*(18.+9.*(i%4)))
		_halo(lights,dust,38.+44.*t,Color("24172b",fade*.89))
		_halo(lights,dust-v*18.,31.,Color(FIRE,fade*.8))
	for i in range(1,49):
		var v := Vector2.from_angle(i*TAU/48)
		var q := p+(x*v.x+y*v.y)*scale
		var inner := p+(x*v.x+y*v.y)*wave
		Ink.line(c,behind,inner,Color("e52a0a",fade),11.,true)
		Ink.line(c,behind,inner,Color("ffb736",fade),4.,true)
		behind = inner
		Ink.line(c,prev,q,Color("d42216",fade*0.59),18,true)
		Ink.line(c,prev,q,Color(FIRE,fade),6,true)
		Ink.line(c,prev,q,Color("fff1bd",fade),2,true)
		prev = q
	_star(c,p-Vector2(0,22),84.*fade,GOLD,6,.42+t)
	_halo(lights,p-Vector2(0,22),85.*fade,Color("fff5bc",fade*.62))
	for i in 24:
		var v := Vector2.from_angle(i*TAU/24+0.3)
		var q := p+(x*v.x+y*v.y)*scale*(0.56+0.2*(i%4))
		q.y -= 16+4*t*(1-t)*(23+13*(i%3))
		var axis := v.rotated(i+t*7)*(4+i%3)
		Ink.line(c,q-axis,q+axis,Color("fff6d5",fade),3,true)
		Ink.circle(c,q+axis,2.6,Color("fff6d5",fade))
		Ink.line(c,q-axis,q-v*27.,Color("ff8920",fade),3,true)
	var size := Vector2(x.length(),y.length())*2.3
	lights.append([Rect2(p-size/2,size),Color(FIRE,fade*.35)])



# Actor sockets already include project(), facing and animation. Only the
# fallback uses a projected world point when a source has left the scene.
func _socket(uid: int, key: String, fallback: Vector2) -> Vector2:
	if last_seen.has(uid):
		var actor: Dictionary = last_seen[uid]
		if key == "soul_siphon" and actor.has("pose") and actor.pose.has("lamp_point"):
			return actor.pose.lamp_point
		if actor.has("graft_points"):
			return actor.graft_points.get(key,fallback)
	return fallback


func _torso(uid: int, feet: Vector2) -> Vector2:
	var h: float = last_seen[uid].get("height",58.) if last_seen.has(uid) else 58.
	return _socket(uid,"chest",feet-Vector2(0,.5*h))


# Sample the nozzle after the actors draw, on every frame of a cast. The
# forearm turns and the gland compresses between launch and impact.
func _silk_origin(uid: int, feet: Vector2, target: Vector2) -> Vector2:
	var fallback := feet-Vector2(signf(target.x-feet.x)*13,32)
	return _socket(uid,"web_silk",fallback)


# Each strip is a run of untextured quads. Only the two texture queues
# at the end of draw() receive sprites, even for a whole volley.
static func _halo(lights: Array, p: Vector2, radius: float, tint: Color) -> void:
	lights.append([Rect2(p-Vector2.ONE*radius,Vector2.ONE*radius*2),tint])


static func _star(c: Node2D, p: Vector2, r: float, color: Color, points := 4, angle := 0.) -> void:
	for i in points:
		var axis := Vector2.from_angle(angle+TAU*i/points)
		var wing := axis.orthogonal()*r*.19
		var tip := p+axis*r*(1.-.29*(i%2))
		var white := Color(Color.WHITE,color.a)
		c.draw_primitive([p-wing,tip,p+wing,p],[Color(color,0.),color,Color(color,0.),white],[])
		c.draw_primitive([p-wing*.32,p.lerp(tip,.87),p+wing*.32,p],[white],[])


static func _sickle(c: Node2D, center: Vector2, dir: Vector2, width: float, tint: Color) -> Vector2:
	var radius := width*.62
	var prev := center+dir.rotated(-1.11)*radius
	var inner := prev
	var lip := prev
	var white := Color(Color.WHITE,tint.a)
	var wash := Color(tint,0.)
	for i in range(1,16):
		var v := dir.rotated(-1.11+2.22*i/15.)
		var depth := sin(i*PI/15.)*width*.215
		var next := center+v*radius
		var base := next-v*depth
		var edge := next-v*depth*.44
		c.draw_primitive([prev,next,edge,lip],[tint,tint,white,white],[])
		c.draw_primitive([lip,edge,base,inner],[white,white,wash,wash],[])
		prev = next
		inner = base
		lip = edge
	return prev


func _slash(c: Node2D, origin: Vector2, end: Vector2, f: Dictionary, t: float, alpha: float, lights: Array) -> void:
	var dir := (origin-Vector2(0,31)).direction_to(end)
	if dir==Vector2.ZERO:
		dir = Vector2.RIGHT
	var sweep := dir.rotated((t-.57)*1.84)
	var w: float = f.power
	var pivot := end-dir*w*.59-Vector2(0,w*.23)
	var tip := _sickle(c,pivot,sweep,w,Color(f.tint,alpha))
	if f.style=="rage":
		_sickle(c,pivot,sweep.rotated(-.41),w*.76,Color(GOLD,alpha))
	for i in 4:
		var axis := sweep.rotated(.8+.42*i)
		var q := tip+axis*(3.+t*(9.+i*5))
		Ink.line(c,q,q+axis*(3.+w*.08),Color(f.tint.lightened(.36),alpha),1.7,true)
	_halo(lights,end,w*.73,Color(f.tint,.21*alpha))


func _impact(c: Node2D, p: Vector2, start: Vector2, f: Dictionary, t: float, alpha: float, lights: Array) -> void:
	var heavy: bool = f.power>0
	if last_seen.has(f.seed_id):
		var struck: String = last_seen[f.seed_id].get("kind","")
		if struck in PLATED or struck in HEAVIES:
			_star(c,p-Vector2(0,23),33.*alpha,Color(GOLD,alpha),4,t)
		elif struck in ["skeleton","bone_guard","bone_thrall","archer"]:
			for i in 4:
				_chip(c,p+Vector2.from_angle(i*1.6)*31.*t-Vector2(0,27.),9.*t+i,alpha)
	var reach := 43. if heavy else 22.
	var dir := start.direction_to(p)
	var r := t*(2.-t)
	var col := Color(f.tint,alpha)
	_halo(lights,p,reach*2.1,Color(f.tint,.36*alpha))
	_star(c,p,reach*(1.-.7*t),col,6 if heavy else 4,dir.angle()+.24)
	for i in (11 if heavy else 5):
		var v := dir.rotated((i%5-2)*.62+.3*sin(i*7.))
		var hit := p+v*reach*(.15+r*(.73+.32*(i%3)))+Vector2.DOWN*22.*t*t
		var side := v.orthogonal()*(2.8 if heavy else 1.55)
		c.draw_primitive([hit-v*reach*.4,hit-side,hit+v*3.,hit+side],
			[Color(col,0.),col,Color(Color.WHITE,alpha),col],[])
	if heavy:
		Ink.arc(c,p,12.+60.*r,0,TAU,28,Color(GOLD,.8*alpha),4.*alpha,true)
		for i in 9:
			var v := Vector2.from_angle(i*TAU/9.)
			var dust := p+v*Vector2(75,24)*r+Vector2.DOWN*24.
			_halo(lights,dust,22.+10.*r,Color("cb9263",.6*alpha))
			_chip(c,dust-Vector2.DOWN*32.*sin(PI*t),i+9.*t,alpha)
	match f.style:
		"arrow":
			Ink.line(c,p-dir*27.,p+dir*45.,col,3.,true)
			_star(c,p,29.*alpha,Color(Color.WHITE,alpha),4,dir.angle())
		"venom":
			_splash(c,p,t,col)
		"soul":
			for i in 3:
				Ink.arc(c,p,8.+r*(25.+i*13.),i+t*5.,i+t*5.+4.7,24,col,3.-i*.7,true)


func _missile(c: Node2D, p: Vector2, end: Vector2, f: Dictionary, t: float, lights: Array) -> void:
	var progress := minf(1.,t*1.52)
	var alpha := 1.-smoothstep(.62,1.,t)
	var head := _curve(p,end,progress,21.)
	var v := _curve(p,end,progress-.04,21.).direction_to(head)
	var n := v.orthogonal()
	var col := Color(f.tint,alpha)
	var arrow: bool = f.type=="arrow"
	var spiral: bool = f.style=="soul"
	var last := head
	var other := last
	for i in range(1,13):
		var k := 1.-i/13.
		var q := _curve(p,end,maxf(0.,progress-i*.043),21.)
		if spiral:
			var side := n*sin(i*.89-t*14.)*8.*k
			Ink.line(c,other,q-side,Color(ICE,k*alpha),2.4*k,true)
			other = q-side
			q += side
		elif not arrow and i%2==0:
			Ink.circle(c,q+n*sin(5.*i+t*7.)*8.,4.5*k,Color(ACID,k*alpha))
		Ink.line(c,last,q,Color(col,k*alpha),k*(3. if arrow else 6.),true)
		last = q
	_halo(lights,head,23. if arrow else 41.,Color(f.tint,.62*alpha))
	if arrow:
		Ink.line(c,head,head-v*29.,Color("fff7cd",alpha),2.5,true)
		Ink.fill(c,[head+v*7.,head-v*3.+n*4.,head-v*3.-n*4.],col)
	else:
		Ink.circle(c,head,9.,col)
		Ink.circle(c,head+v*2.-n,5.,Color("f7fff1",alpha))


static func _splash(c: Node2D, p: Vector2, t: float, tint: Color) -> void:
	var r := 13.+42.*t*(2.-t)
	Ink.arc(c,p,r,0,TAU,25,tint,3.,true)
	for j in 11:
		var v := Vector2.from_angle(j*2.4)
		var q := p+v*r*(1.+.13*(j%4))
		Ink.line(c,q-v*9.,q,tint,3.4,true)
		Ink.circle(c,q,2.+j%3,tint)


static func _chip(c: Node2D, p: Vector2, angle: float, fade: float) -> void:
	var v := Vector2.from_angle(angle)*6.
	var w := v.orthogonal()*.56
	c.draw_primitive([p-v,p-w,p+v,p+w*.65],
		[Color("ffecc4",fade),Color("fffbea",fade),Color("895852",fade),Color("563e45",fade)],[])


func _remains(c: Node2D, p: Vector2, t: float, f: Dictionary, lights: Array) -> void:
	var fade := 1.-smoothstep(.57,1.,t)
	if f.style=="spirit":
		var center := p-Vector2(0,37.+92.*smoothstep(.46,1.,t))
		var r := 48.*(1.-smoothstep(.0,.6,t))+4.
		_halo(lights,center,67.,Color(FROST,fade))
		for j in 4:
			var prev := center
			for i in range(1,14):
				var q := center+Vector2.from_angle(4.*t+j*PI*.5+i*.23)*r*i/13.
				Ink.line(c,prev,q,Color(ICE,fade),4.-i*.21,true)
				prev = q
		if t>.45:
			_embers(c,center,53.,78.,(t-.45)/.55,16,Color(ICE,fade))
		return
	for j in 9:
		var v := Vector2.from_angle(j*2.4)
		var dust := p+v*Vector2(48.,17.)*t-Vector2(0,9.)
		var q := dust-Vector2.DOWN*(sin(t*PI)*(19.+j*5.))
		if f.style=="beast":
			var ink := Color("132834" if j%2 else "286945",fade)
			Ink.circle(c,q,3.+j%4,ink)
			Ink.line(c,q,q+v*16.,ink,4.,true)
			Ink.circle(c,dust,6.*t,ink)
			if j%2:
				_chip(c,q+v*14.,t*10.+j,fade)
		else:
			_halo(lights,dust,31.+16.*t,Color("211829",.58*fade))
			Ink.arc(c,q,7.+j%4,j+8.*t,j+8.*t+1.9,7,Color("fff0c9",fade),3.,true)
	if f.style!="bone":
		return
	# A second, smaller bounce gives the rolling skull a distinct silhouette.
	var side := -1. if f.seed_id%2 else 1.
	var roll := 1.-(1.-t)*(1.-t)
	var bounce := 54.*absf(sin(2.*PI*t))*(1.-t)
	var skull := p+Vector2(side*69.*roll,-11.-bounce-26.*(1.-roll))
	var bone := Color("f6e6c4",fade)
	var dark := Color("211927",fade)
	c.draw_set_transform(skull,side*7.*t)
	Ink.circle(c,Vector2.ZERO,12.,dark)
	Ink.circle(c,Vector2.ZERO,10.,bone)
	Ink.line(c,Vector2(-6,10),Vector2(6,10),bone,7.)
	for j in [-1.,1.]:
		Ink.circle(c,Vector2(4.*j,2),3.3,dark)
		Ink.line(c,Vector2(2.*j,11),Vector2(2.*j,14),dark,1.6)
	Ink.fill(c,[Vector2(-2,8),Vector2(0,4),Vector2(2,8)],dark)
	c.draw_set_transform(Vector2.ZERO)


static func _embers(c: Node2D, p: Vector2, rx: float, h: float, t: float, count: int, tint: Color) -> void:
	for i in count:
		var k := fposmod(i*.38197+t,1.)
		var q := p+Vector2(sin(i*41.)*rx+sin(9.*k+i)*17.,-k*h)
		var v := Vector2(cos(13.*k+i)*5.,-6.-i%9)
		var col := Color(tint,tint.a*sin(PI*k))
		Ink.line(c,q,q+v,col,2.+i%3,true)
		Ink.line(c,q,q+v*.49,Color(Color.WHITE,col.a),1.4,true)


static func _finale(c: Node2D, p: Vector2, t: float, lights: Array) -> void:
	for j in 3:
		var phase := (t-j*.23)*2.
		if phase<=0. or phase>=1.:
			continue
		var origin := p+Vector2([-41,47,0][j],-48.-j*46.)
		var size := 85.+25.*j
		var fade := 1.-phase
		_halo(lights,origin,size*1.7,Color(FIRE,fade))
		_halo(lights,origin,size*.78,Color("fff6bc",fade))
		_star(c,origin,size*fade,Color(GOLD,fade),6,.3+j)
		for i in 2:
			var r := size*(1.-fade*fade)*(1.4-i*.52)
			Ink.arc(c,origin,r,0,TAU,38,Color(RED if i==0 else GOLD,fade),9.-4.*i,true)
	_embers(c,p,164.,305.,1.4*t,57,Color(GOLD,1.-t*t))


func _lightning(c: Node2D, p: Vector2, top: float, t: float, lights: Array) -> void:
	var a := 1.-t*t
	var width := Vector2(67.*a,0)
	var tip := Vector2(p.x,minf(top,p.y-225.))
	c.draw_primitive([p-width,p+width,tip+width*.45,tip-width*.45],
		[Color(RED,.38*a),Color(RED,.38*a),Color(RED,.12*a),Color(RED,.12*a)],[])
	for j in 3:
		var prev := p
		for i in range(1,15):
			var q := p.lerp(tip,i/14.)+Vector2((j-1)*(74.-i*2.)+sin(i*36.+j+floor(t*18.))*26.,0)
			Ink.line(c,prev,q,Color(RED,.57*a),14.-absf(j-1)*7.,true)
			Ink.line(c,prev,q,Color(GOLD,a),7.,true)
			Ink.line(c,prev,q,Color(Color.WHITE,a),2.4,true)
			prev = q
	_halo(lights,p-Vector2(0,80),128.,Color(FIRE,.46*a))
	for i in 2:
		Ink.arc(c,p-Vector2(0,59),28.+(1.-pow(1.-t,3))*(132.-i*51.),0,TAU,46,
			Color(GOLD if i else RED,a),5.,true)


static func _wash(c: Node2D, rect: Rect2, above: Color, below: Color) -> void:
	c.draw_primitive([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)],
		[above,above,below,below],[])


func atmosphere(c: Node2D, view: Rect2) -> void:
	if boss_omen.is_empty():
		return
	var row := latest_omen()
	var t: float = (clock-row.start)/OMEN_TIME
	var a := smoothstep(0.,.09,t)*(1.-smoothstep(.56,1.,t))
	var top := view.position
	var screen := view.size
	match row.kind:
		"boss_alpha_wolf":
			_wash(c,view,Color("131939",.51*a),Color("444885",.17*a))
		"boss_broodmother":
			_wash(c,view,Color("24512b",.44*a),Color("9ad534",.08*a))
		"boss_iron_colossus":
			_wash(c,view,Color("81402a",.3*a),Color("d84e18",.05*a))
		"boss_crypt_lich":
			_wash(c,view,Color("03192c",.62*a),Color("082d40",.24*a))
		"boss_monarch":
			_wash(c,view,Color("b20c25",.53*a),Color("780a26",.19*a))
			_wash(c,Rect2(top+Vector2(0,screen.y*.49),screen*Vector2(1.,.51)),Color(RED,0.),Color("ad1026",.4*a))


# A diffuse backlight, a passing shadow and a thin, brighter limb.
# The edges fall off continuously, even at the darkest part of the eclipse.
static func _moon(lights: Array, p: Vector2, unit: float, t: float, a: float, blood: bool) -> void:
	var radius := unit*(61. if blood else 48.)
	var hue := Color("ff4338") if blood else Color("b5d8ff")
	var rim := Color("ffb16f") if blood else Color("e2f8ff")
	var shadow := Color("6b0526") if blood else Color("0d1434")
	_halo(lights,p,radius*4.6,Color(hue,.35*a))
	_halo(lights,p,radius*2.55,Color(hue,.62*a))
	_halo(lights,p,radius*1.53,Color(rim,.76*a))
	var offset := Vector2(-.17,-.2) if blood else Vector2((t-.53)*1.94,-.19)
	_halo(lights,p+radius*offset,radius*1.5,Color(shadow,.97*a))
	_halo(lights,p+radius*offset,radius*1.18,Color(shadow,.96*a))
	for i in 38:
		var dir := Vector2.from_angle(TAU*i/38.)
		var glow := smoothstep(-.26,.33,-dir.dot(offset))
		_halo(lights,p+dir*radius*.91,radius*.34,Color(hue,a*(.13+.32*glow)))
		_halo(lights,p+dir*radius*.91,radius*.17,Color(rim,a*glow*.83))


static func _silk(c: Node2D, origin: Vector2, tip: Vector2, index: int, t: float, a: float) -> Vector2:
	var last := origin
	var knot := origin
	var previous := 0.
	var alpha := 0.
	for j in range(1,13):
		var k := j/12.
		var drift := sin(PI*k)*(7.*sin(index*3.+t*5.)+3.*sin(k*6.+t*8.+index))
		var point := origin.lerp(tip,k)+Vector2(drift,0)
		var width := (.68+.25*cos(index+k*7.+t*4.))*(.78+.39*k)
		var fade := a*smoothstep(.03,.37,k)*(.78+.18*sin(index+4.*k))
		for layer in 2:
			var glow := Color("63ff93") if layer==0 else Color("e5ffe9")
			var edge := Vector2.RIGHT*(3.8 if layer==0 else 1.)
			var u := edge*previous
			var v := edge*width
			var strength := .22 if layer==0 else 1.
			var start := Color(glow,alpha*strength)
			var end := Color(glow,fade*strength)
			c.draw_primitive([last-u,last+u,point+v,point-v],[start,start,end,end],[])
		last = point
		previous = width
		alpha = fade
		if j==5+index%4:
			knot = point
	return knot


func _omen(c: Node2D, view: Rect2, project: Callable, webs: Array, lights: Array) -> void:
	if last_seen.has(enraged_uid):
		var king: Vector2 = project.call(_at(enraged_uid))
		if view.grow(180).has_point(king):
			_embers(c,king,96.,236.,clock*.74,27,Color("ff8041"))
	if boss_omen.is_empty():
		return
	# One atmospheric pass regardless of how many bosses spawn in a fixture.
	var row := latest_omen()
	var t: float = (clock-row.start)/OMEN_TIME
	var a := smoothstep(0.,.09,t)*(1.-smoothstep(.56,1.,t))
	var tint := Color(row.tint,a)
	var anchor: Vector2 = row.p
	if row.kind=="boss_crypt_lich" and last_seen.has(row.uid):
		anchor = _at(row.uid)
	var p: Vector2 = project.call(anchor)
	var screen := view.size
	var top := view.position
	var unit := screen.y/720.
	var sky := top+screen*Vector2(.74,.184)
	match row.kind:
		"boss_alpha_wolf":
			var sweep := top+screen*Vector2(-.22+1.6*t,.39)
			_halo(lights,sweep,screen.x*.54,Color("070d27",.46*a))
			_moon(lights,sky,unit,t,a,false)
			for i in 17:
				var head := top+screen*Vector2(fposmod(i*.27-2.2*t,1.2)-.1,fposmod(i*.618,1.))
				var tail := head+Vector2(138.+(i%4)*43.,-15.)*unit
				Ink.line(c,head,tail,Color(tint,.31*a),1.7*unit,true)
			for j in 3:
				var r := fposmod(t*1.65-j*.23,1.)
				_sickle(c,p-Vector2(0,92),Vector2.LEFT.rotated(-.28),95.+304.*r,Color(tint,a*sin(r*PI)))
		"boss_broodmother":
			for i in 7:
				var q := top+Vector2(screen.x*(.08+i*.14),screen.y*(.56+.13*sin(i+t*7.)))
				_halo(lights,q,310.*unit,Color("8ad632",.19*a))
			for i in 9:
				var x := (i-4)*74.
				var origin := Vector2(p.x+x,top.y)
				var end := p+Vector2(.29*x,-34.-(i%3)*36.)
				var tip := origin.lerp(end,smoothstep(0.,.24,t))
				var knot := _silk(c,origin,tip,i,t,a)
				_star(c,knot,5.+i%3,tint)
				_halo(lights,tip,27.,Color(tint,.51*a))
			_web(c,p-Vector2(0,4),t,webs,lights)
		"boss_iron_colossus":
			for i in 36:
				var k := fposmod(i*.37+t*1.62,1.)
				var q := top+screen*Vector2(fposmod(i*.617,1.),.58*k*k)
				var edge := Vector2.from_angle(i+4.*k)*(9.+(i%4)*2.5)*unit
				var n := edge.orthogonal()*.64
				var shade := Color("241727",a*(1.-k*k*k))
				c.draw_primitive([q-edge,q-n,q+edge,q+n],[shade,Color(tint,shade.a),shade,shade],[])
				_halo(lights,q-n,30.*unit,Color("c4a087",shade.a*.5))
			for i in 12:
				var v := Vector2.from_angle(i*TAU/12.)*Vector2(1.,.49)
				var end := v*(122.+i%4*22.)*smoothstep(.01,.22,t)
				var fissure := PackedVector2Array([p,p+end*.38,p+end.rotated(.21)*.53,p+end])
				Ink.polyline(c,fissure,Color("301621",a),11.,true)
				Ink.polyline(c,fissure,Color(FIRE,a),6.,true)
				Ink.polyline(c,fissure,Color("ffe39a",a),2.1,true)
				_halo(lights,p+end*.53,40.,Color(FIRE,a))
		"boss_crypt_lich":
			for i in 4:
				var corner := top+Vector2(i%2,i>>1)*screen
				_halo(lights,corner,screen.x*.56,Color("010f1d",.97*a))
			for i in 6:
				var angle := i*TAU/6.+t*3.2
				var v := Vector2.from_angle(angle)
				var q := p+v*Vector2(132,51)-Vector2(0,39.+130.*t+14.*sin(17.*t+i))
				var tip := q+Vector2(7.*cos(i+t*19.),-28.-(i%3)*4.)
				_halo(lights,q,68.,tint)
				Ink.line(c,q-Vector2(0,17),q+Vector2(0,17),Color("1e443f",a),15.)
				Ink.arc(c,q,14.,0,TAU,16,Color(GOLD,a),1.7,true)
				Ink.fill(c,[q-Vector2(10,0),tip,q+Vector2(10,0)],tint)
				Ink.circle(c,q,6.,Color("f1fffb",a))
				Ink.arc(c,p-Vector2(0,72),54.+10.*i,angle,angle+2.8,24,Color(tint,.66*a),2.,true)
		"boss_monarch":
			_moon(lights,sky,unit,t,a,true)
			_embers(c,view.get_center()+Vector2(0,screen.y*.5),screen.x*.5,screen.y,t,98,Color("ffa54b",a))


func draw(c: Node2D, project: Callable, visible: Rect2, shake_structures := true) -> void:
	var lights := []
	var webs := []
	_omen(c,visible,project,webs,lights)
	for slot in _active:
		var f := pool[slot]
		if f.end <= clock:
			continue
		var t: float = (clock-f.start)/(f.end-f.start)
		var p: Vector2 = project.call(f.p)
		# Keep f.p and f.q in world space. Move only the projected contact,
		# shared by a slash, projectile end and spark, never the source.
		var shift: Vector2 = f.impact_offset
		if shake_structures and f.siege != "" and f.siege != "gate":
			shift = shake(f.siege)
		if f.type in ["plate_block","thorn_reflect","poison_apply","poison_tick","net","frost_apply"] and last_seen.has(f.seed_id):
			p = project.call(_at(f.seed_id))
		if f.type == "construction" and p.x < visible.position.x-96:
			continue
		if not visible.grow(320.).has_point(p) and f.type not in ["return","withdraw","shot","arrow","thread","leech_heal","siphon_heal","furnace_distill"]:
			continue
		var fade := 1.0-t
		var impact: Vector2 = f.p if f.type == "spark" else f.q
		if f.siege == "" and f.type in ROUTINE and last_seen.has(f.seed_id):
			impact = _at(f.seed_id)
			if f.type == "spark":
				p = project.call(impact)
		if f.type in ["slash","spark"]:
			if f.type=="spark" and f.style in ["arrow","soul","venom"]:
				# Match the flare to the arriving projectile, including low FPS.
				if t<.51:
					continue
				t = (t-.51)/.49
			fade = (1.-t*t)*_strike_alpha(impact)
		var col := Color(f.tint,fade)
		match f.type:
			"altar_pulse":
				if last_seen.has(f.seed_id):
					p = project.call(_at(f.seed_id))
				if not visible.grow(84).has_point(p):
					continue
				lights.append([Rect2(p-Vector2(44,66),Vector2(88,89)),Color(f.tint,.8*fade)])
				for i in 4:
					var h := fposmod(t+i*.25,1.)
					var star := p+Vector2(sin(f.seed_id+i*2.4+t)*29,-6-85*h)
					var trail := p+Vector2(cos(i*2.4+t)*22.,-6.)
					Ink.line(c,trail,star,Color(ICE,.35*fade),2.,true)
					_halo(lights,star,19.,Color(ICE,sin(h*PI)*fade))
					var shine := Color(f.tint.lightened(.55),sin(h*PI)*sqrt(fade))
					Ink.line(c,star-Vector2(0,8),star+Vector2(0,8),shine,3.5,true)
					Ink.line(c,star-Vector2(6,0),star+Vector2(6,0),shine,3.5,true)
			"furnace_distill":
				_distill(c,p-Vector2(0,22),project.call(f.q)-Vector2(0,18),t,lights)
			"summon_link":
				var dest: Vector2 = _at(f.seed_id) if last_seen.has(f.seed_id) else f.q
				_summon_link(c,p,project.call(dest),t,f.tint,lights)
			"boss_enrage":
				_lightning(c,p,visible.position.y,t,lights)
			"siphon_heal":
				if last_seen.has(f.source):
					p = project.call(_at(f.source))
				var dest: Vector2 = _at(f.seed_id) if last_seen.has(f.seed_id) else f.q
				var lamp := _socket(f.source,"soul_siphon",p-Vector2(0,48))
				_stream(c,lamp,_torso(f.seed_id,project.call(dest)),t,false,lights)
			"frost_apply":
				_frost_shards(c,p-Vector2(0,28),t,f.seed_id,lights)
			"volatile_blast":
				_blast(c,project,f.p,f.q.x,t,lights)
			"construction":
				c.draw_set_transform(p+Vector2(0,24),0,Vector2(1,0.36))
				Ink.arc(c,Vector2.ZERO,42+51*(1-fade*fade),0,TAU,64,col,4*fade,true)
				c.draw_set_transform(Vector2.ZERO)
				for i in 15:
					var q := p+Vector2(cos(i*2.4)*(43+t*31),24+sin(i*2.4)*17-t*(54+i%4*21))
					Ink.line(c,q,q+Vector2(0,7*fade),col,2,true)
					Ink.circle(c,q,1.8,Color(Color.WHITE,fade))
				lights.append([Rect2(p-Vector2(83,67),Vector2(166,134)),Color(f.tint,fade*0.55)])
			"poison_apply","poison_tick":
				lights.append([Rect2(p-Vector2(44,77+t*30),Vector2(88,87)),Color(f.tint,fade*0.8)])
				if f.type == "poison_apply" and t < .56 and last_seen.has(f.source):
					var gland := _socket(f.source,"venom_sac",Vector2.INF)
					if gland.is_finite():
						var force := 1.-t/.56
						lights.append([Rect2(gland-Vector2.ONE*19.,Vector2.ONE*38.),Color(f.tint,.56*force)])
						for i in 4:
							var v := Vector2.from_angle(-2.45+.64*i)
							Ink.line(c,gland+v*t*24.,gland+v*(7.+26.*t),Color(f.tint,force),1.8,true)
				if f.type=="poison_apply":
					_splash(c,p-Vector2(0,24),t,Color(ACID,fade))
					for i in 4:
						_halo(lights,p+Vector2(33.*cos(i*2.),-26.-i*11.-t*15.),47.,Color("79e916",fade*.65))
				_poison(c,p,t,f.seed_id)
			"leech_heal":
				if last_seen.has(f.source):
					p = project.call(_at(f.source))
				var dest: Vector2 = _at(f.seed_id) if last_seen.has(f.seed_id) else f.q
				var end := _socket(f.seed_id,"jaw",project.call(dest)-Vector2(0,31))
				lights.append([Rect2(end-Vector2(29,29),Vector2(58,58)),Color("ff174a",fade)])
				_stream(c,p-Vector2(0,22),end,t,true,lights)
			"thorn_reflect":
				p = _socket(f.seed_id,"thorn_shell",p-Vector2(0,29))
				_halo(lights,p,75.,Color("ca56ff",fade))
				for i in 14:
					var v := Vector2.from_angle(i*TAU/14+f.seed_id)
					var a := p+v*(14.+26.*t)
					var b := a+v*(fade*(36.+25.*(i%2)))
					var wing := v.orthogonal()*7.*fade
					c.draw_primitive([a-wing,b,a+wing,a],[Color("6f26bd",fade),Color(GOLD,fade),
						Color("bd6fff",fade),Color("ffe6bf",fade)],[])
					Ink.line(c,a,b,Color(GOLD,fade),2.,true)
			"plate_block":
				p = _socket(f.seed_id,"iron_plate",p+Vector2(20,-34))
				var face := .0
				if last_seen.has(f.seed_id) and last_seen[f.seed_id].has("pose"):
					face = PI if last_seen[f.seed_id].pose.get("facing",1.) < 0. else .0
				var outward := Vector2.from_angle(face)
				var pivot := p-outward*18.
				_sickle(c,pivot,outward,76.+t*19.,Color(ICE,fade))
				Ink.arc(c,pivot,35.+10.*t,face-1.32,face+1.32,26,col,3.,true)
				_halo(lights,p,57.,col)
				for i in 6:
					var v := outward.rotated(-1.31+i*.51)
					_star(c,p+v*(25.+53.*t),11.*fade,Color(GOLD,fade),4,t+i)
			"thread":
				if last_seen.has(f.source):
					p = project.call(_at(f.source))
				var dest: Vector2 = _at(f.seed_id) if last_seen.has(f.seed_id) else f.q
				var b := _torso(f.seed_id,project.call(dest))
				var a := _silk_origin(f.source,p,b)
				var tip := a.lerp(b,minf(1,t*5))
				for side in [-1.,1.]:
					var mid := a.lerp(tip,.5)+Vector2(0,side*(5.+15.*fade)-10.*sin(t*PI))
					Ink.polyline(c,[a,mid,tip],Color("65f2ed",fade*.65),6.,true)
					Ink.polyline(c,[a,mid,tip],Color("f6ffff",1.-t*t),2.6,true)
				_halo(lights,tip,36.,Color(ICE,fade))
			"slash":
				if last_seen.has(f.source):
					p = project.call(_at(f.source))
				var contact: Vector2 = project.call(impact)+(shift if f.siege != "" else Vector2(0,-32))
				_slash(c,p,contact,f,t,fade,lights)
			"arrow","shot":
				var end: Vector2 = project.call(impact)+(shift if f.siege!="" else Vector2(0,-24))
				_missile(c,p-Vector2(0,55 if f.type=="arrow" else 29),end,f,t,lights)
			"return","withdraw":
				var target: Vector2 = project.call(impact)-Vector2(0,28)
				var lift := 64.+float(f.seed_id%5)*14
				var progress := t*(.46+.54*t)
				p.y -= 29
				var head := _curve(p,target,progress,lift)
				var prev := head
				for i in 14:
					var k := 1.-float(i)/14.
					var next := _curve(p,target,maxf(0.,progress-.19*(i+1)/14.),lift)
					Ink.line(c,prev,next,Color(FROST.lerp(Color.WHITE,k*k),k*.94),k*3.5,true)
					prev = next
				_halo(lights,head,31.,f.tint)
				Ink.circle(c,head,4.1,Color.WHITE,true,-1,true)
			"mist","cancel":
				for i in 9:
					var fog := ICE.lerp(f.tint,(i%3)*0.5) if f.type == "mist" else RED
					var center := p+Vector2(sin(i*5+t*4+f.seed_id)*(12+17*t),-t*(40+5*i)-i*3)
					lights.append([Rect2(center-Vector2(11,16),Vector2(22,32)),Color(fog,fade*0.38)])
					Ink.line(c,center,center+Vector2(1,5),Color(fog,fade*0.74),1.7,true)
			"net":
				_web(c,p-Vector2(0,24),t,webs,lights)
			"split","land":
				var white: bool = f.type == "split"
				if white:
					p.y -= 18
					_star(c,p,71.*fade,Color("fffce7",fade),6,t)
					_ritual(c,p+Vector2(0,18),Color("ffe9bf"),t)
					for i in 12:
						_chip(c,p+Vector2.from_angle(i*2.4)*(20.+55.*t)-Vector2(0,sin(t*PI)*41.),i+8.*t,fade)
				lights.append([Rect2(p-Vector2(62,60),Vector2(124,105)),Color(Color.WHITE if white else ICE,fade)])
				c.draw_set_transform(p,0,Vector2(1,0.88 if white else 0.35))
				for i in 2:
					Ink.arc(c, Vector2.ZERO,13+42*t+7*i,0,TAU,52,Color(Color.WHITE if white else ICE,fade),3-i,true)
				c.draw_set_transform(Vector2.ZERO)
				for i in 9:
					var v := Vector2.from_angle(i*TAU/9)
					var a := p+v*(12+t*18) if white else p+Vector2(v.x*32,-t*60)
					var d := v*21 if white else Vector2.UP*33
					Ink.polyline(c, [a,a+d*0.5+Vector2(4,2),a+d],Color(Color.WHITE,fade),2,true)
			"death":
				_remains(c,p,t,f,lights)
			"finale":
				if f.style!="transition":
					_finale(c,p,t,lights)
			"spark":
				p += shift if f.siege!="" else Vector2(0,-24)
				_impact(c,p,project.call(f.q)-Vector2(0,28),f,t,fade,lights)
			"breach":
				p += shift
				_halo(lights,p,120.,col)
				for i in 12:
					var dir := Vector2.from_angle(i*2.4+f.seed_id)*120.*(.65+.17*(i%4))
					var head := p+dir*t+Vector2(0,t*t*84.)
					Ink.line(c,head,head-dir*.31,Color("e8be8d",fade) if i%2 else col,2.5,true)
					Ink.circle(c,head,1.7,Color(Color.WHITE,fade))
	draw_tail(c,webs,lights)


static func draw_tail(c: Node2D, webs: Array, lights: Array) -> void:
	for web in webs:
		c.draw_texture_rect(WEB,web[0],false,web[1])
	for light in lights:
		c.draw_texture_rect(GLOW,light[0],false,light[1])
