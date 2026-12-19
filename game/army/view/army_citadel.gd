extends RefCounted
## Coordinates refer to the open cobbled areas of the courtyard, in the
## same world frame as marching troops. The hearth is not a production timer.
const C = preload("res://army/data/config.gd")
const Landscape = preload("res://army/view/army_landscape.gd")
const City = preload("res://army/sim/army_city.gd")
const Actors = preload("res://army/view/army_actors.gd")
const ArmyTheme = preload("res://army/view/army_theme.gd")
const Ink = preload("res://army/view/army_ink.gd")
const FLAME = preload("res://art/ember.svg")
const KINDS := ["hall","workshop","barrack","mine","altar","morgue","furnace"]
const FIXED := {"hall":Vector2(-540,251),"workshop":Vector2(-656,438),
	"barrack_0":Vector2(-243,253),"barrack_1":Vector2(-195,439)}
const PLOTS := [Vector2(-391,250),Vector2(-505,438),Vector2(-349,437)]
const GOLD := Color("ffda91")
const ICE := Color("a1e0eb")
const NIGHT := Color("0f192b")
const SLATE := Color("505766")
const RIM := Color("ab9e89")
const EMPTY := Color("8593a8a8")
const ROWS := [282.0,484.0]
const ALLEY := -427.0
const CROSS := -183.0
const ARCH := Vector2(C.GATE_X,350)
const SPACING := 38.0
const INNER_X := -14.0
const PATHS := [[Vector2(-621,ROWS[0]),Vector2(CROSS,ROWS[0])],
	[Vector2(-590,ROWS[1]),Vector2(-122,ROWS[1])],
	[Vector2(ALLEY,ROWS[0]),Vector2(ALLEY,ROWS[1])]]
const FLARE_SECONDS := 1.52
var furnace_flare := 0.0
var plot_light := [0.0,0.0,0.0]
var residents := []
var work_site := Vector2.INF
var work_left := 0.0
var routes := {}


# Each site retains its own paint order. A lower roof may cover a higher
# doorstep, so never sort the whole town by texture.
class Site extends Node2D:
	var masonry := Node2D.new()
	var lamps := Node2D.new()
	var badges := Node2D.new()
	var effects := Node2D.new()
	var foundation := []
	var portrait := []
	var place: Dictionary
	var building: Dictionary
	var camp: Dictionary
	var variants: Dictionary
	var time: float
	var selected: bool
	var point: Vector2
	var town

	func _init() -> void:
		show_behind_parent = true
		hide()
		add_child(masonry)
		add_child(lamps)
		add_child(badges)
		add_child(effects)
		masonry.draw.connect(func(): town._base(masonry,point,place,building))
		lamps.draw.connect(func(): town._lamps(lamps,point,place,building,camp,time))
		badges.draw.connect(func():
			if camp and camp.get("card",{}):
				town._portraits(badges,point,camp,variants))
		effects.draw.connect(func(): town._effects(effects,point,place,building,time,selected))

	func sync(city, at: Vector2, site: Dictionary, house: Dictionary, barrack: Dictionary,
			choices: Dictionary, clock: float, chosen: bool) -> void:
		town = city
		point = at
		place = site
		building = house
		camp = barrack
		variants = choices
		time = clock
		selected = chosen
		var kind: String = place.get("kind","")
		var next := [kind,building.get("level",1),point,building.get("damaged",false),
			building.get("destroyed",false),town.plot_light[place.plot] if not kind else 0.]
		if next!=foundation:
			foundation = next
			masonry.queue_redraw()
		var icon := [point,camp.get("card",{}),camp.get("pending_card",{}),
			camp.get("lane",0),camp.get("progress",0.),variants] if camp else []
		if icon!=portrait:
			portrait = icon.duplicate(true)
			badges.queue_redraw()
		lamps.queue_redraw()
		effects.queue_redraw()
		show()


func _init() -> void:
	for i in PATHS.size():
		var path: Array = PATHS[i]
		residents.append({"kind":"cart_skeleton" if i == 1 else "ghost",
			"p":path[0].lerp(path[1],[0.28,0.66,0.53][i]),"out":i != 1,"mood":"idle","clock":i*0.76})


func busy(point: Vector2) -> void:
	if point.is_finite():
		work_site = point
		work_left = 3.2


func flare_furnace() -> void:
	furnace_flare = FLARE_SECONDS


static func _row(spot: Vector2) -> float:
	return ROWS[0] if spot.y < 350 else ROWS[1]


static func _walk(p: Vector2, target: Vector2, stride: float) -> Vector2:
	# Turn through the nearest cross street, never diagonally through a house.
	if p.y > ROWS[1]:
		p = p.move_toward(Vector2(p.x,ROWS[1]),stride)
		return p
	if p.y != target.y:
		if p.y in ROWS:
			var junction := ALLEY
			for x in [-626.0,CROSS]:
				if absf(p.x-x)+absf(target.x-x) < absf(p.x-junction)+absf(target.x-junction):
					junction = x
			if p.x != junction:
				return p.move_toward(Vector2(junction,p.y),stride)
		return p.move_toward(Vector2(p.x,target.y),stride)
	return p.move_toward(target,stride)


