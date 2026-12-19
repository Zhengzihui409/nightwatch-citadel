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
	for table in [attack,slam,hurt,shakes,boss_summon_cast,boss_arrive]:
		for id in table.keys():
			if table[id] <= clock:
				table.erase(id)


func shake(id: String) -> Vector2:
	var force := clampf((shakes.get(id,clock)-clock)/0.24,0,1)
	return Vector2(sin(clock*113+1),cos(clock*94))*force*4


func remember(units: Array) -> void:
	for u in units:
		last_seen[u.uid] = u


func _at(id: int) -> Vector2:
	var u: Dictionary = last_seen[id]
	return u.get("display_pos",Vector2(u.x,u.y))


func _add(kind: String, p: Vector2, span: float, q := Vector2.ZERO, tint := ICE, seed_id := 0,
		source := -1, siege := "", impact_offset := Vector2.ZERO) -> void:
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
				_add("altar_pulse",e.pos,.82,Vector2.ZERO,Color("86ecff"),id)
			"spawn":
				if e.get("is_boss",false):
					boss_arrive[id] = clock+0.68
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
				# Retain the target UID as well as the last known impact. The
				# latter is authoritative once a victim dies in this very tick.
				var victim: int = e.get("target",-1)
				_add("spark",impact,0.22,Vector2.ZERO,Color("d88e74"),victim,id,siege,offset)
				if last_seen.has(id):
					var actor: Dictionary = last_seen[id]
					var origin: Vector2 = e.get("from",_at(id)) if siege=="gate" and city.get("field",{}).has("wall_x") else _at(id)
					var tint := Color("e4beac") if actor.enemy else Color("dbe1dd")
					match actor.kind:
						"archer":
							_add("arrow",origin,0.18,impact,Color("d4caba"),victim,id,siege,offset)
						"spider","enemy_spider","boss_broodmother":
							_add("shot",origin,0.18,impact,Color("a7bf86"),victim,id,siege,offset)
						"necromancer","enemy_mage","boss_crypt_lich":
							_add("shot",origin,0.18,impact,Color("9dcbd8"),victim,id,siege,offset)
						_:
							_add("slash",origin,0.14,impact,tint,victim,id,siege,offset)
			"furnace_distill":
				_add(e.type,Vector2(e.x,e.y),1.1,_home(city,"furnace"),FROST)
			"boss_enrage":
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
				shakes.screen = clock+0.24
				_add(e.type,Vector2(locked.x,locked.y),0.62,Vector2(locked.radius,0),RED,id)
				for target in e.targets:
					hurt[target] = clock+0.2
			"poison_apply","poison_tick":
				if last_seen.has(e.target):
					_add(e.type,_at(e.target),0.65,Vector2.ZERO,Color("98fa29"),e.target,id if e.type == "poison_apply" else -1)
			"leech_heal":
				var source: int = victims.get(Vector2i(id,e.tick),-1)
				if last_seen.has(id) and last_seen.has(source):
					_add(e.type,_at(source),0.47,_at(id),RED,id,source)
			"siphon_heal":
				if last_seen.has(id) and last_seen.has(e.target):
					_add(e.type,_at(id),0.73,_at(e.target),MINT,e.target,id)
			"frost_apply":
				if last_seen.has(e.target):
					_add(e.type,_at(e.target),0.46,Vector2.ZERO,FROST,e.target)
			"volatile_blast":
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
				_add("death",_at(id),0.51,Vector2.ZERO,Color("d9c7ac"),id)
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
				exits.append({"pose":actor.pose.duplicate(),"mode":mode,"kind":actor.kind,
					"reason":e.type,"part":actor.part,"start":clock,"duration":duration})
			last_seen.erase(e.uid)
			graft_pulse.erase(e.uid)
		elif e.type == "wave_end":
			last_seen.clear()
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
	for i in 7:
		var q := p+Vector2(sin(seed_id+i*4+t*3)*25,-13-i*3-t*(31+i*5))
		var size := 2.0+i%3
		Ink.circle(c,q,size+3,Color("509026",0.4*(1-t)))
		Ink.circle(c,q,size,Color("adff39",1-t),false,1.5,true)
		Ink.circle(c,q-Vector2(1,1),1.1,Color("e8ff93",1-t))


