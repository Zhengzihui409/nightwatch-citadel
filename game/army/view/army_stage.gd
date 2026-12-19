extends Node2D
const Ink = preload("res://army/view/army_ink.gd")
## Mount at the viewport origin, underneath the HUD. No independent process or input loop.
const C = preload("res://army/data/config.gd")
const Battle = preload("res://army/sim/army_battle.gd")
const OpenField = preload("res://army/view/army_open_field.gd")
const Actors = preload("res://army/view/army_actors.gd")
const Effects = preload("res://army/view/army_fx.gd")
const Landscape = preload("res://army/view/army_landscape.gd")
const Citadel = preload("res://army/view/army_citadel.gd")
const ArmyTheme = preload("res://army/view/army_theme.gd")
const City = preload("res://army/sim/army_city.gd")
# These two public constants are read only by the legacy offline baker.
# Both crops now come from the same watercolor plate.
const ROAD := preload("res://army/art/v11/battle_valley.webp")
const WIDE_ROAD := ROAD
const LIGHT := preload("res://art/halo.svg")
const WATCH_SANS := preload("res://art/type/watch-sans.otf")
const ICE := Color("a7ecff")
const GOLD := Color("fdd88c")
const SEA := Color("5ff6cf")
const RED := Color("ff6056")
const INK := Color("091528")
const LANE_HALF := 55.0
const RANK_OFFSETS := [0,34,55,77]
const MELEE_SLOTS := [Vector2(46,22),Vector2(46,-22),Vector2(70,13),Vector2(70,-13)]
const LANDMARKS := {"wolf_valley":"wolf","silk_forest":"silk","iron_fortress":"iron",
	"bone_tomb":"tomb","blood_moon":"king"}
# Upper/lower approaches in the 1280 painting. X is the west silhouette at
# body height. Y/Z locate solid paint for the strike, relative to the left
# edge of the same sprite and the road axis. The keep's lower gate is a wing.
const APPROACH := {
	"wolf":[Vector3(39,52,-32),Vector3(0,11,-50)],
	"silk":[Vector3(10,32,-42),Vector3(0,12,-50)],
	"iron":[Vector3(36,42,-22),Vector3(0,9,-44)],
	"tomb":[Vector3(54,59,22),Vector3(3,12,-55)],
	"king":[Vector3(46,53,-12),Vector3(0,11,-30)],
	"keep":[Vector3(0,12,-40),Vector3(70,75,-32)],
	"bastion":[Vector3(0,11,-32),Vector3(76,81,-32)],
}
# Unlike the buildings the rigs use fixed 720-high plate pixels. Reserve
# the extended hand (39 px) plus shake, and extra reach for longer poses.
const FRONT_MARGIN := 46.0
const EXTRA_REACH := {"wolf":21,"iron_guard":33,"brute":44,"enemy_brute":44,
	"armored":6,"archer":7,"spider":8,"enemy_spider":12,"bat":16}
var gate_road_min := 96.0
var _exiting := {}
var _visual_variants := {}
var _march_fraction := 0.0
var _smooth_feet := {}
var _dirty := true
var _cached_tick := -1
var _cached_unit_count := -1
var _cached_result := ""
var _by_id := {}
var _battle
var _state := {}
var _overlay := {}
var _fx := Effects.new()
var _last_burst: LastBurst
var _actors := Actors.new()
var _ground := Node2D.new()
var _street := Node2D.new()
var _field := Node2D.new()
var _projection: Transform2D
var _width := 1280.0
var _zoom := 1.0
var _cam_x := 0.0
var _in_city := false
var _citadel := Citadel.new()
var _sites: Array[Citadel.Site] = []
var _open := OpenField.new()
var _layout := {}
var _preview := false
var _view := 1.0
var _cam_y := 0.0
var _shake := true
var _pressure := 0.0
var _repaired := false
var _plates: Array[Texture2D] = []
var _font := WATCH_SANS.duplicate() as FontFile


func _init() -> void:
	_font.allow_system_fallback = false
	_ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ground.draw.connect(_terrain)
	# Keep the pavers in a separately culled canvas item. Their geometry
	# only changes with the projection, never during a pan or a battle tick.
	_ground.add_child(_street)
	_street.draw.connect(func(): Citadel.street(_street,_city_projection()))
	# Retained ground commands hold texture RIDs across scene-cache eviction.
	_plates.assign([ArmyTheme.scene_texture("citadel_courtyard"),ArmyTheme.scene_texture("battle_valley")])
	_field.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_field.draw.connect(_paint)
	add_child(_open)
	add_child(_ground)
	add_child(_field)
	for i in Citadel.FIXED.size()+Citadel.PLOTS.size():
		var site := Citadel.Site.new()
		_sites.append(site)
		_field.add_child(site)
	set_viewport_size(Vector2(1280,720))


static func projection(width: float) -> Transform2D:
	# The bridge axis is at 832/1600, and the two paths at 445 and 665.
	var scale := width/1600.0
	var down := scale*220.0/(C.LANE_Y[1]-C.LANE_Y[0])
	return Transform2D(Vector2(width/C.MAP_WIDTH,0),Vector2(0,down),
		Vector2(0.02*width,Landscape.plate(width).position.y+445*scale-down*C.LANE_Y[0]))


func _city_projection() -> Transform2D:
	if _layout.has("wall_x"):
		return Transform2D(Vector2.RIGHT*OpenField.SCALE.x,Vector2.DOWN*OpenField.SCALE.y,
			Vector2(0,360)-Citadel.ARCH*OpenField.SCALE)
	return Landscape.city_projection(_width,_projection)


func field_layout() -> Dictionary:
	return _layout


# Stable until OpenField rebuilds its retained scenery. Read-only.
func field_overview() -> Dictionary:
	return _open.overview if _layout else {}


func _sync_layout() -> void:
	var next: Dictionary = _state.get("field",_state.get("city",{}).get("field",{}))
	var changed := next.is_empty() != _layout.is_empty() or next.has("wall_x") != _layout.has("wall_x")
	_layout = next
	_open.visible = not _layout.is_empty()
	if _open.visible:
		_open.configure(_layout,_city_projection(),_width,_state.wave.get("theme",""))
	if changed:
		for site in _sites:
			site.hide()
		_street.visible = not _layout.has("wall_x")
		_street.queue_redraw()
		_ground.queue_redraw()
		_cam_y = 0
		_view = 1
		_cam_x = min_camera_x() if _in_city else field_camera_x()


func _map(p: Vector2) -> Vector2:
	if not _layout.is_empty():
		return _open.xf*p
	if p.x <= C.GATE_X:
		return _city_projection()*p
	var q := _projection*p
	# Keep the two outer limits and the painted bridge fixed. Only the
	# outskirts change horizontal scale. FX and picking use the same map.
	if p.x < C.NEAR_END:
		q.x = remap(p.x,C.GATE_X,C.NEAR_END,0,_width*0.24)
	elif p.x > C.BARRACKS_X:
		q.x = remap(p.x,C.BARRACKS_X,C.MAP_WIDTH,_width*0.82,_width)
	return q


func _unmap(q: Vector2) -> Vector2:
	if not _layout.is_empty():
		return _open.xf.affine_inverse()*q
	if q.x <= 0:
		return _city_projection().affine_inverse()*q
	var p := _projection.affine_inverse()*q
	if q.x < _width*0.24:
		p.x = remap(q.x,0,_width*0.24,C.GATE_X,C.NEAR_END)
	elif q.x > _width*0.82:
		p.x = remap(q.x,_width*0.82,_width,C.BARRACKS_X,C.MAP_WIDTH)
	return p


func set_viewport_size(size: Vector2) -> void:
	if size.x <= 0 or size.y <= 0:
		return
	_zoom = size.y/720.0
	_width = size.x/_zoom
	_projection = projection(_width)
	if _layout:
		_sync_layout()
		if _in_city and not _layout.has("wall_x"):
			_cam_x = min_camera_x()
	gate_road_min = 96.0*(_width/1280.0)
	_exiting.clear()
	_march_fraction = 0.0
	_ground.queue_redraw()
	_street.queue_redraw()
	_position_layers()
	if _battle != null:
		_actors.motion.clear()
		_smooth_feet.clear()
		_fx.last_seen.clear()
		sync_state()


# In field mode camera offsets are in projected pixels relative to the seam.
# City slots retain their own legacy grid. A world point stays affine across
# the gate, including the parts of a warning circle outside the play area.
func field_camera_x() -> float:
	if _layout.has("wall_x"):
		return -_width*.5+(_width*.5-minf(_width*.28,385.))/_view
	return -_width*.5+(_width*.5-minf(_width*.14,205.))/_view if _layout else 0.0


func focus_gate() -> void:
	_cam_y = 0
	set_camera_x(field_camera_x())


func focus_world(pos: Vector2) -> void:
	if _layout and pos.is_finite():
		var center := _map(pos)-Vector2(_width,720)*0.5
		_cam_y = center.y
		set_camera_x(center.x if _layout.has("wall_x") else maxf(center.x,-_width*.5+_width*.24/_view))


func browse_world(pos: Vector2, outside := false) -> void:
	if not _layout or not pos.is_finite():
		return
	if outside and _layout.has("wall_x"):
		_cam_y = _map(pos).y-360
		set_camera_x(maxf(_map(pos).x-_width*.5,-_width*.5+_width*.22/_view))
		return
	if outside or pos.x>=_layout.gate.x:
		focus_world(pos)
		return
	var center := _map(pos)-Vector2(_width,720)*.5
	_cam_y = center.y
	set_camera_x(center.x)


func visible_world_rect() -> Rect2:
	var r := _visible_area()
	return Rect2(_unmap(r.position),_unmap(r.end)-_unmap(r.position))


func min_camera_x() -> float:
	if _layout.has("wall_x"):
		return _map(_layout.yard.position).x-148+_width*.5*(1./_view-1.)
	if _layout:
		return -_width+_width*0.5*(1.0/_view-1.0)
	return -C.MAP_WIDTH-_camera_extra()


func max_camera_x() -> float:
	if _layout:
		return _open.land.end.x+335-_width*0.5*(1.0+1.0/_view)
	return _camera_extra()


func _camera_extra() -> float:
	# Only a magnified view needs extra travel to reach the ends of a plate.
	return C.MAP_WIDTH*maxf(0.0,1.0-1.0/_view)*0.5


func camera_x() -> float:
	return _cam_x


func in_city() -> bool:
	return _in_city


func city_camera_ratio() -> float:
	if _layout:
		return clampf(inverse_lerp(field_camera_x(),min_camera_x(),_cam_x),0,1)
	return clampf(-_cam_x/C.MAP_WIDTH,0,1)


func set_camera_x(x: float) -> void:
	_cam_x = clampf(x,min_camera_x(),max_camera_x())
	if _layout.has("wall_x"):
		_in_city = _cam_x+_width*.5 < _map(_layout.gate).x
	elif not _in_city and city_camera_ratio() >= 0.48:
		_in_city = true
	elif _in_city and city_camera_ratio() <= 0.30:
		_in_city = false
	_position_layers()


