extends RefCounted
## 规则14。先按步首坐标选敌、出手，再按实际占位移动，最后复用原伤亡结算。
const C = preload("res://army/data/config.gd")
const M = preload("res://army/data/field_map.gd")
const O = preload("res://army/data/organs.gd")
const R = preload("res://army/data/relics.gd")
const Field = preload("res://army/sim/army_field.gd")
const Tactics = preload("res://army/sim/army_tactics.gd")
const SPACING := M.RADIUS*2
const ARRIVE := 6.0
# 按步首横坐标分桶，覆盖士兵半径和双方一拍的最大位移。
const CELL := 96.0
const TURNS := [0.0,0.48,-0.48,0.92,-0.92,1.24,-1.24,1.57,-1.57,1.95,-1.95]


# 告警的坐标始终取自真实脚点投影或最近的实际命中。仅重叠脚点合计人数。
static func dangers(d: Dictionary) -> Array:
	var marks := {}
	var hits: Array = d.report.gate_hits
	for j in range(hits.size()-1,-1,-1):
		var hit: Dictionary = hits[j]
		if d.tick-hit.tick>C.DANGER_HIT_TICKS:
			break
		if not marks.has(hit.pos):
			marks[hit.pos] = {"level":2,"count":0,"pos":hit.pos,"distance":0.0}
	for u in d.units:
		if not u.enemy:
			continue
		var distance: float = u.x-M.GATE.x
		if distance>M.SIGHT:
			continue
		var p := Vector2(M.GATE.x,u.y)
		if not marks.has(p):
			marks[p] = {"level":2 if distance<160 else 1,"count":0,"pos":p,"distance":distance}
		var m: Dictionary = marks[p]
		m.count += 1
		m.distance = minf(m.distance,distance)
		m.level = maxi(m.level,2 if distance<160 else 1)
	var result := marks.values()
	var first := 0
	for j in result.size():
		if result[j].distance<result[first].distance:
			first = j
	if first:
		result.push_front(result.pop_at(first))
	return result


# 出生区域固定在本营附近。预留整批位置后才扣队列，传送另走 landings。
static func street_places(d: Dictionary, origin: Vector2, count: int) -> Array:
	var result := []
	for offset in [0,1,-1,2,-2]:
		var p := origin+Vector2(offset*M.PITCH,0)
		if M.walkable(d.city.field,p) and vacant(d.units,p):
			result.append(p)
			if result.size()==count:
				break
	return result


static func entry_places(d: Dictionary, origin: Vector2, count: int) -> Array:
	var result := []
	for ring in 4:
		for j in maxi(1,ring*8):
			var p := origin+Vector2.DOWN.rotated(PI*j/maxi(1,4*ring))*M.PITCH*ring
			if M.legal(p) and M.clear(origin,p) and vacant(d.units,p) and result.all(func(q): return p.distance_squared_to(q)>=SPACING*SPACING):
				result.append(p)
				if result.size()==count:
					return result
	return []


static func stance(d: Dictionary, u: Dictionary, behavior: String, goal: Vector2) -> void:
	var op := "hold" if behavior=="defend" else behavior
	Field.assign([u],op,goal)
	if op in ["hold","rally"]:
		u.intent.slot = _watch_slot(d,goal,u.reach>C.MELEE)


static func danger(d: Dictionary) -> Dictionary:
	var nearest := INF
	var count := 0
	for u in d.units:
		if u.enemy:
			var distance := M.point(u).distance_to(M.GATE)
			nearest = minf(nearest,distance)
			count += int(distance<=M.SIGHT)
	var hits: Array = d.report.gate_hits
	var recent: bool = not hits.is_empty() and d.tick-hits.back().tick<=C.DANGER_HIT_TICKS
	return {"level":2 if recent or nearest<160 else int(count>0),"count":count,"pos":M.GATE,"distance":nearest}


static func vacant(units: Array, p: Vector2) -> bool:
	for u in units:
		if M.point(u).distance_squared_to(p)<SPACING*SPACING:
			return false
	return true