func _leech(c: Node2D, start: Vector2, end: Vector2, t: float) -> void:
	for strand in 2:
		var lift := 22.0+strand*15
		var prev := start
		for i in range(1,17):
			var k := i/16.0
			var q := _curve(start,end,k,lift)
			var bright := clampf(1-absf(t-k)*4,0,1)
			Ink.line(c,prev,q,Color("76082f",1-t),4,true)
			Ink.line(c,prev,q,Color("ff3251").lerp(Color.WHITE,bright),1.5,true)
			prev = q
		Ink.circle(c,_curve(start,end,t,lift),3,Color("ffadb1"))
	var h := end+Vector2(0,-23*t)
	Ink.line(c,h-Vector2(6,0),h+Vector2(6,0),Color("84ffac",1-t),3,true)
	Ink.line(c,h-Vector2(0,6),h+Vector2(0,6),Color("84ffac",1-t),3,true)


# Use the same untextured primitive batch as hit sparks. Glow textures are
# queued for the common final pass, including when multiple cores detonate.
func _siphon(c: Node2D, start: Vector2, end: Vector2, t: float, lights: Array) -> void:
	var gold := Color("ffe89a")
	var lead := minf(t*2.6,1)
	var tail := clampf((t-0.24)*2.6,0,1)
	var lift := 33+minf(32,start.distance_to(end)*0.17)
	if tail < lead:
		for strand in 2:
			var prev := _curve(start,end,tail,lift)
			for i in range(1,19):
				var k := lerpf(tail,lead,i/18.0)
				var q := _curve(start,end,k,lift)
				q.y += (1-strand*2)*sin(k*PI)*sin(k*TAU*1.5-t*9)*6
				var tint := MINT if strand == 0 else gold
				Ink.line(c,prev,q,Color(tint,0.19),7,true)
				Ink.line(c,prev,q,tint,2.7 if strand == 0 else 1.6,true)
				prev = q
			Ink.circle(c,prev,3.5,Color.WHITE)
			lights.append([Rect2(prev-Vector2.ONE*24,Vector2.ONE*48),MINT])
	if t < 0.29:
		return
	var phase := (t-0.29)/0.71
	var strength := sin(phase*PI)
	var r := 20+19*phase
	lights.append([Rect2(end-Vector2(49,58),Vector2(98,116)),Color(MINT,strength)])
	Ink.arc(c,end,r,0,TAU,38,Color(MINT,0.22*strength),8,true)
	Ink.arc(c,end,r,0,TAU,38,Color(gold,strength),1.5,true)
	for i in 5:
		var p := end+Vector2((i-2)*11,19-phase*51+(i%2)*12)
		var size := 3+2*sin(i*2.6+phase*PI)
		Ink.line(c,p-Vector2(size,0),p+Vector2(size,0),Color(gold,strength),2,true)
		Ink.line(c,p-Vector2(0,size+1),p+Vector2(0,size+1),Color(MINT,strength),2.3,true)


func _crystal(c: Node2D, p: Vector2, spine: Vector2, opacity: float) -> void:
	var side := spine.orthogonal()*0.29
	var a := p-spine*0.4
	var b := p+spine
	c.draw_primitive([a,p-side,b,p+side],[Color("1589dd",opacity),Color(FROST,opacity),
		Color(Color.WHITE,opacity),Color("34a8ee",opacity)],[])
	Ink.line(c,p,b,Color("efffff",opacity),1.5,true)


func _frost_shards(c: Node2D, p: Vector2, t: float, uid: int, lights: Array) -> void:
	lights.append([Rect2(p-Vector2.ONE*43,Vector2.ONE*86),Color(FROST,1-t)])
	for i in 12:
		var v := Vector2.from_angle(i*TAU/12+uid)
		var q := p+v*(8+(28+i%3*8)*t*(2-t))+Vector2(0,28*t*t-15*t)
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
	for i in range(1,49):
		var v := Vector2.from_angle(i*TAU/48)
		var q := p+(x*v.x+y*v.y)*scale
		Ink.line(c,prev,q,Color("d42216",fade*0.39),14,true)
		Ink.line(c,prev,q,Color(FIRE,fade),6,true)
		Ink.line(c,prev,q,Color("fff1bd",fade),2,true)
		prev = q
	for i in 16:
		var v := Vector2.from_angle(i*TAU/16+0.3)
		var q := p+(x*v.x+y*v.y)*scale*(0.43+0.16*(i%4))
		q.y -= 16+4*t*(1-t)*(23+13*(i%3))
		var axis := v.rotated(i+t*7)*(4+i%3)
		Ink.line(c,q-axis,q+axis,Color("fff6d5",fade),3,true)
		Ink.circle(c,q+axis,2.6,Color("fff6d5",fade))
		Ink.line(c,q-axis,q-axis*2,Color(FIRE,fade),2,true)
	var size := Vector2(x.length(),y.length())*2.7
	lights.append([Rect2(p-size/2,size),Color(FIRE,fade)])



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


