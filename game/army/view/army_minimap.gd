extends Node2D
## Read-only overview. Keep the painting, moving symbols and lens on separate canvases.
const C = preload("res://army/data/config.gd")
const Field = preload("res://army/view/army_open_field.gd")
const SIZE := Vector2(214,108)
const INNER := Rect2(7,7,200,94)
const ICE := Color("8decff")
const FIRE := Color("ff7361")
const GOLD := Color("ffd389")
const INK := Color("111827")
const PAPER := Color("fff2cf")
const KEY := "overview"
enum { WARNING, NEUTRAL, OWNED, LOST, CONTESTED, ALLY, SELECTED, CROWN, HIT, CRITICAL }
const CELL := Vector2(20,20)
var marks := Node2D.new()
var lens := Node2D.new()
var _wash := Node2D.new()
var _cache := SubViewport.new()
var _plate := Node2D.new()
var terrain := {}
var projection := Transform2D.IDENTITY
var frame := Rect2()
var warnings := {}
var approaches := []
var danger := {}
var alarms := {} # world hit -> severity, without per-tick distance or counts
var _posts := []
var _units := []
var _selection := {}
var _last_tick := -1
var _dirty := []
var _owner := -1
var _origin := Vector2.ZERO
var _held := {}
var _stage


func _init() -> void:
	hide()
	# Retained CanvasItem commands still cost one submission per stroke on
	# GLES. Bake only the small static plate, never the main viewport.
	_cache.disable_3d = true
	_cache.size = Vector2i(SIZE+Vector2(0,CELL.y))
	_cache.transparent_bg = true
	_cache.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_cache.gui_disable_input = true
	add_child(_cache)
	_cache.add_child(_wash)
	_cache.add_child(_plate)
	_wash.draw.connect(_draw_wash)
	_plate.draw.connect(_draw_terrain)
	add_child(lens)
	add_child(marks)
	marks.draw.connect(_draw_marks)
	lens.draw.connect(_draw_frame)


func _available(u) -> bool:
	if u.phase not in [u.PREP,u.BATTLE] or not u.prep.has("field") or not u.stage.has_method("field_overview"):
		return false
	if u.confirm_reset or u._film() or u.field.roster.active:
		return false
	if u.phase==u.PREP:
		return not u.sync_pending and u.workshop.can_pan(u)
	return u.view.has("field") and not (u.hud.legend or u.hud.menu or u.hud.inspected or u.city.open())


# Reserve before edge alerts choose their rectangles. Dialogs clear all regions.
func reserve(u) -> void:
	if _available(u):
		# Keep the right column free for the battle purse and relic case.
		var inset := 364 if u.phase==u.BATTLE else 228
		if u.phase==u.BATTLE and u.command_rules():
			inset = 312 if u.view.roguelike.relics else 228
		position = Vector2(u.width-inset,73)
		u.regions[KEY] = Rect2(position,SIZE)
	else:
		hide()


func sync(u) -> void:
	var show_map: bool = u.regions.has(KEY) and _available(u)
	if not show_map:
		u.regions.erase(KEY)
		hide()
		_owner = -1
		return
	_stage = u.stage
	var data: Dictionary = _stage.field_overview()
	if not data:
		u.regions.erase(KEY)
		hide()
		return
	var changed := not is_same(data,terrain)
	if changed:
		terrain = data
		var total: Rect2 = data.bounds.merge(data.yard)
		var ratio := INNER.size/total.size
		projection = Transform2D(Vector2.RIGHT*ratio.x,Vector2.DOWN*ratio.y,INNER.position-total.position*ratio)
		_wash.material = data.wash
		_wash.queue_redraw()
		_plate.queue_redraw()
		_cache.render_target_update_mode = SubViewport.UPDATE_ONCE
		queue_redraw()
	var combat: bool = u.phase==u.BATTLE
	var v: Dictionary = u.view if combat else {}
	var layout: Dictionary = v.field if combat else u.prep.field
	var units: Array = v.units if combat else []
	var tick: int = v.tick if combat else -1
	var alert: Dictionary = layout.get("danger",{})
	var threats := {}
	for item in layout.get("dangers",[alert]):
		if item.get("level",0)>0:
			threats[item.pos] = maxi(item.level,threats.get(item.pos,0))
	# Keep one entry per world hit, even when two project onto the same pixel.
	# Picking always uses the freshest world positions, including skipped frames.
	danger = alert
	alarms = threats
	var pixels := PackedVector3Array()
	for pos: Vector2 in threats:
		var at := (projection*pos).round()
		pixels.append(Vector3(at.x,at.y,threats[pos]))
	var incoming := entrances(v.wave.plan if combat else u.run.d.wave.plan,tick,layout.has("wall_x"))
	var signature := [combat,units.size(),units.back().uid if units else 0,pixels,
		incoming,u.field.ids.duplicate(),layout.posts]
	if changed or not visible or signature!=_dirty or tick<_last_tick or tick-_last_tick>=C.TICK_HZ*.1:
		_dirty = signature
		warnings = incoming
		approaches.clear()
		if not combat and layout.has("wall_x"):
			for pos in warnings:
				var anchor: Vector2 = projection*pos
				if not approaches.any(func(p): return anchor.distance_to(projection*p)<10):
					approaches.append(pos)
		_units = units
		_posts = layout.posts
		_selection.clear()
		for id in u.field.ids:
			_selection[id] = true
		_last_tick = tick
		marks.queue_redraw()
	show()
	_update_frame()


