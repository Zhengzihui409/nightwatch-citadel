extends RefCounted
const Squads = preload("res://army/sim/army_squads.gd")
## 规则14。逻辑像素、模拟步。建筑与出生口使用同一份世界坐标。
const C = preload("res://army/data/config.gd")
const BOUNDS := Rect2(0,0,2000,1250)
const GATE := Vector2(80,625)
const CAMP := Vector2(1920,625)
const WATCH := Vector2(302,625)
const ALTAR := Vector2(985,940)
const WALLS := [Rect2(745,245,125,290),Rect2(1230,770,210,125),
	Rect2(1450,170,155,135),Rect2(1450,395,155,105)]
const BRIDGE := Rect2(1450,305,155,90)
const RADIUS := 14.0
const PITCH := 34.0
const SPEED := 2.25
const RANGED := 1.45
const SIGHT := 335.0
const GUARD := 260.0
const GATE_RADIUS := 230.0
const POST_RADIUS := 140.0
const CAPTURE := 5*C.TICK_HZ
const GATHER := 5*C.TICK_HZ
const SKILL_RADIUS := 172.0
const SIDES := ["ally","enemy","neutral"]
const BEHAVIORS := ["attack","defend","rally"]
const ORDERS := ["move","attack_move","focus","follow","retreat","hold"]
const COMMAND_ORDERS := ["move","rush","focus","retreat","hold"]


const YARD := Rect2(-820,0,900,1250)
const EXITS := [Vector2(1812,102),Vector2(1808,625),Vector2(1770,1118)]
# Citadel 锚点移到 y=625 的战场坐标。空地基也保留占位，施工不会压住士兵。
const SITES := [Vector2(-540,526),Vector2(-656,713),Vector2(-243,528),Vector2(-195,714),
	Vector2(-391,525),Vector2(-505,713),Vector2(-349,712)]
static var _corners := []
static var _links := []


static func _origins(city: Dictionary) -> Array:
	var result := []
	for b in city.barracks:
		var plot: int = city.plots.find(b.instance_id)
		var index := 4+plot if plot>=0 else (2 if b.instance_id=="barrack_0" else 3)
		result.append(SITES[index]+Vector2(0,36))
	return result


static func _city_map(city: Dictionary) -> Dictionary:
	var homes := []
	for p in SITES:
		homes.append(Rect2(p-Vector2(52,68),Vector2(104,68)))
	return {"wall_x":GATE.x,"yard":YARD,"home_obstacles":homes,"exits":EXITS.duplicate(),
		"origins":_origins(city)}


static func walkable(field: Dictionary, p: Variant) -> bool:
	if not p is Vector2 or not p.is_finite():
		return false
	if p.x>=GATE.x:
		return legal(p)
	if not field.has("wall_x") or p.x<YARD.position.x+RADIUS or p.y<RADIUS or p.y>YARD.end.y-RADIUS:
		return false
	for r: Rect2 in field.home_obstacles:
		if r.grow(RADIUS).has_point(p):
			return false
	return true


# Never assign a final stop on the stone footprint. Transit beneath the
# parapet is still available at every Y for the owner's army.
static func floor_point(field: Dictionary, at: Vector2) -> Vector2:
	if not field.has("wall_x") or not at.is_finite():
		return at
	var inner := -18.0 if absf(at.y-GATE.y)>175.0 else -99.0
	if at.x<GATE.x:
		return Vector2(minf(at.x,inner),at.y)
	return Vector2(maxf(at.x,GATE.x+RADIUS),at.y)


static func visible(field: Dictionary, a: Vector2, b: Vector2) -> bool:
	if maxf(a.x,b.x)>720 and not clear(a,b):
		return false
	if minf(a.x,b.x)<-100 and field.has("wall_x"):
		return _segment(a,b,field.home_obstacles)
	return true


# 两侧固定障碍只连一次边。每次改令只搜索可见角点，不把临时单位写入地图。
static func _graph(field: Dictionary) -> void:
	for wall: Rect2 in WALLS+field.home_obstacles:
		var r := wall.grow(RADIUS+2)
		for p in [r.position,r.end,Vector2(r.position.x,r.end.y),Vector2(r.end.x,r.position.y)]:
			if walkable(field,p):
				_corners.append(p)
	for a: Vector2 in _corners:
		var edges := {}
		for j in _corners.size():
			var b: Vector2 = _corners[j]
			if a!=b and visible(field,a,b):
				edges[j] = a.distance_to(b)
		_links.append(edges)


# 先在墙内向目标纵深靠拢，回城先离开战斗。预览和逐步行走使用同一转向点。
static func approach(a: Vector2, b: Vector2) -> Vector2:
	if a.x<GATE.x and b.x>=GATE.x and absf(b.y-a.y)>PITCH:
		return Vector2(-46,b.y)
	if a.x>=GATE.x and b.x<GATE.x:
		return Vector2(-46,a.y)
	return b