func update(delta: float, danger: bool, selected := -1, blood_moon := false) -> void:
	furnace_flare = maxf(0,furnace_flare-delta)
	for i in plot_light.size():
		plot_light[i] = move_toward(plot_light[i],float(i == selected),delta*5)
	work_left = maxf(0,work_left-delta)
	for i in residents.size():
		var actor: Dictionary = residents[i]
		if blood_moon:
			# Hold the exact street position and stride, including a cart
			# already turning away from the gate when the monarch arrives.
			actor.mood = "moon"
			actor.out = true
			continue
		actor.clock += delta
		if danger:
			actor.mood = "alert"
			actor.out = true
			if actor.kind == "cart_skeleton":
				var edge: float = ROWS[0]-24 if actor.p.y <= ROWS[0] else ROWS[1]+38
				actor.p.y = move_toward(actor.p.y,edge,delta*164)
			continue
		var target: Vector2 = PATHS[i][int(actor.out)]
		actor.mood = "idle"
		var speed := 30.0+i*3
		if work_left > 0:
			actor.mood = "busy"
			target = Vector2(work_site.x+(i-1)*42,_row(work_site))
			speed = 253
			actor.out = (work_site.x if actor.p == target else target.x) >= actor.p.x
		if actor.p.y < ROWS[0]:
			actor.p.y = move_toward(actor.p.y,ROWS[0],speed*delta)
		else:
			actor.p = _walk(actor.p,target,speed*delta)
		if actor.p == target and work_left == 0:
			actor.out = not actor.out


static func anchor(key: String, city: Dictionary) -> Vector2:
	if key in FIXED:
		return FIXED[key]
	for i in city.plots.size():
		if key == "plot_%d" % i or (key != "" and city.plots[i] == key):
			return PLOTS[i]
	return Vector2.INF


static func slots(city: Dictionary) -> Array:
	var places := []
	for id in FIXED:
		if id in city.buildings:
			places.append(_building(city,id))
	for i in city.plots.size():
		var id: String = city.plots[i]
		if id.is_empty():
			places.append({"type":"plot","plot":i})
		elif id in city.buildings:
			places.append(_building(city,id))
	return places


static func _display_sites(city: Dictionary) -> Array:
	# Allocation follows plot order, independent of painter's order or clipping.
	var count: int = city.get("morgue",[]).size()
	var places := slots(city)
	for place in places:
		place.spot = anchor(key_of(place),city)
		if place.get("kind") == "morgue":
			place.occupied = mini(count,city.buildings[place.id].capacity)
			count -= place.occupied
	places.sort_custom(func(a,b): return a.spot.y < b.spot.y)
	return places


static func _building(city: Dictionary, id: String) -> Dictionary:
	var b: Dictionary = city.buildings[id]
	var slot := -1
	if b.kind == "barrack":
		for i in city.barracks.size():
			if city.barracks[i].instance_id == id:
				slot = i
				break
	return {"type":"building","id":id,"kind":b.kind,"plot":b.plot_index,"slot":slot}


static func key_of(place: Dictionary) -> String:
	return place.get("id","plot_%d" % place.plot)


static func footprint(kind: String) -> Rect2:
	match kind:
		"hall": return Rect2(-88,-170,176,184)
		"workshop": return Rect2(-83,-125,166,142)
		"": return Rect2(-74,-67,148,88)
		_: return Rect2(-73,-127,146,147)


static func _approach(row: float) -> PackedVector2Array:
	# Follow the foot of the painted wall, then meet the existing cobbles
	# just before the gate. No road is laid across the vertical stone face.
	var path := PackedVector2Array([Vector2(CROSS,row)])
	if row == ROWS[0]:
		path.append_array([Vector2(-142,326),Vector2(-93,378)])
	else:
		path.append_array([Vector2(-122,474),Vector2(-86,426)])
	path.append_array([Vector2(-51,400),Vector2(-24,377),Vector2(0,ARCH.y),ARCH])
	return path


static func road_segments() -> Array:
	var roads := []
	for y in ROWS:
		roads.append([Vector2(-656,y),Vector2(CROSS,y)])
		var path := _approach(y)
		for j in range(1,path.size()):
			roads.append([path[j-1],path[j]])
	for x in [-626,ALLEY]:
		roads.append([Vector2(x,ROWS[0]),Vector2(x,ROWS[1])])
	for spot in FIXED.values()+PLOTS:
		roads.append([spot,Vector2(spot.x,_row(spot))])
	return roads


static func _roads(xf: Transform2D) -> Array:
	var roads := []
	var scale := Landscape.city_scale(xf)
	for segment in road_segments():
		var a: Vector2 = xf*segment[0]
		var b: Vector2 = xf*segment[1]
		var spur: bool = segment[0] in FIXED.values() or segment[0] in PLOTS
		roads.append([a,b,(15 if spur else 22)*scale])
	return roads


# Signed distance to the union, so a crossroad has exactly the same wash
# as a straight run. All strips and stones share this single coverage mask.
static func _road_edge(roads: Array, p: Vector2) -> float:
	var edge := INF
	for road in roads:
		var nearest := Geometry2D.get_closest_point_to_segment(p,road[0],road[1])
		edge = minf(edge,p.distance_to(nearest)-road[2])
	return edge


static func _wash(edge: float, p: Vector2) -> Color:
	var wear := sin(p.x*0.036+p.y*0.16)*2+cos(p.y*0.063-p.x*0.074)*2
	var moss := smoothstep(-6,5,edge+wear)
	var color := Color("695e52").lerp(Color("646044"),moss)
	color.a = 0.32*(1.0-smoothstep(-5,15,edge+wear))*smoothstep(0,124,-p.x)
	return color