func draw(c: Node2D, project: Callable, visible: Rect2, shake_structures := true) -> void:
	var lights := []
	var webs := []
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
		if p.x > visible.end.x+160 and f.type not in ["return","withdraw","shot","arrow","thread","leech_heal","siphon_heal","furnace_distill"]:
			continue
		var fade := 1.0-t
		var impact: Vector2 = f.p if f.type == "spark" else f.q
		if f.siege == "" and f.type in ROUTINE and last_seen.has(f.seed_id):
			impact = _at(f.seed_id)
			if f.type == "spark":
				p = project.call(impact)
		if f.type in ["slash","spark"]:
			fade *= 0.69*_strike_alpha(impact)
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
					var star := p+Vector2(sin(f.seed_id+i*2.4+t)*23,-6-70*h)
					var shine := Color(f.tint.lightened(.35),sin(h*PI)*sqrt(fade))
					Ink.line(c,star-Vector2(0,6),star+Vector2(0,6),shine,2,true)
					Ink.line(c,star-Vector2(4,0),star+Vector2(4,0),shine,2,true)
			"furnace_distill":
				_distill(c,p-Vector2(0,22),project.call(f.q)-Vector2(0,18),t,lights)
			"summon_link":
				var dest: Vector2 = _at(f.seed_id) if last_seen.has(f.seed_id) else f.q
				_summon_link(c,p,project.call(dest),t,f.tint,lights)
			"boss_enrage":
				for j in 26:
					var rise := fposmod(t*1.6+j*0.43,1)
					var dx := cos(j*2.4)*(51+rise*53)
					var shard := p+Vector2(dx,-rise*(95+j%5*19)+sin(j)*16)
					var tip := shard+Vector2(dx*0.12,-23*fade)
					Ink.fill(c,[shard-Vector2(4,0),tip,shard+Vector2(4,2)],Color("ee773f",fade*0.58))
					Ink.line(c,shard,shard.lerp(tip,0.54),Color("ffbc63",fade*0.66),1.4,true)
			"siphon_heal":
				if last_seen.has(f.source):
					p = project.call(_at(f.source))
				var dest: Vector2 = _at(f.seed_id) if last_seen.has(f.seed_id) else f.q
				var lamp := _socket(f.source,"soul_siphon",p-Vector2(0,48))
				_siphon(c,lamp,_torso(f.seed_id,project.call(dest)),t,lights)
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
				_poison(c,p,t,f.seed_id)
			"leech_heal":
				if last_seen.has(f.source):
					p = project.call(_at(f.source))
				var dest: Vector2 = _at(f.seed_id) if last_seen.has(f.seed_id) else f.q
				var end := _socket(f.seed_id,"jaw",project.call(dest)-Vector2(0,31))
				lights.append([Rect2(end-Vector2(29,29),Vector2(58,58)),Color("ff174a",fade)])
				_leech(c,p-Vector2(0,22),end,t)
			"thorn_reflect":
				p = _socket(f.seed_id,"thorn_shell",p-Vector2(0,29))
				for i in 10:
					var v := Vector2.from_angle(i*TAU/10+f.seed_id)
					var a := p+v*(13+25*t)
					var b := a+v*(23*fade)
					Ink.fill(c,[a-v.orthogonal()*5,b,a+v.orthogonal()*5],Color("ae4eff",fade))
					Ink.line(c,a,b,Color("e7bcff",fade),2,true)
			"plate_block":
				p = _socket(f.seed_id,"iron_plate",p+Vector2(20,-34))
				var face := .0
				if last_seen.has(f.seed_id) and last_seen[f.seed_id].has("pose"):
					face = PI if last_seen[f.seed_id].pose.get("facing",1.) < 0. else .0
				Ink.arc(c,p,14+t*16,face-1.45,face+1.45,22,col,5*fade,true)
				for i in 6:
					var v := Vector2.from_angle(i*TAU/6+0.4)
					Ink.line(c,p+v*9,p+v*(21+13*t),Color(Color.WHITE,fade),2,true)
			"thread":
				if last_seen.has(f.source):
					p = project.call(_at(f.source))
				var dest: Vector2 = _at(f.seed_id) if last_seen.has(f.seed_id) else f.q
				var b := _torso(f.seed_id,project.call(dest))
				var a := _silk_origin(f.source,p,b)
				var tip := a.lerp(b,minf(1,t*5))
				Ink.line(c,a,tip,Color("1a3245",fade),3.4,true)
				Ink.line(c,a,tip,Color("e4eff2",1-t*t),1.7,true)
			"slash":
				if last_seen.has(f.source):
					p = project.call(_at(f.source))
				var contact: Vector2 = project.call(impact)+(shift if f.siege != "" else Vector2(0,-32))
				var dir := p.direction_to(contact)
				var prev := contact-dir.rotated(-1.06+t)*18
				var tip := prev
				# One tapered strip, no overlapping line caps at every vertex.
				for i in range(1,8):
					var axis := dir.rotated(-1.06+t+i*.21)
					var q := contact-axis*18
					var inner := q+axis*sin(i*PI/7)*3.
					c.draw_primitive([prev,q,inner,tip],[col],[])
					prev = q
					tip = inner
			"return","withdraw","shot","arrow":
				var home: bool = f.type in ["return","withdraw"]
				var target: Vector2 = project.call(impact)
				var lift := 64.0+float(f.seed_id%5)*14 if home else 20.0
				var trail := 0.19 if home else 0.27
				var steps := 14 if home else 6
				var progress := t*(0.46+0.54*t) if home else t
				var trail_color: Color = f.tint
				p.y -= 55 if f.type == "arrow" else 29
				target += shift if f.siege != "" else Vector2(0,-28)
				for i in steps:
					var a := maxf(0,progress-trail*i/steps)
					var b := maxf(0,progress-trail*(i+1)/steps)
					var k := 1-float(i)/steps
					var hue := FROST.lerp(Color.WHITE,k*k) if home else trail_color
					Ink.line(c, _curve(p,target,a,lift),_curve(p,target,b,lift),
						Color(hue,k*(0.94 if home else 0.5)),k*(3.5 if home else 1.5),true)
				var head := _curve(p,target,progress,lift)
				if f.type == "arrow":
					var v := _curve(p,target,t-0.05,lift).direction_to(head)
					var shaft := Color(f.tint,0.79)
					Ink.line(c,head,head-v*19,shaft,1.5,true)
					Ink.fill(c,[head+v*5,head-v*2+v.orthogonal()*2,head-v*2-v.orthogonal()*2],shaft)
					continue
				var size := 31.0 if home else 13.0
				lights.append([Rect2(head-Vector2.ONE*size,Vector2.ONE*size*2),Color(f.tint,1 if home else 0.55)])
				Ink.circle(c,head,4.1 if home else 2.1,Color.WHITE if home else Color(f.tint,0.86),true,-1,true)
			"mist","cancel":
				for i in 9:
					var fog := ICE.lerp(f.tint,(i%3)*0.5) if f.type == "mist" else RED
					var center := p+Vector2(sin(i*5+t*4+f.seed_id)*(12+17*t),-t*(40+5*i)-i*3)
					lights.append([Rect2(center-Vector2(11,16),Vector2(22,32)),Color(fog,fade*0.38)])
					Ink.line(c,center,center+Vector2(1,5),Color(fog,fade*0.74),1.7,true)
			"net":
				var size := 29+42*t
				webs.append([Rect2(p-Vector2(size*0.5,size*0.5+20),Vector2.ONE*size),Color(ICE,(1-t*t)*0.82)])
			"split","land":
				var white: bool = f.type == "split"
				if white:
					p.y -= 18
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
				for j in 7:
					var dust := p+Vector2((j-3)*12*t,-sin(t*PI)*7)
					lights.append([Rect2(dust-Vector2(23,16),Vector2(46,32)),Color("281f2b",0.78*fade)])
					var bone := dust-Vector2(0,sin(t*PI)*(12+j*4))
					var chip := Vector2.from_angle(t*12+j)*7
					Ink.line(c,bone,bone+chip,Color("423545",fade),4,true)
					Ink.line(c,bone,bone+chip,col,2.4,true)
			"spark","breach":
				var size := 16.0 if f.type == "spark" else 120.0
				p += shift if f.siege != "" else Vector2(0,-24)
				if f.type == "breach":
					lights.append([Rect2(p-Vector2.ONE*size,Vector2.ONE*size*2),col])
				for i in (3 if size < 32 else 12):
					var dir := Vector2.from_angle(i*2.4+f.seed_id)*size*(0.65+0.17*(i%4))
					var head := p+dir*t+Vector2(0,t*t*size*0.7)
					Ink.line(c,head,head-dir*0.31,Color("e8be8d",fade) if i%2 else col,1.7 if size < 32 else 2.5,true)
					var v := Vector2(1.2,1.2)
					c.draw_primitive([head-v,head+v.orthogonal(),head+v,head-v.orthogonal()],[Color(Color.WHITE,fade)],[])
	for web in webs:
		c.draw_texture_rect(WEB,web[0],false,web[1])
	for light in lights:
		c.draw_texture_rect(GLOW,light[0],false,light[1])
