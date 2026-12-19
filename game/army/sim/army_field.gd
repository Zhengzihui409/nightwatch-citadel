extends RefCounted
const Squads = preload("res://army/sim/army_squads.gd")
## 规则14的指令、传送与占点。只读报价与提交都重新读取同一份战场。
const M = preload("res://army/data/field_map.gd")
const C = preload("res://army/data/config.gd")
const Supply = preload("res://army/sim/army_supply.gd")
const City = preload("res://army/sim/army_city.gd")
const R = preload("res://army/data/relics.gd")
const Tactics = preload("res://army/sim/army_tactics.gd")


static func preview(b, o: Dictionary) -> Dictionary:
	var d: Dictionary = b.d
	if not d.city.has("field") or d.result:
		return b._reject("当前不能下令")
	var op = o.get("op")
	var command := M.command(d.city.field)
	if command and op in ["rally_point","barrack_pause"]:
		return City.field_preview(d.city,o,d.camp_hp>0 and not d.wave.camp_invulnerable)
	if command and op not in M.COMMAND_ORDERS and op!="skill":
		return b._reject("当前不能下令")
	if str(op).begins_with("team_"):
		return Squads.preview(d.city,o,b)
	if op=="stance":
		return City.field_preview(d.city,o)
	if op=="dispatch":
		return _dispatch(b,o)
	var pos = o.get("pos")
	if op=="skill":
		if not M.legal(pos):
			return b._reject("请选空地")
		var p := Tactics.preview(d,{"pos":pos})
		if not p.ok:
			return b._reject("本波已用" if d.skill.used or d.skill.pending else "范围内没有可用目标")
		p.merge({"reason":"","path":[],"cost":0,"ticks":C.LORD_SKILLS[d.city.lord_id].ticks,
			"radius":M.SKILL_RADIUS,"pos":pos})
		return p
	if (not command and op not in M.ORDERS) or not o.get("ids") is Array:
		return b._reject("请选择部队")
	var ids := []
	var start := Vector2.ZERO
	var target = o.get("target",0)
	if not target is int:
		return b._reject("请重新选择目标")
	var mark := {}
	for u in d.units:
		if u.uid==target:
			mark = u
		if not u.enemy and u.uid in o.ids:
			ids.append(u.uid)
			start += M.point(u)
	if ids.is_empty():
		return b._reject("请选择部队")
	start /= ids.size()
	if op=="focus" and target==0:
		if d.camp_hp<=0 or d.wave.camp_invulnerable:
			return b._reject("无法攻击敌营")
		pos = M.CAMP
	elif op in ["follow","focus"]:
		if not mark or mark.enemy!=(op=="focus") or target in ids:
			return b._reject("请重新选择目标")
		pos = M.point(mark)
	else:
		target = 0
		if command and op=="retreat":
			if pos==null:
				pos = Vector2(12,start.y)
			if not pos is Vector2 or pos.x>=M.GATE.x:
				return b._reject("请选城内空地")
		elif op=="retreat":
			pos = Vector2(12,start.y) if d.city.field.has("wall_x") else M.GATE
		elif op=="hold" and pos==null:
			pos = start
	if op in ["move","rush","attack_move","hold","retreat"] and pos is Vector2:
		pos = M.floor_point(d.city.field,pos)
	if not M.walkable(d.city.field,pos):
		return b._reject("请选空地")
	if not M.walkable(d.city.field,start):
		for u in d.units:
			if u.uid==ids[0]:
				start = M.point(u)
	var path := M.route(d.city.field,start,pos)
	if not path:
		return b._reject("此处无法到达")
	return {"ok":true,"reason":"","ids":ids,"path":path,"pos":pos,"target":target,"cost":0,"ticks":0}