# 从入口向外逐圈找空位，不依赖渲染顺序或帧率。
static func berth(units: Array, origin: Vector2, zone := Vector2.INF, radius := INF, field := {}) -> Vector2:
	for ring in range(0,12):
		for j in maxi(1,ring*8):
			var p := origin+Vector2.DOWN.rotated(PI*j/maxi(1,4*ring))*M.PITCH*ring
			if field.has("wall_x") and (origin.x<M.GATE.x)!=(p.x<M.GATE.x):
				continue
			if M.walkable(field,p) and (radius==INF or p.distance_to(zone)<=radius) and M.visible(field,origin,p) and vacant(units,p):
				return p
	return Vector2.INF


static func landings(d: Dictionary, pos: Vector2, count: int) -> Array:
	var at_gate := pos.distance_to(M.GATE)<=M.GATE_RADIUS
	var center := M.GATE if at_gate else M.ALTAR
	var radius := M.GATE_RADIUS if at_gate else M.POST_RADIUS
	var taken: Array = d.units.duplicate()
	var result := []
	for n in count:
		var p := berth(taken,pos,center,radius)
		if p==Vector2.INF:
			return []
		taken.append({"x":p.x,"y":p.y})
		result.append(p)
	return result


static func spawn(d: Dictionary, u: Dictionary) -> void:
	var setup: Dictionary = u.depart
	u.erase("depart")
	var p: Vector2 = setup.landings[d.units.size()-setup.start] if setup.has("landings") else Vector2.INF
	if p==Vector2.INF:
		p = berth(d.units,setup.origin,Vector2.INF,INF,d.city.field)
	u.x = p.x
	u.y = p.y
	u.speed *= M.SPEED
	u.reach = M.reach(u.reach)
	u.facing = Vector2.LEFT if u.enemy else Vector2.RIGHT
	u.team = 0
	var batch: Dictionary = d.batches[u.batch_id]
	if u.parent_uid<0:
		batch.x = setup.origin.x
		batch.y = setup.origin.y
	if d.city.field.has("wall_x"):
		u.deployed = u.enemy or p.x>=M.GATE.x or u.parent_uid>=0
		if u.enemy:
			u.task = setup.get("task","press")
	if u.enemy:
		var post: bool = setup.post==1
		var dest: Vector2 = M.GATE
		if u.has("task"):
			dest = setup.get("goal",Vector2(M.GATE.x,p.y))
		Field.assign([u],"capture" if post else "attack",M.ALTAR if post else dest)
		if setup.has("route") and setup.route.size()>2 and M.clear(p,setup.route[1]):
			u.waypoint = setup.route[1]
			u.route_goal = dest
		if post:
			u.gather_until = -1
	elif M.command(d.city.field):
		u.retaliate_uid = -1
		u.retaliate_until = 0
		u.retaliate_switch = 0
		if setup.get("rally_target",-1)==0 and d.camp_hp>0 and not d.wave.camp_invulnerable:
			Field.assign([u],"focus",M.CAMP)
		else:
			Field.assign([u],"move",setup.pos)
			u.intent.slot = _watch_slot(d,setup.pos,u.reach>C.MELEE)
	else:
		stance(d,u,setup.behavior,setup.pos)


# 为连续出门的同营守军保留原位。上一批离开或阵亡才复用它的落脚点。
static func _watch_slot(d: Dictionary, center: Vector2, rear: bool) -> Vector2:
	var taken := []
	for other in d.units:
		if not other.enemy and (other.intent.op in ["hold","rally"] or (M.command(d.city.field) and other.intent.op=="move")):
			var p: Vector2 = other.intent.slot
			taken.append({"x":p.x,"y":p.y})
	if d.city.field.has("wall_x"):
		# 临墙排兵不把后排放到墙另一侧。中心被占时沿纵深和两翼继续展开。
		for ring in 14:
			for j in maxi(1,ring*8):
				var delta := Vector2.LEFT.rotated(PI*j/maxi(1,4*ring))*M.PITCH*ring
				var candidate := center+delta
				if rear and center.x>=M.GATE.x+C.REAR_GAP:
					candidate.x -= C.REAR_GAP
				candidate = M.floor_point(d.city.field,candidate)
				if (candidate.x<M.GATE.x)==(center.x<M.GATE.x) and M.walkable(d.city.field,candidate) and vacant(taken,candidate):
					return candidate
		return center
	for depth in 4:
		for column in [0,1,-1,2,-2,3,-3]:
			var x := -C.REAR_GAP-depth*M.PITCH if rear else depth*M.PITCH
			var candidate := center+Vector2(x,column*M.PITCH)
			if candidate.distance_to(center)<=M.POST_RADIUS-ARRIVE and M.legal(candidate) and vacant(taken,candidate):
				return candidate
	return center