static func street(c: Node2D, xf: Transform2D) -> void:
	# Retained, just once per projection. Shared vertices feather the bed
	# into soil without a second translucent stroke through a junction.
	var roads := _roads(xf)
	var s := Landscape.city_scale(xf)
	var top := (xf*Vector2(0,ROWS[0])).y-74*s
	var prev := PackedColorArray()
	for row in 43:
		var colors := PackedColorArray()
		var y := top+row*8*s
		for col in 102:
			var p := Vector2((col-101)*11*s,y)
			var color := _wash(_road_edge(roads,p)/s,p/s)
			colors.append(color)
			if row == 0 or col == 0 or (color.a+prev[col].a+prev[col-1].a+colors[col-1].a) == 0:
				continue
			c.draw_primitive([p-Vector2(11,8)*s,p-Vector2(0,8)*s,p,p-Vector2(11,0)*s],
				[prev[col-1],prev[col],color,colors[col-1]],[])
		prev = colors
	# One staggered lattice across all branches, including both T junctions.
	for row in 33:
		for col in 48:
			var seed := sin(col*6.71+row*13.4)
			var q := Vector2((col-48)*23+10*(row%2)+seed,top/s+row*10)*s
			var fade := smoothstep(0,96,-q.x/s)*(1-smoothstep(-8,3,_road_edge(roads,q)/s))
			if fade <= 0.01:
				continue
			var d := Vector2(20+seed,0.8*seed)*s
			var h := Vector2(seed*1.8,8+seed*0.7)*s
			var light := Color("e6cfaa",(0.10+0.05*seed)*fade)
			var dark := Color("40394a",(0.14-0.05*seed)*fade)
			c.draw_primitive([q,q+d,q+d+h,q+h-d*0.04],[light,light,dark,dark],[])
			if seed > 0.78:
				Ink.line(c,q+d*0.16,q+d*0.75,Color("f1cd95",0.22*fade),1.15*s,true)


static func _grounding(c: Node2D, p: Vector2, kind: String, level: int) -> void:
	var width := (76.0 if kind in ["hall","workshop"] else 61.0)*(0.94+level*0.045)
	# A broken contact beneath the near stones and a longer cool shadow
	# carried to the left. Feather all four sides into the original paper.
	for i in 2:
		var center := p+Vector2(-17,2) if i == 0 else p+Vector2(-5,-4)
		var size := Vector2(width*(1.24 if i == 0 else 1.04),24 if i == 0 else 15)
		var ink := Color("292633",0.14 if i == 0 else 0.22)
		var clear := Color(ink,0)
		var last := Vector2.RIGHT*size
		for j in range(1,17):
			var edge := Vector2.from_angle(TAU*j/16)*size
			edge.x -= edge.y*0.72
			edge.y *= 1+0.11*sin(j*3.7+width)
			c.draw_primitive([center,center+last*0.54,center+edge*0.54,center],[ink],[])
			c.draw_primitive([center+last*0.54,center+last,center+edge,center+edge*0.54],
				[ink,clear,clear,ink],[])
			last = edge
	var door := p+Vector2({"hall":23,"workshop":-28,"barrack":-21,"mine":-9}.get(kind,0),-8)
	for i in 3:
		var a := door.lerp(p+Vector2(0,17),float(i)/2)-Vector2(12+i*2,0)
		var b := a+Vector2(24+i*4,-1)
		var step := Vector2(-2,7)
		c.draw_primitive([a,b,b+step,a+step],[Color("bc9977a1"),Color("c6ad8e99"),
			Color("71675d82"),Color("75675874")],[])
		Ink.line(c,a,b,Color("edcd9e80"),1.2,true)
	if level >= 3:
		for side in [-1,1]:
			for j in 2:
				var a := p+Vector2(side*(width*0.61+j*13),2-j*4)
				var b := a+Vector2(side*11,-3)
				Ink.line(c,a,b,Color("b2a995b0"),5,true)
				Ink.line(c,a+Vector2.UP*2,b+Vector2.UP*2,Color("e2d3b79e"),1.2,true)


static func facade(c: CanvasItem, p: Vector2, kind: String, level: int, light := 0.0) -> void:
	var id := kind if kind != "" else "empty"
	var aspect: float = ArmyTheme.CELLS.buildings_wc[id][0].size.aspect()
	var h := {"hall":170.0,"workshop":126.0,"barrack":125.0,"empty":83.0}.get(id,123.0) as float
	h *= 0.94+level*0.045
	var w := h*aspect
	var tint := EMPTY.lerp(Color.WHITE,smoothstep(0,1,light)) if kind == "" else Color.WHITE
	ArmyTheme._cell(c,"buildings_wc",id,Rect2(p-Vector2(w*0.5,h),Vector2(w,h)),tint)


static func draw_building_icon(canvas: CanvasItem, kind: String, level: int, rect: Rect2) -> void:
	if kind in KINDS and rect.has_area():
		ArmyTheme.draw_building_wc(canvas,kind,rect.grow(-minf(rect.size.x,rect.size.y)*(3-level)*0.022))