func pan_camera_by_screen_dx(dx: float) -> void:
	if _layout:
		set_camera_x(_cam_x+dx/(_zoom*_view))
		return
	set_camera_x(_cam_x+dx/(_zoom*_view*_projection.x.x))


func pan_view(delta_screen: Vector2) -> void:
	if _layout or _view > 1:
		_cam_y += delta_screen.y/(_zoom*_view)
	pan_camera_by_screen_dx(delta_screen.x)


func set_view_zoom(zoom: float, focus_screen := Vector2(-1,-1)) -> void:
	var focus: Vector2 = focus_screen/_zoom
	var center := Vector2(_width,720)*0.5
	if focus_screen.x < 0 or focus_screen.y < 0:
		focus = center
	var old := _view
	if _layout:
		_view = clampf(zoom,0.515 if _layout.has("wall_x") else 0.72,1.85)
		var correction := (focus-center)*(1/old-1/_view)
		_cam_y += correction.y
		set_camera_x(_cam_x+correction.x)
		return
	_view = clampf(zoom,0.85,1.85)
	if minf(old,1.0) != minf(_view,1.0):
		_ground.queue_redraw()
	var shift := (focus-center)*(1/old-1/_view)
	_cam_y += shift.y
	set_camera_x(_cam_x+shift.x/_projection.x.x)


func view_zoom() -> float:
	return _view


func reset_view_zoom() -> void:
	if not _layout:
		_cam_y = 0
	set_view_zoom(1.0)


func set_visual_variants(map: Dictionary) -> void:
	if map == _visual_variants:
		return
	_visual_variants = map.duplicate(true)
	if _actors.has_method("set_visual_variants"):
		_actors.call("set_visual_variants",_visual_variants)
	_field.queue_redraw()


func set_hp_bar_mode(mode: String) -> void:
	if mode in ["always","smart","minimal"]:
		_actors.bar_mode = mode
		_update_bars()


func hp_bar_mode() -> String:
	return _actors.bar_mode


func set_shake_enabled(enabled: bool) -> void:
	_shake = enabled
	_position_layers()


func shake_enabled() -> bool:
	return _shake


func show_world_bars(enabled := true) -> void:
	_overlay.show_world_bars = enabled
	_field.queue_redraw()


func _tray_shift() -> float:
	# Portraits and temporary orders overlay the painting. Neither changes
	# the shared camera used by scouting, battle, pause and recovery.
	return 0.0


func _position_layers() -> void:
	var y_limit := 360*absf(1-1/_view)
	if _layout:
		_cam_x = clampf(_cam_x,min_camera_x(),max_camera_x())
		var half := 360/_view
		var city_weight := 0. if _layout.has("wall_x") else smoothstep(0.30,0.88,city_camera_ratio())
		var street_limit := maxf(0,360-half)
		var low := lerpf(_open.land.position.y-210+half-360,-street_limit,city_weight)
		var high := lerpf(_open.land.end.y+(304.0 if _layout.has("wall_x") else 185.0)-half-360,street_limit,city_weight)
		_cam_y = clampf(_cam_y,low,high)
	else:
		_cam_y = clampf(_cam_y,-y_limit,y_limit)
	var drift := Vector2.ZERO
	if _shake and not _overlay.get("precision",false) and not _actors.paused and not _overlay.get("hold_flag_mode",false) and _overlay.get("summon_card_id","") == "":
		drift = _fx.shake("screen")
	_field.scale = Vector2.ONE*_view*_zoom
	_field.position = (Vector2(_width,720)*0.5*(1-_view)-Vector2(_cam_x if _layout else _cam_x*_projection.x.x,_cam_y)*_view+drift)*_zoom
	if _layout:
		_open.transform = _field.transform
	_ground.position = _field.position
	_ground.scale = _field.scale
	_field.queue_redraw()


func world_to_screen(pos: Vector2) -> Vector2:
	return _map(pos)*_field.scale+_field.position


func screen_to_world(screen_pos: Vector2) -> Vector2:
	var p := _unmap((screen_pos-_field.position)/_field.scale)
	if _layout:
		return p
	var edge := C.GATE_X-15.0
	if absf(p.x-edge) < 0.001 and world_to_screen(Vector2(edge,p.y)).x == screen_pos.x:
		p.x = edge
	return p


func pick_lane(screen_pos: Vector2) -> int:
	if _layout:
		return -1
	var p := screen_to_world(screen_pos)
	if p.x < C.GATE_X-15.0 or p.x > C.MAP_WIDTH+0.001:
		return -1
	for lane in 2:
		if absf(p.y-C.LANE_Y[lane]) <= LANE_HALF+0.001:
			return lane
	return -1


func city_slot_screen_rect(key: String) -> Rect2:
	if _state.is_empty():
		return Rect2()
	var city: Dictionary = _state.city
	var point := Citadel.anchor(key,city)
	if not point.is_finite():
		return Rect2()
	var building: Dictionary = city.buildings.get(key,{})
	if building.is_empty() and key.begins_with("plot_"):
		building = city.buildings.get(city.plots[Citadel.PLOTS.find(point)],{})
	var box := Citadel.footprint(building.get("kind",""))
	var anchor := (_city_projection()*point)*_field.scale+_field.position if _layout else world_to_screen(point)
	return Rect2(anchor+box.position*_field.scale,box.size*_field.scale)


func pick_city_slot(screen_pos: Vector2) -> Dictionary:
	if _state.is_empty() or not Rect2(Vector2.ZERO,Vector2(_width,720)*_zoom).has_point(screen_pos):
		return {}
	for place in Citadel.slots(_state.city):
		var box := city_slot_screen_rect(Citadel.key_of(place))
		if box.has_point(screen_pos):
			place.screen_rect = box
			return place
	return {}


func _at_pixel(screen_pos: Vector2) -> Dictionary:
	if not Rect2(Vector2.ZERO,Vector2(_width,720)*_zoom).has_point(screen_pos):
		return {}
	var p := (screen_pos-_field.position)/_field.scale
	var units: Array = _state.get("units",[])
	var closest := INF
	var result := {}
	for i in range(units.size()-1,-1,-1):
		var u: Dictionary = units[i]
		var h: float = u.height
		if _layout:
			# Give a contact point precedence even behind a taller front rank.
			var dist: float = (p-u.feet).length_squared()
			if dist < 22*22 and dist-500 < closest:
				result = u
				closest = dist-500
		var half := Vector2(clampf(u.part.region.size.aspect()*h*0.43,20,65),h*0.54)
		var d: Vector2 = (p-u.feet+Vector2(0,h*0.46))/half
		if absf(d.x) <= 1 and absf(d.y) <= 1 and d.length_squared() < closest:
			closest = d.length_squared()
			result = u
	return result


func unit_feet(uid: int) -> Vector2:
	if not _by_id.has(uid):
		return Vector2.INF
	return _by_id[uid].feet*_field.scale+_field.position


func unit_center(uid: int) -> Vector2:
	var u: Dictionary = _by_id.get(uid,{})
	if not u:
		return Vector2.INF
	var center: Vector2 = (u.feet-Vector2(0,u.height*0.46))*_field.scale+_field.position
	return center if _layout else to_global(center)


func unit_at_screen(screen_pos: Vector2) -> Dictionary:
	var u := _at_pixel(screen_pos)
	if u.is_empty():
		return {}
	var status := []
	for key in ["root","slow","poison","frost"]:
		if u.get(key+"_until",0) > _state.tick:
			status.append(key)
	if u.initial_max_hp > u.current_max_hp:
		status.append("decay")
	return {"id":u.uid,"kind":u.kind,"name":u.name,"enemy":u.enemy,"hp":u.hp,
		"max_hp":u.initial_max_hp,"healable_hp":u.current_max_hp,
		"decay_loss":u.initial_max_hp-u.current_max_hp,"lane":u.get("lane",-1),
		"feet_screen":unit_feet(u.uid),"world_pos":u.display_pos,
		"organs":u.organs.duplicate(),"status":status,"is_boss":u.is_boss,
		"enraged":u.get("enraged",false),"atk":u.damage,"speed":u.speed,
		"screen_pos":(u.feet-Vector2(0,u.height*0.46))*_field.scale+_field.position}


func set_inspected_unit(unit_id: int) -> void:
	_actors.inspected = unit_id
	_update_bars()


func _update_bars() -> void:
	_dirty = true
	for u in _state.get("units",[]):
		_actors.opacity[u.uid] = float(_actors.wants_bar(u))
	_field.queue_redraw()


func set_preview_state(snapshot: Dictionary) -> void:
	if not _preview:
		if not snapshot.get("city",{}).has("field"):
			_overlay.clear()
		bind(null)
		_preview = true
	var city: Dictionary = snapshot.get("city",{}).duplicate(true)
	if city.is_empty():
		_state.clear()
		_sync_layout()
		_field.queue_redraw()
		return
	city.gate_hp = snapshot.get("gate_hp",city.get("gate_hp",C.GATE_HP))
	var previous: Dictionary = _state.get("city",{})
	if not previous.is_empty():
		if previous.get("cards",{}) != city.get("cards",{}) or snapshot.get("forging",false):
			_citadel.busy(Citadel.FIXED.workshop)
		if city.gate_hp > previous.gate_hp:
			if _layout.has("wall_x"):
				_open.wall.repair(_fx.clock)
			_repaired = true
		for id in city.buildings:
			if previous.buildings.get(id,{}) != city.buildings[id]:
				_citadel.busy(Citadel.anchor(id,city))
	for slot in city.barracks:
		var id: String = slot.get("card_id","")
		if not slot.has("card"):
			slot.card = City.resolve_card(city,city.cards[id]) if id in city.get("cards",{}) else {}
		slot.progress = slot.get("progress",0.0)
	var wave: Dictionary = snapshot.get("wave_spec",{}).duplicate(true)
	wave.theme = snapshot.get("theme",wave.get("theme","fog_crossing"))
	wave.wave_type = wave.get("wave_type","")
	wave.camp_hp = wave.get("camp_hp",C.CAMP_HP)
	var enemy: Variant = snapshot.get("enemy_preview",{})
	var lanes := []
	for lane in 2:
		var hp := C.POST_HP
		var scout := ""
		if enemy is Dictionary:
			hp = enemy.get("post_hp",hp)
		elif enemy is Array:
			for row in enemy:
				if row is Dictionary and row.get("lane",-1) == lane:
					scout = row.get("kind","")
					if scout != "":
						break
		lanes.append({"post_hp":hp,"scout":scout,"command":Battle.ATTACK,"control_x":C.NEAR_END,"front_x":C.GATE_X})
	_state = {"city":city,"gate_max_hp":snapshot.get("gate_max_hp",C.GATE_HP),"wave":wave,
		"enemy_preview":enemy,"tick":0,"camp_hp":wave.camp_hp,"lanes":lanes,"units":[],"orders":[],
		"result":"","window_open":false}
	_state.field = snapshot.get("field",city.get("field",{}))
	_sync_layout()
	_position_layers()