static func route(field: Dictionary, a: Vector2, b: Vector2) -> Array:
	if not field.has("wall_x"):
		return path(a,b)
	var via := approach(a,b)
	var result := _route_leg(field,a,via)
	if via!=b and result:
		var tail := _route_leg(field,via,b)
		if not tail:
			return []
		result.append_array(tail.slice(1))
	return result


static func _route_leg(field: Dictionary, a: Vector2, b: Vector2) -> Array:
	if not walkable(field,a) or not walkable(field,b):
		return []
	if visible(field,a,b):
		return [a,b]
	if not _corners:
		_graph(field)
	var pending := {}
	var prev := {}
	var costs := {}
	for j in _corners.size():
		var p: Vector2 = _corners[j]
		if visible(field,a,p):
			costs[j] = a.distance_to(p)
			pending[j] = costs[j]+p.distance_to(b)
			prev[j] = -1
	while pending:
		var i := -1
		for k in pending:
			if i<0 or pending[k]<pending[i]:
				i = k
		pending.erase(i)
		if visible(field,_corners[i],b):
			var result := [b]
			while i>=0:
				result.push_front(_corners[i])
				i = prev[i]
			result.push_front(a)
			return result
		for j in _links[i]:
			var cost: float = costs[i]+_links[i][j]
			if cost<costs.get(j,INF):
				costs[j] = cost
				prev[j] = i
				pending[j] = cost+_corners[j].distance_to(b)
	return []


static func layout(teams := []) -> Dictionary:
	return {"bounds":BOUNDS,"gate":GATE,"camp":CAMP,"gate_radius":GATE_RADIUS,
		"obstacles":WALLS.duplicate(),"threats":[],"teams":teams,
		"posts":[{"id":1,"pos":ALTAR,"radius":POST_RADIUS,"owner":"neutral",
		"claim":"neutral","elapsed":0,"progress":0.0,"contested":false,"active":false}]}


static func command(field: Variant) -> bool:
	return field is Dictionary and field.get("rules_version")==C.COMMAND_RULES


static func defaults(city: Dictionary) -> void:
	if city.field.has("wall_x"):
		city.field.origins = _origins(city)
	if command(city.field):
		city.mana_floor = 0
	for b in city.barracks:
		b.get_or_add("behavior","defend")
		b.get_or_add("pos",WATCH)
		if command(city.field):
			b.get_or_add("rally_target",-1)
			b.priority = 1
			b.policy = "stop" if b.get("policy")=="stop" else "advance"


static func migrate(city: Dictionary, rules := C.FIELD_RULES) -> void:
	var previous: Dictionary = city.get("field",{})
	city.field = layout(previous.get("teams",[]))
	if rules in C.WALL_VERSIONS:
		city.field.merge(_city_map(city))
	city.field.next_team = previous.get("next_team",1)
	if rules==C.COMMAND_RULES:
		city.field.rules_version = rules
		city.field.teams = []
		city.field.posts[0].remainder = 0
	else:
		for b in city.barracks:
			b.pos = CAMP if b.get("behavior")=="attack" else WATCH
	defaults(city)