# Only the entrance is public. Never store a future unit, count or type.
# PREP uses the same disclosed entrances as draw_field_scout.
static func incoming_at(row: Dictionary,tick: int,queue_at_exit := false) -> bool:
	if not row.has("pos") or row.get("cancelled",false) or row.get("actual_tick",-1)>=0:
		return false
	# A blocked entrance keeps a pending batch past due_tick. Only
	# actual_tick confirms that the unit marker has taken its place.
	return tick<0 or (row.has("due_tick") and (queue_at_exit or row.due_tick>=tick) and row.due_tick-tick<=C.SCOUT_LEAD)


static func entrances(plan: Array, tick: int,queue_at_exit := false) -> Dictionary:
	var result := {}
	for row in plan:
		if incoming_at(row,tick,queue_at_exit):
			result[row.pos] = true
	return result


func _process(_delta: float) -> void:
	if visible:
		_update_frame()


func _update_frame() -> void:
	var r := (projection*(_stage.visible_world_rect() as Rect2)).intersection(INNER)
	if frame!=r:
		frame = r
		lens.queue_redraw()


func _draw_frame() -> void:
	if frame.has_area():
		lens.draw_rect(frame,Color(PAPER,.05))
		_border(3,Color(INK,.8))
		_border(1.3,PAPER)


# Match the centred strokes with non-overlapping, batched rectangles.
func _border(width: float, ink: Color) -> void:
	var r := frame.grow(width*.5)
	lens.draw_rect(Rect2(r.position,Vector2(r.size.x,width)),ink)
	lens.draw_rect(Rect2(r.end-Vector2(r.size.x,width),Vector2(r.size.x,width)),ink)
	var side := Vector2(width,maxf(0,r.size.y-2*width))
	lens.draw_rect(Rect2(r.position+Vector2(0,width),side),ink)
	lens.draw_rect(Rect2(r.end-side-Vector2(0,width),side),ink)


func _draw_wash() -> void:
	if terrain:
		var floor_box: Rect2 = projection*terrain.floor_rect
		var pixels := Field.YARD.get_size()/floor_box.size
		var crop := Rect2((INNER.position-floor_box.position)*pixels,INNER.size*pixels)
		_wash.draw_texture_rect_region(Field.YARD,INNER,crop)


func _draw() -> void:
	if terrain:
		var r := Rect2(Vector2.ZERO,SIZE)
		draw_texture_rect_region(_cache.get_texture(),r,r)


func _draw_terrain() -> void:
	if not terrain:
		return
	_plate.draw_rect(INNER.grow(3.5),Color("0a1423ed"),false,7)
	_plate.draw_rect(Rect2(Vector2.ONE,SIZE-Vector2.ONE*2),Color("85755f"),false,1)
	_plate.draw_rect(INNER,Color("08162564"))
	var yard: Rect2 = projection*terrain.yard
	_plate.draw_rect(yard,Color("172536"))
	if terrain.has("wall_x"):
		# Use a cropped wash, never stretch the old horizontal courtyard.
		var size := Field.YARD.get_size()
		var crop := yard.size*minf(size.x/yard.size.x,size.y/yard.size.y)
		_plate.draw_texture_rect_region(Field.YARD,yard,Rect2((size-crop)*.5,crop),Color("b6b7c855"))
		for foundation in terrain.home_obstacles:
			var footprint: Rect2 = projection*foundation
			_plate.draw_rect(footprint,INK)
			_plate.draw_line(footprint.position,footprint.position+Vector2.RIGHT*footprint.size.x,Color("8d8779"),1.5,true)
		# Quiet landmarks. Only a disclosed, pending batch lights an exit.
		for mouth in terrain.exits:
			var point: Vector2 = projection*mouth
			_plate.draw_arc(point,4,-1.3,1.3,7,Color("bd9779"),1.6,true)
	else:
		_plate.draw_texture_rect(Field.YARD,yard,false,Color("b6b7c862"))
	for segment in terrain.roads:
		_plate.draw_polyline(projection*segment,Color("dbb786aa"),1.2,true)
	var gate: Vector2 = projection*terrain.gate
	var wall: Vector2 = projection*Vector2(terrain.get("wall_x",terrain.gate.x),0)
	_plate.draw_line(Vector2(wall.x,yard.position.y),Vector2(wall.x,yard.end.y),Color("a6987e"),2.2,true)
	for obstacle in terrain.obstacles:
		var box: Rect2 = projection*obstacle
		if obstacle in terrain.water:
			_plate.draw_rect(box,Color("3f778e"))
			_plate.draw_rect(box,Color("80c6c9"),false,1)
		else:
			_plate.draw_rect(box,Color("142233"))
			_plate.draw_rect(box.grow(-1.5),Color("736f67"))
			_plate.draw_line(box.position,box.position+Vector2.RIGHT*box.size.x,Color("c5b69c"),1.6,true)
	if terrain.water.size()==2:
		var a: Rect2 = projection*terrain.water[0]
		var b: Rect2 = projection*terrain.water[1]
		for y in [a.end.y,b.position.y]:
			_plate.draw_line(Vector2(maxf(a.position.x,b.position.x)-1,y),Vector2(minf(a.end.x,b.end.x)+1,y),GOLD,1.3,true)
	_keep(gate,ICE)
	_keep(projection*terrain.camp,FIRE)
	_symbols()