func bind_battle(battle) -> void:
	bind(battle)


func sync_state() -> void:
	_dirty = true
	_refresh()


func bind(battle) -> void:
	if is_instance_valid(_last_burst):
		_last_burst.queue_free()
	_battle = battle
	_dirty = true
	_by_id.clear()
	_smooth_feet.clear()
	_exiting.clear()
	_march_fraction = 0.0
	_fx = Effects.new()
	_open.wall.reset_impacts()
	_state = {}
	_preview = false
	_actors.reset()
	set_visual_variants(_visual_variants)
	_citadel = Citadel.new()
	_repaired = false
	_pressure = 0.0
	_position_layers()
	if battle != null:
		# A restored paused step may already be suppressing a post.
		for event in battle.events:
			if event.type == "suppress":
				_fx.suppressed[event.lane] = event.tick
	else:
		_sync_layout()
	_refresh()


func _snapshot_changed(d: Dictionary) -> bool:
	# Orders can be issued while paused, before the next simulation tick.
	if _dirty or d.tick != _cached_tick or d.units.size() != _cached_unit_count \
			or d.result != _cached_result or d.sequence != _state.sequence:
		return true
	for unit in d.units:
		var cached: Dictionary = _by_id.get(unit.uid,{})
		if cached.is_empty() or unit.hp != cached.hp or unit.current_max_hp != cached.current_max_hp:
			return true
	return false


func _refresh(delta := 0.0, snapshot := {}) -> void:
	if _battle != null:
		# consume_events can refresh several ticks before the corresponding
		# visual delta arrives. Keep the remainder for smooth street movement.
		if _snapshot_changed(_battle.d):
			var previous := _state
			if snapshot:
				# HUD and stage read the same public data for this tick. Depth
				# sorting and render fields belong exclusively to the stage.
				_state = snapshot.duplicate()
				var rows: Array = snapshot.units.duplicate()
				for i in rows.size():
					rows[i] = rows[i].duplicate()
				_state.units = rows
			else:
				_state = _battle.ui_state()
			_sync_layout()
			if _layout:
				_field_targets(previous)
			else:
				_formation_targets(previous)
			# last_seen holds references. Gliding updates those same objects.
			_fx.remember(_state.units)
			if _layout.has("wall_x") and previous.is_empty():
				_open.wall.restore(_state)
				# A cold snapshot already displays the completed simulation step.
				_march_fraction = C.STEP
			_march_fraction -= (_state.tick-previous.get("tick",_state.tick))*C.STEP
			_cached_tick = _state.tick
			_cached_unit_count = _state.units.size()
			_cached_result = _state.result
			_dirty = false
		if delta > 0:
			_march_fraction = clampf(_march_fraction+delta,0,C.STEP)
			_glide(delta)
		var hover = _overlay.get("hover_world")
		_actors.hovered = _at_pixel(world_to_screen(hover)).get("uid",-1) if hover is Vector2 and hover.is_finite() else -1
		# A shared final-step snapshot is followed by tick_visual. Resolve
		# poses after gliding, or on demand for a camera-only redraw or death.
		var view := _visible_area() if _layout.has("wall_x") else Rect2()
		_actors.update_motion(_state.units,_state.tick,delta,_fx,view,not snapshot.is_empty())
	if not _state.is_empty():
		var boss: bool = _state.units.any(func(u): return u.is_boss)
		var danger: bool = _state.city.gate_hp < 0.35*_state.get("gate_max_hp",C.GATE_HP) or boss
		if _layout:
			danger = danger or _layout.get("danger",{}).get("level",0)==2
		for line in _state.get("lanes",[]):
			danger = danger or line.get("danger",{}).get("level",0) == 2
		_citadel.update(delta,danger,_overlay.get("selected_city_plot",-1),_fx.blood_moon())
		_pressure = move_toward(_pressure,float(boss),delta*1.8)
	_position_layers()


# Feet are in unzoomed plate pixels. The simulation's nearest opponent can
# be across the entire map, even under RETREAT. Only close ranks make contact.
func _formation_targets(previous: Dictionary) -> void:
	var units: Array = _state.units
	_by_id.clear()
	for u in units:
		_by_id[u.uid] = u
	for id in _smooth_feet.keys():
		if not _by_id.has(id):
			_smooth_feet.erase(id)
			_exiting.erase(id)
	for u in units:
		var target: Dictionary = _by_id.get(u.target,{})
		u.target_in_reach = not target.is_empty() and Vector2(target.x-u.x,target.y-u.y).length() <= u.reach+1
		u.visual_engaged = u.to_lane < 0 and u.queue == 0 and u.reach <= 45 and u.target_in_reach
		u.backline = not u.is_boss and u.kind in ["archer","spider","enemy_spider","necromancer","enemy_mage"]
	_handoff(previous)
	units.sort_custom(func(a,b):
		if a.is_boss != b.is_boss:
			return a.is_boss
		if a.to_lane != b.to_lane:
			return a.to_lane < b.to_lane
		if a.to_lane >= 0 and a.y != b.y:
			return a.y > b.y if a.to_lane == 1 else a.y < b.y
		if a.visual_engaged != b.visual_engaged:
			return a.visual_engaged
		if a.backline != b.backline:
			return b.backline
		if a.enemy != b.enemy:
			return a.enemy
		if a.x == b.x:
			return a.uid < b.uid
		return a.x < b.x if a.enemy else a.x > b.x)
	_fx.sync_warnings(units,_state.tick)
	var road_ends := [_east_road_max(0),_east_road_max(1)]
	var occupied := [[],[]]
	var bosses := []
	for u in units:
		u.east_limit = road_ends[u.lane]
		if _state.camp_hp > 0:
			u.east_limit -= 60 if u.is_boss else EXTRA_REACH.get(u.kind,0)
		var team: Array = occupied[int(u.enemy)]
		var p := _map(Vector2(u.x,u.y))
		var last: Dictionary = _fx.last_seen.get(u.uid,{})
		if u.to_lane >= 0:
			p = _bridge_feet(u,p,team)
		elif not u.is_boss:
			p = _rank_feet(u,p,_by_id.get(u.target,{}),team,bosses)
		else:
			p.x = clampf(p.x,_road_start(u.lane),u.east_limit)
		if not u.enemy and not _fx.warnings.is_empty():
			p = _respect_warnings(u,p)
		# Resolve the entire file even on a zero-time event refresh. Neither
		# adjacent ranks nor a boss's clearance depend on render frequency.
		u.target_feet = p
		u.feet = _smooth_feet.get(u.uid,last.get("feet",p))
		if not u.enemy and not _fx.warnings.is_empty():
			var aligned := _respect_warnings(u,u.feet)
			if aligned != u.feet:
				# A true slam can pull a newly spawned unit onto the road.
				# Never send it back to an earlier waypoint on the next step.
				_exiting.erase(u.uid)
			u.feet = aligned
			if _smooth_feet.has(u.uid):
				_smooth_feet[u.uid] = u.feet
		u.display_pos = _unmap(u.feet)
		u.facing_hint = last.get("facing_hint",-1.0 if u.enemy else 1.0)
		if u.is_boss:
			bosses.append(u)
		team.append(u)
	_face_targets()
	units.sort_custom(func(a,b): return a.feet.y < b.feet.y)
	var bars := []
	for u in units:
		Actors.prepare(u,bars)
		u.bar_offset = u.bar-u.feet


# Only newly appended auto batches can inherit a march. Look up the old
# slot because the simulation may already have switched to its pending card.
# A cold bind (including restore) has no prior schedule to replay.
func _handoff(previous: Dictionary) -> void:
	if previous.is_empty():
		return
	var batches: Array = _state.batches
	var released := {}
	for index in range(previous.batches.size(),batches.size()):
		var batch: Dictionary = batches[index]
		if batch.source != "auto" or batch.x != C.GATE_X:
			continue
		if _layout and _release_file(previous,batch,released):
			continue
		for slot in previous.supply.marches if previous.has("supply") else previous.city.barracks:
			if batch.get("instance_id",slot.instance_id) != slot.instance_id:
				continue
			if slot.get("count",batch.count) != batch.count:
				continue
			if slot.card_id != batch.card_id or (not _layout and slot.lane != batch.lane) or slot.next_tick != batch.tick:
				continue
			var members: Array = _state.units.filter(func(u):
				return u.batch_id == batch.id and u.parent_uid < 0 and not u.enemy and u.id == batch.card_id)
			members.sort_custom(func(a,b): return a.uid < b.uid)
			var spot := Citadel.anchor(slot.instance_id,previous.city)
			var info := Citadel.route(slot,spot,_city_projection())
			for i in members.size():
				_start_exit(members[i],batch,info,i,maxf(0,_march_fraction) if slot.remaining_ticks == 0 else 0.)
			break
	# A gate assault can begin after dispatch, while the tail is still inside.
	for uid in _exiting:
		var u: Dictionary = _by_id[uid]
		var exit: Dictionary = _exiting[uid]
		if not exit.urgent and _gate_alarm(u):
			exit.urgent = true
			exit.step_idx = exit.path.size()-1


# Manual and full-roster release can both happen between two battle ticks.
# The batch links real new units to their former places inside the gate.
func _release_file(previous: Dictionary, batch: Dictionary, released: Dictionary) -> bool:
	var members := []
	for u in _state.units:
		if u.batch_id==batch.id and u.parent_uid<0 and u.get("team",0)>0:
			members.append(u)
	if not members:
		return false
	members.sort_custom(func(a,b): return a.uid<b.uid)
	var city := _city_projection()
	var gate := city*Citadel.ARCH
	for u in members:
		var index: int = released.get(u.team,0)
		released[u.team] = index+1
		var p := Citadel.assembly_point(previous,city,u.team,index)
		var path := PackedVector2Array([p,gate+Vector2(-67,48),gate+Vector2(-13,0),gate])
		var urgent := _gate_alarm(u)
		_smooth_feet[u.uid] = p
		_exiting[u.uid] = {"path":path,"step_idx":path.size()-1 if urgent else 1,
			"urgent":urgent,"pace":maxf(470.,p.distance_to(gate)*1.65)}
		_actors.seed_motion(u.uid,p,0.,p.direction_to(gate),_fx.clock)
	return true


func _gate_alarm(u: Dictionary) -> bool:
	if _layout:
		return u.visual_engaged or _state.units.any(func(other):
			return other.enemy and Vector2(other.x,other.y).distance_to(_layout.gate)<90)
	return u.visual_engaged or _state.units.any(func(other):
		return other.enemy and other.lane == u.lane and other.x < C.GATE_X+70)