# 仅给既有批次分配入口和任务，不再抽兵，不改批次时间或威胁预算。
static func _fronts(w: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([w.enemy_seed,w.node_id,"wall"])
	var north: bool = w.node_id=="n1a" or (w.node_id!="n1b" and rng.randi_range(0,1)==0)
	var flank: int = 0 if north else 2
	var offset := rng.randf_range(-52,52)
	var post_count := 0
	for row in w.plan:
		var side: bool = row.id%3==1
		if w.wave_index==3 and w.node_id=="n1a":
			side = row.kind=="wolf" and (row.id==0 or row.id%3==0)
		if w.template_id=="feint_strike" and w.wave_index!=3:
			side = row.lane!=w.plan[0].lane
		if row.kind.begins_with("boss_"):
			side = false
		row.post = int(w.stage_wave>1 and post_count<2 and not row.kind.begins_with("boss_") and (not north or not side))
		post_count += row.post
		row.task = "flank" if side else "press"
		row.pos = EXITS[flank if side else 1]+Vector2(0,rng.randf_range(-28,28))
		var y: float = clampf(row.pos.y+offset,58,1192)
		var dest := ALTAR if row.post else Vector2(GATE.x,y)
		# 侦察与实战共用同一条起始路线。接敌或绕障后就地重新投影墙面。
		row.route = path(row.pos,dest)


# 锁定侦察表，不消耗额外随机数，不增减原预算。第二波开始首两批普通兵走侧翼。
static func plan(w: Dictionary) -> void:
	if w.get("rules_version") in C.WALL_VERSIONS:
		_fronts(w)
		# 旧 lane 仅保留原预算、统计和压制上限，不再代表地图方位。
		var lead := "中部" if w.wave_type=="boss_hunt" or w.plan[0].task=="press" else ("北侧" if w.plan[0].pos.y<GATE.y else "南侧")
		w.scout = w.scout.replace("上路第","第").replace("下路第","第").replace("上路",lead).replace("下路",lead)
		w.name = w.name.replace("双路","两翼")
		w.scout = w.scout.replace("两路","两翼").replace("双路","两翼")
		return
	var flank := 0
	for row in w.plan:
		var side := -1 if row.lane==0 else 1
		row.pos = CAMP + Vector2(-112,side*(84+row.id%3*47))
		row.post = 0
		if w.stage_wave>1 and flank<2 and not row.kind.begins_with("boss_"):
			row.post = 1
			flank += 1
	w.name = w.name.replace("双路","两翼")
	w.scout = w.scout.replace("上路","北侧").replace("下路","南侧").replace("两路","两翼").replace("双路","两翼")


static func forecast(city: Dictionary, wave: Dictionary) -> void:
	city.field.threats = []
	for row in wave.plan:
		if row.post:
			city.field.threats.append({"pos":ALTAR,"from":row.pos,"kind":row.kind,
				"count":row.count,"tick":row.plan_tick,"post":row.post})


static func point(u: Dictionary) -> Vector2:
	return Vector2(u.x,u.y)


static func reach(base: float) -> float:
	return base*RANGED if base>C.MELEE else base


static func legal(p: Variant) -> bool:
	if not p is Vector2 or not p.is_finite() or p.x<GATE.x or p.x>CAMP.x or p.y<RADIUS or p.y>BOUNDS.end.y-RADIUS:
		return false
	for wall: Rect2 in WALLS:
		if wall.grow(RADIUS).has_point(p):
			return false
	return true


static func clear(a: Vector2, b: Vector2) -> bool:
	return _segment(a,b,WALLS)


static func _segment(a: Vector2, b: Vector2, boxes: Array) -> bool:
	var half := (b-a)*0.5
	var span := half.abs()
	var center := (a+b)*0.5
	for wall: Rect2 in boxes:
		var gap := center-wall.get_center()
		var ext := wall.size*0.5+Vector2.ONE*(RADIUS-0.01)
		if absf(gap.x)>ext.x+span.x or absf(gap.y)>ext.y+span.y:
			continue
		if absf(gap.cross(half))<=ext.x*span.y+ext.y*span.x:
			return false
	return true


# 断墙和岩石的扩张角点构成小型可见图。直线畅通时不建图。
static func path(a: Vector2, b: Vector2) -> Array:
	if clear(a,b):
		return [a,b]
	var nodes := [a,b]
	for wall: Rect2 in WALLS:
		var r := wall.grow(RADIUS+2)
		nodes.append_array([r.position,r.end,Vector2(r.position.x,r.end.y),Vector2(r.end.x,r.position.y)])
	var pending := {0:0.0}
	var done := {}
	var prev := {}
	while pending:
		var i := -1
		for k in pending:
			if i<0 or pending[k]<pending[i]:
				i = k
		if i==1:
			var result := [b]
			while i:
				i = prev[i]
				result.push_front(nodes[i])
			return result
		var cost: float = pending[i]
		done[i] = true
		pending.erase(i)
		for j in nodes.size():
			if done.has(j):
				continue
			var distance: float = cost+nodes[i].distance_to(nodes[j])
			if distance<pending.get(j,INF) and clear(nodes[i],nodes[j]):
				pending[j] = distance
				prev[j] = i
	return []


static func valid(city: Dictionary) -> bool:
	var f = city.get("field")
	var base := layout()
	if not f is Dictionary or not f.get("posts") is Array or f.posts.size()!=1 or not f.get("teams") is Array or not f.get("threats") is Array:
		return false
	if not Squads.valid(city):
		return false
	for key in ["bounds","gate","camp","gate_radius","obstacles"]:
		if f.get(key)!=base[key]:
			return false
	if not f.has("wall_x") and (f.has("origins") or f.has("exits") or f.has("yard") or f.has("home_obstacles")):
		return false
	if f.has("wall_x"):
		var fixed := _city_map(city)
		for key in fixed:
			if f.get(key)!=fixed[key]:
				return false
	var p = f.posts[0]
	if not p is Dictionary or p.get("id")!=1 or p.get("pos")!=ALTAR or p.get("radius")!=POST_RADIUS \
			or p.get("owner") not in SIDES or p.get("claim") not in SIDES or not p.get("elapsed") is int \
			or p.elapsed<0 or p.elapsed>=CAPTURE*2 or p.get("progress")!=float(p.elapsed)/(CAPTURE*2) \
			or not p.get("contested") is bool or not p.get("active") is bool:
		return false
	if p.active!=(p.owner=="ally" and not p.contested) or (p.elapsed==0)!=(p.claim=="neutral"):
		return false
	if command(f) and (f.teams or not p.get("remainder") is int or p.remainder<0 or p.remainder>=100 or (p.elapsed==0 and p.remainder)):
		return false
	if city.phase!="battle" and (p.elapsed or p.contested):
		return false
	for b in city.barracks:
		if b.get("behavior") not in BEHAVIORS or not walkable(f,b.get("pos")):
			return false
		if command(f) and (not b.get("rally_target") is int or b.rally_target not in [-1,0] or (b.rally_target==0 and b.pos!=CAMP)):
			return false
	return true