static func issue(b, o: Dictionary) -> Dictionary:
	if b.paused:
		return b._reject("请先继续战斗")
	var p := preview(b,o)
	if not p.ok:
		return p
	var d: Dictionary = b.d
	if o.op in ["rally_point","barrack_pause"]:
		City.apply_factory(d.city,p)
		if o.op=="barrack_pause" and p.paused and d.supply.waiting[1]==p.slot:
			d.supply.waiting[1] = -1
		p.seq = b._record("field",o.duplicate(true))
		return p
	if p.has("team"):
		if p.has("ticket") and o.get("ticket") != p.ticket:
			return b._reject("请重新选择储兵")
		# 允许在首场合版旧局中首次保存编队，不重放生产。
		if not d.supply.has("made"):
			d.supply.made = Squads.ledger(d)
		var previous: Array = b.events
		b.events = d.pending_events
		Squads.apply(d.city,o,p,b)
		b.events = previous
		p.seq = b._record("field",o.duplicate(true))
		return p
	match o.op:
		"stance":
			City.field_issue(d.city,o)
		"skill":
			if not b.issue_skill({"pos":p.pos}):
				return b._reject("无法施放")
			return p
		"dispatch":
			if o.get("ticket")!=d.supply.ticket:
				return b._reject("请重新选择储兵")
			d.supply.ticket += 1
			if p.teleport:
				b._reserve(p)
			else:
				Supply.take(d.city.barracks[p.slot],p.card_id,p.count)
				Supply.march(d,p.slot,p.card_id,p.lane,p.count)
				if o.has("pos"):
					d.supply.marches.back().pos = p.pos
				p.seq = b._record("march",p.duplicate(true))
			return p
	p.seq = b._record("field",o.duplicate(true))
	if o.op!="stance":
		var members := []
		for u in d.units:
			if u.uid in p.ids:
				members.append(u)
		for u in members:
			u.erase("assembly")
		var command := M.command(d.city.field)
		var op: String = "retreat" if command and o.op in ["move","rush"] and p.pos.x<M.GATE.x else o.op
		assign(members,op,p.pos,p.target,p.seq,d.city.field)
		var eligible := op in ["move","rush","focus","retreat"] if command else op in ["move","attack_move","retreat"]
		if eligible and R.has_relic(d.city,"soul_bell") and not d.roguelike.battle_used.has("soul_bell"):
			d.roguelike.battle_used.soul_bell = {"seq":p.seq,"uids":p.ids.duplicate()}
			for u in members:
				u.intent.bell = true
	return p


static func assign(members: Array, op: String, pos: Vector2, target := 0, group := 0, field := {}) -> void:
	var origin := Vector2.ZERO
	var front := 0
	for u in members:
		origin += M.point(u)
		front += int(u.reach<=C.MELEE)
	var heading := (origin/maxi(members.size(),1)).direction_to(pos)
	if heading.is_zero_approx():
		heading = Vector2.RIGHT
	var index := [0,0]
	for u in members:
		var rear := int(u.reach>C.MELEE)
		var size := front if not rear else members.size()-front
		var i: int = index[rear]
		var column := (i%5-(mini(5,size-5*floori(i/5.0))-1)*0.5)*M.PITCH
		var depth := floori(i/5.0)*M.PITCH
		if rear and front:
			depth += C.REAR_GAP+floori((front-1)/5.0)*M.PITCH
		index[rear] += 1
		var slot := pos+heading.orthogonal()*column-heading*depth
		var center := pos
		if field.has("wall_x"):
			if op=="retreat" and not M.command(field):
				center = M.floor_point(field,Vector2(12,u.y))
				slot = center
			if (slot.x<M.GATE.x)!=(center.x<M.GATE.x):
				slot.x = center.x
			if op in ["move","rush","attack_move","hold","retreat","rally"]:
				slot = M.floor_point(field,slot)
		u.intent = {"op":op,"pos":center,"target":target,"group":group,
			"slot":slot if M.walkable(field,slot) else center,"heading":heading}
		u.erase("waypoint")
		u.erase("detour")
		u.queue = 0


static func controlled(d: Dictionary, pos: Vector2) -> bool:
	if not M.legal(pos):
		return false
	if M.GATE.distance_to(pos)<=M.GATE_RADIUS:
		return true
	for p in d.city.field.posts:
		if p.active and pos.distance_to(p.pos)<=p.radius:
			return true
	return false


static func march_ticks(city: Dictionary, id: String, path: Array) -> int:
	var distance := 0.0
	for i in range(1,path.size()):
		distance += path[i-1].distance_to(path[i])
	return ceili(distance/(City.resolve_card(city,city.cards[id]).speed*M.SPEED*C.STEP))