func _keep(p: Vector2, tint: Color) -> void:
	_plate.draw_rect(Rect2(p-Vector2(5,5),Vector2(10,10)),INK)
	_plate.draw_polyline([p+Vector2(-4,4),p+Vector2(-4,-4),p+Vector2(-4,-1),p+Vector2(4,-1),
		p+Vector2(4,-4),p+Vector2(4,4)],tint,2.1,true)
	_plate.draw_line(p+Vector2.UP*4,p,tint,2,true)


# The bottom strip is an atlas so even a large selection can batch its rings.
func _cell(index: int) -> Rect2:
	return Rect2(Vector2(index*CELL.x,SIZE.y),CELL)


func _symbols() -> void:
	var p := _cell(WARNING).get_center()
	_plate.draw_polyline([p+Vector2(3,-3),p+Vector2.LEFT*2,p+Vector2(3,3)],GOLD,1.7,true)
	for i in [NEUTRAL,OWNED,LOST,CONTESTED]:
		p = _cell(i).get_center()
		var tint := ICE if i==OWNED else (FIRE if i==LOST else GOLD)
		var a := p+Vector2.UP*6
		var b := p+Vector2.DOWN*6
		_plate.draw_polyline([a,p+Vector2.LEFT*6,b],ICE if i==CONTESTED else tint,2,true)
		_plate.draw_polyline([a,p+Vector2.RIGHT*6,b],FIRE if i==CONTESTED else tint,2,true)
	_plate.draw_circle(_cell(ALLY).get_center(),2.4,ICE,true,-1,true)
	p = _cell(SELECTED).get_center()
	_plate.draw_circle(p,4.3,INK,true,-1,true)
	_plate.draw_circle(p,2.6,ICE,true,-1,true)
	_plate.draw_circle(p,4.6,PAPER,false,1.4,true)
	p = _cell(CROWN).get_center()
	_plate.draw_circle(p,7,INK,true,-1,true)
	_plate.draw_colored_polygon([p+Vector2(-6,-4),p+Vector2(-2,0),p+Vector2.UP*6,p+Vector2(2,0),
		p+Vector2(6,-4),p+Vector2(4,4),p+Vector2(-4,4)],FIRE)
	_plate.draw_line(p+Vector2(-4,5),p+Vector2(4,5),GOLD,2,true)
	for index in [HIT,CRITICAL]:
		p = _cell(index).get_center()
		var tint := FIRE if index==CRITICAL else GOLD
		_plate.draw_arc(p,7,0,TAU,18,INK,3.6,true)
		_plate.draw_arc(p,7,0,TAU,18,tint,2,true)
		_plate.draw_line(p+Vector2.UP*3,p,tint,2,true)
		_plate.draw_circle(p+Vector2.DOWN*3,1.2,tint)


func _stamp(index: int,p: Vector2) -> void:
	marks.draw_texture_rect_region(_cache.get_texture(),Rect2(p-CELL*.5,CELL),_cell(index))


# Indicate disclosed approaches without turning repeated batches into a
# count. Keep the camp itself visible to the right of each brush mark.
func _approach(p: Vector2) -> void:
	var tip := p+Vector2.LEFT*17
	var arrow := PackedVector2Array([tip+Vector2(8,-6),tip,tip+Vector2(8,6)])
	marks.draw_line(tip,p,INK,5,true)
	marks.draw_polyline(arrow,INK,6,true)
	marks.draw_line(tip,p,FIRE,2.5,true)
	marks.draw_polyline(arrow,GOLD,3,true)
	marks.draw_circle(p,2.6,FIRE,true,-1,true)