static func _nearest(u: Dictionary, opponents: Array) -> Dictionary:
	var best := {}
	var dist := INF
	var pos := M.point(u)
	for v: Dictionary in opponents:
		var r := pos.distance_squared_to(Vector2(v.x,v.y))
		if r<dist:
			dist = r
			best = v
	return best


static func _enemy(b, u: Dictionary, nearest: Dictionary, by_id: Dictionary) -> Dictionary:
	var d: Dictionary = b.d
	var pos := M.point(u)
	if u.intent.op=="capture":
		var post: Dictionary = d.city.field.posts[0]
		var arrived := pos.distance_to(M.ALTAR)<M.POST_RADIUS
		if arrived and post.owner=="enemy" and u.gather_until<0:
			u.gather_until = d.tick+M.GATHER
		if u.gather_until>=0:
			var waiting := false
			if post.owner=="enemy" and d.tick<u.gather_until:
				for row in d.wave.plan:
					if row.post and row.actual_tick<0 and not row.cancelled:
						waiting = true
				for other in d.units:
					if other.enemy and other.intent.op=="capture" and M.point(other).distance_to(M.ALTAR)>=M.POST_RADIUS:
						waiting = true
			if not waiting:
				Field.assign([u],"attack",Vector2(M.GATE.x,pos.y) if u.has("task") else M.GATE)
	if u.kind in ["archer","enemy_mage"]:
		u.erase("cover")
		var guard := {}
		var range2 := M.SIGHT*M.SIGHT
		var heading := pos.direction_to(u.intent.pos)
		for v in d.units:
			if v.enemy and v.kind=="armored" and v.intent.op==u.intent.op and v.get("task")==u.get("task"):
				var delta := M.point(v)-pos
				if delta.dot(heading)>=0 and delta.length_squared()<range2:
					guard = v
					range2 = delta.length_squared()
		if guard:
			u.cover = guard.uid
			var victim: Dictionary = by_id.get(guard.target,{})
			if guard.engaged and victim and (not u.has("task") or victim.x>=M.GATE.x) and pos.distance_to(M.point(victim))<=u.reach:
				return victim
	if u.kind=="wolf":
		if not nearest or nearest.reach<=C.MELEE or pos.distance_to(M.point(nearest))<=C.MELEE \
				or u.get("prey",nearest.uid)!=nearest.uid or not M.clear(pos,M.point(nearest)):
			u.erase("windup")
			u.erase("prey")
		elif not u.has("prey") and pos.distance_to(M.point(nearest))>C.POUNCE_MIN_X and pos.distance_to(M.point(nearest))<M.SIGHT*2:
			u.prey = nearest.uid
			u.windup = d.tick+C.POUNCE_WINDUP
			b._emit("wolf_ready",{"uid":u.uid,"lane":u.lane,"target":nearest.uid,"pos":pos,"due_tick":u.windup})
	return nearest