static func _dispatch(b, o: Dictionary) -> Dictionary:
	var d: Dictionary = b.d
	var slot = o.get("slot")
	var id = o.get("card_id")
	var count = o.get("count")
	var teleport = o.get("teleport",false)
	if not slot is int or slot<0 or slot>=d.city.barracks.size() or not count is int or count<1 or not teleport is bool:
		return b._reject("请选择储兵")
	var camp: Dictionary = d.city.barracks[slot]
	if not id is String or camp.stock.get(id,0)-Supply.locked(d,slot,id)<count:
		return b._reject("储兵不足")
	var pos = o.get("pos",null if teleport else camp.pos)
	if not M.walkable(d.city.field,pos):
		return b._reject("请选空地")
	if teleport and not b._open():
		return b._reject("本波已停止传送")
	if teleport and not controlled(d,pos):
		return b._reject("请选城门或我方据点附近")
	if teleport and not b.Combat.landings(d,pos,count):
		return b._reject("落点已被占满")
	var cost: int = count*C.TELEPORT_PER_UNIT if teleport else 0
	if d.city.mana-d.reserved<cost:
		return b._reject("可用灵力不足")
	var base := C.FAR_CHANNEL if teleport and M.GATE.distance_to(pos)>M.GATE_RADIUS else 0
	var lamp: bool = base>0 and R.has_relic(d.city,"lantern_path") and not d.roguelike.battle_used.has("lantern_path")
	var channel := ceili(base*R.DEFS.lantern_path.channel) if lamp else base
	var ticks := channel if teleport else C.COURTYARD_TICKS
	var origin: Vector2 = d.city.field.origins[slot] if d.city.field.has("wall_x") else M.GATE
	var path := [pos] if teleport else M.route(d.city.field,origin,pos)
	if not teleport and d.city.field.has("wall_x"):
		ticks = march_ticks(d.city,id,path)
	return {"ok":true,"reason":"","ids":[],"path":path,
		"cost":cost,"pos":pos,"x":pos.x,"y":pos.y,"lane":int(pos.y>M.GATE.y),"teleport":teleport,
		"count":count,"card_id":id,"slot":slot,"instance_id":camp.instance_id,"ticket":d.supply.ticket,
		"tick":d.tick,"ticks":ticks,"channel_ticks":channel,"base_channel_ticks":base,"lantern_path":lamp,
		"due_tick":d.tick+ticks,"eta_sec":ticks*C.STEP}


static func capture(b, closing := false, damage := {}) -> void:
	var d: Dictionary = b.d
	var command := M.command(d.city.field)
	for p in d.city.field.posts:
		var n := [0,0]
		if not closing:
			for u in d.units:
				if command and u.hp<=damage.get(u.uid,0):
					continue
				if M.point(u).distance_squared_to(p.pos)<=p.radius*p.radius:
					n[int(u.enemy)] += 1
		var side := "enemy" if n[1] else ("ally" if n[0] else "neutral")
		var frozen: bool = n[0]>0 and n[1]>0
		p.contested = frozen or (side!="neutral" and p.owner!="neutral" and p.owner!=side)
		if not frozen:
			if command and (side!=p.claim or side=="neutral" or p.owner==side):
				p.remainder = 0
			if side=="neutral" or p.owner==side:
				p.elapsed = 0
				p.claim = "neutral"
			else:
				if side!=p.claim:
					p.claim = side
					p.elapsed = 0
				var progress := mini(4,1+n[0]+n[1])
				if command and side=="ally" and R.has_relic(d.city,"lantern_path"):
					var bonus: int = p.remainder + progress*R.LANTERN_CAPTURE_BONUS
					progress += floori(bonus/100.0)
					p.remainder = bonus%100
				p.elapsed += progress
				if p.elapsed>=M.CAPTURE*2:
					if command:
						p.remainder = 0
					p.owner = side
					p.claim = "neutral"
					p.elapsed = 0
					p.contested = false
					b._emit("captured",{"id":p.id,"owner":side,"pos":p.pos})
		p.progress = float(p.elapsed)/(M.CAPTURE*2)
		p.active = p.owner=="ally" and not p.contested
		d.report.post_owner = p.owner