func _start_exit(u: Dictionary, batch: Dictionary, info: Dictionary, index: int, fraction: float) -> void:
	var path: PackedVector2Array = info.path.duplicate()
	var arch_y: float = path[-1].y
	# Seed from the last displayed sub-tick before advancing this frame.
	var entry := Citadel.member(info,index,-fraction)
	if batch.tick == 0:
		entry.feet = Vector2(-12-index*34,arch_y)
		entry.distance = 0.0
		entry.step_idx = path.size()
	var urgent := _gate_alarm(u)
	if urgent:
		if batch.tick == 0:
			entry.feet = Vector2(-6,arch_y+index*12)
		entry.step_idx = path.size()+2
	var s := _width/1280.0
	if _layout:
		path.append(Vector2(0,arch_y))
		_smooth_feet[u.uid] = entry.feet
		_exiting[u.uid] = {"path":path,"step_idx":entry.step_idx,"urgent":urgent,
			"pace":maxf(info.pace,310.)}
		_actors.seed_motion(u.uid,entry.feet,entry.distance,entry.dir,_fx.clock)
		return
	var lane_y := _map(Vector2(C.GATE_X,C.LANE_Y[batch.lane])).y
	path.append(Vector2(0,arch_y))
	path.append(Vector2(52*s,arch_y))
	path.append(Vector2(_road_start(batch.lane),lane_y))
	_smooth_feet[u.uid] = entry.feet
	_exiting[u.uid] = {"path":path,"step_idx":entry.step_idx,"lane_y":lane_y,
		"urgent":urgent,"pace":maxf(info.pace,u.speed*_width*0.24/(C.NEAR_END-C.GATE_X))}
	if _actors.has_method("seed_motion"):
		_actors.call("seed_motion",u.uid,entry.feet,entry.distance,entry.dir,_fx.clock,1.0)
	else:
		_actors.motion[u.uid] = {"last":entry.feet,"distance":entry.distance,"dir":entry.dir,
			"last_step":_fx.clock,"weight":1.0}


func _exit_step(u: Dictionary, prior: Vector2, delta: float) -> Vector2:
	var exit: Dictionary = _exiting[u.uid]
	var path: PackedVector2Array = exit.path
	var pace: float = exit.pace
	if _layout:
		# The exit must catch even a boosted wolf already moving outside.
		pace = maxf(pace,u.speed*OpenField.SCALE.x+225.)
	var remaining: float = (1650*_width/1280.0 if exit.urgent else pace)*delta
	while exit.step_idx < path.size():
		var goal: Vector2 = path[exit.step_idx]
		if exit.urgent and u.visual_engaged:
			goal = u.target_feet
		var span := prior.distance_to(goal)
		if span > remaining:
			return prior.move_toward(goal,remaining)
		remaining -= span
		prior = goal
		exit.step_idx += 1
	if _layout:
		prior = prior.move_toward(u.target_feet,remaining)
		if not prior.is_equal_approx(u.target_feet):
			return prior
	_exiting.erase(u.uid)
	return prior


func _glide(delta: float) -> void:
	if _layout:
		_field_glide(delta)
		return
	for u in _state.units:
		var prior: Vector2 = u.feet
		var p: Vector2 = u.target_feet
		var distance := prior.distance_to(p)
		if _exiting.has(u.uid):
			p = _exit_step(u,prior,delta)
		else:
			var pace := maxf(32,u.speed*_projection.x.x)
			var catch_up := clampf((distance-pace*C.STEP)*8,0,280)
			p = prior.move_toward(p,(pace+catch_up)*delta)
		if not u.enemy and not _fx.warnings.is_empty():
			p = _respect_warnings(u,p)
		u.feet = p
		u.display_pos = _unmap(p)
		u.bar = p+u.bar_offset
		if absf(p.x-prior.x) > 0.01:
			u.facing_hint = signf(p.x-prior.x)
		elif _fx.clock-_actors.motion.get(u.uid,{}).get("last_step",-1.0) > 0.065:
			u.facing_hint = -1.0 if u.enemy else 1.0
		_smooth_feet[u.uid] = p
	_face_targets()


func _face_targets() -> void:
	for u in _state.units:
		if _exiting.has(u.uid):
			u.facing_hint = 1.0
			continue
		var target: Dictionary = _by_id.get(u.target,{})
		if target.is_empty():
			continue
		var retreat: bool = not u.enemy and _state.lanes[u.lane].command == Battle.RETREAT
		if (retreat or u.to_lane >= 0) and not u.visual_engaged and not _fx.attack.has(u.uid):
			continue
		var dx: float = target.feet.x-u.feet.x
		if absf(dx) > 0.01:
			u.facing_hint = signf(dx)


static func _bridge_track(destination: int) -> float:
	return lerpf(C.BRIDGE_LEFT,C.BRIDGE_RIGHT,0.26 if destination == 1 else 0.74)


func _bridge_feet(u: Dictionary, p: Vector2, team: Array) -> Vector2:
	var approach := absf(u.x-clampf(u.x,C.BRIDGE_LEFT,C.BRIDGE_RIGHT))
	var track := _map(Vector2(_bridge_track(u.to_lane),u.y))
	p.x = lerpf(track.x,p.x,smoothstep(0,64,approach))
	# Follow in short files when a single order sends several ranks over.
	var direction := 1 if u.to_lane == 1 else -1
	for other in team:
		if other.to_lane != u.to_lane or absf(other.target_feet.x-p.x) > 38:
			continue
		var gap: float = (other.target_feet.y-p.y)*direction
		if absf(gap) < 32:
			p.y -= direction*(32-gap)
	var start := _map(Vector2(u.x,C.LANE_Y[u.lane]))
	p.y = start.y+direction*maxf(-38,(p.y-start.y)*direction)
	p.x = clampf(p.x,_road_start(u.lane),u.east_limit)
	if approach > 64:
		var spread := (24.0 if p.x < _width*0.5 else 26.0)*_width/1280.0
		p.y = clampf(p.y,start.y-spread,start.y+spread)
	return p


func _respect_warnings(u: Dictionary, p: Vector2) -> Vector2:
	# Preserve real circle membership in world space. Project a displaced file
	# back along the road first: radial correction alone can push a foot off
	# the shoulder, or even back through the gate.
	var world := _unmap(p)
	var actual := Vector2(u.x,u.y)
	for id in _fx.warnings:
		var warning: Dictionary = _fx.warnings[id]
		var origin := Vector2(warning.x,warning.y)
		var radius: float = warning.radius
		var inside := actual.distance_to(origin) <= radius
		if inside == (world.distance_to(origin) <= radius):
			continue
		var west := _unmap(Vector2(gate_road_min,0)).x
		var east := _unmap(Vector2(u.east_limit,0)).x
		if inside and absf(world.y-origin.y) >= radius:
			world.y = actual.y
		var half := sqrt(maxf(0,radius*radius-pow(world.y-origin.y,2)))
		if inside:
			world.x = clampf(world.x,origin.x-half,origin.x+half)
			world.x = move_toward(world.x,origin.x,0.5)
		else:
			var left := origin.x-half-0.5
			var right := origin.x+half+0.5
			world.x = left if right > east or (left >= west and world.x < origin.x) else right
		world.x = clampf(world.x,west,east)
		p = _map(world)
	# Overlapping warnings may demand incompatible visual offsets.
	if _fx.warnings.size() > 1:
		for warning in _fx.warnings.values():
			var origin := Vector2(warning.x,warning.y)
			if (actual.distance_to(origin) <= warning.radius) != (world.distance_to(origin) <= warning.radius):
				return _map(actual)
	return p


# The upper road skirts the outer tower. The lower road meets the apron
# earlier, but both waiting files must clear the west HUD button.
func _road_start(lane: int) -> float:
	return gate_road_min+(96.0 if lane == 0 else 22.0)*(_width/1280.0)


func _east_road_max(lane: int) -> float:
	var s := _width/1280.0
	if _state.camp_hp <= 0:
		return _width-68*s
	# The standing post also blocks its own garrison. Do not chase the
	# impact shake with the formation, or idle feet would slide every hit.
	if _state.lanes[lane].post_hp > 0:
		return _post_rect(lane,"barrack",false).position.x-FRONT_MARGIN
	var kind := _camp_kind()
	return _camp_rect(kind,false).position.x+APPROACH[kind][lane].x*s-FRONT_MARGIN


func _siege_contact(key: String, lane: int) -> Vector2:
	if _layout:
		return _layout.gate+Vector2(5,-28) if key=="gate" else _layout.camp+Vector2(39,-41)
	var s := _width/1280.0
	var y := _map(Vector2(C.CAMP_X,C.LANE_Y[lane])).y
	if key == "post":
		return _unmap(Vector2(_post_rect(lane,"barrack",false).position.x+10*s,y-21*s))
	if key == "camp" and _state.camp_hp > 0:
		var kind := _camp_kind()
		var approach: Vector3 = APPROACH[kind][lane]
		return _unmap(Vector2(_camp_rect(kind,false).position.x+approach.y*s,y+approach.z*s))
	return Effects.siege_anchor(key,lane)