static func _ring(c: Node2D, p: Vector2, radius: float, tint: Color, spin: float) -> void:
	c.draw_set_transform(p,0,Vector2(1,0.32))
	for i in 4:
		var a := spin+i*PI/2
		Ink.arc(c,Vector2.ZERO,radius,a+0.12,a+1.45,17,tint,2.4,true)
		var d := Vector2.from_angle(a)
		Ink.line(c,d*(radius-5),d*(radius+5),tint,3,true)
	c.draw_set_transform(Vector2.ZERO)


static func _rank(c: Node2D, p: Vector2, level: int) -> void:
	for i in level:
		var v := p+Vector2((i-(level-1)*0.5)*11,0)
		var pts := [v+Vector2(-4,0),v+Vector2(0,-5),v+Vector2(4,0),v+Vector2(0,5)]
		Ink.fill(c,pts,GOLD)
		Ink.polyline(c,pts+[pts[0]],NIGHT,1.6,true)


static func _fire(c: Node2D, base: Vector2, h: float, time: float) -> void:
	var height := h*(1+0.09*sin(time*9)+0.06*sin(time*14))
	c.draw_texture_rect(FLAME,Rect2(base-Vector2(h*0.37,height),Vector2(h*0.74,height)),false)


static func _portraits(c: Node2D, p: Vector2, b: Dictionary, variants: Dictionary) -> void:
	var tint := GOLD if b.lane == 1 else ICE
	var point := p+Vector2(51,-33)
	var next: Dictionary = b.get("pending_card",{})
	for card in [b.card,next]:
		if card.is_empty():
			continue
		var r := 22.0 if card == b.card else 15.0
		Ink.circle(c,point,r,NIGHT)
		Ink.arc(c,point,r,-PI/2,TAU-PI/2,32,Color(tint,0.55),1.25,true)
		if card == b.card and b.get("progress",0) > 0:
			Ink.arc(c,point,r,-PI/2,TAU*b.progress-PI/2,32,tint,3,true)
		var box := Rect2(point-Vector2.ONE*(r-3),Vector2.ONE*(r-3)*2)
		var api: Script = Actors
		if variants.is_empty() or not api.has_method("_unit_variants"):
			Actors.draw_portrait(c,card.kind,card.get("organs",[]),box)
		else:
			var unit := {"kind":card.kind,"organs":card.organs,"enemy":false}
			var selected: Dictionary = api.call("_unit_variants",unit,variants)
			api.call("draw_portrait",c,card.kind,card.organs,box,false,false,selected)
		point += Vector2(5,-39)


# Plate pixels throughout. The last straight accommodates the whole tail
# before the two files split on the *outside* of the arch.
static func route(b: Dictionary, spot: Vector2, xf: Transform2D) -> Dictionary:
	var row := _row(spot)
	var path := PackedVector2Array([xf*spot,xf*Vector2(spot.x,row)])
	# Simultaneous barracks can be ordered onto the same lane. Keep
	# separate tracks on the shared approach until they clear the jamb.
	var track: float = {"barrack_0":-12.0,"barrack_1":12.0}.get(b.instance_id,0.0)
	var offset := Vector2.DOWN*(track+(5 if b.lane else -5))*Landscape.city_scale(xf)
	for point in _approach(row):
		path.append(xf*point+offset*smoothstep(CROSS,-16,point.x))
	path[-1].x = INNER_X
	var length := 0.0
	for j in range(1,path.size()):
		length += path[j-1].distance_to(path[j])
	var speed := maxf(42.0,b.card.speed*xf.x.x)
	var cycle := maxi(1,b.get("cycle_ticks",b.interval_ticks))*C.STEP
	var lead: float = b.march_ticks*C.STEP if b.has("march_ticks") else minf(length/speed,0.90*cycle)
	var spacing := minf(SPACING,length/maxi(1,b.card.batch)) if b.has("march_ticks") else SPACING
	return {"path":path,"length":length,"lead":lead,"pace":length/lead,"spacing":spacing}


static func member(route_info: Dictionary, i: int, remaining := 0.0) -> Dictionary:
	var distance: float = route_info.length-i*route_info.get("spacing",SPACING)-remaining*route_info.pace
	if distance < 0:
		return {}
	var path: PackedVector2Array = route_info.path
	var left := distance
	for j in range(1,path.size()):
		var span := path[j-1].distance_to(path[j])
		if left <= span or j == path.size()-1:
			var dir := path[j-1].direction_to(path[j])
			# A dispatch at tick T is consumed on T -> T+1. Continue down
			# the straight under the arch during that final partial tick.
			var past := maxf(0,left-span)
			return {"feet":path[j-1].move_toward(path[j],left)+dir*past,"distance":distance,
				"dir":dir,"step_idx":j+int(past>0),"weight":1.0}
		left -= span
	return {}


static func _rally(queue: Array, b: Dictionary, spot: Vector2, xf: Transform2D, fraction := 0.0,
		cache := {}) -> void:
	# One route per barracks. Never cache its card or departure time.
	var info: Dictionary = cache.get(b.instance_id,{})
	var cycle: int = b.get("cycle_ticks",b.interval_ticks)
	var duration: int = b.get("march_ticks",0)
	if not info or info.spot != spot or info.xf != xf or info.speed != b.card.speed or info.cycle != cycle \
			or info.lane != b.lane or info.duration != duration or info.batch != b.card.batch:
		info = route(b,spot,xf)
		info.merge({"spot":spot,"xf":xf,"speed":b.card.speed,"cycle":cycle,"lane":b.lane,
			"duration":duration,"batch":b.card.batch})
		cache[b.instance_id] = info
	var remaining: float = b.remaining_ticks*C.STEP-fraction
	if remaining > info.lead:
		return
	for i in b.card.batch:
		var entry := member(info,i,remaining)
		if entry.is_empty():
			break
		entry.card = b.card
		entry.barrack = b.instance_id
		entry.index = i
		entry.lane = b.lane
		entry.tick = b.next_tick
		queue.append(entry)