# Keep the ordered destination and formation slot intact during a temporary fight.
static func _command_action(b, u: Dictionary, opponents: Array, by_id: Dictionary, pos: Vector2) -> Array:
	var i: Dictionary = u.intent
	var goal: Vector2 = i.slot
	var counter: Dictionary = by_id.get(u.retaliate_uid,{})
	if u.retaliate_uid>0 and (not counter or not counter.enemy or b.d.tick>=u.retaliate_until or pos.x<M.GATE.x \
			or pos.distance_to(M.point(counter))>maxf(M.GUARD+90.0,u.reach+140.0)):
		counter = {}
		u.retaliate_uid = -1
		u.retaliate_until = 0
		u.retaliate_switch = 0
	if i.op=="focus":
		goal = M.point(by_id[i.target]) if i.target else M.CAMP
	if pos.x<M.GATE.x or goal.x<M.GATE.x or i.op in ["rush","retreat"]:
		return [u,{},"",goal]
	var victim := {}
	if i.op=="focus":
		if pos.distance_to(goal)<=u.reach and M.clear(pos,goal):
			if i.target==0:
				return [u,{},"camp",goal]
			victim = by_id[i.target]
	elif counter:
		victim = counter
	if not victim:
		# Shoot a clear target first. A focus order never chases a bystander.
		var best := INF
		var firing := false
		for v: Dictionary in opponents:
			var at := M.point(v)
			var dist := pos.distance_squared_to(at)
			var can_hit: bool = dist<=u.reach*u.reach and M.clear(pos,at)
			if not can_hit:
				if firing or i.op=="focus":
					continue
				var center: Vector2 = i.pos if i.op=="hold" else pos
				if center.distance_squared_to(at)>M.GUARD*M.GUARD:
					continue
			if (can_hit and not firing) or dist<best:
				firing = can_hit
				best = dist
				victim = v
	if victim:
		goal = M.point(victim)
		if pos.distance_to(goal)<=u.reach and M.clear(pos,goal):
			if victim.has("fog_until"):
				b._end_fog(victim)
			if u.has("fog_until"):
				b._end_fog(u)
			return [u,victim,"",goal]
	return [u,{},"",goal]


static func _action(b,u: Dictionary,opponents: Array,by_id: Dictionary) -> Array:
	var d: Dictionary = b.d
	var pos := M.point(u)
	var continuous := u.has("deployed")
	var inside := continuous and pos.x<M.GATE.x
	var command: bool = not u.enemy and M.command(d.city.field)
	var skip: bool = command or inside or (continuous and u.intent.op in ["move","retreat","focus"])
	var target := {} if skip else _nearest(u,opponents)
	if u.enemy:
		if continuous and target:
			var delta := M.point(target)-pos
			# 侧队只迎击挡路、贴身或已在射程内的威胁。中场诱饵不改变行军方向。
			if u.task=="flank" and delta.length()>u.reach and (delta.x>SPACING or delta.length()>M.POST_RADIUS or absf(delta.y)>M.PITCH*2 or absf(target.y-u.intent.pos.y)>M.POST_RADIUS):
				target = {}
			elif delta.length()>maxf(M.SIGHT,u.reach):
				target = {}
		target = _enemy(b,u,target,by_id)
	var i: Dictionary = u.intent
	var aim: Dictionary = by_id.get(i.target,{})
	if i.op in ["focus","follow"] and ((i.target and not aim) or (not i.target and d.camp_hp<=0)):
		Field.assign([u],"hold",pos)
		i = u.intent
	if i.op in ["move","rush","attack_move","retreat","hold","rally"] and u.queue>=8 and pos.distance_to(i.slot)<M.PITCH*1.5:
		for nearby in d.units:
			if nearby.uid!=u.uid and nearby.enemy==u.enemy and M.point(nearby).distance_to(i.slot)<SPACING and (not continuous or inside==(i.slot.x<M.GATE.x)):
				i.slot = pos
				break
	if i.op in ["move","rush","attack_move","retreat"] and pos.distance_to(i.slot)<=ARRIVE and (not continuous or inside==(i.slot.x<M.GATE.x)):
		i.op = "hold"
		i.erase("bell")
	if command:
		return _command_action(b,u,opponents,by_id,pos)
	var goal: Vector2 = i.slot
	if i.op=="attack_move" or (i.op=="attack" and i.group < 0):
		i.heading = pos.direction_to(goal)
	var base := M.GATE if u.enemy else M.CAMP
	if continuous and u.enemy:
		base.y = pos.y
		if i.op=="attack" and (pos.x<720 or u.engaged or u.queue>6 or u.has("waypoint")):
			i.pos = base
			i.slot = base
			goal = base
	if continuous and not u.enemy and i.op in ["move","attack_move","retreat","rally","hold"] and goal.x<M.GATE.x:
		return [u,{},"",goal]
	var building := ""
	var attacking: bool = i.op=="attack" or (i.op=="focus" and i.target==0)
	if attacking and (u.enemy or (d.camp_hp>0 and not d.wave.camp_invulnerable)) and pos.distance_to(base)<=u.reach and (not continuous or M.clear(pos,base)):
		building = "gate" if u.enemy else "camp"
	var dist := pos.distance_to(M.point(target)) if target else INF
	var chase := false
	match i.op:
		"move","retreat":
			target = {}
		"focus":
			target = aim
			chase = not aim.is_empty()
		"follow":
			var behind: Vector2 = -aim.facing if aim.facing!=Vector2.ZERO else Vector2.LEFT
			goal = M.point(aim)+behind*(C.REAR_GAP if u.reach<=C.MELEE else C.SCREEN_GAP)
			if not M.walkable(d.city.field,goal) or (continuous and (goal.x<M.GATE.x)!=(aim.x<M.GATE.x)):
				goal = M.point(aim)
			if dist>u.reach or pos.distance_to(goal)>M.GUARD:
				target = {}
		"rally":
			if dist>u.reach or pos.distance_to(goal)>SPACING:
				target = {}
		"hold":
			chase = target and M.point(target).distance_to(i.pos)<=M.GUARD
			if pos.distance_to(i.pos)>M.GUARD or not chase:
				chase = false
				if dist>u.reach:
					target = {}
		"capture":
			chase = target and dist<=M.GUARD and M.point(target).distance_to(M.ALTAR)<M.POST_RADIUS
			if u.reach>C.MELEE:
				goal += Vector2.RIGHT*C.SCREEN_GAP
		_:
			chase = target and (dist<=maxf(M.SIGHT,u.reach) or (i.op=="attack" and not u.enemy and (d.camp_hp<=0 or d.wave.camp_invulnerable)))
	if target and (chase or dist<=u.reach):
		var victim := M.point(target)
		if not inside and pos.distance_to(victim)<=u.reach and M.clear(pos,victim):
			if target.has("fog_until"):
				b._end_fog(target)
			if u.has("fog_until"):
				b._end_fog(u)
			return [u,target,"",victim]
		if chase and not building:
			goal = victim
			if i.op=="attack_move":
				i.heading = pos.direction_to(victim)
	if building:
		return [u,{},building,base]
	if u.has("cover") and not chase:
		var guard: Dictionary = by_id[u.cover]
		var behind := M.point(guard)+M.point(guard).direction_to(pos)*C.SCREEN_GAP
		if M.legal(behind) and (not continuous or guard.engaged or behind.x<pos.x):
			goal = behind
	if u.enemy:
		var raid := Tactics.flank(d.wave)
		if raid and raid.id==d.batches[u.batch_id].plan_id and d.tick<raid.actual_tick+C.RAID_RALLY:
			goal = pos
	return [u,{},"",goal]