func _rank_feet(u: Dictionary, p: Vector2, target: Dictionary, team: Array, bosses: Array) -> Vector2:
	var home := 1 if u.enemy else -1
	var center := _map(Vector2(u.x,C.LANE_Y[u.lane]))
	var side := -1 if p.y < center.y or (p.y == center.y and u.uid%2 == 0) else 1
	var s := _width/1280.0
	var west := _road_start(u.lane)
	var east: float = u.east_limit
	var gate: bool = p.x <= west+38*s
	var siege: bool = p.x >= east-76*s or (not u.enemy and p.x >= east-u.reach*s)
	var retreat: bool = not u.enemy and _state.lanes[u.lane].command == Battle.RETREAT
	var file_line: bool = (gate or siege) and not u.visual_engaged
	var contact := Vector2.ZERO
	if u.visual_engaged:
		contact = _map(Vector2(target.x,target.y))
		if p.x != contact.x:
			home = int(signf(p.x-contact.x))
		if target.has("target_feet"):
			contact = target.target_feet
		elif target.visual_engaged and target.target == u.uid:
			# Assign the first of a reciprocal pair about their true midpoint.
			contact = (p+contact)*0.5-MELEE_SLOTS[0]*Vector2(home,side)*0.5
		p = contact+MELEE_SLOTS[0]*Vector2(home,side)
	elif file_line:
		# Units at the same siege distance must share a common file origin.
		# Projecting individual simulation file offsets here skews the pitch.
		if siege and p.x >= east-12*s:
			u.file_origin = east
			for other in team:
				if other.lane == u.lane and other.has("file_origin"):
					u.file_origin = other.file_origin
					break
			p.x = u.file_origin
			# Lead with the row facing the near parapet or the foot of the stairs.
			p.y = center.y+(20 if u.lane == 0 else -20)*s
	elif u.backline:
		p.y = center.y+side*31
		for other in team:
			if other.lane != u.lane or other.to_lane >= 0 or other.backline:
				continue
			var lead: float = (p.x-other.target_feet.x)*home
			if lead >= -20 and lead < 50:
				p.x = other.target_feet.x+home*50
				if absf(other.target_feet.y-p.y) < 14:
					side = -side
					p.y = center.y+side*31
				break
	else:
		var dy: float = u.y-C.LANE_Y[u.lane]
		p += Vector2(-dy*0.62,dy*1.55)
	if gate and u.enemy and u.visual_engaged:
		# Leave room for the defending melee rank between attacker and gate.
		p.x = maxf(p.x,west+46)
	p.x = clampf(p.x,west,u.get("file_origin",east))
	# Both factions yield the shoulder line to a boss, including guards
	# summoned on its own exact simulation point.
	for boss in bosses:
		var shoulder: Vector2 = boss.target_feet
		if absf(shoulder.y-p.y) < 64 and absf(shoulder.x-p.x) < 45:
			home = (1 if u.enemy else -1) if absf(shoulder.x-p.x) < 12 else int(signf(p.x-shoulder.x))
			if shoulder.x-55 < west:
				home = 1
			elif shoulder.x+55 > east:
				home = -1
			p.x = shoulder.x+home*55
			if not u.visual_engaged:
				p.y = center.y+side*24
	var best := p
	var score := INF
	var slots := MELEE_SLOTS.size() if u.visual_engaged else 12
	if file_line:
		slots = maxi(12,team.size()+4)
	for rank in slots:
		var trial := p
		var file := floori(rank/3.0)
		if u.visual_engaged:
			trial += (MELEE_SLOTS[rank]-MELEE_SLOTS[0])*Vector2(home,side)
		elif file_line:
			# Keep two clear rows and extend the formation down the road,
			# even when three barracks send more than twelve waiting troops.
			file = floori(rank/2.0)
			trial.x += (1 if gate else -1)*(file*44+9*(rank%2))*s
			if trial.x > east:
				continue # A longer pose needs the next full slot, never a half-rank.
			var near_row := rank%2 == 0
			if siege and u.lane == 1:
				near_row = not near_row
			trial.y = center.y+(20 if near_row else -20)*s
		elif rank > 0:
			trial.x += home*RANK_OFFSETS[file]
			trial.y = center.y+side*[34,-34,0][rank%3]
		trial.x = clampf(trial.x,west,east)
		if gate or siege or retreat:
			var spread := (24.0 if gate or retreat else 26.0)*s
			trial.y = clampf(trial.y,center.y-spread,center.y+spread)
		if not u.enemy and not _fx.warnings.is_empty():
			trial = _respect_warnings(u,trial)
		var cost := trial.distance_to(p)*0.16
		if file_line and cost >= score and _fx.warnings.is_empty():
			break
		# All overlap penalties are nonnegative. Ties retain the first slot.
		if cost >= score:
			continue
		for other in team:
			var diff: Vector2 = (other.target_feet-trial).abs()
			if diff.y > 90 or diff.x > 70:
				continue
			var heavy: bool = other.is_boss or other.kind in ["brute","enemy_brute"] or u.kind in ["brute","enemy_brute"]
			var gap := 68.0 if heavy else 54.0
			cost += maxf(0,gap-diff.x-diff.y*0.65)
			cost += maxf(0,30-diff.length())*(10 if file_line else 3)
			if cost >= score:
				break
		if cost < score:
			score = cost
			best = trial
		if cost <= 0:
			break
	return best


# A boss kill can end the wave in this very tick. The results page covers
# the field and can stop ticking it. Carry just the three sparks across
# that cut, on one transient, input-free canvas in front of the transition.
class LastBurst extends Node2D:
	var phase := .0

	func play() -> void:
		z_index = 1
		var tween := create_tween()
		tween.tween_method(_advance,0.,1.,1.05)
		tween.tween_callback(queue_free)

	func _advance(t: float) -> void:
		phase = t
		queue_redraw()

	func _draw() -> void:
		var lights := []
		Effects._finale(self,Vector2.ZERO,phase,lights)
		Effects.draw_tail(self,[],lights)


func _carry_finale() -> void:
	for index in _fx._active:
		var effect := _fx.pool[index]
		if effect.type!="finale" or effect.start!=_fx.clock or effect.style=="transition":
			continue
		_last_burst = LastBurst.new()
		_last_burst.position = world_to_screen(effect.p)
		_last_burst.scale = _field.scale
		effect.style = "transition"
		add_child(_last_burst)
		_last_burst.play()
		return


func consume_events(events: Array, snapshot := {}) -> void:
	# Events may refer to a plot built since the previous UI snapshot.
	var city: Dictionary = _battle.d.city if _battle != null else _state.get("city",{})
	var victory := false
	for e in events:
		if e.type=="wave_end" and e.result==Battle.VICTORY_BOSS:
			victory = true
		if e.type in ["city_build","city_upgrade"]:
			_citadel.busy(Citadel.anchor(e.instance_id,city))
		elif e.type == "city_repair":
			_repaired = true
		elif e.type in ["kill","despawn","recycle"] and _layout.has("wall_x") and _by_id.has(e.uid):
			_actors.resolve_pose(_by_id[e.uid],_state.tick,_fx)
		elif e.type == "furnace_distill":
			_citadel.flare_furnace()
	if _layout.has("wall_x"):
		_open.wall.record(events,_fx.clock)
	_fx.consume(events,city,_siege_contact)
	if victory and is_inside_tree():
		_carry_finale()
	_dirty = true
	_refresh(0.0,snapshot)


func tick_visual(delta: float, paused: bool) -> void:
	if paused != _actors.paused:
		_dirty = true
	_actors.paused = paused
	var elapsed := 0.0 if paused else maxf(delta,0)
	if elapsed > 0:
		_fx.advance(elapsed)
	_refresh(elapsed)


func set_overlay(overlay: Dictionary) -> void:
	if _overlay == overlay:
		return
	if not _layout:
		_dirty = true
	_overlay = overlay.duplicate(true)
	_position_layers()


func _glow(canvas: Node2D, p: Vector2, size: Vector2, tint: Color) -> void:
	canvas.draw_texture_rect(LIGHT,Rect2(p-size*0.5,size),false,tint)


func _poly(canvas: Node2D, coords: Array, tint: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0,coords.size(),2):
		points.append(Vector2(coords[i],coords[i+1]))
	Ink.fill(canvas, points,tint)
	points.append(points[0])
	Ink.polyline(canvas, points,tint,0.8,true)


func _gem(canvas: Node2D, p: Vector2, r: float, color: Color) -> void:
	Ink.fill(canvas, [p+Vector2.UP*r,p+Vector2.RIGHT*r*0.68,p+Vector2.DOWN*r,p+Vector2.LEFT*r*0.68],color)
	Ink.fill(canvas, [p+Vector2.UP*r,p,p+Vector2.LEFT*r*0.68],color.lightened(0.64))
	Ink.fill(canvas, [p+Vector2.DOWN*r,p,p+Vector2.RIGHT*r*0.68],color.darkened(0.43))


func _terrain() -> void:
	if _layout:
		if not _layout.has("wall_x"):
			_open.courtyard(_ground,_width)
		return
	Landscape.paint(_ground,_projection,_width,_view)


func _visible_area() -> Rect2:
	return Rect2(-_field.position/_field.scale,Vector2(_width,720)/_view)


func _paint() -> void:
	if _layout:
		_paint_open_field()
		return
	var c := _field
	var time := _fx.clock
	var visible_area := _visible_area()
	var theme: String = _state.get("wave",{}).get("theme","fog_crossing")
	Landscape.atmosphere(c,visible_area,_width,theme,time,_pressure)
	if _state.is_empty():
		return
	if visible_area.position.x < -60:
		_citadel.paint(c,_city_projection(),_state,_overlay,time,visible_area,_visual_variants)
	var gate_visible := visible_area.position.x < _width*0.22 and visible_area.end.x > -_width*0.21
	if gate_visible:
		_castle_back()
	if visible_area.end.x >= _width*0.77:
		_camp()
	for lane in 2:
		if visible_area.end.x >= _map(Vector2(C.BARRACKS_X,C.LANE_Y[lane])).x-110:
			_post(lane)
		if not _preview:
			_lane_marks(lane)
	if _preview:
		if gate_visible:
			_castle_arch_front()
		Landscape.motes(c,visible_area,time)
		return
	_orders()
	var counts := [0,0]
	var units: Array = _state.units
	for u in units:
		if u.to_lane >= 0:
			counts[u.to_lane] += 1
	var preview: Dictionary = _overlay.get("transfer_preview",{})
	for lane in 2:
		if preview.get("to_lane",-1) == lane and preview.get("ok",true):
			_transfer(lane,preview.get("count",0),true)
		elif counts[lane] > 0:
			_transfer(lane,counts[lane],false)
	if _cam_x != 0 or _view > 1:
		units = units.filter(func(u): return visible_area.grow(90 if not u.is_boss else 190).has_point(u.feet))
	_fx.atmosphere(c,visible_area)
	var rims := _fx.ground(c,_map,units,_state.tick)
	var actors := units
	if visible_area.position.x < 130:
		var queue := Citadel.rally(_state,_city_projection(),maxf(0,_march_fraction),_citadel.routes)
		if not queue.is_empty():
			actors = units+Citadel.march(queue,_fx,_state.tick,visible_area,_visual_variants)
			actors.sort_custom(func(a,b): return a.feet.y < b.feet.y)
	_actors.render_army(c,actors,_state.tick,_fx)
	if gate_visible:
		_castle_arch_front()
	# Persistent frost is independent of transient hit FX, webs and poison.
	for u in units:
		if u.frost_until > _state.tick:
			_fx.frost_ring(c,u.feet,u.uid)
	_fx.danger_marks(c,units,rims)
	_fx.draw(c,_map,visible_area,_shake)
	_draw_popups(_map,visible_area)
	for lane in 2:
		var line: Dictionary = _state.lanes[lane]
		if line.command == Battle.HOLD:
			_flag_top(_map(Vector2(line.hold_x,C.LANE_Y[lane])),SEA)
	_hover()
	Landscape.motes(c,visible_area,time)


func boss_banner() -> Dictionary:
	var row := _fx.latest_omen()
	if row.is_empty():
		return {}
	return {"kind":row.kind,"tint":row.tint,"phase":(_fx.clock-row.start)/Effects.OMEN_TIME}


func _draw_popups(project: Callable, view: Rect2) -> void:
	if _fx.popups.is_empty():
		return
	var glyphs := []
	var scale := clampf(1./_view,.84,1.45)
	for row in _fx.popups:
		var p: Vector2 = project.call(row.p)
		if not view.grow(220.).has_point(p):
			continue
		var t: float = (_fx.clock-row.start)/Effects.POPUP_TIME
		var bounce := .68+.32*smoothstep(0.,.09,t)+.34*sin(PI*minf(1.,t*4.))
		var size := scale*bounce*(.73 if row.heal else 1.)
		var alpha := 1.-smoothstep(.57,1.,t)
		p.y -= maxf(row.height+15.,81.*scale)
		p += Vector2((1 if glyphs.size()%2 else -1)*t*27.,-68.*t*(2.-t))*scale
		# Stack nearby bursts in plate coordinates without displacing the actors.
		for other in glyphs:
			if absf(other.p.x-p.x)<77.*scale and absf(other.p.y-p.y)<31.*scale:
				p.y = other.p.y-32.*scale
		glyphs.append({"p":p,"size":size,"alpha":alpha,"row":row})
	# One glyph size and two contiguous atlas passes even at the popup limit.
	for outline in [true,false]:
		for entry in glyphs:
			var row: Dictionary = entry.row
			_field.draw_set_transform(entry.p,0.,Vector2.ONE*entry.size)
			if outline:
				_field.draw_string_outline(_font,Vector2(-90,0),row.text,HORIZONTAL_ALIGNMENT_CENTER,
					180,31,7,Color(INK,entry.alpha))
			else:
				_field.draw_string(_font,Vector2(-90,0),row.text,HORIZONTAL_ALIGNMENT_CENTER,
					180,31,Color(row.tint,entry.alpha))
	_field.draw_set_transform(Vector2.ZERO)