# Team IDs are persistent and can exceed four after a disband. Only the
# current roster order chooses a file. Totals never create visual soldiers.
static func assembly_point(state: Dictionary, xf: Transform2D, team: int, index: int) -> Vector2:
	var file: int = state.field.teams.find_custom(func(t): return t.id==team)
	var scale := Landscape.city_scale(xf)
	return xf*ARCH+Vector2((-92-104*maxi(file,0)-44*(index%2))*scale,96+37*floori(index/2.))


static func _waiting(queue: Array, state: Dictionary, xf: Transform2D, counts: Dictionary) -> void:
	for row in state.supply.get("assembly",[]):
		var card := City.resolve_card(state.city,state.city.cards[row.card_id])
		for i in row.count:
			var index: int = counts.get(row.team,0)
			var p := assembly_point(state,xf,row.team,index)
			queue.append({"feet":p,"card":card,"dir":Vector2.RIGHT,"weight":0.,"distance":0.,
				"barrack":row.instance_id,"index":index,"lane":-1,"tick":state.tick})
			counts[row.team] = index+1


static func _assemble(queue: Array, state: Dictionary, xf: Transform2D, b: Dictionary,
		spot: Vector2, fraction: float, counts: Dictionary) -> void:
	var road := route(b,spot,xf)
	var t := clampf(1.-(b.remaining_ticks*C.STEP-fraction)/road.lead,0.,1.)
	for i in b.count:
		var index: int = counts.get(b.team,0)
		counts[b.team] = index+1
		var point := assembly_point(state,xf,b.team,index)
		var delay := minf(.34,.065*index)
		var step := clampf((t-delay)/(1.-delay),0.,1.)
		var entry := member(road,0,(1.-minf(step/.66,1.)*.68)*road.lead)
		if entry.is_empty():
			continue
		if step>=.66:
			entry.dir = entry.feet.direction_to(point)
			entry.distance += entry.feet.distance_to(point)*(step-.66)/.34
			entry.feet = entry.feet.lerp(point,(step-.66)/.34)
		entry.card = b.card
		entry.facing = -1.0 if entry.dir.x<-.05 else 1.
		queue.append(entry)


static func rally(state: Dictionary, xf: Transform2D, fraction: float, cache := {}) -> Array:
	var queue := []
	if state.has("supply"):
		var counts := {}
		if state.has("field"):
			_waiting(queue,state,xf,counts)
		for b in state.supply.marches:
			if b.next_tick == 0:
				continue
			var spot := anchor(b.instance_id,state.city)
			if state.has("field") and b.get("team",0)>0:
				_assemble(queue,state,xf,b,spot,fraction,counts)
			else:
				_rally(queue,b,spot,xf,fraction,cache)
	elif state.window_open:
		for b in state.city.barracks:
			if not b.card.is_empty() and b.next_tick > 0 and b.next_tick < state.wave.time_limit_ticks:
				_rally(queue,b,anchor(b.instance_id,state.city),xf,fraction,cache)
	return queue


# Draw-only entries join render_army for the same rig, graft ordering, shadow
# and light batching. Negative IDs never enter picking, effects or the battle.
static func march(queue: Array, fx, tick: int, visible: Rect2, variants: Dictionary) -> Array:
	var units := []
	for i in queue.size():
		var entry: Dictionary = queue[i]
		if not visible.grow(130).has_point(entry.feet):
			continue
		var card: Dictionary = entry.card
		var u := {"uid":-2-i,"kind":card.kind,"organs":card.organs,"enemy":false,
			"feet":entry.feet,"facing_hint":entry.get("facing",1.0),"is_boss":false,"is_summoned_minion":false,
			"target":-1,"root_until":0,"slow_until":0,"poison_until":0,"stable_ticks_left":1}
		Actors.prepare_body(u)
		u.pose = Actors.pose_for(u,tick,entry,fx,variants)
		units.append(u)
	return units


# Local offsets follow the doors, windows and chimneys of buildings_wc.
const WINDOWS := {"hall":Vector2(27,-108),"workshop":Vector2(18,-47),"barrack":Vector2(22,-44),
	"mine":Vector2(37,-62),"altar":Vector2(0,-79),"morgue":Vector2(28,-54),"furnace":Vector2(12,-38)}
const ROOFS := {"hall":Vector2(-19,-176),"workshop":Vector2(-33,-132),"barrack":Vector2(30,-120),
	"mine":Vector2(-12,-118),"altar":Vector2(-22,-123),"morgue":Vector2(17,-123),"furnace":Vector2(0,-126)}


static func _pennant(c: Node2D, top: Vector2, tint: Color, time: float) -> void:
	var tip := top+Vector2(-30,5*sin(time*3+top.x))
	Ink.line(c,top+Vector2.DOWN*48,top+Vector2.UP*6,NIGHT,4,true)
	Ink.line(c,top+Vector2.DOWN*47,top+Vector2.UP*5,RIM,1,true)
	Ink.circle(c,top-Vector2(0,5),2.3,GOLD)
	Ink.fill(c,[top,tip,tip+Vector2(8,10),tip+Vector2(1,21),top+Vector2(0,17)],tint.darkened(0.45))
	Ink.line(c,top,tip,tint,1.7,true)
	Ink.line(c,top+Vector2(-3,3),top+Vector2(-3,15),GOLD,1.5,true)