static func _formation(u: Dictionary) -> bool:
	return u.intent.op=="attack_move" or (u.intent.op=="attack" and u.intent.group < 0) \
		or (u.intent.op=="move" and u.intent.group>0 and u.has("retaliate_uid"))


static func _stride(b,u: Dictionary,group: Array,by_id: Dictionary,goal: Vector2) -> float:
	var tick: int = b.d.tick
	if tick<u.root_until or tick<u.get("windup",0) or (u.is_boss and u.kind in C.SLAM_BOSSES and tick>=u.slam_tick-b._warning(u)):
		return 0
	var speed: float = u.speed
	var pos := M.point(u)
	if _formation(u):
		var heading: Vector2 = u.intent.heading
		for v in group:
			if v.uid==u.uid or tick<v.root_until or v.queue>8:
				continue
			var delta := M.point(v)-pos
			if delta.length()>M.SIGHT:
				continue
			var lead := -delta.dot(heading)
			if u.reach>C.MELEE and v.reach<=C.MELEE:
				lead += C.REAR_GAP
			# 开阔地留出前排间距。桥口收回纵深，以原有单列速度会车。
			elif u.reach<=C.MELEE and v.reach>C.MELEE and not M.BRIDGE.grow(M.SIGHT).has_point(pos):
				lead -= C.REAR_GAP
			if lead>SPACING and not v.engaged:
				speed = minf(speed,v.speed*0.65)
			elif lead>=0:
				speed = minf(speed,v.speed)
	elif u.intent.op=="follow" and by_id.has(u.intent.target) and pos.distance_to(goal)<C.SCREEN_GAP:
		speed = minf(speed,by_id[u.intent.target].speed)
	if tick<u.get("horn_until",0):
		speed *= C.LORD_SKILLS.harbinger.speed
	if tick<u.slow_until:
		speed *= O.DEFS.web_silk.speed
	if tick<u.frost_until:
		speed *= O.DEFS.frost_touch.speed
	if tick<u.get("fog_until",0):
		speed *= u.fog_speed
	if u.intent.get("bell",false):
		speed *= R.DEFS.soul_bell.speed
	return speed*C.STEP