func _meter(p: Vector2, width: float, progress: float, tint: Color) -> void:
	if not _overlay.get("show_world_bars",true):
		return
	var left := p-Vector2(width*0.5,0)
	Actors.capsule(_field,left,width,9,Color("111828e0"))
	Actors.capsule(_field,left,width,5,Color("372936"))
	if progress > 0:
		var end := left+Vector2(width*progress,0)
		Ink.line(_field,left,end,tint,5)
		Ink.line(_field,left+Vector2.UP*2,end+Vector2.UP*2,tint.lightened(0.42),1)
	for side in [-1,1]:
		_gem(_field,p+Vector2(side*(width*0.5+3),0),4.2,ArmyTheme.GOLD)


# All building dimensions below are for the 1280-wide painting. Use the
# trimmed sprite's aspect and baseline, including the shorter breached crown.
func _footprint(kind: String, foot: Vector2, width: float) -> Rect2:
	var atlas: Dictionary = ArmyTheme.CELLS.get("landmarks_wc",{})
	if not atlas.has(kind):
		atlas = ArmyTheme.CELLS.structures_wc if ArmyTheme.CELLS.structures_wc.has(kind) \
			else ArmyTheme.CELLS.camps_residents_wc
		if not atlas.has(kind):
			kind = _fallback_camp()
	var src: Rect2 = atlas[kind][0]
	var size := Vector2(width,width/src.size.aspect())*(_width/1280.0)
	return Rect2(foot-Vector2(size.x*0.5,size.y),size)


func _contact(foot: Vector2, width: float) -> void:
	var span := Vector2(width*1.38,width*0.29)
	_glow(_field,foot,span,Color("101728c4"))
	_glow(_field,foot,span*Vector2(0.77,0.54),Color("0c1020ed"))


func _gate_kind(health: float) -> String:
	return "gatehouse_breached" if health < 0.35 else "gatehouse_intact"


func _gate_rect(kind: String) -> Rect2:
	if _layout:
		return _footprint(kind,_map(_layout.gate)+Vector2(-54,79)*(_width/1280.),380)
	var foot := _map(Vector2(C.GATE_X,C.LANE_Y[1]))+Vector2(22,6.4)*(_width/1280.0)
	return _footprint(kind,foot,380)


func _castle_back() -> void:
	var s := _width/1280.0
	var health := clampf(float(_state.city.gate_hp)/_state.get("gate_max_hp",C.GATE_HP),0,1)
	var kind := _gate_kind(health)
	var r := _gate_rect(kind)
	_contact(r.get_center()+Vector2(0,r.size.y*0.41),r.size.x)
	ArmyTheme.draw_structure_wc(_field,kind,r,Color("d5d8e4"))
	if kind == "gatehouse_intact":
		var lamp := r.position+r.size*Vector2(0.61,0.61)
		_glow(_field,lamp,Vector2(104,118)*s,Color("ffb156",0.58+0.08*sin(_fx.clock*7)))
		_glow(_field,lamp,Vector2(28,34)*s,Color("ffe2a2bd"))


# The upper file turns behind the eastern tower. Carry the foreground all
# the way to its outer silhouette so feet cannot reappear on the masonry.
# Follow the stone base above the lower road and keep the arch open.
const ARCH_FRONT := {
	"gatehouse_intact":[Vector2(234,174),Vector2(491,174),Vector2(491,343),
		Vector2(451,349),Vector2(425,364),Vector2(361,378),
		Vector2(334,377),Vector2(321,371),Vector2(321,287),Vector2(317,265),
		Vector2(307,246),Vector2(290,231),Vector2(274,241),Vector2(259,260),
		Vector2(251,286),Vector2(236,292)],
	"gatehouse_breached":[Vector2(767,685),Vector2(1003,685),Vector2(1003,845),
		Vector2(949,858),Vector2(887,876),
		Vector2(861,884),Vector2(851,864),Vector2(851,790),Vector2(845,770),
		Vector2(832,751),Vector2(818,742),Vector2(799,757),Vector2(786,779),
		Vector2(781,801),Vector2(767,801)]}


func _castle_arch_front() -> void:
	var s := _width/1280.0
	var health := clampf(float(_state.city.gate_hp)/_state.get("gate_max_hp",C.GATE_HP),0,1)
	var kind := _gate_kind(health)
	var r := _gate_rect(kind)
	var tex := ArmyTheme.atlas("structures_wc")
	var src: Rect2 = ArmyTheme.CELLS.structures_wc[kind][0]
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	for point: Vector2 in ARCH_FRONT[kind]:
		var t := (point-src.position)/src.size
		points.append(r.position+r.size*t)
		uv.append(point/tex.get_size())
	_field.draw_polygon(points,[Color("d5d8e4")],uv,tex)
	# Both cuts share the same threshold and only the battlements collapse.
	var sill := r.end-Vector2(157,83)*s
	_damage(sill,health,1.4*s)
	if _repaired:
		for side in [-1,1]:
			var p := sill+Vector2(64*side,-96)*s
			for i in 3:
				var point := p+Vector2(-3*(i%2),7*i)*s
				var edge := point+Vector2(23,-3*side)*s
				Ink.line(_field,point,edge,Color("382a27"),7*s,true)
				Ink.line(_field,point,edge,Color("af8863"),4*s,true)
				Ink.circle(_field,point+Vector2.RIGHT*3*s,s,INK)
	_meter(Vector2(r.get_center().x if _layout else 74.,r.position.y-12*s),108,health,Color("7bc9c5"))


func _ruin(kind: String, r: Rect2) -> void:
	var s := r.size.x/180.0
	_contact(r.get_center()+Vector2(0,r.size.y*0.32),r.size.x)
	ArmyTheme.draw_structure_wc(_field,kind,r,Color("d3ccca"))
	# Residual heat and ash are tied to the rubble, even after loading a save.
	for i in 2:
		var root := r.position+r.size*Vector2(0.31+0.35*i,0.68-0.11*i)
		var pulse := 0.33+0.1*sin(_fx.clock*3+i*7)
		_glow(_field,root,Vector2(32,19)*s,Color("e97043",pulse))
		for j in 4:
			var t := fposmod(_fx.clock*0.33+j*0.25+i*0.47,1)
			var drift := Vector2(6*sin(t*5+i)+t*12,-t*79)*s
			_glow(_field,root+drift,Vector2(29,35)*(0.8+t)*s,Color("564e50",0.42*(1-t)))
			Ink.circle(_field,root+drift*0.48,1.6*s*(1-t),Color("ffb16a",1-t))


func _camp_kind() -> String:
	if _state.camp_hp <= 0:
		return "keep_ruin_stone"
	var theme: String = _state.wave.get("theme","fog_crossing")
	return LANDMARKS.get(Landscape.THEMES.get(theme,theme),_fallback_camp())


func _fallback_camp() -> String:
	return "bastion" if _state.wave.wave_type == "timed_siege" else "keep"


func camp_hit(pos: Vector2) -> bool:
	return _layout.has("wall_x") and _camp_rect(_camp_kind(),false).grow(10).has_point(_field.transform.affine_inverse()*pos)


func _camp_rect(kind: String, shaken := true) -> Rect2:
	if _layout:
		var foot := _map(_layout.camp)+Vector2(127,57)*(_width/1280.)
		if shaken and _shake:
			foot += _fx.shake("camp")
		return _footprint(kind,foot,285)
	var s := _width/1280.0
	var p := _map(Vector2(C.CAMP_X,C.LANE_Y[0]))+Vector2(6,66)*s
	if shaken and _shake:
		p += _fx.shake("camp")
	if kind == "keep_ruin_stone":
		return _footprint(kind,p+Vector2(0,86)*s,248)
	if kind not in ["keep","bastion"]:
		# Both impacts must fall on opaque pigment, including the split
		# between the wolves and the narrow spires of the crypt.
		var offset := Vector2(-49,102) if kind == "wolf" else Vector2(-54,106)
		return _footprint(kind,p+offset*s,292 if kind == "wolf" else 280)
	return _footprint(kind,p,256 if kind == "bastion" else 244)


# Follow the parapet and the stepped stone sill of the keep's near wall.
# Its portcullis is the lower approach, extending down from the raised apron.
static var _wing_points := PackedVector2Array([
	Vector2(138,256),Vector2(153,262),Vector2(153,274),Vector2(162,278),
	Vector2(162,266),Vector2(176,272),Vector2(176,284),Vector2(186,288),
	Vector2(186,274),Vector2(201,281),Vector2(201,295),Vector2(210,299),
	Vector2(210,284),Vector2(224,290),Vector2(224,305),Vector2(234,310),
	Vector2(234,294),Vector2(244,297),Vector2(238,274),Vector2(238,237),
	Vector2(251,232),Vector2(259,235),Vector2(260,229),Vector2(278,223),
	Vector2(285,225),Vector2(293,214),Vector2(306,220),Vector2(320,223),
	Vector2(327,230),Vector2(344,235),Vector2(349,266),Vector2(344,303),
	Vector2(355,299),Vector2(355,291),Vector2(365,287),Vector2(365,295),
	Vector2(376,289),Vector2(376,278),Vector2(388,275),Vector2(388,286),
	Vector2(396,282),Vector2(396,272),Vector2(409,268),Vector2(409,276),
	Vector2(420,270),Vector2(420,260),Vector2(428,266),Vector2(434,360),
	Vector2(482,384),Vector2(482,495),Vector2(138,495)])
static var _wing_uv := PackedVector2Array()


func _wing_origin() -> Vector2:
	var p := _map(Effects.siege_anchor("camp",1))-Vector2(190,384)*0.60*(_width/1280.0)
	return p+_fx.shake("camp") if _shake else p


func _wing() -> void:
	var s := _width/1280.0
	var origin := _wing_origin()
	if _wing_uv.is_empty():
		for point in _wing_points:
			_wing_uv.append((point+Vector2(512,0))/1024.0)
	_contact(origin+Vector2(168,270)*s,174*s)
	_field.draw_set_transform(origin,0,Vector2.ONE*0.60*s)
	_field.draw_polygon(_wing_points,[Color("d9d6d2")],_wing_uv,ArmyTheme.atlas("camps_residents_wc"))
	_field.draw_set_transform(Vector2.ZERO)