static func _addition(c: Node2D, p: Vector2, kind: String, lane: int, time: float) -> void:
	match kind:
		"hall":
			_pennant(c,p+Vector2(-42,-171),Color("b6987e"),time)
			var bowl := p+Vector2(60,-34)
			Ink.line(c,bowl,bowl+Vector2.DOWN*27,NIGHT,6,true)
			Ink.fill(c,[bowl+Vector2(-11,0),bowl+Vector2(11,0),bowl+Vector2(5,9),bowl+Vector2(-5,9)],SLATE)
			Ink.line(c,bowl-Vector2(10,0),bowl+Vector2(10,0),RIM,2,true)
			_fire(c,bowl,24,time)
		"barrack":
			_pennant(c,p+Vector2(-48,-114),GOLD if lane else ICE,time)
			for i in 3:
				var foot := p+Vector2(-53+i*8,-9)
				var tip := foot+Vector2(-7,-40+absf(i-1)*6)
				Ink.line(c,foot,tip,Color("43302a"),3,true)
				Ink.fill(c,[tip-Vector2(2,11),tip+Vector2(-4,2),tip+Vector2(4,0)],Color("bcc4cb"))
			Ink.line(c,p+Vector2(-59,-25),p+Vector2(-35,-22),Color("553c32"),5,true)
		"mine":
			var rail := p+Vector2(-10,-34)
			for i in 6:
				var q := rail+Vector2(i*12,i*6)
				Ink.line(c,q+Vector2(-7,7),q+Vector2(7,-7),Color("372a29"),4,true)
			for side in [-1,1]:
				var q := rail+Vector2(5,-5)*float(side)
				Ink.line(c,q,q+Vector2(74,37),NIGHT,4,true)
				Ink.line(c,q,q+Vector2(74,37),RIM,1,true)
			var cart := p+Vector2(43,-12)
			for i in 4:
				Ink.circle(c,cart+Vector2(i*7-10,-19-5*(i%2)),6,SLATE.lightened(0.09*i))
			Ink.fill(c,[cart+Vector2(-19,-20),cart+Vector2(19,-18),cart+Vector2(14,-1),cart+Vector2(-12,-3)],NIGHT)
			Ink.line(c,cart+Vector2(-19,-20),cart+Vector2(19,-18),RIM,3,true)
			for side in [-1,1]:
				Ink.circle(c,cart+Vector2(10*side,0),6,SLATE)
				Ink.circle(c,cart+Vector2(10*side,0),2,RIM)
		"altar":
			for side in [-1,1]:
				var q := p+Vector2(61*side,-21)
				Ink.line(c,q,q+Vector2.UP*81,NIGHT,13,true)
				Ink.line(c,q,q+Vector2.UP*81,SLATE,8,true)
				Ink.fill(c,[q+Vector2(-8,-80),q+Vector2(0,-98),q+Vector2(8,-80)],NIGHT)
				for i in 3:
					var rune := q-Vector2(0,27+17*i)
					Ink.polyline(c,[rune+Vector2(-4,-5),rune,rune+Vector2(4,-5)],ICE,2,true)
					Ink.line(c,rune,rune+Vector2.DOWN*6,ICE,1.6,true)
		"morgue":
			var apex := p+Vector2(-22,-76)
			for side in [-1,1]:
				var base := apex+Vector2(26*side,63)
				var path := [base,base+Vector2(0,-41),apex+Vector2(14*side,8),apex]
				Ink.polyline(c,path,NIGHT,13,true)
				Ink.polyline(c,path,SLATE,10,true)
				Ink.polyline(c,path,RIM,2,true)
				for i in 3:
					Ink.line(c,base+Vector2(-7,-i*19),base+Vector2(7,-i*19),RIM,2,true)
		"furnace":
			var top := p+Vector2(-28,-147)
			Ink.line(c,top,top+Vector2.DOWN*72,NIGHT,18,true)
			Ink.line(c,top+Vector2.LEFT*3,top+Vector2(-3,72),SLATE,6,true)
			for i in 4:
				var q := top+Vector2(0,i*19)
				Ink.line(c,q-Vector2(12,0),q+Vector2(12,0),SLATE,6,true)
				for side in [-1,1]:
					Ink.circle(c,q+Vector2(7*side,0),1.5,RIM)
		"workshop":
			var post := p+Vector2(63,-86)
			Ink.line(c,post,post+Vector2.DOWN*79,NIGHT,5,true)
			Ink.line(c,post,post+Vector2.LEFT*30,NIGHT,5,true)
			var spool := post+Vector2(-17,19)
			Ink.line(c,spool,spool+Vector2.UP*19,NIGHT,2)
			Ink.line(c,spool+Vector2.UP*9,spool+Vector2.DOWN*9,SLATE,16)
			for i in 4:
				Ink.line(c,spool+Vector2(-8,-5+4*i),spool+Vector2(8,-8+4*i),ICE,2,true)
			Ink.line(c,spool+Vector2(-6,15),spool+Vector2(11,-14),Color.WHITE,1.5,true)
			c.draw_texture_rect(Actors.HALO,Rect2(spool-Vector2.ONE*29,Vector2.ONE*58),false,Color(ICE,0.65))