func _draw_marks() -> void:
	if approaches:
		for pos in approaches:
			_approach(projection*pos)
	else:
		for pos in warnings:
			_stamp(WARNING,projection*pos)
	for post in _posts:
		var key := OWNED if post.owner=="ally" else (LOST if post.owner=="enemy" else NEUTRAL)
		_stamp(CONTESTED if post.contested else key,projection*post.pos)
	var cells := {}
	var bosses := []
	var chosen := []
	for unit in _units:
		if unit.hp<=0:
			continue
		var p := projection*Vector2(unit.x,unit.y)
		if unit.is_boss:
			bosses.append(p)
			continue
		if _selection.has(unit.uid):
			chosen.append(p)
			continue
		var cell := Vector2i(p/5.0)
		var side := 2 if unit.enemy else 1
		if cells.get(cell,0)&side:
			continue
		cells[cell] = cells.get(cell,0)|side
		if unit.enemy:
			var dir: Vector2 = unit.get("facing",Vector2.LEFT)
			dir = projection.basis_xform(dir).normalized() if dir else Vector2.LEFT
			var wing := dir.orthogonal()*3.3
			marks.draw_primitive([p+dir*4,p-dir*3+wing,p-dir*3-wing],[FIRE],[])
		else:
			_stamp(ALLY,p)
	for p: Vector2 in chosen:
		_stamp(SELECTED,p)
	for p: Vector2 in bosses:
		_stamp(CROWN,p)
	for pos in alarms:
		var p: Vector2 = projection*pos
		if terrain.has("wall_x"):
			_stamp(CRITICAL if alarms[pos]>1 else HIT,p)
			continue
		var tint := FIRE if alarms[pos]>1 else GOLD
		marks.draw_arc(p,10,0,TAU,26,tint,2.3,true)
		marks.draw_line(p+Vector2.UP*21,p+Vector2.UP*15,tint,3,true)
		marks.draw_circle(p+Vector2.UP*12,1.5,tint)


func captured() -> bool:
	return not _held.is_empty()


func clear_press() -> void:
	_owner = -1
	_held.clear()


func _browse(u, at: Vector2, dragging := false) -> void:
	var local := at-position
	var goal := projection.affine_inverse()*local.clamp(INNER.position,INNER.end)
	if not dragging:
		for pos in approaches:
			if Rect2(projection*pos-Vector2(22,10),Vector2(28,20)).has_point(local):
				goal = pos
				break
	var alarm := false
	var continuous := terrain.has("wall_x")
	# Resolve overlapping targets by distance. A drag browses freely between
	# marks and must still reach the street immediately behind the wall.
	if not continuous or not dragging:
		var best := 11.0 if continuous else 18.0
		for pos in alarms:
			var center: Vector2 = projection*pos
			var distance := local.distance_to(center if continuous else center-Vector2(0,5))
			if distance<=best:
				goal = pos
				alarm = true
				best = distance
	var city: bool = u.is_in_city()
	u.pan_elapsed = u.PAN_SECONDS
	_stage.browse_world(goal,alarm or (not continuous and not u.field.aim.is_empty()))
	_update_frame()
	if city!=u.is_in_city():
		u.queue_redraw()
	elif u.phase==u.PREP:
		u.redraw_camera()


# Own every event in a map gesture, including release over another control.
# A second contact cancels until both lift. Leave field-first pinches to FieldTouch.
func capture(u,e: InputEvent) -> bool:
	var touch := e is InputEventScreenTouch or e is InputEventScreenDrag
	var moving := e is InputEventScreenDrag or e is InputEventMouseMotion
	if not touch and not moving and not e is InputEventMouseButton:
		return false
	var id: int = e.index if touch else -2
	var inside: bool = visible and Rect2(position,SIZE).has_point(e.position)
	var primary: bool = touch or moving or e.button_index==MOUSE_BUTTON_LEFT
	if not primary:
		if e.button_index not in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:
			return inside or not _held.is_empty()
		id = -2-e.button_index
	if _held:
		if not moving and not e.pressed:
			_held.erase(id)
			if id==_owner:
				_owner = -1
				if u.phase==u.BATTLE:
					u.queue_redraw() # refresh off-screen alerts and building hit regions
		elif not moving:
			_held[id] = true
			_owner = -1
		elif id==_owner and _available(u):
			if not terrain.has("wall_x") or _origin.distance_to(e.position)>3:
				_origin = Vector2.INF
				_browse(u,e.position,true)
		return true
	if not inside or u.finger!=-1 or u.pinching:
		return false
	if not moving and e.pressed and _available(u) and u.regions.has(KEY):
		_held[id] = true
		if not primary:
			return true
		_owner = id
		_origin = e.position
		u.field.last_id = ""
		_browse(u,e.position)
	return true