func _camp() -> void:
	var s := _width/1280.0
	var kind := _camp_kind()
	var r := _camp_rect(kind)
	var p := r.get_center()+Vector2(0,r.size.y*0.5)
	if kind == "keep_ruin_stone":
		_ruin(kind,r)
		return
	var health := float(_state.camp_hp)/maxf(_state.wave.camp_hp,1)
	_contact(p-Vector2(0,18)*s,r.size.x)
	var regional := kind not in ["keep","bastion"]
	# Late bind the optional atlas so this script also loads with the old theme.
	var api: Script = ArmyTheme
	if ArmyTheme.CELLS.get("landmarks_wc",{}).has(kind) and api.has_method("draw_landmark_wc"):
		api.call("draw_landmark_wc",_field,kind,r)
	else:
		ArmyTheme.draw_camp_wc(_field,_fallback_camp() if regional else kind,r)
	_damage(p,health,1.16*s)
	if not regional and not _layout:
		_wing()
	if _state.wave.get("camp_invulnerable",false):
		_barrier(r.get_center()+Vector2(0,52)*s if regional else p,s)
	else:
		# Tall regional roofs put the meter at the upper post's countdown.
		# Keep the full bar to its east even when the two lanes are busy.
		var meter_x := p.x+(36 if regional else -12)*s
		_meter(Vector2(meter_x,r.position.y-13*s),124,health,Color("cc6154"))


func _barrier(p: Vector2, s: float) -> void:
	var c := _field
	var center := p-Vector2(0,52)*s
	_glow(c,center,Vector2(325,415)*s,Color("a184dc8e"))
	var cold := Color("a8d4f6")
	for i in 9:
		var angle := TAU*i/9+_fx.clock*0.15
		Ink.arc(c,center,158*s,angle,angle+0.59,18,Color(cold,0.78),1.8,true)
		_gem(c,center+Vector2.from_angle(angle)*158*s,3.6*s,cold)
	ArmyTheme.draw_resource_wc(c,"shield",Rect2(center-Vector2(19,177)*s,Vector2(38,38)*s))


func _damage(p: Vector2, health: float, scale: float) -> void:
	# Persistent scars are derived from health; embers and smoke use visual time.
	for i in 3:
		if health > 0.80-0.27*i:
			continue
		var side := 1 if i%2 else -1
		var root := p+Vector2(side*(48-6*i),-79+14*i)*scale
		var axis := Vector2(side,1)*scale
		var joint := root+Vector2(-6,14+i*2)*axis
		var fissure := PackedVector2Array([root,root+Vector2(-2,10)*axis,joint,
			joint+Vector2(-1,8)*axis,joint+Vector2(-9,11)*axis,joint+Vector2(-13+i*3,25)*axis])
		for k in range(1,fissure.size()):
			var edge := Vector2(1,0.7)*scale
			Ink.line(_field,fissure[k-1]+edge,fissure[k]+edge,Color("b5a49162"),1.4*scale,true)
			Ink.line(_field,fissure[k-1],fissure[k],Color("171522de"),(3.4-0.45*k)*scale,true)
		Ink.line(_field,joint,joint+Vector2(12,4)*axis,Color("231f2aba"),1.2*scale,true)
		Ink.line(_field,root,fissure[1],Color("ac5442ab"),1.2*scale,true)
		_glow(_field,root,Vector2.ONE*41*scale,Color("9b382b",0.49+0.09*sin(_fx.clock*3+i)))
		for j in 5:
			var t := fposmod(_fx.clock*0.47+j*0.2+i*0.4,1)
			var smoke := root+Vector2(6*sin(i+t*7)+side*t*29,-82*t)*scale
			var size := (27+45*t)*scale
			var tint := Color("5c3639").lerp(Color("8791a4"),t)
			_glow(_field,smoke,Vector2.ONE*size,Color(tint,(1-t)*0.62))


func _label(p: Vector2, text: String, color: Color, size := 18) -> void:
	if _overlay.get("hide_text",false):
		return
	var pos := p+Vector2(-100,size*0.36)
	_field.draw_string_outline(_font,pos,text,HORIZONTAL_ALIGNMENT_CENTER,200,size,5,INK)
	_field.draw_string(_font,pos,text,HORIZONTAL_ALIGNMENT_CENTER,200,size,color)


func _post_kind(lane: int) -> String:
	return "camp_ruin_wood" if _state.lanes[lane].post_hp <= 0 else "barrack"


func _post_rect(lane: int, kind: String, shaken := true) -> Rect2:
	var p := _map(Vector2(C.BARRACKS_X,C.LANE_Y[lane]))+Vector2(0,11)*(_width/1280.0)
	if shaken and _shake:
		p += _fx.shake("post"+str(lane))
	return _footprint(kind,p,112)


func _post(lane: int) -> void:
	var line: Dictionary = _state.lanes[lane]
	var c := _field
	var s := _width/1280.0
	var kind := _post_kind(lane)
	var r := _post_rect(lane,kind)
	if kind == "camp_ruin_wood":
		_ruin(kind,r)
		return
	var p := r.get_center()+Vector2(0,r.size.y*0.5-11*s)
	var health := float(line.post_hp)/C.POST_HP
	_contact(p,r.size.x)
	ArmyTheme.draw_camp_wc(c,kind,r)
	_damage(p,health,0.54*s)
	_meter(p-Vector2(0,116)*s,67,health,Color("c9685e"))
	if _preview:
		if line.get("scout","") != "":
			var scout := p-Vector2(69,34)*s
			Actors.draw_portrait(c,line.scout,[],Rect2(scout-Vector2(26,26),Vector2(52,52)),true)
		return
	var locked: bool = _fx.suppressed[lane] == _state.tick-1 and _state.tick > 0
	for batch in _state.wave.plan:
		if batch.lane != lane or batch.actual_tick >= 0 or batch.cancelled:
			continue
		var seconds := maxf(0,batch.due_tick-_state.tick)*C.STEP
		var progress := clampf(seconds/12.0,0,1)
		if locked or (seconds <= 12 and progress > 0.01):
			var dial := p+Vector2(49,-116)*s
			var tone := ICE if locked else ArmyTheme.GOLD
			Ink.circle(c,dial,10,Color(INK,0.36),true,-1,true)
			Ink.circle(c,dial,10,Color(tone,0.28),false,1.5,true)
			if progress > 0.01:
				Ink.arc(c,dial,10,-PI/2,TAU*progress-PI/2,28,Color(tone,0.88),2,true)
		if locked:
			_label(p-Vector2(0,139)*s,"封锁中 +%.1fs" % (line.delay_ticks*C.STEP),ICE,15)
		break
	if locked:
		c.draw_set_transform(p,0,Vector2(1,0.36)*s)
		for i in 3:
			var angle := i*TAU/3+_fx.clock*1.2
			Ink.arc(c,Vector2.ZERO,61,angle,angle+1.81,28,ICE,3,true)
		c.draw_set_transform(Vector2.ZERO)
		_glow(c,p-Vector2(0,39)*s,Vector2(128,132)*s,Color("94e4ff77"))


func _lane_marks(lane: int) -> void:
	var line: Dictionary = _state.lanes[lane]
	var y: float = C.LANE_Y[lane]
	var c := _field
	var selected: bool = _overlay.get("selected_lane",-1) == lane
	if selected:
		for edge in [-1,1]:
			var rim := _rim(C.DROP_MIN,C.DROP_MAX,y,edge)
			Ink.polyline(c, rim,Color(GOLD,0.19),5,true)
			Ink.polyline(c, rim,Color(GOLD,0.74),1.4,true)
			_gem(c,rim[0],6,GOLD)
	if _overlay.get("summon_card_id","") != "":
		var end: float = line.control_x
		_zone(y,C.DROP_MIN,C.NEAR_END,ICE,0)
		_zone(y,C.NEAR_END,minf(C.MID_END,end),ICE,1)
		_zone(y,C.MID_END,end,ICE,2)
		_zone(y,end,C.DROP_MAX,Color("dd9987"),3)
		var p := _map(Vector2(end,y))
		_glow(c,p,Vector2(28,148),Color("c9fcff80"))
		for edge in [-1,1]:
			_gem(c,_map(Vector2(end,y+edge*40)),8,Color.WHITE)
	if line.command == Battle.HOLD:
		_flag(line.hold_x,y,SEA)
	elif line.command == Battle.RETREAT:
		_dashes(_map(Vector2(clampf(line.front_x+35,C.NEAR_END,C.DROP_MAX),y+30)),_map(Vector2(C.DROP_MIN+40,y+30)),SEA)


func _rim(a: float, b: float, y: float, edge: int) -> PackedVector2Array:
	var rim := PackedVector2Array()
	var count := ceili((b-a)/10.0)
	for i in count+1:
		var x := lerpf(a,b,float(i)/count)
		var h := 44+2.5*sin(x*0.033+y)+1.6*cos(x*0.086+edge)
		rim.append(_map(Vector2(x,y+edge*h)))
	return rim


func _zone(y: float, a: float, b: float, color: Color, mode: int) -> void:
	if b-a < 0.01:
		return
	for edge in [-1,1]:
		var rim := _rim(a,b,y,edge)
		Ink.polyline(_field,rim,Color(color,0.18),5,true)
		Ink.polyline(_field,rim,Color(color,0.65+0.19*sin(_fx.clock*3)),1.6,true)
		_gem(_field,rim[0],4,color)
	Ink.line(_field,_map(Vector2(a,y-39)),_map(Vector2(a,y+39)),Color(color,0.48),1.3,true)
	if b-a >= 47:
		var label: String = ["即时","2s","4s","×"][mode]
		_label(_map(Vector2((a+b)*0.5,y+33)),label,color.lightened(0.48))


func _flag(x: float, y: float, tint: Color) -> void:
	var c := _field
	var p := _map(Vector2(x,y))
	c.draw_set_transform(p,0,Vector2(1,0.25))
	var arc := PackedVector2Array([Vector2.ZERO])
	for i in 33:
		arc.append(Vector2.from_angle(-PI/2+i*PI/32)*C.GUARD_RADIUS)
	Ink.fill(c, arc,Color(tint,0.15))
	Ink.arc(c, Vector2.ZERO,C.GUARD_RADIUS,-PI/2,PI/2,48,Color(tint,0.72),3,true)
	c.draw_set_transform(p)
	Ink.line(c, Vector2.ZERO,Vector2.UP*91,INK,6,true)
	Ink.line(c, Vector2.ZERO,Vector2.UP*91,GOLD,2.5,true)
	c.draw_set_transform(Vector2.ZERO)


func _flag_top(p: Vector2, tint: Color) -> void:
	var c := _field
	c.draw_set_transform(p-Vector2(0,22))
	Ink.line(c, Vector2.UP*64,Vector2.UP*95,GOLD,2.5,true)
	_gem(c,Vector2(0,-95),8,GOLD)
	var edge := 45+sin(_fx.clock*4)*4
	_poly(c,[0,-85,18,-88,edge,-80,35,-66,edge,-53,21,-59,0,-54],GOLD)
	_poly(c,[1,-83,18,-86,edge-4,-79,32,-66,edge-6,-57,21,-62,1,-57],Color("12555d"))
	_gem(c,Vector2(18,-72),10,tint)
	c.draw_set_transform(Vector2.ZERO)