static func _crest(c: Node2D, p: Vector2, kind: String) -> void:
	var roof: Vector2 = p+ROOFS[kind]
	for i in range(-1,2):
		var base := roof+Vector2(12*i,19)
		var tip := roof+Vector2(12*i,-29+absf(i)*16)
		Ink.fill(c,[base-Vector2(4,0),tip,base+Vector2(4,0)],NIGHT)
		Ink.line(c,base,tip,RIM,1.2,true)
		Ink.circle(c,tip+Vector2(0,8),2.7,RIM)
	Ink.polyline(c,[roof+Vector2(-18,-1),roof+Vector2(0,-8),roof+Vector2(18,-1)],NIGHT,4,true)
	var lamps := [p+Vector2(-55,-51),p+Vector2(55,-103 if kind == "barrack" else -51)]
	for lamp: Vector2 in lamps:
		var side := signf(lamp.x-p.x)
		Ink.line(c,lamp,lamp+Vector2(-12*side,-17),NIGHT,3,true)
		Ink.line(c,lamp-Vector2(0,6),lamp+Vector2(0,8),NIGHT,11,true)
		Ink.line(c,lamp-Vector2(0,4),lamp+Vector2(0,5),GOLD,6,true)
	for lamp: Vector2 in lamps:
		c.draw_texture_rect(Actors.HALO,Rect2(lamp-Vector2.ONE*23,Vector2.ONE*46),false,Color("ffab53a8"))


static func _growth(c: Node2D, p: Vector2, level: int, kind: String, time: float, lane := 0) -> void:
	if level >= 2:
		_addition(c,p,kind,lane,time)
	if level >= 3:
		_crest(c,p,kind)
	var lamp: Vector2 = p+WINDOWS[kind]*(0.94+level*0.045)
	var warmth := ICE if kind == "altar" else Color("ffaf51")
	c.draw_texture_rect(Actors.HALO,Rect2(lamp-Vector2(34,37),Vector2(68,74)),false,
		Color(warmth,0.23+level*0.13+0.07*sin(time*7+p.x)))
	if kind in ["workshop","furnace"] or level >= 3:
		var source: Vector2 = p+ROOFS[kind]
		if kind == "furnace" and level >= 2:
			source = p+Vector2(-28,-147)
		for i in 5:
			var t := fposmod(time*0.38+i*0.2+p.y,1)
			var q := source+Vector2(sin(t*5+p.x)*6+23*t,-t*54)
			var size := Vector2(31,41)*(0.7+t)
			var mist := ICE if kind in ["altar","morgue"] else Color("babbbd")
			c.draw_texture_rect(Actors.HALO,Rect2(q-size*0.5,size),false,Color(mist,0.32*(1-t)))
	_rank(c,p+Vector2(0,6),level)


static func _scaffold(c: Node2D, p: Vector2, progress: float, time: float) -> void:
	var fade := 1-smoothstep(0.72,1.0,progress)
	for side in [-1,1]:
		var q := p+Vector2(48*side,0)
		for beam in [Vector2(0,-95),Vector2(-92*side,-77),Vector2(-96*side,0)]:
			var a := q-Vector2(0,73 if beam.y == 0 else 0)
			Ink.line(c,a,a+beam,Color("3a2e2a",fade),6,true)
			Ink.line(c,a,a+beam,Color("b89972",fade),2,true)
	for i in 9:
		var t := fposmod(i*0.32+time,1)
		var q := p+Vector2(49*sin(i*2.4),-44*t)
		c.draw_texture_rect(Actors.HALO,Rect2(q-Vector2.ONE*22,Vector2.ONE*44),false,
			Color("e5c195",0.53*fade*(1-t)))
	Ink.arc(c,p-Vector2(0,42),25,-PI/2,TAU*progress-PI/2,38,Color(GOLD,fade),2.5,true)


static func _niches(c: Node2D, p: Vector2, capacity: int, occupied: int, time: float) -> void:
	for i in capacity:
		var q := p+Vector2(18+(i-(capacity-1)*0.5)*22,-8)
		var rim := [q+Vector2(-8,0),q+Vector2(-9,-20),q+Vector2(-5,-27),
			q+Vector2(5,-27),q+Vector2(9,-20),q+Vector2(8,0),q+Vector2(-8,0)]
		Ink.fill(c,rim.slice(0,6),NIGHT)
		Ink.polyline(c,rim,SLATE,3,true)
		if i < occupied:
			Ink.line(c,q-Vector2(7,2),q+Vector2(7,-2),RIM,5,true)
			Ink.circle(c,q+Vector2.UP*10,5,Color("538797"))
			Ink.line(c,q+Vector2(-5,-15),q+Vector2(5,-15),ICE,2,true)
			Ink.fill(c,[q+Vector2(-4,-18),q+Vector2(1,-29+sin(time*7+i)*2),q+Vector2(4,-18)],ICE)
	for i in occupied:
		var q := p+Vector2(18+(i-(capacity-1)*0.5)*22,-28)
		c.draw_texture_rect(Actors.HALO,Rect2(q-Vector2.ONE*22,Vector2.ONE*44),false,Color("76effcdb"))