static func _route(u: Dictionary, pos: Vector2, goal: Vector2, field := {}) -> Vector2:
	# 仅桥上会车靠右。入口外先排成单列，桥外仍走可见图。
	var bridge := M.BRIDGE
	var east := goal.x>pos.x
	var near := bridge.position.x if east else bridge.end.x
	var far := bridge.end.x if east else bridge.position.x
	var sign_x := 1 if east else -1
	if (goal.x-far)*sign_x>SPACING and (far-pos.x)*sign_x>0 and (near-pos.x)*sign_x<150 \
			and absf(goal.y-bridge.get_center().y)<bridge.size.y and absf(pos.y-bridge.get_center().y)<bridge.size.y:
		var y := bridge.get_center().y+sign_x*M.PITCH*0.55
		var entry := Vector2(near-sign_x*M.PITCH,y)
		var exit := Vector2(far+sign_x*M.PITCH,y)
		if (entry.x-pos.x)*sign_x>1 and M.clear(pos,entry):
			return entry
		if M.clear(pos,exit):
			return exit
	if M.visible(field,pos,goal):
		u.erase("waypoint")
		return goal
	if u.has("waypoint") and pos.distance_to(u.waypoint)>1 and M.visible(field,pos,u.waypoint) and goal.distance_to(u.route_goal)<M.PITCH:
		return u.waypoint
	var path := M.route(field,pos,goal)
	if path.size()<2:
		return pos
	u.route_goal = goal
	u.waypoint = path[1]
	return path[1]


static func _blocker(near: Array, pos: Vector2, next: Vector2) -> Dictionary:
	for v in near:
		var other := M.point(v)
		var foot := Geometry2D.get_closest_point_to_segment(other,pos,next)
		if foot.distance_squared_to(other)<SPACING*SPACING-0.01:
			return v
	return {}


static func _nearby(d: Dictionary, u: Dictionary, pos: Vector2, stride: float, cells: Dictionary) -> Array:
	var near := []
	var radius := SPACING+stride+1
	if cells:
		var bin := floori(pos.x/CELL)
		for k in range(bin-1,bin+2):
			if not cells.has(k):
				continue
			for other: Dictionary in cells[k]:
				if other.uid!=u.uid and pos.distance_squared_to(Vector2(other.x,other.y))<radius*radius:
					near.append(other)
		if near.size()>1:
			near.sort_custom(func(a,b): return a.uid<b.uid)
	else:
		for v in d.units:
			if v.uid!=u.uid and pos.distance_to(M.point(v))<radius:
				near.append(v)
	return near


static func _move(d: Dictionary,u: Dictionary,goal: Vector2,stride: float,cells := {}) -> void:
	var pos := M.point(u)
	if stride<=0 or (pos.distance_to(goal)<1 and (pos.x<M.GATE.x)==(goal.x<M.GATE.x)):
		return
	var field: Dictionary = d.city.field
	if u.has("deployed") and not u.enemy:
		goal = M.approach(pos,goal)
	var waypoint := _route(u,pos,goal,field)
	var direction := pos.direction_to(waypoint)
	if direction==Vector2.ZERO:
		return
	var nearby := _nearby(d,u,pos,stride,cells)
	var side: int = u.get("detour",1)
	var crossing := M.BRIDGE.grow(M.PITCH*1.5).has_point(pos) and absf(direction.x)>0.8
	for turn in TURNS:
		var travel := direction.rotated(turn*side)
		var next := pos+travel*minf(stride,pos.distance_to(waypoint))
		if u.enemy and field.has("wall_x"):
			next.x = maxf(next.x,M.GATE.x+M.RADIUS)
		if (u.enemy and next.x<M.GATE.x) or not M.walkable(field,next) or not M.visible(field,pos,next):
			continue
		if u.has("deployed") and pos.x<M.GATE.x and goal.x<M.GATE.x and next.x>=M.GATE.x:
			continue
		var obstacle := _blocker(nearby,pos,next)
		if obstacle:
			if not turn and obstacle.enemy!=u.enemy and pos.distance_to(M.point(obstacle))>C.MELEE:
				# 不因高速整步会越界而永远停在近战距离之外。
				var step := pos.distance_to(M.point(obstacle))-SPACING
				var stop := pos+direction*step
				if step>0 and not _blocker(nearby,pos,stop):
					u.x = stop.x
					u.y = stop.y
					u.facing = direction
					u.queue += 1
					return
			if crossing and not turn and obstacle.enemy==u.enemy and obstacle.intent.op in ["attack_move","move","rush","retreat"] \
					and obstacle.root_until<=d.tick and absf(waypoint.y-pos.y)<M.RADIUS:
				break
			continue
		if turn!=0:
			u.detour = side if turn>0 else -side
		else:
			u.erase("detour")
		u.x = next.x
		u.y = next.y
		u.facing = travel
		u.queue = 0 if turn==0 else u.queue+1
		return
	u.queue += 1