static func valid(d: Dictionary) -> bool:
	if not M.valid(d.city) or not d.report.get("gate_hits") is Array or d.report.get("post_owner")!=d.city.field.posts[0].owner:
		return false
	var field: Dictionary = d.city.field
	if field.has("wall_x")!=(d.wave.get("rules_version") in C.WALL_VERSIONS):
		return false
	var command := M.command(field)
	if command!=(d.wave.get("rules_version")==C.COMMAND_RULES):
		return false
	if command and (d.orders or d.supply.ticket or not d.report.get("altar_heals") is int or d.report.altar_heals<0):
		return false
	if field.has("wall_x"):
		var total := 0
		var last_tick := -1
		for hit in d.report.gate_hits:
			if not hit is Dictionary or not M.legal(hit.get("pos")) or not M.legal(hit.get("from")) or hit.pos!=Vector2(M.GATE.x,hit.from.y) \
					or not hit.get("tick") is int or hit.tick<last_tick or hit.tick<0 or hit.tick>=d.tick or not hit.get("amount") is int or hit.amount<0:
				return false
			last_tick = hit.tick
			total += hit.amount
		if not d.report.get("gate_damage_by_lane") is Array or d.report.gate_damage_by_lane.size()!=2 \
				or not d.report.gate_damage_by_lane[0] is int or not d.report.gate_damage_by_lane[1] is int \
				or total!=d.report.gate_damage_by_lane[0]+d.report.gate_damage_by_lane[1]:
			return false
	var seen := {}
	var tickets := {}
	if not d.get("uid") is int:
		return false
	for u in d.units:
		if not u is Dictionary or not u.get("uid") is int or u.uid<1 or u.uid>d.uid or seen.has(u.uid) or not u.get("x") is float or not u.get("y") is float \
				or not M.walkable(field,M.point(u)) or not u.get("facing") is Vector2 or not u.get("team") is int or not u.get("intent") is Dictionary:
			return false
		if field.has("wall_x"):
			if not u.get("age") is int or not u.get("enemy") is bool or not u.get("deployed") is bool or (not u.deployed and (u.x>=M.GATE.x or u.age!=0)) or (u.enemy and (u.x<M.GATE.x or u.get("task") not in ["press","flank"])):
				return false
			if u.has("assembly") and (u.assembly not in ["walking","ready"] or u.deployed or not u.team or u.intent.get("op")!="rally"):
				return false
			if u.has("waypoint") and (not M.walkable(field,u.waypoint) or not M.walkable(field,u.get("route_goal"))):
				return false
			if not u.get("parent_uid") is int or not u.get("batch_id") is int or not d.get("batches") is Array or u.batch_id<0 or u.batch_id>=d.batches.size() or not d.batches[u.batch_id] is Dictionary:
				return false
			if u.enemy and u.parent_uid<0:
				var plan_id: int = d.batches[u.batch_id].get("plan_id",-1)
				if plan_id>=0 and (plan_id>=d.wave.plan.size() or not d.wave.plan[plan_id] is Dictionary or d.wave.plan[plan_id].get("task")!=u.task):
					return false
			if u.enemy and (u.intent.get("op") not in ["attack","capture"]):
				return false
		elif u.has("deployed") or u.has("assembly"):
			return false
		seen[u.uid] = true
		var i: Dictionary = u.intent
		if not i.get("group") is int or not i.get("heading") is Vector2 or not M.walkable(field,i.get("pos")) or not M.walkable(field,i.get("slot")) or not i.get("target") is int:
			return false
		if command and not u.enemy:
			if i.get("op") not in M.COMMAND_ORDERS or u.team or u.has("assembly") or i.target<0 or i.target>d.uid:
				return false
			if not u.get("retaliate_uid") is int or u.retaliate_uid < -1 or u.retaliate_uid>d.uid or u.retaliate_uid in [0,u.uid] \
					or not u.get("retaliate_until") is int or not u.get("retaliate_switch") is int \
					or u.retaliate_switch<0 or u.retaliate_until<u.retaliate_switch or u.retaliate_until>d.tick+C.RETALIATE_TICKS:
				return false
		elif i.get("op") not in M.ORDERS and i.get("op") not in ["attack","rally","capture"]:
			return false
	for row in d.supply.marches:
		if row.has("pos") and not M.walkable(field,row.pos):
			return false
	for order in d.orders:
		if not M.legal(order.get("pos")) or order.pos.x!=order.x or order.pos.y!=order.get("y") \
				or not order.get("ticket") is int or order.ticket>=d.supply.ticket or order.ticket<0 or tickets.has(order.ticket) \
				or not order.get("tick") is int or order.tick>d.tick or order.get("channel_ticks") not in [0,C.FAR_CHANNEL,ceili(C.FAR_CHANNEL*R.DEFS.lantern_path.channel)] \
				or order.due_tick!=order.tick+order.channel_ticks:
			return false
		tickets[order.ticket] = true
	if not Squads.valid_battle(d):
		return false
	for row in d.wave.plan:
		if field.has("wall_x") and (not row is Dictionary or row.get("task") not in ["press","flank"] or not row.get("route") is Array or row.route.size()<2 or row.route[0]!=row.get("pos")):
			return false
		if not row is Dictionary or row.get("post") not in [0,1] or not M.legal(row.get("pos")):
			return false
	return true