func _hearth(c: Node2D, p: Vector2, level: int, time: float) -> void:
	var q := p+Vector2(12,-31)
	# The soul in Effects._distill lands 0.87 * 1.1 seconds after the event.
	var age := FLARE_SECONDS-furnace_flare
	var heat := smoothstep(0.0,0.956,age)*smoothstep(0,0.45,furnace_flare)
	_fire(c,q,15+level*3+heat*25,time)
	if level >= 2:
		for i in range(-1,2):
			var bar := q+Vector2(6*i,0)
			Ink.line(c,bar,bar+Vector2.UP*15,NIGHT,2,true)
	if heat > 0:
		for i in 11:
			var t := fposmod(age*1.75+i*0.31,1)
			var spark := q+Vector2(sin(i*57.5)*t*43,-t*(46+i*3))
			Ink.circle(c,spark,2.1-t,Color(ICE if i%2 else GOLD,(1-t)*heat))
		c.draw_texture_rect(Actors.HALO,Rect2(q-Vector2(66,80),Vector2(132,137)),false,Color("ff8a24",heat))
		c.draw_texture_rect(Actors.HALO,Rect2(q-Vector2(31,49),Vector2(62,64)),false,Color(ICE,heat))


func _base(c: Node2D, p: Vector2, place: Dictionary, building: Dictionary) -> void:
	var kind: String = place.get("kind","")
	var level: int = building.get("level",1)
	if kind:
		_grounding(c,p,kind,level)
	facade(c,p,kind,level,plot_light[place.plot] if not kind else 0.)


func _lamps(c: Node2D, p: Vector2, place: Dictionary, building: Dictionary, camp: Dictionary, time: float) -> void:
	var kind: String = place.get("kind","")
	if kind:
		_growth(c,p,building.get("level",1),kind,time,camp.get("lane",0))


func _effects(c: Node2D, p: Vector2, place: Dictionary, building: Dictionary, time: float, selected: bool) -> void:
	var kind: String = place.get("kind","")
	if kind == "morgue":
		_niches(c,p,building.capacity,place.occupied,time)
	if kind == "furnace":
		_hearth(c,p,building.get("level",1),time)
	if selected:
		_ring(c,p,79,ICE,time*0.23)
	if work_left > 2 and work_site == place.spot and kind != "workshop":
		_scaffold(c,p,(3.2-work_left)/1.2,time)
	elif building.has("build_progress") and building.build_progress < 1:
		_scaffold(c,p,building.build_progress,time)


func paint(c: Node2D, xf: Transform2D, state: Dictionary, overlay: Dictionary,
		time: float, visible: Rect2, variants := {}, sites := []) -> void:
	var city: Dictionary = state.city
	var places := _display_sites(city)
	for i in places.size():
		var place: Dictionary = places[i]
		var key := key_of(place)
		var p := xf*Vector2(place.spot)
		if not visible.intersects(Rect2(p-Vector2(108,258),Vector2(216,304))):
			if sites:
				sites[i].hide()
			continue
		var building: Dictionary = city.buildings.get(key,{})
		var camp: Dictionary = city.barracks[place.slot] if place.get("slot",-1)>=0 else {}
		var selected: bool = (place.type=="plot" and place.plot==overlay.get("selected_city_plot",-1)) or key==overlay.get("selected_city_id","")
		if sites:
			sites[i].sync(self,p,place,building,camp,variants,time,selected)
		else:
			# Legacy plates also paint atmosphere on the parent before the town.
			_base(c,p,place,building)
			_lamps(c,p,place,building,camp,time)
			if camp and camp.get("card",{}):
				_portraits(c,p,camp,variants)
			_effects(c,p,place,building,time,selected)
	for i in range(places.size(),sites.size()):
		sites[i].hide()
	for resident in residents:
		var p := xf*Vector2(resident.p)
		var ghost: bool = resident.kind == "ghost"
		var alert: bool = resident.mood in ["alert","moon"]
		var t: float = resident.clock
		var size := Vector2(51,51) if ghost else Vector2(51,68)
		var shadow := Rect2(p-Vector2(23,6),Vector2(46,13))
		p.y -= 8+sin(t*3)*4 if ghost else (0.0 if alert else absf(sin(t*7))*2)
		var lamp := p+Vector2(19 if resident.out else -19,-16 if not alert else -27)
		var body := Rect2(-size*Vector2(.5,1),size)
		var pose := Transform2D(-.52,p+Vector2(14,0)) if ghost and alert else Transform2D(0,p)
		var bounds := shadow.merge(pose*body)
		if ghost:
			bounds = bounds.merge(Rect2(lamp-Vector2(37,37),Vector2(74,74)))
		if not visible.intersects(bounds):
			continue
		c.draw_texture_rect(Actors.SHADOW,shadow,false)
		if ghost:
			c.draw_texture_rect(Actors.HALO,Rect2(lamp-Vector2(37,37),Vector2(74,74)),false,
				Color("ff7148") if resident.mood=="moon" else Color("ffd384",0.88 if alert else 0.53))
			if alert:
				c.draw_set_transform(p+Vector2(14,0),-0.52)
				ArmyTheme.draw_resident_wc(c,resident.kind,Rect2(-size*Vector2(0.5,1),size))
				c.draw_set_transform(Vector2.ZERO)
				continue
		var flip: bool = not resident.out if ghost else resident.out
		ArmyTheme.draw_resident_wc(c,resident.kind,Rect2(p-size*Vector2(0.5,1),size),flip)