static func advance(b) -> Dictionary:
	var d: Dictionary = b.d
	var by_id := {}
	var groups := {}
	var teams := [[],[]]
	var cells := {}
	var indexed: bool = d.city.field.has("wall_x") and d.units.size()>=12
	for u in d.units:
		if indexed:
			cells.get_or_add(floori(u.x/CELL),[]).append(u)
		by_id[u.uid] = u
		if not u.has("deployed") or u.x>=M.GATE.x:
			teams[int(u.enemy)].append(u)
		if _formation(u):
			groups.get_or_add(u.intent.group,[]).append(u)
		if u.has("fog_until") and d.tick>=u.fog_until:
			b._end_fog(u)
	var actions := []
	for u in d.units:
		if u.intent.get("joining",false):
			Field.Squads.regroup(b,u,by_id)
		var a := _action(b,u,teams[int(not u.enemy)],by_id)
		# 轻点移动或点杀允许绕路，连续被封住才攻击实际挡路者。
		if not M.command(d.city.field) and (not u.has("deployed") or (u.x>=M.GATE.x and u.intent.pos.x>=M.GATE.x)) and u.queue>=8 and not a[1] and not a[2] and u.intent.op in ["move","focus","retreat"]:
			var block := _nearest(u,teams[int(not u.enemy)])
			if block and M.point(u).distance_to(M.point(block))<=u.reach and M.clear(M.point(u),M.point(block)):
				a[1] = block
				a[3] = M.point(block)
		actions.append(a)
	var damage := {}
	for u in d.units:
		b._effects(u,damage)
		if u.is_boss and u.kind in C.SLAM_BOSSES:
			if d.tick>=u.slam_tick-b._warning(u):
				u.warning = {"pos":M.point(u),"radius":u.get("warned_radius",C.SLAM_RADIUS),"due_tick":u.slam_tick}
			else:
				u.erase("warning")
	for a in actions:
		var u: Dictionary = a[0]
		u.engaged = not a[1].is_empty()
		u.target = a[1].get("uid",-1)
		if u.engaged or a[2]:
			u.facing = M.point(u).direction_to(a[3])
			if d.tick>=u.ready_tick:
				if u.engaged:
					b._strike(u,a[1],damage)
				else:
					b._building_hit(u,a[2])
	var pressing := [false,false]
	var exposed := {}
	for a in actions:
		var u: Dictionary = a[0]
		if not u.engaged and not a[2]:
			_move(d,u,a[3],_stride(b,u,groups.get(u.intent.group,[]),by_id,a[3]),cells)
		if not u.get("deployed",true) and u.x>=M.GATE.x:
			u.deployed = true
		if not u.enemy and (u.x>1300 if u.has("deployed") else M.point(u).distance_to(M.CAMP)<M.SIGHT):
			for row in d.wave.plan:
				if row.actual_tick<0 and not row.cancelled and M.point(u).distance_to(row.pos)<=maxf(u.reach,C.SCREEN_GAP):
					pressing[row.lane] = true
					if u.has("deployed"):
						exposed[row.id] = true
	for side in 2:
		if pressing[side]:
			b._suppress(side,exposed)
	return damage