func _arrow(tip: Vector2, dir: Vector2, tint: Color, r: float) -> void:
	var base := tip-dir*r
	var wing := dir.orthogonal()*r*0.74
	Ink.polyline(_field, [base-wing,tip,base+wing],tint,3,true)


func _dashes(a: Vector2, b: Vector2, tint: Color) -> void:
	var dir := a.direction_to(b)
	var length := a.distance_to(b)
	var s := fposmod(_fx.clock*37,17)
	while s < length:
		Ink.line(_field, a+dir*s,a+dir*minf(s+10,length),INK,5,true)
		Ink.line(_field, a+dir*s,a+dir*minf(s+10,length),tint,3,true)
		s += 17
	_arrow(b,dir,tint,12)


func _transfer(lane: int, count: int, preview: bool) -> void:
	var x := _bridge_track(lane)
	var a := _map(Vector2(x,C.LANE_Y[1-lane]))
	var b := _map(Vector2(x,C.LANE_Y[lane]))
	_dashes(a,b,GOLD if preview else SEA)
	var p := a.lerp(b,0.5)+Vector2(93 if lane == 0 else -93,0)
	Ink.circle(_field, p,19,INK,true,-1,true)
	Ink.circle(_field, p,19,GOLD if preview else SEA,false,2,true)
	_label(p,str(count),Color.WHITE)


func _orders() -> void:
	for order in _state.orders:
		if order.status == "pending":
			var left: float = maxf(0,order.due_tick-_state.tick)
			var p := _map(order.pos) if _layout else _map(Vector2(order.x,C.LANE_Y[order.lane]))
			_seal(p,ICE,1-left/maxf(order.channel_ticks,1))
			_label(p-Vector2(0,44),"%.1fs" % (left*C.STEP),ICE)


func _seal(p: Vector2, tint: Color, progress: float) -> void:
	var c := _field
	_glow(c,p,Vector2(123,77),Color(tint,0.67))
	c.draw_set_transform(p,0,Vector2(1,0.60))
	Ink.arc(c, Vector2.ZERO,44,0,TAU,64,tint,2,true)
	Ink.arc(c, Vector2.ZERO,31,0,TAU,64,tint,1.3,true)
	for i in 12:
		var angle := i*TAU/12+_fx.clock
		var dir := Vector2.from_angle(angle)
		Ink.line(c, dir*37,dir.rotated(0.45)*37,tint,2,true)
		Ink.line(c, dir*31,dir.rotated(PI/3)*31,tint,1,true)
		_gem(c,dir*45,5,tint)
	if progress >= 0.999:
		Ink.circle(c, Vector2.ZERO,23,Color(tint,0.63),true,-1,true)
	elif progress > 0:
		var points := PackedVector2Array([Vector2.ZERO])
		for i in 49:
			points.append(Vector2.from_angle(-PI/2+i*TAU*progress/48)*23)
		Ink.fill(c, points,Color(tint,0.63))
	c.draw_set_transform(Vector2.ZERO)


func _hover() -> void:
	var pos = _overlay.get("hover_world")
	if not pos is Vector2 or not pos.is_finite():
		return
	var lane := pick_lane(world_to_screen(pos))
	if lane < 0:
		return
	var y: float = C.LANE_Y[lane]
	var card: String = _overlay.get("summon_card_id","")
	if card != "":
		var preview: Dictionary = _battle.preview_dispatch(_overlay.dispatch_slot,card,_overlay.dispatch_count,lane,pos.x,true) if _overlay.has("dispatch_slot") else _battle.preview_summon(card,lane,pos.x)
		var p := _map(Vector2(pos.x,y))
		_seal(p,SEA if preview.ok else RED,0)
		var caption := "×"
		if preview.ok:
			caption = "%d灵 · %.1fs" % [preview.cost, preview.channel_ticks*C.STEP]
			if not _overlay.get("hide_text",false):
				_gem(_field,p-Vector2(56,45),7,SEA)
		_label(p-Vector2(0,45),caption,SEA if preview.ok else RED)
	elif _overlay.get("hold_flag_mode",false):
		var ok: bool = pos.x >= C.DROP_MIN and pos.x <= _state.lanes[lane].control_x
		_flag(pos.x,y,SEA if ok else RED)
		_flag_top(_map(Vector2(pos.x,y)),SEA if ok else RED)

# Rule 14 uses simulation positions directly. Interpolate only the last
# step, never run the lane formation, queue or siege packing heuristics.
func _field_targets(previous: Dictionary) -> void:
	var units: Array = _state.units
	_by_id.clear()
	for u in units:
		_by_id[u.uid] = u
		u.visual_engaged = u.engaged and u.reach<=55
		u.field_walk = true
		u.target_in_reach = u.engaged
	for id in _smooth_feet.keys():
		if not _by_id.has(id):
			_smooth_feet.erase(id)
			_exiting.erase(id)
	if not _layout.has("wall_x"):
		_handoff(previous)
	_fx.sync_warnings(units,_state.tick)
	for u in units:
		var p := _map(Vector2(u.x,u.y))
		var last: Dictionary = _fx.last_seen.get(u.uid,{})
		var q: Vector2 = _smooth_feet.get(u.uid,last.get("feet",p))
		if not _exiting.has(u.uid) and (q.distance_to(p)>125 or _actors.paused):
			q = p
		u.target_feet = p
		u.feet = q
		u.display_pos = _unmap(q)
		u.facing_hint = last.get("facing_hint",-1. if u.enemy else 1.)
		var heading: Vector2 = u.get("facing",p-q)
		if absf(heading.x)>.04:
			u.facing_hint = signf(heading.x)
		_smooth_feet[u.uid] = q
	_depth(units)
	var bars := []
	for u in units:
		Actors.prepare(u,bars)
		u.bar_offset = u.bar-u.feet


static func _depth(units: Array) -> void:
	units.sort_custom(func(a,b): return a.uid<b.uid if a.feet.y==b.feet.y else a.feet.y<b.feet.y)


func _field_glide(delta: float) -> void:
	for u in _state.units:
		var prior: Vector2 = u.feet
		var p: Vector2 = u.target_feet
		if _exiting.has(u.uid):
			p = _exit_step(u,prior,delta)
		else:
			var speed := maxf(36.,prior.distance_to(p)/maxf(.001,C.STEP-_march_fraction+delta))
			p = prior.move_toward(p,speed*delta)
		if _layout.has("wall_x") and not u.enemy and (prior.x < 0) != (p.x < 0):
			_open.wall.cross(u.uid,prior.lerp(p,prior.x/(prior.x-p.x)),_fx.clock)
		u.feet = p
		u.bar = p+u.bar_offset
		u.display_pos = _unmap(p)
		_smooth_feet[u.uid] = p
	# Most soldiers travel in formation. Only re-sort when one foot has
	# actually passed another in depth.
	for i in range(1,_state.units.size()):
		var prev: Dictionary = _state.units[i-1]
		var next: Dictionary = _state.units[i]
		if prev.feet.y>next.feet.y or (prev.feet.y==next.feet.y and prev.uid>next.uid):
			_depth(_state.units)
			break


func _field_fx(p: Vector2) -> Vector2:
	if not _layout.has("wall_x") and (p.x<0 or p==Effects.HOME):
		return _city_projection()*p
	return _map(p)


func _paint_open_field() -> void:
	var c := _field
	var time := _fx.clock
	var view := _visible_area()
	var gate := _map(_layout.gate)
	var continuous := _layout.has("wall_x")
	if view.position.x < -60:
		_citadel.paint(c,_city_projection(),_state,_overlay,time,view,_visual_variants,_sites if continuous else [])
	elif continuous:
		for site in _sites:
			site.hide()
	var near_gate := not continuous and view.grow(310).has_point(gate)
	if near_gate:
		_castle_back()
	if view.grow(450).has_point(_map(_layout.camp)):
		_camp()
	for post in _layout.posts:
		if view.grow(post.radius*OpenField.SCALE.x+32).has_point(_map(post.pos)):
			_open.shrine(c,post,time)
	var visible_units := []
	var near := view.grow(165)
	var bosses := view.grow(265)
	for u in _state.units:
		if (bosses if u.is_boss else near).has_point(u.feet):
			if continuous:
				_actors.resolve_pose(u,_state.tick,_fx)
			if continuous and not u.enemy and u.feet.x < 64:
				_open.wall.passage(c,u,time)
			visible_units.append(u)
	var layers := []
	for item in _open.solids:
		var box: Rect2 = item.box
		if not view.intersects(box.grow(112)):
			continue
		item.obscures = visible_units.any(func(u): return box.grow(64).has_point(u.feet) and u.feet.y<box.end.y)
		layers.append(item)
	layers.sort_custom(func(a,b): return a.depth < b.depth)
	_orders()
	_fx.atmosphere(c,view)
	var rims := _fx.ground(c,_map,visible_units,_state.tick)
	_open.cues(c,_overlay,visible_units,time)
	var actors := visible_units
	if not continuous and not _preview and view.position.x<130:
		var queue := Citadel.rally(_state,_city_projection(),maxf(0,_march_fraction),_citadel.routes)
		if queue:
			actors = actors+Citadel.march(queue,_fx,_state.tick,view,_visual_variants)
			_depth(actors)
	if near_gate:
		# Only the interior column passes behind the parapet. Never redraw
		# the east tower on top of a living combatant at the gate.
		var inside := actors.filter(func(u): return u.feet.x < 0 and u.feet.y < gate.y+70 and (u.uid<0 or _exiting.has(u.uid)))
		if inside:
			actors = actors.filter(func(u): return u.feet.x >= 0 or u.feet.y >= gate.y+70 or (u.uid>=0 and not _exiting.has(u.uid)))
			_actors.render_army(c,inside,_state.tick,_fx,[],Callable(),false)
		_castle_arch_front()
	if continuous:
		# Keep Y-sorting within each ground plane. An ally returning along
		# the inside of the wall passes behind the deck, never on top of it.
		var inside: Array = []
		var outside: Array = []
		for actor in actors:
			if actor.feet.x < gate.x:
				inside.append(actor)
			else:
				outside.append(actor)
		if inside:
			_actors.render_army(c,inside,_state.tick,_fx,[],Callable(),false)
		_open.wall.face(c,view)
		_open.wall.feedback(c,view,time,_state,_preview)
		var fire := _camp_rect(_camp_kind()) if _state.camp_hp>0 else Rect2()
		_open.atmosphere(c,view,time,_layout.posts,_sites,fire)
		actors = outside
	_actors.render_army(c,actors,_state.tick,_fx,layers,_open.scenery,true,view)
	for u in visible_units:
		if u.frost_until>_state.tick:
			_fx.frost_ring(c,u.feet,u.uid)
	_fx.danger_marks(c,visible_units,rims)
	_fx.draw(c,_field_fx,view,_shake)
	_draw_popups(_field_fx,view)
	if _overlay.get("command",false):
		_open.command_targets(c,_overlay,_by_id,time)
	Landscape.motes(c,view,time)
