extends SceneTree
## Windows graphical regression. Fixtures isolate several states that cannot coexist
## in the two-card starting inventory. Wave-end and event streams use Battle.step().
const Stage = preload("res://army/view/army_stage.gd")
const Landscape = preload("res://army/view/army_landscape.gd")
const Effects = preload("res://army/view/army_fx.gd")
const Hud = preload("res://army/view/army_hud.gd")
const ArmyTheme = preload("res://army/view/army_theme.gd")
const Sound = preload("res://army/view/army_sound.gd")
const Rig = preload("res://army/view/army_wc_rig.gd")
const Actors = preload("res://army/view/army_actors.gd")
const Battle = preload("res://army/sim/army_battle.gd")
const C = preload("res://army/data/config.gd")
const U = preload("res://army/data/units.gd")
var viewport := SubViewport.new()
var stage := Stage.new()
var failures := 0
var checks := 0
var folder := ProjectSettings.globalize_path("res://../build/verify-v11-battle")


class RenderLog extends Logger:
	var problems := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			_rationale: String, _editor_notify: bool, _error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		problems += 1


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)


func _fixture() -> Battle:
	var b := Battle.new()
	b.d.tick = 200
	for slot in b.d.city.barracks:
		slot.next_tick = C.WINDOW
	for row in b.d.wave.plan:
		if row.due_tick < b.d.tick+50:
			row.actual_tick = row.due_tick
	return b


func _place(b: Battle, kind: String, lane: int, x: float, file: float, graft := "") -> Dictionary:
	var enemy: bool = kind in U.ENEMIES
	var card := U.stats(kind)
	if not enemy and kind != "bone_thrall":
		var source := U.card(str(b.d.uid),kind)
		if graft != "":
			source.grafts[graft] = "fixture"
		card = U.resolve_card(source)
	b._batch(card,lane,x,"enemy" if enemy else "auto",1)
	var u: Dictionary = b.d.units.back()
	u.y = C.LANE_Y[lane]+file
	return u


func _frame() -> Image:
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _save(tag: String, frame: Image) -> void:
	check(frame.get_size() == viewport.size,"exact render size")
	check(frame.get_pixel(3,330).v > 0.03 and frame.get_pixel(viewport.size.x-4,330).v > 0.03,"full bleed")
	var path := folder.path_join("%s-%dx%d.png" % [tag,viewport.size.x,viewport.size.y])
	check(frame.save_png(path) == OK,path)
	print("PNG ",path)


func _mid() -> void:
	var b := _fixture()
	_place(b,"skeleton",0,178,8)
	_place(b,"spider",0,255,-6)
	var worn := _place(b,"skeleton",0,342,9,"web_silk")
	worn.stable_ticks_left = 0
	worn.age = worn.stable_ticks+8*C.TICK_HZ
	worn.current_max_hp = 76
	worn.hp = 42
	_place(b,"spider",0,409,-5,"bone_marrow")
	_place(b,"skeleton",0,482,5,"web_silk")
	_place(b,"armored",0,512,5)
	_place(b,"bone_guard",0,575,-9)
	_place(b,"archer",0,648,6)
	_place(b,"wolf",0,720,-7)
	_place(b,"spider",1,203,8,"bone_marrow")
	_place(b,"skeleton",1,275,-7)
	_place(b,"bone_thrall",1,313,8)
	_place(b,"spider",1,362,8)
	_place(b,"skeleton",1,422,-10,"web_silk")
	_place(b,"skeleton",1,491,7).hp = 1
	_place(b,"wolf",1,519,7)
	_place(b,"wolf",1,590,-9)
	_place(b,"archer",1,673,6)
	_place(b,"bone_guard",1,738,-9)
	stage.bind(b)
	var events := b.step()
	check(events.any(func(e): return e.type == "web_root"),"real web")
	check(events.any(func(e): return e.type == "split_spawn"),"real split")
	stage.consume_events(events)
	var hash_before := b.state_hash()
	stage.set_overlay({"selected_lane":0})
	stage.tick_visual(0.13,false)
	var clash := await _frame()
	_save("mid-clash",clash)
	stage.tick_visual(0,true)
	var paused_view := await _frame()
	stage.tick_visual(1.8,true)
	var frozen := await _frame()
	check(frozen.get_data() == paused_view.get_data(),"pause freezes every pixel")
	stage.set_overlay({"hold_flag_mode":true,"hover_world":Vector2(230,455),"selected_lane":1})
	stage.tick_visual(0.5,true)
	var hover := await _frame()
	check(hover.get_data() != clash.get_data(),"paused hover responsive")
	stage.set_overlay({"selected_lane":0,"hide_text":true})
	var gray := await _frame()
	gray.convert(Image.FORMAT_L8)
	_save("mid-gray",gray)
	stage.tick_visual(0.1,false)
	var resumed := await _frame()
	resumed.convert(Image.FORMAT_L8)
	check(resumed.get_data() != gray.get_data(),"animation resumes")
	check(b.state_hash() == hash_before,"read only")


func _zones() -> void:
	var b := _fixture()
	_place(b,"skeleton",0,686,2,"web_silk")
	_place(b,"spider",1,475,1,"bone_marrow")
	_place(b,"wolf",1,608,1)
	b._update_lines()
	check(b.issue_summon("p2",0,628).ok and b.issue_summon("s1",1,289).ok,"channel setup")
	for i in 17:
		b.step()
	stage.bind(b)
	stage.set_overlay({"summon_card_id":"s1","selected_lane":0,"hover_world":Vector2(395,245)})
	stage.tick_visual(0.67,false)
	_save("summon-zones",await _frame())


func _instant_paused() -> void:
	var b := _fixture()
	var log_capture := RenderLog.new()
	OS.add_logger(log_capture)
	b.paused = true
	stage.bind(b)
	stage.set_overlay({})
	var before := await _frame()
	var order := b.issue_summon("s1",0,199)
	check(order.ok and order.channel_ticks == 0,"instant summon while paused")
	stage.tick_visual(0.5,true)
	var full := await _frame()
	var center := Vector2i(stage.world_to_screen(Vector2(199,C.LANE_Y[0])))
	for offset in [Vector2i(-12,0),Vector2i(12,0),Vector2i(0,-7),Vector2i(0,7)]:
		var p: Vector2i = center+offset
		check(full.get_pixelv(p).b > before.get_pixelv(p).b+0.25,"full seal quadrant")
	check(b.step().is_empty() and b.d.orders.back().status == "pending","paused order retained")
	stage.tick_visual(1.0,true)
	var frozen := await _frame()
	OS.remove_logger(log_capture)
	check(log_capture.problems == 0,"no paused instant summon render errors")
	check(full.get_data() == frozen.get_data(),"full seal frozen")
	_save("instant-paused",full)
	b.paused = false
	var events := b.step()
	stage.consume_events(events)
	check(events.any(func(e): return e.type == "summon_land"),"instant order lands on resume")


func _paint_cards(canvas: Control) -> void:
	var examples := [["skeleton",[]],["skeleton",["bone_marrow","web_silk"]],["bone_thrall",[]],
		["spider",["web_silk"]],["spider",["web_silk","bone_marrow"]],["enemy_wolf",[]],
		["enemy_bone",[]],["enemy_armor",[]],["enemy_archer",[]]]
	canvas.draw_rect(Rect2(0,0,720,720),Color("0a1423"))
	for i in examples.size():
		var cell := Rect2(i%3*240,floori(i/3.0)*240,240,240)
		canvas.draw_rect(cell.grow(-4),Color("344153"))
		Actors.draw_portrait(canvas,examples[i][0],examples[i][1],cell.grow(-14))


func _portraits() -> void:
	stage.hide()
	viewport.size = Vector2i(720,720)
	var cards := Control.new()
	viewport.add_child(cards)
	cards.draw.connect(_paint_cards.bind(cards))
	var sheet := await _frame()
	check(sheet.save_png(folder.path_join("portraits.png")) == OK,"portrait grid")
	for row in [0,240]:
		var plain := sheet.get_region(Rect2i(0,row,240,240))
		var sewn := sheet.get_region(Rect2i(240,row,240,240))
		check(plain.get_data() != sewn.get_data(),"grafts visible on cards")
	cards.queue_free()
	stage.show()


func _transfer() -> void:
	var b := _fixture()
	_place(b,"spider",0,653,-7,"bone_marrow")
	_place(b,"skeleton",0,328,1)
	_place(b,"skeleton",0,490,-9,"web_silk")
	_place(b,"spider",0,539,9)
	_place(b,"skeleton",1,277,9)
	_place(b,"spider",1,368,5,"bone_marrow")
	_place(b,"armored",1,655,1)
	_place(b,"wolf",1,729,-9)
	b._update_lines()
	b.set_lane_hold_x(1,332)
	b.set_lane_command(1,Battle.HOLD)
	stage.bind(b)
	var preview := b.preview_transfer(0,"half")
	stage.set_overlay({"transfer_preview":preview})
	_save("transfer-preview",await _frame())
	check(b.issue_transfer(0,"half").count == 2,"real transfer")
	stage.set_overlay({"selected_lane":1})
	for i in 47:
		stage.consume_events(b.step())
		stage.tick_visual(C.STEP,false)
	check(b.d.lanes[0].delay_ticks == 47 and b.d.lanes[0].post_hp > 0,"suppression")
	_save("transfer-suppress",await _frame())
	for i in 20:
		stage.consume_events(b.step())
		stage.tick_visual(C.STEP,false)
	check(b.d.lanes[0].post_hp == 0,"guard defeated after suppression")
	_save("guard-down",await _frame())


func _exits() -> void:
	var b := _fixture()
	_place(b,"skeleton",0,565,3)
	_place(b,"spider",1,530,-6)
	var fading := _place(b,"bone_thrall",0,300,2)
	fading.age = fading.stable_ticks+4*C.TICK_HZ-1
	fading.stable_ticks_left = 0
	fading.current_max_hp = 9
	fading.hp = 9
	b._update_lines()
	check(b.issue_summon("p2",0,499).ok,"reserve before control loss")
	check(b.issue_summon("s1",1,172).ok,"instant drop")
	_place(b,"wolf",0,420,2)
	b.set_lane_command(1,Battle.RETREAT)
	stage.bind(b)
	stage.set_overlay({"selected_lane":1})
	var events := b.step()
	stage.consume_events(events)
	for kind in ["cancel","land","mist"]:
		check(stage._fx.pool.any(func(f): return f.get("type") == kind),kind)
	stage.tick_visual(0.29,false)
	_save("cancel-land-fade",await _frame())


func _recycle() -> void:
	var b := Battle.new()
	stage.bind(b)
	stage.set_overlay({})
	var saw_damage := false
	var gate_file := {}
	for i in C.WINDOW:
		stage.consume_events(b.step())
		stage.tick_visual(C.STEP,false)
		if not saw_damage and b.d.camp_hp > 0 and b.d.camp_hp < C.CAMP_HP*0.25:
			saw_damage = true
			var damage := await _frame()
			_save("camp-damage",damage)
			stage.tick_visual(0,true)
			damage = await _frame()
			stage.tick_visual(1.5,true)
			var paused := await _frame()
			check(paused.get_data() == damage.get_data(),"damage smoke freezes")
		if i == 242:
			var live := await _frame()
			_save("live-battle",live)
			var fresh := 0
			for u in stage._state.units:
				if not u.enemy and u.x < C.GATE_X+10:
					fresh += 1
					var exit_point := stage.world_to_screen(Vector2(C.GATE_X,C.LANE_Y[u.lane]))
					var foot_x := stage.world_to_screen(u.display_pos).x-exit_point.x
					gate_file[u.uid] = foot_x
					check(foot_x >= -6 or (stage._exiting.has(u.uid) and foot_x > Citadel.INNER_X-Citadel.SPACING
						and u.pose.move_weight == 1.),"last marcher still stepping through arch")
			check(fresh == 3,"both live spawn lanes")
			stage.set_overlay({"show_world_bars":false})
			var hidden := await _frame()
			for x in [0,viewport.size.x-220]:
				var area := Rect2i(x,45,220,137)
				check(live.get_region(area).get_data() != hidden.get_region(area).get_data(),"hide fort bar")
			var road := Rect2i(0,182,viewport.size.x-362,370)
			check(live.get_region(road).get_data() == hidden.get_region(road).get_data(),"preserve tactical bars")
			stage.set_overlay({"show_world_bars":true})
			var shown := await _frame()
			check(live.get_data() == shown.get_data(),"bars shown by default")
		if i == 252:
			for id in gate_file:
				var unit: Dictionary = stage._by_id[id]
				var exit_point := stage.world_to_screen(Vector2(C.GATE_X,C.LANE_Y[unit.lane]))
				var foot_x := stage.world_to_screen(unit.display_pos).x-exit_point.x
				check(foot_x >= -6 and foot_x > gate_file[id],"entire file clears the gate in order")
		if b.d.result != "":
			break
	check(saw_damage,"critical health before breach")
	check(b.d.result == Battle.VICTORY_BREACH,"unmodified two-slot breach")
	var active := stage._fx.pool.filter(func(f): return f.end > stage._fx.clock and f.type == "return")
	check(active.size() > 0 and active.size() == b.battle_summary().recycle.eligible,"one light per eligible survivor")
	stage.tick_visual(0.37,false)
	_save("recycle-win",await _frame())
	stage.tick_visual(2,false)
	check(stage._fx.pool.all(func(f): return f.end <= stage._fx.clock),"effects expired")



const Waves = preload("res://army/data/waves.gd")
const Forge = preload("res://army/sim/army_forge.gd")
const GRAFTS := [
	["web_silk","bat_wing","venom_sac"],
	["iron_plate","thorn_shell","giant_heart","leech_fang"],
	["bone_marrow","keen_eye"],
	["bat_wing","thorn_shell","giant_heart","wolf_fang","venom_sac"],
	["iron_plate","web_silk","keen_eye","venom_sac","leech_fang"]]


func _board(c: Control, organs: bool) -> void:
	c.draw_rect(Rect2(0,0,1600,720),Color("080e1c"))
	for row in 2:
		var count := (10 if row == 0 else 5) if organs else (8 if row == 0 else 7)
		var w := 1560.0/count
		var accent := Color("73b4bd" if row == 0 or organs else "d86755")
		for i in count:
			if not organs and row == 1:
				w = 196
			var width := 384.0 if not organs and row == 1 and i == 6 else w
			var cell := Rect2(20+w*i,25+row*345,width,325).grow(-4)
			var mid := cell.get_center()
			c.draw_rect(cell,Color("161e30"))
			c.draw_rect(cell.grow(-4),Color("42435a"),false,1)
			c.draw_texture_rect(Stage.LIGHT,Rect2(mid-Vector2(width/2,134),Vector2(width,268)),false,Color(accent,0.24))
			c.draw_line(mid-Vector2(22,158),mid+Vector2(22,-158),accent,2)
			if organs and row == 0:
				Actors.draw_organ_icon(c,Actors.PARTS[i],cell.grow(-5))
				continue
			if organs:
				Actors.draw_portrait(c,["skeleton","brute","wolf","spider","bat"][i],GRAFTS[i],cell.grow(-12))
			elif row == 0:
				var kind: String = (U.CLASSIC+["bone_thrall"])[i]
				Actors.draw_portrait(c,kind,[],cell.grow(-54 if kind == "bone_thrall" else -10))
			else:
				var kind: String = ["bone_guard","armored","archer","wolf","enemy_spider","enemy_brute","boss_monarch"][i]
				Actors.draw_portrait(c,kind,[],cell.grow(-8),kind in ["wolf","archer"])


const FUSION_CELL := Vector2i(122,80)
const FUSION_RECT := Rect2i(11,5,100,70)


func _paint_fusions(c: Control, count: int) -> void:
	c.draw_rect(Rect2(0,0,1600,720),Color.BLACK)
	for row in U.PLAYABLE.size():
		for col in Actors.PARTS.size():
			var ids := []
			for j in count:
				var offset := j+1 if count == 12 else j
				ids.append(Actors.PARTS[(col+offset*3)%Actors.PARTS.size()])
			var box := FUSION_RECT
			box.position += FUSION_CELL*Vector2i(col,row)
			Actors.draw_portrait(c,U.PLAYABLE[row],ids,box)


func _check_fusions() -> void:
	var c := Control.new()
	viewport.add_child(c)
	var reference := {}
	# Compare each graft both by itself and by removing it from a full build.
	# Use identical screen positions to exclude subpixel sampling differences.
	for count in [0,1,5,13,12]:
		var draw := _paint_fusions.bind(c,count)
		c.draw.connect(draw,CONNECT_ONE_SHOT)
		c.queue_redraw()
		var frame := await _frame()
		if count > 0:
			check(frame.save_png(folder.path_join("v09-mounts-%d.png" % count)) == OK,"graft matrix")
		var blank := Image.create_empty(FUSION_CELL.x,FUSION_CELL.y,false,frame.get_format())
		blank.fill(Color.BLACK)
		for row in U.PLAYABLE.size():
			var kind: String = U.PLAYABLE[row]
			for col in Actors.PARTS.size():
				var cell := frame.get_region(Rect2i(FUSION_CELL*Vector2i(col,row),FUSION_CELL))
				var visible := cell.get_region(FUSION_RECT).get_data()
				cell.fill_rect(FUSION_RECT,Color.BLACK)
				check(cell.get_data() == blank.get_data() and visible != blank.get_region(FUSION_RECT).get_data(),
					"grafts inside portrait %s %d %d" % [kind,col,count])
				if count in [0,13]:
					reference[Vector2i(col,row)] = visible
				if count in [1,12]:
					check((reference[Vector2i(col,row)] == visible) == (U.DEFS[kind].native == Actors.PARTS[col]),
						"visible graft %s %s count %d" % [kind,Actors.PARTS[col],count])
	c.queue_free()


func _atlas_edges() -> void:
	var paper: Vector2 = Rig.CUTS.alpha_mane[0].position+Actors.BatchPose.PAPER
	check(Rig.SHEET.get_image().get_pixelv(Vector2i(paper)) == Color.WHITE,
		"rig ink samples opaque white after repacking")
	for sheet in ArmyTheme.CELLS:
		var tex := ArmyTheme.atlas(sheet)
		check(tex.has_mipmaps(),"mipmaps "+sheet)
		for id in ArmyTheme.CELLS[sheet]:
			var cell: Array = ArmyTheme.CELLS[sheet][id]
			check(Rect2(Vector2.ZERO,tex.get_size()).encloses(cell[0]),"watercolor region "+id)
			check(cell[1].y >= 0 and cell[1].y <= cell[0].size.y,"foot anchor "+id)


func _gate_stack(render: bool) -> void:
	var b := _fixture()
	stage.set_overlay({"hide_text":true})
	for i in 8:
		_place(b,"skeleton",1,C.GATE_X,0,"web_silk")
	var before := b.state_hash()
	stage.bind(b)
	stage.sync_state()
	var bars := []
	var feet := []
	for u in stage._state.units:
		var box := Rect2(u.bar,Vector2(42,10))
		check(not bars.any(func(other): return box.intersects(other)),"separate gate bars")
		check(not u.feet in feet,"separate gate shadows")
		check(feet.all(func(q): return u.feet.distance_to(q) >= 36),"space for gate silhouettes")
		bars.append(box)
		feet.append(u.feet)
	check(before == b.state_hash(),"formation does not move simulation units")
	if render:
		_save("gate-stack",await _frame())
	stage.set_overlay({})


func _boards() -> void:
	stage.hide()
	viewport.size = Vector2i(1600,720)
	for organs in [false,true]:
		var cards := Control.new()
		viewport.add_child(cards)
		cards.draw.connect(_board.bind(cards,organs))
		var sheet := await _frame()
		var path := folder.path_join("portraits-organs.png" if organs else "portraits-units.png")
		check(sheet.save_png(path) == OK,"atlas review")
		cards.queue_free()
	await _check_fusions()
	for kind in U.PLAYABLE:
		check(Actors._mounts(kind,[U.DEFS[kind].native]).is_empty(),"native in base "+kind)
		check(Actors._mounts(kind,Actors.PARTS).size() == 12,"all grafts "+kind)
	for kind in ["enemy_mage","enemy_wraith"]:
		check(Actors._mounts(kind,U.stats(kind).organs).is_empty(),"hostile native in base "+kind)
	for kind in ["wolf","archer"]:
		check(Actors._row(kind,true) != Actors._row(kind,false),"faction "+kind)
	stage.show()


# The review sheets use the same public calls as the codex and forge.
func _niche(c: Control, box: Rect2, tint: Color) -> void:
	var p := box.get_center()
	var w := box.size.x*0.5-5
	var h := box.size.y*0.5-6
	c.draw_set_transform(p)
	var edge := PackedVector2Array([Vector2(-w,h-9),Vector2(-w,24-h),Vector2(-w*0.65,10-h),
		Vector2(0,-h),Vector2(w*0.65,10-h),Vector2(w,24-h),Vector2(w,h-9),Vector2(0,h)])
	c.draw_colored_polygon(edge,Color("151f31"))
	edge.append(edge[0])
	c.draw_polyline(edge,Color(tint,0.38),1.4,true)
	c.draw_texture_rect(Stage.LIGHT,Rect2(-w,-h,w*2,h*2),false,Color(tint,0.22))
	c.draw_line(Vector2(-w*0.45,h-12),Vector2(w*0.45,h-12),tint,1.5)
	c.draw_set_transform(Vector2.ZERO)


func _review(c: Control, badges: bool) -> void:
	c.draw_rect(Rect2(0,0,1600,720),Color("080e1b"))
	var gold := Color("e9b573")
	var sea := Color("69dec7")
	var red := Color("e65d5c")
	if not badges:
		for row in 2:
			var kinds := U.PLAYABLE+["bone_thrall"] if row == 0 else [
				"bone_guard","enemy_spider","wolf","armored","archer","enemy_brute",
				"enemy_mage","enemy_wraith","boss_monarch"]
			for i in kinds.size():
				var box := Rect2(10+158*i,10+350*row,316 if row == 1 and i == 8 else 158,350)
				var id: String = kinds[i]
				_niche(c,box,sea if row == 0 else red)
				Actors.draw_portrait(c,id,[],box.grow(-40 if id == "bone_thrall" else -9),
					row == 1 and id in ["wolf","archer"])
		return
	for i in Actors.PARTS.size():
		Actors.draw_organ_icon(c,Actors.PARTS[i],Rect2(24+120*i,17,112,112))
	for y in [145,337]:
		c.draw_line(Vector2(28,y),Vector2(1572,y),Color(gold,0.52),1.3)
		c.draw_colored_polygon([Vector2(791,y),Vector2(800,y-6),Vector2(809,y),Vector2(800,y+6)],gold)
	for i in Actors.RELICS.size():
		Actors.draw_relic_icon(c,Actors.RELICS[i],Rect2(23+166*i,163,156,156))
	c.draw_line(Vector2(1012,177),Vector2(1012,305),Color(gold,0.52),1.3)
	for i in Actors.LORDS.size():
		Actors.draw_lord_crest(c,Actors.LORDS[i],Rect2(1034+186*i,153,176,176))
	var combos := [["necromancer",["frost_touch","volatile_core"]],
		["wraith",["soul_siphon","bat_wing"]],["iron_guard",["soul_siphon","frost_touch"]],
		["wolf",["volatile_core","thorn_shell"]],["spider",["soul_siphon","frost_touch","volatile_core"]]]
	for i in combos.size():
		var box := Rect2(10+316*i,346,316,369)
		_niche(c,box,gold)
		Actors.draw_portrait(c,combos[i][0],combos[i][1],box.grow(-21))


func _reviews() -> void:
	stage.hide()
	for badges in [false,true]:
		var card := Control.new()
		card.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		viewport.add_child(card)
		card.draw.connect(_review.bind(card,badges))
		var frame := await _frame()
		var name := "v09-organs-relics-lords" if badges else "v09-portraits-all"
		check(frame.save_png(folder.path_join(name+".png")) == OK,"review "+name)
		card.queue_free()
	stage.show()



func _waves() -> void:
	for number in [4,5]:
		var b := Battle.new(Forge.initial_state(),Waves.fog_wave(number))
		stage.bind_battle(b)
		stage.set_overlay({})
		var warning_frames := 0
		for i in 500:
			var events := b.step()
			stage.consume_events(events)
			stage.tick_visual(C.STEP,false)
			if number == 4 and i == 414:
				check(b.d.wave.wave_type == "timed_siege","fortress")
				_save("w4-fortress",await _frame())
				await _measure("siege")
				break
			if number == 5:
				if not stage._fx.warnings.is_empty():
					warning_frames += 1
				if i == 334:
					_save("w5-arrival",await _frame())
				if i == 434:
					check(warning_frames == 35,"second warning")
					for event in stage._fx.warnings.values():
						var origin := Vector2(event.x,event.y)
						for u in stage._state.units:
							if not u.enemy and Vector2(u.x,u.y).distance_to(origin) <= event.radius:
								check(origin.distance_to(u.display_pos) <= event.radius,"feet inside warning")
					var frame := await _frame()
					_save("w5-boss",frame)
					await _measure("boss")
					stage.tick_visual(0,true)
					frame = await _frame()
					stage.tick_visual(0.8,true)
					var frozen := await _frame()
					check(frame.get_data() == frozen.get_data(),"boss warning paused")
					stage.bind_battle(b)
					check(not stage._fx.warnings.is_empty(),"warning restored")
				if i == 440:
					check(events.any(func(e): return e.type == "boss_slam"),"real slam")
					check(warning_frames == 40 and stage._fx.warnings.is_empty(),"20 ticks per warning")
					stage.tick_visual(0.12,false)
					_save("w5-slam",await _frame())
					break


func _new_combat(render: bool) -> void:
	var b := _fixture()
	_place(b,"wraith",0,203,-10,"bat_wing")
	var patient := _place(b,"skeleton",0,245,11,"soul_siphon")
	patient.hp -= 60
	var caster := _place(b,"necromancer",0,352,-10)
	caster.siphon_hits = 2
	_place(b,"iron_guard",0,432,-10)
	var spirit := _place(b,"wraith",0,481,11)
	var frost := _place(b,"enemy_wraith",0,511,11)
	_place(b,"armored",0,572,-11)
	_place(b,"enemy_mage",0,637,10)
	_place(b,"enemy_wraith",0,716,-9)
	_place(b,"necromancer",1,182,10,"volatile_core")
	_place(b,"spider",1,260,-9,"frost_touch")
	_place(b,"wraith",1,336,8,"soul_siphon")
	_place(b,"necromancer",1,402,-12)
	var core := _place(b,"bat",1,494,5,"volatile_core")
	core.hp = 1
	_place(b,"enemy_brute",1,519,5)
	_place(b,"enemy_wraith",1,600,-9)
	_place(b,"enemy_mage",1,683,12)
	_place(b,"bone_guard",1,740,-12)
	b._update_lines()
	stage.bind(b)
	stage.set_overlay({})
	var events := b.step()
	var before := b.state_hash()
	stage.consume_events(events)
	var fx = stage._fx
	for tag in ["siphon_heal","frost_apply","volatile_blast"]:
		check(events.any(func(e): return e.type == tag),"real V0.9 "+tag)
		check(fx.pool.any(func(f): return f.get("type") == tag),"render V0.9 "+tag)
	check(fx.pool.any(func(f): return f.get("type") == "siphon_heal" and f.source == caster.uid \
		and f.seed_id == patient.uid),"healing direction")
	check(spirit.frost_until > b.d.tick and frost.frost_until > b.d.tick,"both sides chilled")
	for event in events:
		if event.type == "volatile_blast":
			check(event.uid == core.uid and not fx.last_seen.has(core.uid) and fx.pool.any(
				func(f): return f.get("type") == event.type and f.p == Vector2(event.x,event.y) \
					and f.q.x == event.radius),"blast origin and radius survive death")
	stage.tick_visual(0.245,false)
	if render:
		stage.tick_visual(0,true)
		var live := await _frame()
		_save("v09-new-combat",live)
		stage.tick_visual(0.4,true)
		check(live.get_data() == (await _frame()).get_data(),"paused new combat")
	stage.tick_visual(1,false)
	check(fx.pool.all(func(f): return f.end <= fx.clock),"expire hit particles")
	stage.bind(b)
	check(before == b.state_hash(),"V0.9 visual effects preserve simulation")
	if render:
		var frozen := await _frame()
		stage.set_overlay({"hide_text":true})
		var gray := await _frame()
		gray.convert(Image.FORMAT_L8)
		_save("v09-gray",gray)
		stage.set_overlay({})
		var pos := Vector2i(stage._fx.last_seen[spirit.uid].feet)
		var ring := Rect2i(pos-Vector2i(36,13),Vector2i(72,28))
		spirit.frost_until = b.d.tick
		stage.sync_state()
		var warm := await _frame()
		check(frozen.get_region(ring).get_data() != warm.get_region(ring).get_data(),
			"frost ring after rebind ends on exact simulation tick")



func _dense(rogue := false) -> void:
	var b := _fixture()
	b.d.wave = Waves.fog_wave(5)
	b.d.camp_hp = b.d.wave.camp_hp
	for row in b.d.wave.plan:
		if row.due_tick <= b.d.tick:
			row.actual_tick = row.due_tick
	for lane in 2:
		for i in 8:
			var kind: String = ["iron_guard","archer","skeleton","spider","wolf","brute","bat","skeleton"][i]
			if rogue and i in [1,2]:
				kind = "wraith" if i == 1 else "necromancer"
			var card := U.card(str(i),kind)
			var parts: Array = GRAFTS[(i+lane)%5] if i else ["thorn_shell","leech_fang","venom_sac"]
			if rogue and i in [1,2]:
				parts = ["bat_wing","soul_siphon"] if i == 1 else ["frost_touch","volatile_core"]
			for part in parts:
				if part != U.DEFS[kind].native:
					card.grafts[part] = "fixture"
			var file := (i%2-0.5)*23
			var u := b._spawn(U.resolve_card(card),lane,485-46*i,false,0)
			if rogue and i == 1:
				u.x = 484
			if rogue and i == 2:
				u.siphon_hits = 2
			u.y = C.LANE_Y[lane]+file
			u.hp -= 12
			kind = ["armored","enemy_spider","bone_guard","archer","wolf","enemy_brute","wolf","bone_guard"][i]
			if rogue and i in [1,3]:
				kind = "enemy_wraith" if i == 1 else "enemy_mage"
			if lane == 0 and i == 2:
				kind = "boss_monarch"
			var v := b._spawn(U.stats(kind),lane,512+41*i,true,0)
			v.y = C.LANE_Y[lane]+file
			if v.is_boss:
				v.slam_tick = b.d.tick+9
	if rogue:
		# The doomed carrier disappears before sampling. 32 fighters remain.
		_place(b,"bat",1,537,11,"volatile_core").hp = 1
	b._update_lines()
	stage.bind(b)
	stage.set_overlay({})
	var events := b.step()
	stage.consume_events(events)
	var tags := ["leech_heal","poison_apply","plate_block","thorn_reflect"]
	if rogue:
		tags.append_array(["siphon_heal","frost_apply","volatile_blast"])
	for tag in tags:
		check(events.any(func(e): return e.type == tag),"dense "+tag)
		check(stage._fx.pool.any(func(f): return f.get("type") == tag),"effect "+tag)
	stage.tick_visual(0.17,false)
	check(b.d.units.size() == 32 and not stage._fx.warnings.is_empty(),"32 fighters with monarch")
	var name := "dense-v09" if rogue else "dense"
	_save(name+"-battle",await _frame())
	await _measure(name)
	# Reuse the same crowd and frozen FX clock to isolate the atmosphere cost.
	for theme in Stage.Landscape.AIR:
		b.d.wave.theme = theme
		await _measure(name+"-"+theme)
	b.d.wave.erase("theme")
	if rogue:
		return
	stage.tick_visual(0.0,true)
	_save("frontline-zero",await _frame())
	stage.set_camera_x(stage.min_camera_x())
	_save("citadel-blood-moon",await _frame())
	stage.set_camera_x(0)
	stage.set_overlay({"hide_text":true})
	var gray := await _frame()
	gray.convert(Image.FORMAT_L8)
	_save("gray-no-text",gray)
	for i in 20:
		stage.consume_events(b.step())
		stage.tick_visual(C.STEP,false)
	check(stage._fx.pool.any(func(f): return f.get("type") == "poison_tick"),"poison repeats")


func _measure(tag: String) -> void:
	# Count just the 2D stage. Keep viewport active through the readback.
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var samples := []
	for i in 12:
		stage.tick_visual(0.0,true)
		await RenderingServer.frame_post_draw
		if i >= 3:
			samples.append(viewport.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	samples.sort()
	print("DRAWS ",tag," ",viewport.size.x," units=",stage._state.units.size()," median=",samples[4]," samples=",samples)
	var limit := 100 if tag in ["v10-dense-32","v112-danger-32","v114-ground"] else 145 # Including articulated pieces and all HP bars.
	check(samples[0] > 0 and samples[-1] <= limit,"canvas draw budget "+tag)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _reference() -> void:
	var b := _fixture()
	for lane in 2:
		for i in 8:
			var row := (i%2-0.5)*22
			_place(b,"skeleton" if i%2 else "spider",lane,480-46*i,row,"web_silk" if i%2 else "bone_marrow")
			_place(b,["armored","wolf","archer","bone_guard"][i%4],lane,520+42*i,row)
	b._update_lines()
	stage.bind(b)
	stage.set_overlay({})
	stage.consume_events(b.step())
	stage.tick_visual(0.11,false)
	await _measure("reference")



const Citadel = preload("res://army/view/army_citadel.gd")


func _paint_buildings(c: Node2D) -> void:
	c.draw_rect(Rect2(0,0,2104,832),Color("192532"))
	for i in Citadel.KINDS.size():
		for level in range(1,4):
			var p := Vector2(145+i*284,240+(level-1)*264)
			var kind: String = Citadel.KINDS[i]
			Citadel._grounding(c,p,kind,level)
			Citadel.facade(c,p,kind,level)
			Citadel._growth(c,p,level,kind,0)
			if kind == "morgue":
				Citadel._niches(c,p,level,level-1,0)
			elif kind == "furnace":
				var town := Citadel.new()
				town._hearth(c,p,level,0)


func _growth_headless() -> void:
	var canvas := Node2D.new()
	viewport.add_child(canvas)
	var draws := [0]
	canvas.draw.connect(func():
		_paint_buildings(canvas)
		draws[0] += 1)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await process_frame
	await process_frame
	check(draws[0] > 0,"submit every Lv1-3 facade and addition")
	canvas.free()


func _building_sheet() -> void:
	stage.hide()
	viewport.size = Vector2i(2104,832)
	var canvas := Node2D.new()
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	viewport.add_child(canvas)
	canvas.draw.connect(_paint_buildings.bind(canvas))
	var frame := await _frame()
	check(frame.save_png(folder.path_join("buildings-sheet.png")) == OK,"building review")
	for i in Citadel.KINDS.size():
		# Exclude the rank diamonds, compare painted architecture only.
		var previous := PackedByteArray()
		for row in 3:
			var upper := frame.get_region(Rect2i(45+i*284,12+row*264,200,210)).get_data()
			check(upper != previous,"distinct facade "+Citadel.KINDS[i]+" "+str(row+1))
			previous = upper
	canvas.queue_free()
	stage.show()


func _check_slots(city: Dictionary) -> void:
	for id in city.buildings:
		var b: Dictionary = city.buildings[id]
		var box := stage.city_slot_screen_rect(id)
		check(box.has_area() and box.position.x > 0 and box.end.x < viewport.size.x and
			box.position.y >= 74 and box.end.y <= 560,"safe area "+id)
		var which := stage.pick_city_slot(box.get_center())
		var slot := -1
		if b.kind == "barrack":
			slot = int(id.trim_prefix("barrack_"))
		check(which == {"type":"building","id":id,"kind":b.kind,"plot":b.plot_index,
			"slot":slot,"screen_rect":box},"picked "+id)
		if b.plot_index >= 0:
			check(stage.city_slot_screen_rect("plot_%d" % b.plot_index) == box,"plot alias")
	for i in city.plots.size():
		if city.plots[i] == "":
			var box := stage.city_slot_screen_rect("plot_%d" % i)
			check(stage.pick_city_slot(box.get_center()) == {"type":"plot","plot":i,"screen_rect":box},"vacant")
	check(stage.city_slot_screen_rect("missing") == Rect2(),"no phantom building")
	check(stage.pick_city_slot(Vector2(10,90)).is_empty(),"street miss")


func _city_fixture(third: bool) -> Battle:
	var b := _fixture()
	var city: Dictionary = b.d.city
	city.gold = 500
	city.cards.s1.grafts = {"bat_wing":"fixture","web_silk":"fixture","venom_sac":"fixture"}
	city.cards.p2.grafts = {"bone_marrow":"fixture","giant_heart":"fixture"}
	city.cards.a3 = U.card("a3","archer")
	city.cards.a3.grafts = {"thorn_shell":"fixture","leech_fang":"fixture"}
	city.cards.w4 = U.card("w4","wolf")
	check(b.confirm_build(0,"mine").ok and b.confirm_build(1,"barrack" if third else "morgue").ok
		and b.confirm_build(2,"altar").ok,"three free plots")
	for id in ["hall","hall","barrack_0","barrack_0","barrack_1","plot_0","plot_2","plot_2"]:
		check(b.confirm_upgrade(id).ok,"upgrade "+id)
	if third:
		check(b.confirm_assign_barrack(2,"a3",1).ok,"third barrack production")
	else:
		check(b.confirm_upgrade("plot_1").ok and b.confirm_upgrade("plot_1").ok,"three coffins")
		for i in 2:
			city.morgue.append({"id":"test%d" % i,"uid":i,"kind":"bone_guard","revive_kind":"skeleton",
				"pool":["bone_marrow"],"roll":0,"wave_index":0})
	for i in city.barracks.size():
		city.barracks[i].next_tick = b.d.tick+roundi(b.barrack_interval_ticks(i)*[0.13,0.14,0.23][i])
		check(b.ui_state().city.barracks[i].progress >= 0.65,"at rally threshold")
	check(b.confirm_assign_barrack(0,"w4").ok,"queue next")
	for lane in 2:
		_place(b,"skeleton",lane,122,-8,"web_silk")
		_place(b,"spider",lane,162,10,"bone_marrow")
		_place(b,"armored",lane,189,10)
		_place(b,"wolf",lane,218,-8)
		_place(b,"archer",lane,310,5)
	b._update_lines()
	return b


func _city_events() -> void:
	var b := _fixture()
	b.d.city.gold = 300
	b.d.city.gate_hp -= 50
	b.d.city.cards.a3 = U.card("a3","archer")
	b.d.city.cards.w4 = U.card("w4","wolf")
	stage.bind(b)
	stage.set_overlay({})
	check(b.confirm_build(1,"barrack").ok and b.confirm_upgrade("barrack_1").ok
		and b.confirm_repair().ok,"city commands in one tick")
	stage.consume_events(b.step())
	for at in [Citadel.PLOTS[1],Citadel.FIXED.barrack_1,Stage.Effects.HOME]:
		check(stage._fx.pool.any(func(f): return f.get("type") == "construction" and f.p == at),"construction at "+str(at))
	stage.tick_visual(1,false)
	var empty := await _frame()
	_save("citadel-empty-barrack",empty)
	var rect := Rect2i(stage.city_slot_screen_rect("barrack_2"))
	check(b.confirm_assign_barrack(2,"a3",1).ok and b.confirm_assign_barrack(2,"w4",1).ok,"assign and queue")
	stage.consume_events(b.step())
	check(stage._fx.pool.any(func(f): return f.end > stage._fx.clock and f.get("p") == Citadel.PLOTS[1]),"assign flash")
	stage.tick_visual(1,false)
	var busy := await _frame()
	check(empty.get_region(rect).get_data() != busy.get_region(rect).get_data(),"staffed barrack")
	for i in 200:
		var events := b.step()
		stage.consume_events(events)
		if events.any(func(e): return e.type == "barrack_switch"):
			break
	var slot: Dictionary = stage._state.city.barracks[2]
	check(slot.card.kind == "wolf" and slot.pending_card.is_empty(),"queued production switched")
	check(stage._fx.pool.any(func(f): return f.end > stage._fx.clock and f.get("p") == Citadel.PLOTS[1]),"switch flash")
	check(stage._fx._home(b.d.city) == Stage.Effects.HOME,"no altar fallback")
	# Real wave-end recycle events must reach the constructed plot, even after
	# the stage has been moved and returned during production.
	b = Battle.new()
	b.d.city.gold = 100
	stage.bind(b)
	check(b.confirm_build(1,"altar").ok,"build recovery point")
	var control := Battle.new()
	control.d.city.gold = 100
	control.confirm_build(1,"altar")
	for i in C.WINDOW:
		if i%47 == 0:
			stage.pan_camera_by_screen_dx(-1100 if i%94 == 0 else 1100)
		stage.consume_events(b.step())
		control.step()
		stage.tick_visual(C.STEP,false)
		if b.d.result != "":
			break
	check(b.d.result != "" and b.state_hash() == control.state_hash(),"pan and stationary full wave hashes")
	stage.set_camera_x(stage.min_camera_x())
	var returns := stage._fx.pool.filter(func(f): return f.end > stage._fx.clock and f.type == "return")
	check(not returns.is_empty() and returns.all(func(f): return f.q == Citadel.PLOTS[1]),"routed recycle")
	stage.tick_visual(1.03,false)
	_save("citadel-recycle",await _frame())


func _citadel() -> void:
	var b := _fixture()
	var initial := b.state_hash()
	stage.bind(b)
	stage.set_overlay({"selected_city_plot":1})
	var limit := stage.min_camera_x()
	check(limit < 0 and stage.max_camera_x() == 0 and stage.camera_x() == 0,"camera bounds")
	check(stage.pick_city_slot(stage.city_slot_screen_rect("hall").get_center()).is_empty(),"off screen")
	stage.pan_camera_by_screen_dx(-114)
	check(is_equal_approx(stage.camera_x(),-114/stage._projection.x.x),"swipe left")
	stage.pan_camera_by_screen_dx(115)
	check(stage.camera_x() == 0,"swipe right")
	for i in 3:
		for f in [0.30,0.43,0.32,0.479]:
			stage.set_camera_x(limit*f)
			check(not stage.in_city(),"hold outside")
		for f in [0.48,0.39,0.47,0.301]:
			stage.set_camera_x(limit*f)
			check(stage.in_city(),"hold inside")
		stage.set_camera_x(limit*0.30)
		check(not stage.in_city(),"exit on line")
	stage.set_camera_x(limit*2)
	check(stage.camera_x() == limit and stage.in_city(),"left clamp")
	_check_slots(b.d.city)
	for lane in 2:
		for x in [-760,-565,-385,-185,0,64.99,65.0,65.01,80]:
			var p := Vector2(x,C.LANE_Y[lane])
			var screen := stage.world_to_screen(p)
			check(p.distance_to(stage.screen_to_world(screen)) < 0.001,"pan round trip")
			check(stage.pick_lane(screen) == (lane if x >= 65 else -1),"no drops inside")
	_save("citadel-empty-plots",await _frame())
	check(b.state_hash() == initial,"camera read only")
	await _city_events()
	for third in [false,true]:
		b = _city_fixture(third)
		stage.bind(b)
		var events := b.step()
		stage.consume_events(events)
		check(stage._fx.pool.any(func(f): return f.get("type") == "construction" and \
			f.p == Citadel.PLOTS[1]),"build halo")
		check(stage._fx._home(b.d.city) == Citadel.PLOTS[2],"altar destination")
		stage.tick_visual(1.1,false)
		stage.set_overlay({"selected_city_id":"barrack_2" if third else "plot_1"})
		_check_slots(b.d.city)
		var before := b.state_hash()
		var frame := await _frame()
		_save("citadel-full" if third else "citadel-morgue",frame)
		await _measure("citadel" if third else "morgue")
		stage.tick_visual(0,true)
		frame = await _frame()
		stage.tick_visual(0.4,true)
		var frozen := await _frame()
		check(frame.get_data() == frozen.get_data(),"city pauses")
		check(before == b.state_hash(),"no additional spawns or income")
	stage.set_overlay({"hide_text":true})
	var gray := await _frame()
	gray.convert(Image.FORMAT_L8)
	_save("citadel-gray",gray)
	stage.set_camera_x(limit*0.39)
	stage.tick_visual(0.04,false)
	_save("wall-straddle",await _frame())
	await _measure("wall")
	stage.set_camera_x(0)
	stage.set_overlay({})


func _chapter_board(c: Control) -> void:
	c.draw_rect(Rect2(0,0,2000,900),Color("080d19"))
	var colors := ["ff634b","adff68","8db5db","86ffd3","ff3856","70efd8","65ebf9","ff6754","df5365"]
	var ids := U.BOSSES+Actors.ROWS.slice(15,19)
	for i in ids.size():
		var box := Rect2(12+i*395,12,394,456) if i < 5 else Rect2(12+(i-5)*494,476,493,408)
		var tint := Color(colors[i])
		_niche(c,box,tint)
		var face := box.grow_individual(-14,-37,-14,-44)
		Actors.draw_portrait(c,ids[i],[],face)
		var center := box.get_center()
		var y := box.end.y-28
		c.draw_colored_polygon([Vector2(center.x-5,y),Vector2(center.x,y-6),
			Vector2(center.x+5,y),Vector2(center.x,y+6)],tint)


func _chapter_portraits() -> void:
	stage.hide()
	viewport.size = Vector2i(2000,900)
	var c := Control.new()
	viewport.add_child(c)
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	c.draw.connect(_chapter_board.bind(c))
	var frame := await _frame()
	check(frame.save_png(folder.path_join("v10-bosses-portraits.png")) == OK,"chapter portraits")
	c.queue_free()
	await _check_icons()
	stage.show()


func _check_icons() -> void:
	# Transparent margins expose any spill, including a mirrored pivot error.
	var cell := Vector2i(144,144)
	viewport.size = cell*Vector2i(11,4)
	viewport.transparent_bg = true
	var c := Control.new()
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	viewport.add_child(c)
	for size in [Vector2i(108,60),Vector2i(60,108),Vector2i(84,84)]:
		var rect := Rect2i((cell-size)/2,size)
		c.draw.connect(_icon_grid.bind(c,cell,rect),CONNECT_ONE_SHOT)
		c.queue_redraw()
		var frame := await _frame()
		for i in 44:
			var tile := Rect2i(Vector2i(i%11,floori(i/11.0))*cell,cell)
			var used := frame.get_region(tile).get_used_rect()
			check(used.has_area() and rect.encloses(used),"icon %d %s inside %s" % [i,used,rect])
		c.draw.connect(_icon_grid.bind(c,cell,rect,true),CONNECT_ONE_SHOT)
		c.queue_redraw()
		var enemies := await _frame()
		for id in U.STAGE_BOSSES:
			var i := Actors.ROWS.find(id)
			var tile := Rect2i(Vector2i(i%11,floori(i/11.0))*cell,cell)
			check(frame.get_region(tile).get_data() == enemies.get_region(tile).get_data(),"left-facing "+id)
	c.queue_free()
	viewport.transparent_bg = false


func _icon_grid(c: Control, cell: Vector2i, rect: Rect2i, enemy := false) -> void:
	for i in Actors.ROWS.size()+Citadel.KINDS.size()*3:
		var box := Rect2(rect)
		box.position += Vector2(Vector2i(i%11,floori(i/11.0))*cell)
		var j := i-Actors.ROWS.size()
		if j < 0:
			Actors.draw_portrait(c,Actors.ROWS[i],[],box,enemy)
		else:
			Citadel.draw_building_icon(c,Citadel.KINDS[floori(j/3.0)],j%3+1,box)


func _chapter_battle(node: String, wave: int) -> Battle:
	var b := Battle.new(Forge.City.initial_state("default","warden",true),
		Waves.chapter_wave("fog_valley",node,wave,1214))
	b.d.tick = 200
	for slot in b.d.city.barracks:
		slot.next_tick = C.WINDOW
	for row in b.d.wave.plan:
		if row.due_tick <= b.d.tick+50:
			row.actual_tick = row.due_tick
	return b


func _furnaces(b: Battle) -> void:
	b.d.city.gold = 250
	b.d.city.mana = 0
	b.d.city.blueprints.append("furnace")
	for i in 3:
		check(b.confirm_build(i,"furnace").ok,"build furnace")
		for j in i:
			check(b.confirm_upgrade("plot_%d" % i).ok,"upgrade furnace")
	check(b.d.city.furnace_mana == 6,"all three grades")


func _chapter_city(render: bool) -> void:
	var b := _chapter_battle("n2a",3)
	_furnaces(b)
	stage.bind_battle(b)
	stage.set_camera_x(stage.min_camera_x())
	stage.set_overlay({"selected_city_id":"plot_1"})
	stage.tick_visual(0.36,false)
	_check_slots(b.d.city)
	if render:
		var first := await _frame()
		_save("v10-furnace-city",first)
		stage.tick_visual(0.34,false)
		var next := await _frame()
		var crop := Rect2i(stage.city_slot_screen_rect("plot_1"))
		check(first.get_region(crop).get_data() != next.get_region(crop).get_data(),"animated furnace")
	stage.set_camera_x(0)
	stage.set_overlay({})


func _effects(tag: String) -> Array:
	return stage._fx.pool.filter(func(f): return f.end > stage._fx.clock and f.type == tag)


# Isolated pressure fixture. The four branch encounters never coincide in the
# campaign. Spawn the roster here and let Battle.step produce all combat events.
func _chapter_combat(render: bool, dense: bool) -> void:
	var b := _chapter_battle("n2b",3)
	if dense:
		b.d.wave.theme = "blood_moon"
	_furnaces(b)
	var alpha := _place(b,"boss_alpha_wolf",0,429,-4)
	var brood := _place(b,"boss_broodmother",0,628,9)
	var iron := _place(b,"boss_iron_colossus",1,423,5)
	var lich := _place(b,"boss_crypt_lich",1,624,-12)
	for u in [alpha,brood,lich]:
		u.call_tick = b.d.tick
		u.slam_tick = b.d.tick+6
	iron.slam_tick = b.d.tick
	iron.hp -= 100
	_place(b,"armored",1,535,12).hp -= 70
	_place(b,"enemy_mage",0,528,-16)
	for lane in 2:
		for j in (7 if dense else 4):
			var kind: String = ["iron_guard","wraith","necromancer","bat","archer","spider","skeleton"][j]
			var ally := _place(b,kind,lane,364-j*(42 if dense else 59),(j%2-0.5)*22,"thorn_shell" if j == 0 else "")
			ally.hp -= 10
	# The wounded lower wraith falls to the hammer. Keep marrow split out
	# of this count so one casualty produces exactly one return.
	_place(b,"brute",1,256 if dense else 157,-12)
	if dense:
		var king := _place(b,"boss_monarch",0,751,7)
		king.hp = floori(king.hp*0.5)
		king.slam_tick = b.d.tick+9
		king.warned_radius = C.SLAM_RADIUS
		_place(b,"enemy_wraith",1,745,9)
	b._update_lines()
	stage.bind_battle(b)
	check(stage._fx.warnings.size() == (2 if dense else 1) and stage._fx.warnings.has(iron.uid),
		"only slam bosses telegraph")
	check(stage._fx.warnings[iron.uid].duration == C.COLOSSUS_WARNING,"colossus countdown 24 ticks")
	var events := b.step()
	stage.consume_events(events)
	check(_effects("boss_slam").size() == 1 and _effects("boss_slam")[0].q.x == 125,"colossus strike")
	check(_effects("boss_summon").size() == (4 if dense else 3),"one ritual per caster")
	check(_effects("summon_link").size() == (10 if dense else 6),"link every guard")
	for link in _effects("summon_link"):
		var guard: Dictionary = stage._fx.last_seen[link.seed_id]
		check(guard.parent_uid == link.source and guard.is_summoned_minion,"arc to guard UID")
	check(_effects("siphon_heal").size() >= 2,"lich mass heal")
	print("COMBAT ",b.d.units.size()," active, effects=",stage._fx.pool.filter(func(f): return f.end > 0).size())
	check(_effects("furnace_distill").size() == 1 and b.d.furnace_mana_gained == 6,"single aggregate return")
	check(stage._citadel.furnace_flare == Citadel.FLARE_SECONDS,"distillation ignites city hearth")
	check(_effects("furnace_distill")[0].q == Citadel.PLOTS[0],"soul returns to a real furnace")
	check(stage._fx.warnings.size() == int(dense),"no false warnings")
	var before := b.state_hash()
	stage.tick_visual(0.18,false)
	check(stage._citadel.furnace_flare < Citadel.FLARE_SECONDS and stage._citadel.furnace_flare > 0,
		"flare decays on visual clock")
	for caster in [alpha,brood,lich]:
		check(is_equal_approx(stage._fx.last_seen[caster.uid].pose.cast,1.0-0.18/0.78),
			caster.kind+" summon drives the rendered pose")
	var tag := "v10-dense-32" if dense else "v10-stage-bosses-combat"
	if dense:
		check(b.d.units.size() == 32 and _effects("boss_enrage").size() == 1,"32 with all five bosses")
		var king: Dictionary = stage._state.units.filter(func(u): return u.kind == "boss_monarch")[0]
		check(king.enraged and king.part.region == ArmyTheme.CELLS.units_boss.boss_monarch_rage[0],"rage crown")
		if render and viewport.size.x == 1600:
			await _capture("boss-monarch-p2")
		check(stage._fx.warnings.values()[0].radius == 125,"existing warning cannot grow on enrage")
	if render:
		_save(tag,await _frame())
		await _measure(tag)
	stage.tick_visual(1.3,false)
	check(_effects("furnace_distill").is_empty() and _effects("boss_enrage").is_empty(),"end transient FX")
	check(before == b.state_hash(),"chapter effects never touch simulation")


func _chapter_monarch(render: bool) -> void:
	var b := _chapter_battle("n3",2)
	var king := _place(b,"boss_monarch",1,536,0)
	king.hp = floori(king.hp*0.5)
	king.slam_tick = b.d.tick+C.SLAM_WARNING+1
	for lane in 2:
		_place(b,"iron_guard",lane,448,3)
		_place(b,"skeleton",lane,362,-11)
		_place(b,"necromancer",lane,281,8)
		_place(b,"enemy_wraith",lane,706,7)
	b._update_lines()
	stage.bind_battle(b)
	stage.consume_events(b.step())
	check(king.enraged and _effects("boss_enrage").size() == 1 and _effects("summon_link").size() == 4,
		"enrage and both lanes")
	for link in _effects("summon_link"):
		check(link.p.y == king.y,"cross-lane ritual begins at caster")
	for i in 9:
		stage.consume_events(b.step())
		stage.tick_visual(C.STEP,false)
	var warning: Dictionary = stage._fx.warnings[king.uid]
	check(warning.radius == 145 and warning.radius == king.warned_radius and warning.duration == 20,
		"enlarged locked radius")
	if render:
		var frame := await _frame()
		_save("v10-monarch-enrage",frame)
		stage.tick_visual(0,true)
		frame = await _frame()
		stage.tick_visual(0.99,true)
		var frozen := await _frame()
		check(frame.get_data() == frozen.get_data(),"freeze enrage and telegraph")
	stage.bind_battle(b)
	check(stage._fx.warnings[king.uid].radius == 145 and _effects("boss_enrage").is_empty(),
		"rebuild warning without replaying enrage")
	for i in C.SLAM_WARNING:
		if b.d.tick > warning.due_tick or not b.d.result.is_empty():
			break
		stage.consume_events(b.step())
	var impacts := _effects("boss_slam")
	check(impacts.size() == 1 and impacts[0].q.x == 145 and impacts[0].p == Vector2(warning.x,warning.y),
		"telegraph locks impact center and radius")


func _chapter_hold(render: bool) -> void:
	var b := _chapter_battle("n2b",2)
	check(b.d.wave.camp_invulnerable and b.d.wave.time_limit_ticks == 55*C.TICK_HZ,"night hold")
	for lane in 2:
		_place(b,"iron_guard",lane,332,-3)
		_place(b,"wraith",lane,248,12)
		_place(b,"armored",lane,410,-3)
		_place(b,"enemy_wraith",lane,548,9)
		_place(b,"bone_guard",lane,629,-8)
	b._update_lines()
	stage.bind_battle(b)
	stage.tick_visual(0.47,false)
	if render:
		var frame := await _frame()
		_save("v10-hold-barrier",frame)
		b.d.wave.camp_invulnerable = false
		stage.sync_state()
		var unshielded := await _frame()
		var camp := Rect2i(viewport.size.x-210,117,202,345)
		check(frame.get_region(camp).get_data() != unshielded.get_region(camp).get_data(),"hold barrier only")


func _capture(name: String) -> Image:
	var frame := await _frame()
	var path := folder.path_join("%s-%d.png" % [name,viewport.size.x])
	check(frame.get_size() == viewport.size and frame.save_png(path) == OK,"evidence "+path)
	print("V11 PNG ",path)
	return frame


func _check_outer_edge(frame: Image, west: bool) -> void:
	# In the outer 1/30 of the screen the old flat wash had almost no
	# horizontal detail. Sample above the bottom fade and allow quiet sky.
	var span := floori(frame.get_width()/30.0)
	var start := 0 if west else frame.get_width()-span
	var rows := 0
	var textured := 0
	for y in range(36,600,6):
		var low := 1.0
		var high := 0.0
		for x in range(start,start+span):
			var value := frame.get_pixel(x,y).get_luminance()
			low = minf(low,value)
			high = maxf(high,value)
		rows += 1
		textured += int(high-low > 0.035)
	print("EDGE ",viewport.size.x," west=",west," textured=",textured,"/",rows)
	check(textured*2 > rows,"paint continues through the outer zoom margin")


func _audio() -> void:
	var sound := Sound.new()
	root.add_child(sound)
	check(sound.loops.size() == 4 and sound.voices.has_all(["wood","arrow","build","slam","bone"]),"voices and layers")
	for player in sound.loops.values():
		check(player.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and player.stream.loop_end ==
			Sound.LOOP_SECONDS*Sound.LOOP_RATE,"loop bounds")
		var pcm: PackedByteArray = player.stream.data
		var end: int = (4 if player.stream.stereo else 2)*player.stream.loop_end
		check(pcm.size() >= end+32 and pcm.slice(end,end+32) == pcm.slice(0,32),"PCM guard at loop boundary")
	sound.update_ambience(1,{"phase":"PREP"})
	check(sound.gains.hearth > 0.35 and sound.gains.drums == 0,"warm city")
	sound.update_ambience(1,{"phase":"BATTLE","city_ratio":0.05,"intensity":0.93})
	check(sound.gains.valley > sound.gains.hearth and sound.gains.drums == 0,"wind without boss")
	var context := {"phase":"BATTLE","boss_active":true,"boss_enraged":true,"danger":true}
	sound.update_ambience(1,context)
	check(sound.gains.drums > 0 and sound.gains.brass > 0 and is_equal_approx(sound._duck,0.65),"boss and ducking")
	context.danger = false
	sound.update_ambience(1,context)
	var loud: float = sound.loops.drums.volume_db
	context.paused = true
	sound.update_ambience(1,context)
	check(sound._duck > 0.94 and sound.loops.drums.volume_db < loud-8,"release duck, soften pause")
	sound.consume([{"type":"boss_slam"}])
	sound.update_ambience(0.2,context)
	check(sound._duck < 0.68 and sound.voices.slam.playing,"impact takes priority")
	sound.toggle()
	for player in sound.loops.values()+sound.voices.values():
		check(not player.playing,"mute now")
	sound.toggle()
	sound.update_ambience(0.2,context)
	sound.play("forge")
	root.remove_child(sound)
	check(sound.loops.is_empty() and sound.voices.is_empty(),"exit releases all players")
	sound.free()
	await process_frame


func _preview_world(render: bool) -> void:
	var b := _fixture()
	b.d.city.gold = 600
	check(b.confirm_build(0,"mine").ok and b.confirm_build(1,"altar").ok,"two plots")
	for id in ["hall","hall","plot_0","barrack_1","barrack_1"]:
		check(b.confirm_upgrade(id).ok,"preview level "+id)
	var before := b.state_hash()
	var snap := {"city":b.d.city.duplicate(true),"gate_hp":800,"gate_max_hp":800,
		"wave_spec":{"wave_type":"timed_siege","camp_hp":1900},"theme":"fog_crossing",
		"enemy_preview":{"post_hp":120}}
	var original := snap.duplicate(true)
	stage.bind(null)
	stage.set_camera_x(stage.min_camera_x())
	stage.set_preview_state(snap)
	check(stage._preview and stage._battle == null and stage._state.wave.camp_hp == 1900
		and stage._state.lanes[0].post_hp == 120,"detached scouting")
	check(stage.city_camera_ratio() == 1 and stage._citadel.residents.size() == 3,"city and residents")
	_check_slots(b.d.city)
	var guest: Dictionary = stage._citadel.residents[0]
	var start: Vector2 = guest.p
	stage.tick_visual(0.87,false)
	check(start != guest.p and guest.mood == "idle","peaceful stroll")
	check(snap == original and before == b.state_hash(),"preview never edits campaign")
	if render:
		await _capture("citadel-prep")
		stage.set_view_zoom(0.85,Vector2(viewport.size.x*0.5,0))
		stage.set_camera_x(stage.min_camera_x())
		_check_outer_edge(await _capture("v111-zoom-city"),true)
		stage.reset_view_zoom()
	var anchor := stage.city_slot_screen_rect("hall").get_center()
	stage.set_view_zoom(1.55,anchor)
	check(stage.city_slot_screen_rect("hall").get_center().distance_to(anchor)<0.002,"city focal point")
	stage.pan_view(Vector2(13,-12))
	var hall := stage.city_slot_screen_rect("hall")
	check(stage.pick_city_slot(hall.get_center()).get("id") == "hall","zoomed hall")
	stage.reset_view_zoom()
	snap.city.buildings.plot_0.level += 1
	stage.set_preview_state(snap)
	stage.tick_visual(0.25,false)
	check(guest.mood == "busy" and stage._citadel.work_site == Citadel.PLOTS[0],"upgrade bustle")
	stage.set_camera_x(-470)
	check(absf(stage.city_camera_ratio()-0.47)<0.001,"partial landscape ratio")
	var left := stage.world_to_screen(Vector2(C.GATE_X-0.001,350))
	var right := stage.world_to_screen(Vector2(C.GATE_X+0.001,350))
	check(left.distance_to(right)<0.008,"continuous wall projection")
	check(is_equal_approx(stage._map(Vector2(-820,350)).x,-viewport.size.x) and
		is_equal_approx(stage._map(Vector2(C.MAP_WIDTH,350)).x,viewport.size.x),"two plate extents")
	check(stage._state.city.gate_hp == 800 and stage._state.gate_max_hp == 800 and
		stage._gate_kind(1.0) == "gatehouse_intact" and not stage._repaired,"full gate at the seam")
	if render:
		await _capture("seam-wall")
	snap.gate_hp = 194
	stage.set_preview_state(snap)
	stage.tick_visual(0.08,false)
	check(guest.mood == "alert" and guest.out,"residents turn to gate")
	stage.set_camera_x(0)
	check(stage.city_camera_ratio() == 0 and stage._state.wave.wave_type == "timed_siege","manual scout")
	if render and viewport.size.x == 1600:
		await _capture("enemy-camps")
		snap.wave_spec.wave_type = "normal"
		snap.enemy_preview = b.d.wave.plan.duplicate(true)
		stage.set_preview_state(snap)
		check(stage._state.lanes.any(func(line): return line.scout != ""),"scout uses public plan")
		await _capture("enemy-keep")
	snap.gate_hp = 780
	stage.set_preview_state(snap)
	check(stage._repaired,"temporary mortar after repair")
	stage.bind(b)
	check(not stage._preview and stage._battle == b,"bind exits preview")


func _friendly(b: Battle, kind: String, lane: int, x: float, file: float, organs := []) -> Dictionary:
	var card := U.card("test-"+str(b.d.uid),kind)
	for organ in organs:
		card.grafts[organ] = "fixture"
	var u := b._spawn(U.resolve_card(card),lane,x,false,0)
	u.y = C.LANE_Y[lane]+file
	return u


func _inspection(render: bool) -> void:
	var b := _fixture()
	var lead := _friendly(b,"skeleton",0,432,6,["bat_wing","web_silk"])
	var arch := _friendly(b,"archer",0,363,-6)
	_friendly(b,"skeleton",0,256,10,["iron_plate"])
	_friendly(b,"wolf",0,173,-4)
	_place(b,"armored",0,524,-4)
	_place(b,"archer",0,631,6)
	_place(b,"bone_guard",0,713,-7)
	_friendly(b,"iron_guard",1,458,-8,["thorn_shell"])
	_friendly(b,"skeleton",1,376,9,["web_silk"])
	_friendly(b,"skeleton",1,302,-7)
	_friendly(b,"spider",1,211,6,["bone_marrow"])
	_place(b,"wolf",1,528,7)
	_place(b,"enemy_spider",1,624,-9)
	_place(b,"archer",1,701,9)
	b._update_lines()
	stage.set_overlay({})
	stage.bind(b)
	check(stage.hp_bar_mode() == "smart" and stage._actors.opacity[lead.uid] == 0,"healthy hidden")
	var first: Vector2 = stage._fx.last_seen[lead.uid].feet
	var distance := 0.0
	var shot := false
	for n in 8:
		stage.consume_events(b.step())
		stage.tick_visual(C.STEP,false)
		var u: Dictionary = stage._fx.last_seen[lead.uid]
		distance += first.distance_to(u.feet)
		first = u.feet
		check(is_equal_approx(distance,stage._actors.motion[lead.uid].distance),"only observed displacement")
		check(is_equal_approx(u.pose.walk_phase,Rig.walk_phase(u.kind,distance,u.height,u.organs)),"winged gait")
		shot = shot or (stage._fx.last_seen[arch.uid].pose.released and not _effects("arrow").is_empty())
	check(shot,"arrow released on strike")
	if render:
		await _capture("bridge-clash")
		# Exercise the outermost right and lower bleed on the same frozen clash.
		stage.set_view_zoom(0.85,Vector2(viewport.size.x*0.5,0))
		stage.set_camera_x(stage.max_camera_x())
		_check_outer_edge(await _capture("v111-zoom-out"),false)
		stage.reset_view_zoom()
		stage.set_camera_x(0)
	stage.tick_visual(0.26,false)
	check(is_zero_approx(stage._actors.motion[lead.uid].weight),"settle at stop")
	lead.hp = 39
	lead.current_max_hp = 77
	stage.tick_visual(0.16,false)
	var state: Dictionary = stage._fx.last_seen[lead.uid]
	var parts := Actors.health_segments(state)
	check(parts.is_equal_approx(Vector3(39,38,48)/125) and stage._actors.opacity[lead.uid] == 1,"three segments")
	stage.set_hp_bar_mode("always")
	check(stage._actors.opacity.values().all(func(v): return v == 1),"always on")
	stage.set_hp_bar_mode("minimal")
	check(stage._actors.opacity[lead.uid] == 0,"minimal")
	stage.set_hp_bar_mode("smart")
	stage.set_overlay({"hover_world":stage._fx.last_seen[arch.uid].display_pos})
	stage.tick_visual(0.15,false)
	check(stage._actors.opacity[arch.uid] == 1,"hover healthy")
	stage.set_overlay({})
	var hash_before := b.state_hash()
	stage.tick_visual(0,true)
	check(stage._actors.opacity.values().all(func(v): return v == 1),"paused all")
	var point: Vector2 = state.feet-Vector2(0,state.height*0.46)
	var focus := stage.screen_to_world(point)
	stage.set_view_zoom(1.55,point)
	check(stage.world_to_screen(focus).distance_to(point) < 0.001,"hold focal point")
	stage.pan_view(Vector2(-44,41))
	var hit := stage.unit_at_screen(stage.world_to_screen(focus))
	check(hit.get("id",-1) == lead.uid and hit.has_all(["id","kind","name","enemy","hp","max_hp","healable_hp",
		"decay_loss","lane","organs","status","is_boss","enraged","atk","speed","screen_pos"]),"zoomed pick schema")
	check(hit.get("healable_hp") == 77 and hit.get("decay_loss") == 48,"inspection values")
	stage.set_inspected_unit(lead.uid)
	if render and viewport.size.x == 1280:
		await _capture("zoom-pause-inspect")
	check(stage.unit_at_screen(Vector2(-21,0)).is_empty(),"pick miss")
	stage.set_inspected_unit(-1)
	for zoom in [0.1,0.97,1.0,1.31,1.85,4.0]:
		stage.set_view_zoom(zoom)
		check(stage.view_zoom() == clampf(zoom,0.85,1.85),"zoom clamp")
		for lane in 2:
			for x in [-805,65,80,127,220,460,500,800,920,1000]:
				var p := Vector2(x,C.LANE_Y[lane])
				var q := stage.world_to_screen(p)
				check(stage.screen_to_world(q).distance_to(p)<0.001 and stage.pick_lane(q) == (lane if x >= 65 else -1),"zoom inverse")
	stage.reset_view_zoom()
	stage.set_camera_x(0)
	check(stage.view_zoom() == 1 and hash_before == b.state_hash(),"inspection read only")
	stage.set_overlay({"show_world_bars":false,"selected_city_id":"","summon_card_id":"s1"})
	check(stage.pick_lane(stage.world_to_screen(Vector2(730,350))) == -1,"river between projected roads")
	stage.set_overlay({})


class HudHost:
	var stage: Stage
	var view: Dictionary
	var pointer := Vector2.ZERO
	var city := {"id":"","plot":-1}

	func _local(pos: Vector2) -> Vector2:
		return pos

	func hit(_pos: Vector2) -> String:
		return ""


func _camera_contract() -> void:
	var w := float(viewport.size.x)
	var b := _fixture()
	var scout := {"city":b.d.city,"wave_spec":b.d.wave}
	stage.reset_view_zoom()
	stage.set_camera_x(0)
	stage.set_preview_state(scout)
	var road := Vector2(500,C.LANE_Y[1])
	var origin := stage.world_to_screen(road)
	check(absf(origin.y-(532.0 if w == 1280 else 546.2)) < 0.001 and origin.y+60 < Hud.TRAY_Y,
		"lower road clear of portraits and flags")
	var host := HudHost.new()
	host.stage = stage
	host.view = b.ui_state()
	var hud := Hud.new()
	stage.bind(b)
	for lane in [-1,0,1,-1]:
		hud.lane = lane
		var overlay := hud.overlay(host)
		check(overlay.tray_height == 0,"HUD does not move world")
		stage.set_overlay(overlay)
		for paused in [false,true]:
			stage.tick_visual(0,paused)
			check(stage._tray_shift() == 0 and stage.world_to_screen(road) == origin,
				"scout, battle, flag and pause share baseline")
	stage.set_overlay({"tray_height":140,"selected_city_id":"","show_world_bars":false})
	check(stage.world_to_screen(road) == origin,"ignore legacy tray")
	var frames := Landscape.plates(w)
	check(frames.size() == 2 and frames[0].has_area() and frames[1].has_area() and
		frames[0].end.x == 0 and frames[1].position.x == 0 and frames[0].size == frames[1].size,
		"one forward-facing plate per district, no mirrored tiles")
	var sky := frames[1]
	var bottom := sky.position.y+116.0*w/1600.0
	for dy in [-0.01,0.0,0.01]:
		var crop := Rect2(0,bottom+dy,w,720)
		check(Landscape.moon_layout(crop,w).lifted == (dy > 0),"strict lower crescent boundary")
	check(Landscape.air_weight(-1) == 0 and Landscape.air_weight(0) == 0 and
		is_equal_approx(Landscape.air_weight(32),0.5) and Landscape.air_weight(64) == 1,
		"smooth 64 px valley fade")
	for x in [-380,-200,-1,0,8,76]:
		var puff := Rect2(x,200,340,80)
		var clipped := Landscape.valley_clip(puff)
		check(clipped.position.x >= 0 and clipped.size.x == maxf(0,puff.end.x-maxf(0,x)),
			"mist never crosses the courtyard")
	var soldier := _friendly(b,"skeleton",0,470,0)
	_friendly(b,"spider",1,480,0)
	var boss := _place(b,"boss_iron_colossus",1,601,0)
	boss.slam_tick = b.d.tick+2
	boss.warned_radius = C.SLAM_RADIUS
	b._update_lines()
	check(b.set_lane_command(0,Battle.HOLD) and b.set_lane_hold_x(0,298) and
		b.issue_summon("s1",1,318).ok,"live hold and summon coordinates")
	stage.bind(b)
	var warning: Dictionary = stage._fx.warnings[boss.uid]
	var center := Vector2(warning.x,warning.y)
	var positions := [Vector2(stage._state.lanes[0].hold_x,C.LANE_Y[0]),
		Vector2(stage._state.orders.back().x,C.LANE_Y[1]),center]
	for lane in 2:
		for x in [C.DROP_MIN,C.NEAR_END,C.MID_END,C.DROP_MAX,stage._state.lanes[lane].control_x]:
			positions.append(Vector2(x,C.LANE_Y[lane]))
	var state_hash := b.state_hash()
	var actor: Dictionary = stage._fx.last_seen[soldier.uid]
	for z in [0.85,1.0,1.85]:
		stage.reset_view_zoom()
		stage.set_camera_x(0)
		stage.set_view_zoom(z)
		if z <= 1.0:
			check(stage.min_camera_x() == -C.MAP_WIDTH and stage.max_camera_x() == 0,
				"zoom out keeps the camera between the two plate centres")
		else:
			check(stage.min_camera_x() < -C.MAP_WIDTH and stage.max_camera_x() > 0,
				"zoom in reaches both outer edges")
		var moon := Landscape.moon_layout(stage._visible_area(),w)
		check(moon.lifted == (z > 1 or (w == 1600 and z == 1)),"one moon at centered zoom")
		for pan in [0.0,1.0,-1.0]:
			if z < 1:
				stage.reset_view_zoom()
				stage.set_view_zoom(z,Vector2(w*0.5,360-360*pan))
			else:
				stage.pan_view(Vector2(0,pan*10000))
			for camera in [stage.min_camera_x(),-500.0,0.0,stage.max_camera_x()]:
				stage.set_camera_x(camera)
				var view := stage._visible_area()
				check(frames[0].merge(sky).grow(Landscape.BLEED*w).encloses(view),"full pan bleed")
				moon = Landscape.moon_layout(view,w)
				var painted := bottom >= view.position.y
				check(int(painted)+int(moon.lifted) == 1 and
					is_equal_approx(moon.center.x,0.6928*w),"one painted or lifted lunar source")
				if painted:
					check(moon.center.is_equal_approx(sky.position+sky.size*Landscape.MOON_UV),
						"glow locked to original crescent")
				for pos: Vector2 in positions:
					var screen := stage.world_to_screen(pos)
					check(stage.screen_to_world(screen).distance_to(pos) < 0.001 and
						stage.pick_lane(screen) == (0 if pos.y == C.LANE_Y[0] else 1),
						"flag, seal and summon zone align")
				for direction in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
					var rim: Vector2 = center+direction*warning.radius
					var ret := stage.screen_to_world(stage.world_to_screen(rim))
					check(absf(ret.distance_to(center)-C.SLAM_RADIUS) < 0.001,"projected slam radius")
				var spot := stage.world_to_screen(actor.display_pos)-Vector2(0,actor.height*0.46*z)
				if Rect2(Vector2.ZERO,viewport.size).has_point(spot):
					check(stage.unit_at_screen(spot).get("id",-1) == actor.uid,"zoomed sprite hit")
	stage.reset_view_zoom()
	stage.set_camera_x(0)
	stage.set_overlay({})
	check(stage.world_to_screen(road) == origin and state_hash == b.state_hash(),"reset preserves state")


func _source_pixel(img: Image, src: Rect2, r: Rect2, p: Vector2) -> Color:
	var uv := (p-r.position)/r.size
	return img.get_pixelv(Vector2i(src.position+uv*src.size))


func _check_siege_contacts(render: bool) -> void:
	var s := viewport.size.x/1280.0
	var architecture := Image.new()
	var camps := Image.new()
	check(architecture.load_png_from_buffer(FileAccess.get_file_as_bytes(ArmyTheme.DIR+"structures_wc.png")) == OK
		and camps.load_png_from_buffer(FileAccess.get_file_as_bytes(ArmyTheme.DIR+"camps_residents_wc.png")) == OK,
		"source pixels for architectural contacts")
	var intact := stage._gate_rect(stage._gate_kind(0.35))
	var breached := stage._gate_rect(stage._gate_kind(0.349))
	check(stage._gate_kind(0.35) == "gatehouse_intact" and stage._gate_kind(0.349) == "gatehouse_breached" and
		intact.position.x < 0 and intact.end.x > 0 and is_equal_approx(intact.end.y,breached.end.y),
		"single spanning gate; breach holds the sill")
	check(Geometry2D.triangulate_polygon(stage._wing_points).size() > 0,"valid crenellated wall")
	for timed in [false,true]:
		var b := _chapter_battle("n2a",2) if timed else _fixture()
		b.d.wave.theme = "outpost"
		stage.bind(b)
		var keep := stage._camp_rect(stage._camp_kind())
		check(stage._camp_kind() == ("bastion" if timed else "keep") and
			keep.size.x >= 230*s and keep.size.x <= 260*s,"fortress scale and type")
		for lane in 2:
			var post := stage._post_rect(lane,stage._post_kind(lane))
			var arch := stage._map(Effects.siege_anchor("gate",lane))
			var wood := stage._map(Effects.siege_anchor("post",lane))
			var stone := stage._map(Effects.siege_anchor("camp",lane))
			check(intact.has_point(arch) and breached.has_point(arch) and arch.x > 0,"gate contact")
			var gates: Dictionary = ArmyTheme.CELLS.structures_wc
			var buildings: Dictionary = ArmyTheme.CELLS.camps_residents_wc
			check(_source_pixel(architecture,gates.gatehouse_intact[0],intact,arch).a > 0.95 and
				_source_pixel(architecture,gates.gatehouse_breached[0],breached,arch).a > 0.95,
				"gate impact lands on opaque stone before and after breach")
			check(post.has_point(wood) and is_equal_approx(post.size.x,112*s) and
				absf(post.end.y-stage._map(Vector2(C.BARRACKS_X,C.LANE_Y[lane])).y-11*s) < 0.001,
				"post door and footing")
			check(_source_pixel(camps,buildings.barrack[0],post,wood).a > 0.95,"solid barrack door")
			var wing_pixel := (stone-stage._wing_origin())/(0.60*s)
			var inside := keep.has_point(stone) if lane == 0 else Geometry2D.is_point_in_polygon(
				wing_pixel,stage._wing_points)
			var paint := _source_pixel(camps,buildings[stage._camp_kind()][0],keep,stone) if lane == 0 \
				else camps.get_pixelv(Vector2i(wing_pixel)+Vector2i(512,0))
			check(paint.a > 0.95,"fortress contact hits opaque wall pigment")
			check(inside and stone.x > wood.x+110*s,"fortress lane contact distinct from wood")
			var edge := stage._map(stage._siege_contact("camp",lane))
			var wing := (edge-stage._wing_origin())/(0.60*s)
			var hit := _source_pixel(camps,buildings[stage._camp_kind()][0],keep,edge) if lane == 0 \
				else camps.get_pixelv(Vector2i(wing)+Vector2i(512,0))
			check(hit.a > 0.95 and (keep.has_point(edge) if lane == 0 else
				Geometry2D.is_point_in_polygon(wing,stage._wing_points)),"front edge of keep or wing")
			var post_hit := stage._map(stage._siege_contact("post",lane))
			check(_source_pixel(camps,buildings.barrack[0],post,post_hit).a > 0.95,"front edge of post")
	for key in ["gate","post","camp"]:
		for lane in 2:
			var b := _fixture()
			var enemy: bool = key == "gate"
			var goal := C.GATE_X if enemy else (C.BARRACKS_X if key == "post" else C.CAMP_X)
			if key == "camp":
				b.d.lanes[lane].post_hp = 0
			for kind in (["bone_guard","archer","enemy_spider"] if enemy else ["skeleton","archer","spider"]):
				var x := goal+(1 if enemy else -1)*(30 if kind in ["bone_guard","skeleton"] else 92)
				if enemy:
					_place(b,kind,lane,x,0)
				else:
					_friendly(b,kind,lane,x,0)
			stage.bind(b)
			var strikes := b.step()
			for routed in [false,true]:
				var expected := stage._siege_contact(key,lane) if routed else Effects.siege_anchor(key,lane)
				if routed:
					stage.bind(b)
					stage.consume_events(strikes)
				else:
					stage._fx.consume(strikes)
				var sparks := _effects("spark")
				check(sparks.size() == 3 and sparks.all(func(f): return f.p == expected),"actual "+key+" impacts")
				for effect in ["slash","arrow","shot"]:
					var hits := _effects(effect)
					check(hits.size() == 1 and hits[0].q == expected and hits[0].siege.begins_with(key),
						key+" "+effect+" contact")
	var siege := _chapter_battle("n2a",2)
	siege.d.lanes[0].post_hp = 1
	siege.d.camp_hp = 1
	_place(siege,"skeleton",0,C.BARRACKS_X-30,0)
	stage.bind(siege)
	stage.set_overlay({"tray_height":102})
	var reference := stage.world_to_screen(Vector2(500,350))
	stage.consume_events(siege.step())
	check(stage._post_kind(0) == "camp_ruin_wood" and stage._post_kind(1) == "barrack" and
		stage._camp_kind() == "iron","wood breaks independently")
	_place(siege,"skeleton",0,C.CAMP_X-30,0)
	stage.sync_state()
	stage.consume_events(siege.step())
	stage.set_overlay({})
	var flashes := _effects("breach")
	check(siege.d.result == Battle.VICTORY_SIEGE and stage._camp_kind() == "keep_ruin_stone" and
		flashes.size() == 1 and stage._camp_rect(stage._camp_kind()).has_point(stage._map(flashes[0].p)),
		"stone breach sits on real rubble")
	check(stage.world_to_screen(Vector2(500,350)) == reference and not _effects("return").is_empty(),
		"recycle retains battlefield framing")
	if render:
		stage.tick_visual(0.36,false)
		await _capture("v111-breach")
	stage.bind(siege)
	check(stage._camp_kind() == "keep_ruin_stone" and stage._post_kind(0) == "camp_ruin_wood" and
		_effects("breach").is_empty(),"restored rubble without repeated breach")
	stage.bind(null)


func _draw_siege(render: bool) -> void:
	# Headless still submits the canvas commands. Check their execution, never
	# infer a rendered pixel or a GPU measurement from the dummy driver.
	var b := _chapter_battle("n2a",2)
	b.d.wave.theme = "blood_moon"
	stage.bind(b)
	var draws := [0]
	var observe := func(): draws[0] += 1
	stage._field.draw.connect(observe)
	for state in ["wall","siege","ruins"]:
		stage.set_camera_x(-405 if state == "wall" else 0)
		if state == "wall":
			b.d.city.gate_hp = 191
			stage.set_view_zoom(0.85)
		else:
			stage.reset_view_zoom()
			stage.set_camera_x(0)
			b.d.city.gate_hp = 680
		if state == "ruins":
			b.d.camp_hp = 0
			b.d.lanes[0].post_hp = 0
		stage.sync_state()
		if state == "wall":
			var health: float = float(stage._state.city.gate_hp)/stage._state.get("gate_max_hp",C.GATE_HP)
			check(stage._gate_kind(health) == "gatehouse_breached" and stage._state.wave.theme == "blood_moon",
				"breached gate under blood moon")
		var before: int = draws[0]
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		if render:
			await _capture("v111-"+state)
		else:
			await process_frame
			await process_frame
		check(draws[0] > before,"submitted "+state+" draw commands")
	stage._field.draw.disconnect(observe)
	# Show both strike targets in a single frame, using real siege events.
	var assault := _chapter_battle("n2a",2)
	assault.d.lanes[0].post_hp = 0
	for lane in 2:
		var target := C.CAMP_X if lane == 0 else C.BARRACKS_X
		_friendly(assault,"skeleton",lane,target-30,0)
		_friendly(assault,"archer",lane,target-110,-6)
		_friendly(assault,"spider",lane,target-92,6)
	stage.bind(assault)
	stage.consume_events(assault.step())
	stage.tick_visual(0.12,false)
	check(stage._camp_kind() == "iron" and _effects("spark").any(func(f): return f.siege == "camp")
		and _effects("spark").any(func(f): return f.siege == "post1"),"timed siege hits stone and wood")
	if render:
		await _capture("v111-siege-hits")
	stage.bind(null)


func _colossus(render: bool) -> void:
	var b := _chapter_battle("n2a",3)
	var giant := _place(b,"boss_iron_colossus",1,544,0)
	giant.slam_tick = b.d.tick+2
	giant.warned_radius = C.SLAM_RADIUS
	_friendly(b,"iron_guard",1,468,6)
	_friendly(b,"skeleton",1,395,-5,["bat_wing"])
	_friendly(b,"archer",1,313,9)
	_place(b,"enemy_mage",1,670,-5)
	_friendly(b,"wolf",0,470,-4)
	_place(b,"armored",0,539,6)
	b._update_lines()
	stage.bind(b)
	check(stage.shake_enabled() and stage._fx.last_seen[giant.uid].pose.slam_rise > 0.9,"raise")
	if render and viewport.size.x == 1280:
		await _capture("boss-colossus-warning")
	for i in 3:
		stage.consume_events(b.step())
		stage.tick_visual(C.STEP,false)
	check(stage._fx.last_seen[giant.uid].pose.slam_pound > 0.6 and not _effects("boss_slam").is_empty(),"pound")
	check(stage._field.position.length() > 0,"short camera impact")
	stage.set_shake_enabled(false)
	check(not stage.shake_enabled() and stage._field.position.is_zero_approx(),"shake disabled")
	if render and viewport.size.x == 1280:
		stage.tick_visual(0.06,false)
		await _capture("boss-colossus-slam")
	stage.set_shake_enabled(true)
	stage.set_overlay({"summon_card_id":"s1"})
	check(stage._field.position.is_zero_approx(),"aim overrides shake")
	stage.set_overlay({})
	stage.bind(null)


func _roster() -> void:
	for kind in U.PLAYABLE+U.ENEMIES+["bone_thrall"]:
		var enemy: bool = kind in U.ENEMIES
		check(not Actors._region(kind,enemy,false).is_empty(),"watercolor "+kind)
	for key in ["archer","wolf"]:
		check(Actors._region(key,false,false).texture != Actors._region(key,true,false).texture,"rival art "+key)
	var allies := ["skeleton","winged_skeleton","archer","wolf","spider","iron_guard","bone_thrall"]
	var foes := ["bone_guard","armored","archer","wolf","enemy_spider","bone_thrall","boss_iron_colossus"]
	for enemy in [false,true]:
		for key in (foes if enemy else allies):
			check(Actors.uses_rig(key,enemy) and Rig.has_rig(key) and Rig.walk_phase(key,11,90) > 0,
				("enemy rig " if enemy else "ally rig ")+key)
	for id in Actors.PARTS:
		var host := "spider" if id == "bone_marrow" else "skeleton"
		check(Actors._mounts(host,[id]).size() == 1,"mounted "+id)
	var b := _fixture()
	var victim := _friendly(b,"skeleton",0,410,0)
	var other := _friendly(b,"bat",1,210,0)
	var survivor := _friendly(b,"spider",1,350,0)
	stage.bind(b)
	var before := b.state_hash()
	stage.consume_events([{"type":"kill","uid":victim.uid},{"type":"despawn","uid":other.uid},
		{"type":"recycle","uid":survivor.uid,"eligible":true}])
	check(stage._fx.exits.size() == 3 and stage._fx.exits[0].mode == "dead" and
		stage._fx.exits[1].mode == "decay" and _effects("return").size() == 1,"distinct exits")
	check(stage._fx.exits.map(func(e): return e.reason) == ["kill","despawn","recycle"] and
		_effects("death").size() == 1 and _effects("mist").size() == 1 and
		_effects("return")[0].q == Effects.HOME,"ground chips, decay ash and homing wisp")
	check(stage._fx.exits.map(func(e): return e.duration) == [0.53,0.84,0.84],"ordinary exit durations")
	stage.tick_visual(1.71,false)
	check(stage._fx.exits.is_empty() and _effects("return").size() == 1,"recycle through 1.8s")
	stage.tick_visual(0.11,false)
	check(_effects("return").is_empty() and before == b.state_hash(),"no event writes")
	stage.bind(null)


func _ranks_and_orders() -> void:
	var b := _fixture()
	var lead := _friendly(b,"iron_guard",0,494,0)
	var next := _friendly(b,"skeleton",0,491,0)
	var archer := _friendly(b,"archer",0,484,0)
	var foe := _place(b,"bone_guard",0,520,0)
	lead.hp = 1
	stage.bind(b)
	stage.tick_visual(C.STEP,false)
	var before: Vector2 = stage._fx.last_seen[next.uid].feet
	var events := b.step()
	check(events.any(func(e): return e.type == "kill" and e.uid == lead.uid),"front rank casualty")
	stage.consume_events(events)
	check(stage._fx.last_seen[next.uid].feet == before,"death event cannot advance feet")
	stage.tick_visual(1.0/60,false)
	var first: Vector2 = stage._fx.last_seen[next.uid].feet
	check(first != before and first.distance_to(before) < 9,"short first step into a vacancy")
	var frozen := stage._smooth_feet.duplicate()
	stage.tick_visual(1.0,true)
	stage.sync_state()
	stage.tick_visual(0,false)
	check(stage._fx.last_seen[next.uid].feet == first and frozen == stage._smooth_feet and not frozen.has(lead.uid),
		"pause and zero time freeze a partial step and prune casualties")
	for i in 30:
		stage.tick_visual(1.0/60,false)
	var front: Dictionary = stage._fx.last_seen[next.uid]
	var enemy: Dictionary = stage._fx.last_seen[foe.uid]
	var rear: Dictionary = stage._fx.last_seen[archer.uid]
	check(front.get("visual_engaged",false) and front.get("facing_hint") == 1.0 and
		enemy.get("facing_hint") == -1.0 and front.pose.facing == 1.0 and enemy.pose.facing == -1.0,
		"surviving pair faces contact")
	check(front.feet.distance_to(enemy.feet) <= 64 and absf(front.feet.y-enemy.feet.y) >= 10,
		"stagger faces within striking distance")
	check(rear.feet.x < front.feet.x-39 and absf(rear.feet.y-front.feet.y) >= 12,
		"bow has a firing corridor")
	foe.hp = 1
	next.ready_tick = b.d.tick
	stage.consume_events(b.step())
	stage.tick_visual(1.0/60,false)
	var released: Dictionary = stage._fx.last_seen[next.uid]
	check(not released.visual_engaged and released.feet.distance_to(front.feet) < 9 and
		not stage._smooth_feet.has(foe.uid),"release dead target without lunging into empty space")
	b = _fixture()
	var runner := _friendly(b,"skeleton",0,500,0)
	_place(b,"armored",0,710,0)
	stage.bind(b)
	check(stage._smooth_feet.is_empty(),"rebind forgets old coordinates despite repeated UIDs")
	check(b.set_lane_command(0,Battle.RETREAT),"temporary retreat")
	before = stage._fx.last_seen[runner.uid].feet
	stage.consume_events(b.step())
	stage.tick_visual(1.0/60,false)
	var retreat: Dictionary = stage._fx.last_seen[runner.uid]
	check(retreat.feet.x < before.x and retreat.get("facing_hint") == -1.0 and retreat.pose.facing == -1.0,
		"retreat faces actual movement even with a distant nearest opponent")
	check(b.issue_transfer(0,"all").ok,"redirect retreat to bridge")
	stage.sync_state()
	stage.tick_visual(1.0/60,false)
	check(retreat.feet.distance_to(stage._fx.last_seen[runner.uid].feet) < 9,"turn onto bridge without snapping")
	stage.set_viewport_size(viewport.size)
	check(stage._smooth_feet.is_empty(),"resize rebuilds plate-space positions")


func _crossing() -> void:
	var b := _fixture()
	var down := _friendly(b,"skeleton",0,500,0)
	var up := _friendly(b,"skeleton",1,500,0)
	stage.bind(b)
	check(b.issue_transfer(0,"all").ok and b.issue_transfer(1,"all").ok,"opposing orders")
	var max_step := 0.0
	var gap := INF
	var on_deck := true
	var previous: Vector2 = stage._fx.last_seen[down.uid].feet
	for i in 92:
		stage.consume_events(b.step())
		for j in 3:
			stage.tick_visual(C.STEP/3,false)
			var a: Dictionary = stage._fx.last_seen[down.uid]
			var z: Dictionary = stage._fx.last_seen[up.uid]
			max_step = maxf(max_step,previous.distance_to(a.feet))
			previous = a.feet
			if absf(a.y-z.y) < 65:
				gap = minf(gap,z.feet.x-a.feet.x)
				on_deck = on_deck and a.display_pos.x >= C.BRIDGE_LEFT and a.display_pos.x < 500 \
					and z.display_pos.x > 500 and z.display_pos.x <= C.BRIDGE_RIGHT
	check(down.lane == 1 and up.lane == 0 and gap < INF,"both finish the real transfer")
	check(on_deck and gap >= 52,"separate opposing files on the deck")
	check(max_step < 9,"no snap on entering or leaving bridge")


func _boss_clearance() -> void:
	for kind in U.BOSSES:
		var b := _fixture()
		var boss := _place(b,kind,0,510,0)
		for i in 4:
			var guard := _friendly(b,"iron_guard",0,492,i*7-10)
			guard.target = boss.uid
			_place(b,"bone_guard",0,510,i*7-10)
		var before := b.state_hash()
		stage.bind(b)
		stage.tick_visual(C.STEP,false)
		var center: Vector2 = stage._fx.last_seen[boss.uid].feet
		var frontline := []
		for u in stage._state.units:
			if u.is_boss:
				continue
			check(absf(u.feet.x-center.x) >= 45 and (u.enemy or u.feet.distance_to(center) < 74),
				kind+" exposed torso and reachable shoulder")
			if not u.enemy:
				check(frontline.all(func(p): return p.distance_to(u.feet) >= 23),
					kind+" four melee attackers keep distinct faces")
				frontline.append(u.feet)
		check(before == b.state_hash(),"visual halo leaves "+kind+" simulation untouched")
		stage._fx.consume([{"type":"kill","uid":boss.uid}])
		stage._fx.advance(1.04)
		check(stage._fx.exits.size() == 1 and stage._fx.exits[0].reason == "kill" and
			stage._fx.exits[0].duration == 1.05,kind+" long death retains its reason")
		stage._fx.advance(0.02)
		check(stage._fx.exits.is_empty(),kind+" death settles on visual time")


func _boss_clocks() -> void:
	var fx := Effects.new()
	fx.advance(2.5)
	fx.consume([{"type":"spawn","kind":"boss_alpha_wolf","is_boss":true,"uid":1,"x":505,"y":245},
		{"type":"spawn","kind":"wolf","is_boss":false,"uid":2,"x":505,"y":245},
		{"type":"boss_summon","uid":1,"uids":[2]}])
	check(fx.boss_arrive == {1:fx.clock+0.68} and fx.boss_summon_cast == {1:fx.clock+0.78},
		"independent boss clocks with no ordinary arrival")
	for i in Effects.LIMIT+5:
		fx._add("spark",Vector2.ZERO,0.2)
	check(fx.pool.any(func(f): return f.type == "boss_summon" and f.tint == Effects.HOWL) and
		fx.pool.any(func(f): return f.type == "arrival"),"routine overflow preserves howl and pressure wave")
	fx.advance(0.69)
	check(fx.boss_arrive.is_empty() and fx.boss_summon_cast.has(1),"arrival settles first")
	fx.advance(0.10)
	check(fx.boss_summon_cast.is_empty(),"howl expires")


func _danger_crowd(render: bool) -> void:
	# Deliberate 32-unit stress fixture. Keep the actual slam threshold,
	# including one foot exactly on it and another just beyond.
	var b := _fixture()
	var boss := _place(b,"boss_monarch",0,510,0)
	boss.slam_tick = b.d.tick+9
	boss.warned_radius = C.SLAM_RADIUS
	for lane in 2:
		for i in 4:
			_friendly(b,"iron_guard",lane,486,i*7-10,["web_silk"] if i == 0 else [])
			if lane == 1 or i > 0:
				_place(b,"armored",lane,522,i*7-10)
		for dx in [90,124,125,126]:
			_friendly(b,"archer",lane,510-dx,0)
			_place(b,"enemy_mage",lane,510+dx,0)
	stage.bind(b)
	stage.set_overlay({})
	var center := Vector2(boss.x,boss.y)
	var fx := stage._fx
	check(fx._strike_alpha(center+Vector2.RIGHT*125) == 0.55 and fx._strike_alpha(center+Vector2.RIGHT*126) == 1,
		"only secondary impacts inside the locked radius dim")
	stage.consume_events(b.step())
	var before := b.state_hash()
	stage.tick_visual(0.06,false)
	check(stage._state.units.size() == 32 and fx.warnings.size() == 1 and
		not _effects("thread").is_empty() and not _effects("net").is_empty() and
		not _effects("slash").is_empty(),"32 fighters keep warning and web among routine strikes")
	var danger := 0
	for u in stage._state.units:
		if not u.enemy:
			var exposed := Vector2(u.x,u.y).distance_to(center) <= C.SLAM_RADIUS
			danger += int(exposed)
			check(fx.in_warning(u.display_pos) == exposed,"smoothed feet preserve exact slam membership")
	check(danger == 7 and before == b.state_hash(),"warning includes boundary without moving the simulation")
	if not render and "benchmark" in OS.get_cmdline_user_args():
		# Same 32-unit snapshot and warning. Measure CPU refresh only, excluding drawing.
		var samples := []
		for i in 105:
			var start := Time.get_ticks_usec()
			stage.tick_visual(C.STEP/3,false)
			if i >= 15:
				samples.append(Time.get_ticks_usec()-start)
		samples.sort()
		print("INTERMEDIATE ",viewport.size.x," median_us=",samples[45]," p95_us=",samples[85])
	if render:
		var frame := await _capture("v112-danger-32")
		check(stage._state.units.all(func(u): return not u.pose.has("anchors") and not u.pose.has("draw_layer")),
			"standard combat draws without graft sockets or callbacks")
		var crimson := 0
		for i in 72:
			var rim := stage.world_to_screen(center+Vector2.from_angle(TAU*i/72)*C.SLAM_RADIUS)
			var pixel := frame.get_pixelv(Vector2i(rim))
			crimson += int(pixel.r > 0.75 and pixel.g < 0.45 and pixel.b < 0.45)
		print("CRIMSON ",viewport.size.x," visible=",crimson,"/72")
		check(crimson >= 36,"most of the true danger boundary remains visible through the crowd")
		await _measure("v112-danger-32")


# Measure the actual text and touch regions without loading saves or entering
# the game's process loop. This also runs with the headless canvas driver.
class PanelProbe extends "res://army/view/army_main.gd":
	var pieces := {}
	var panel_rect := Rect2()
	var fits := true

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_DISABLED
		add_child(stage)
		stage.hide()
		sound.free()

	func _draw() -> void:
		pass

	func dialog(w: float, h: float) -> void:
		panel_rect = Rect2((width-w)/2,360-h/2,w,h)

	func label(s: String,x: float,y: float,size := 18,color := CREAM,title := false,left := false) -> void:
		var font := SERIF if title else SANS
		var span := font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size)
		pieces[s+str(pieces.size())] = Rect2(x if left else x-span.x/2,y-span.y/2,span.x,span.y)

	func button(key: String,r: Rect2,s: String,style := "",size := 18) -> void:
		var font := SERIF if style == "gold" else SANS
		fits = fits and r.size.y >= 48 and font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x <= r.size.x
		pieces[key] = r


func _panel_layout(u: PanelProbe, key: String, prep: bool) -> void:
	u.pieces.clear()
	u.regions.clear()
	u.fits = true
	var place := {"type":"plot","plot":0} if key == "plot" else {"type":"building","id":key}
	var rect: Rect2
	if prep:
		u.workshop.city.select(place)
		u.workshop.city.draw(u)
		rect = u.panel_rect
		var stored: bool = key == "plot_1" and not u.prep.morgue.is_empty()
		check(rect.size == Vector2(1040,372) if key == "plot" else
			(rect.size.x == (780 if stored else 496) and rect.size.y <= (382 if stored else 272)),
			"content sized "+key)
	else:
		place.screen_rect = u.stage.city_slot_screen_rect("plot_0" if key == "plot" else key)
		u.city.select(place)
		if key == "barrack_0" and not u.view.idle_cards.is_empty():
			u.city.choice = u.view.idle_cards[0]
		u.city.draw(u)
		rect = u.city.bounds
		check(rect.end.x < u.width-122 and rect.position.y >= 130 and not rect.has_point(place.screen_rect.get_center()),
			"clear selected site and alerts "+key)
		if key == "workshop" or (key == "barrack_0" and u.view.idle_cards.is_empty()):
			check(rect.size.y <= 160,"no idle tray "+key)
	check(u.fits and u.pieces.size() >= 3,"touch targets and button captions "+key)
	var seen := {}
	for text in u.pieces:
		var box: Rect2 = u.pieces[text]
		check(rect.encloses(box),"inside "+key+" "+text)
		for other in seen:
			if box.intersects(seen[other]):
				check(false,"overlap "+key+" "+text+" / "+other)
		seen[text] = box


func _panel_cases(u: PanelProbe) -> void:
	var b := _fixture()
	b.d.city.gold = 500
	b.d.city.gate_hp -= 100
	for i in 5:
		if i == 4:
			b = _city_fixture(false)
		u.run.d.city = b.d.city.duplicate(true)
		u.run.d.city.phase = "prep"
		u.run.battle = b
		u.view = b.ui_state()
		u.stage.bind(b)
		var keys: Array = b.d.city.buildings.keys()
		if i == 0:
			keys.append("plot")
		for key in keys:
			_panel_layout(u,key,true)
			_panel_layout(u,key,false)
		if i == 0:
			b.d.city.blueprints.append("furnace")
			u.view = b.ui_state()
			u.run.d.city.blueprints.append("furnace")
			_panel_layout(u,"plot",true)
			_panel_layout(u,"plot",false)
			for j in 3:
				check(b.confirm_build(j,["furnace","morgue","altar"][j]).ok,"inspector fixture")
		else:
			if i == 1:
				b.d.city.morgue = _city_fixture(false).d.city.morgue
			if i < 3:
				for key in keys:
					if key != "workshop":
						check(b.confirm_upgrade(key).ok,"upgrade visible site")


func _panels() -> void:
	var u := PanelProbe.new()
	u.width = viewport.size.x
	u.stage.set_viewport_size(viewport.size)
	u.stage.set_camera_x(u.stage.min_camera_x())
	u.draw.connect(_panel_cases.bind(u),CONNECT_ONE_SHOT)
	viewport.add_child(u)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await process_frame
	await process_frame
	check(u.pieces.size() > 0,"submitted panel probes")
	u.free()


class CountingBattle extends Battle:
	var reads := 0

	func ui_state() -> Dictionary:
		reads += 1
		return super.ui_state()


func _tick_cache() -> void:
	var b := CountingBattle.new()
	var runner := _friendly(b,"skeleton",0,318,0)
	_friendly(b,"archer",1,335,-5)
	_place(b,"wolf",0,677,8)
	stage.set_camera_x(0)
	stage.set_overlay({})
	stage.bind(b)
	var reference := Stage.new()
	reference.set_viewport_size(viewport.size)
	for i in 6:
		var before: Vector2 = stage._by_id[runner.uid].feet
		var reads := b.reads
		var events := b.step()
		if i%2 == 0:
			stage.consume_events(events)
		else:
			stage.tick_visual(0,false)
		check(b.reads == reads+1 and stage._state.tick == b.d.tick,"one snapshot per step")
		var cached := stage._state
		var snapshot := b.snapshot()
		var fresh := Battle.new()
		check(fresh.restore(snapshot),"cold reference battle")
		reference.bind(fresh)
		for u in cached.units:
			check(u.target_feet == reference._by_id[u.uid].feet,"target matches cold formation")
		for frame in 3:
			stage.tick_visual(C.STEP/3,false)
			var actor: Dictionary = stage._by_id[runner.uid]
			check(is_same(cached,stage._state) and b.reads == reads+1,"skip intermediate snapshot")
			check(actor.feet.x > before.x and actor.feet.distance_to(before) < 5 and
				actor.bar == actor.feet+actor.bar_offset,"smooth substep carries bar")
			var pos := stage.world_to_screen(actor.display_pos)-Vector2(0,actor.height*0.46)
			check(stage.unit_at_screen(pos).get("id") == runner.uid,"pick follows glide")
			before = actor.feet
	reference.free()
	var feet: Vector2 = stage._by_id[runner.uid].feet
	stage.tick_visual(1,true)
	var last := b.reads
	stage.tick_visual(1,true)
	check(b.reads == last and stage._by_id[runner.uid].feet == feet,"paused cache freezes positions")
	b.set_lane_command(0,Battle.RETREAT)
	stage.tick_visual(0,true)
	check(b.reads == last+1 and stage._state.lanes[0].command == Battle.RETREAT,"same-tick order")
	b.d.units.erase(runner)
	var replacement := _friendly(b,"wolf",0,501,0)
	stage.tick_visual(0,true)
	check(stage._by_id.has(replacement.uid) and not stage._by_id.has(runner.uid) and
		not stage._smooth_feet.has(runner.uid),"same-count replacement invalidates cached feet")
	stage.sync_state()
	last = b.reads
	stage.set_overlay({"hover_world":stage._by_id[replacement.uid].display_pos})
	stage.tick_visual(0,true)
	check(b.reads == last+1 and stage._actors.hovered == replacement.uid,"paused hover after refresh")
	stage.set_overlay({})
	stage.bind(null)


func _regions(render: bool) -> void:
	var api: Script = ArmyTheme
	var regional := ArmyTheme.CELLS.has("landmarks_wc")
	var texture := Image.new()
	var atlas: Dictionary = ArmyTheme.CELLS.get("landmarks_wc",ArmyTheme.CELLS.camps_residents_wc)
	var sheet := "landmarks_wc" if regional else "camps_residents_wc"
	check(api.has_method("draw_landmark_wc" if regional else "draw_camp_wc"),"late-bound atlas API")
	check(texture.load_png_from_buffer(FileAccess.get_file_as_bytes(ArmyTheme.DIR+sheet+".png")) == OK,
		"regional source pixels")
	var b := _fixture()
	stage.set_camera_x(0)
	stage.bind(b)
	var west := PackedByteArray()
	var wall := Rect2i(0,0,floori(viewport.size.x*0.5)-1,720)
	if render:
		stage.set_camera_x(-C.MAP_WIDTH/2)
		west = (await _frame()).get_region(wall).get_data()
		stage.set_camera_x(0)
	for pair in [["wolf_gorge","wolf_valley","wolf"],["spider_nest","silk_forest","silk"],
			["iron_fortress","iron_fortress","iron"],["bone_crypt","bone_tomb","tomb"],
			["monarch_tomb","blood_moon","king"]]:
		var theme: String = pair[0]
		var kind: String = pair[2]
		b.d.wave.camp_invulnerable = kind == "tomb"
		b.d.camp_hp = b.d.wave.camp_hp/2.0
		for key in [theme,pair[1]]:
			b.d.wave.theme = key
			stage.sync_state()
			check(stage._camp_kind() == kind,"regional key "+key)
		var rect := stage._camp_rect(kind)
		var width := rect.size.x*1280/viewport.size.x
		check(width >= 270 and width <= 295,"regional silhouette size "+kind)
		var src: Rect2 = atlas[kind if regional else stage._fallback_camp()][0]
		for lane in 2:
			var hit := stage._map(Effects.siege_anchor("camp",lane))
			check(rect.has_point(hit) and _source_pixel(texture,src,rect,hit).a > 0.95,
				"opaque "+kind+" contact "+str(lane))
			var edge := stage._map(stage._siege_contact("camp",lane))
			check(rect.has_point(edge) and _source_pixel(texture,src,rect,edge).a > 0.95,
				"opaque "+kind+" west face "+str(lane))
		check(Landscape.air_weight(-1) == 0 and Landscape.valley_clip(Rect2(-500,0,480,150)).size.x == 0,
			"wall stops "+theme)
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		if render:
			await _capture("v113-"+kind)
			await _measure("v113-"+kind)
			stage.set_camera_x(-C.MAP_WIDTH/2)
			check((await _frame()).get_region(wall).get_data() == west,"no theme pixels west of wall "+kind)
			stage.set_camera_x(0)
		else:
			await process_frame
			await process_frame
		b.d.camp_hp = 0
		stage.sync_state()
		check(stage._camp_kind() == "keep_ruin_stone","broken "+kind)
	stage.bind(null)


func _road_crowd(render: bool) -> void:
	var s := viewport.size.x/1280.0
	for spec in [["n1a",1,3],["n2a",1,6],["n2a",2,7],["n3",1,9]]:
		var b := _chapter_battle(spec[0],spec[1])
		var west: bool = spec[2] == 3
		var city: Dictionary = b.d.city
		city.gold = 300
		city.cards.guard = U.card("guard","iron_guard")
		check(b.d.wave.wave_index == spec[2] and b.confirm_build(1,"barrack").ok
			and b.confirm_assign_barrack(2,"guard",0).ok,"three-barrack wave "+str(spec[2]))
		for lane in 2:
			if west:
				check(b.set_lane_command(lane,Battle.RETREAT),"order retreat")
			else:
				b.d.lanes[lane].post_hp = 0
			for j in 16:
				var kind: String = ["skeleton","iron_guard","archer"][j%3]
				_friendly(b,kind,lane,C.GATE_X if west else C.CAMP_X-32,j%4*9-13.5,
					["web_silk","bat_wing"] if kind == "skeleton" else [])
		var before := b.state_hash()
		stage.bind(b)
		stage.tick_visual(0,true)
		var feet := []
		var front := [false,false]
		for u in stage._state.units:
			var center := stage._map(Vector2(C.CAMP_X,C.LANE_Y[u.lane]))
			# Independent plate measurements, including the standing wood on wave 3.
			var wall := 1045.84 if spec[2] == 9 else 1035.84
			if west or u.lane == 1:
				wall = 993.6 if west else 999.84
			var limit := wall*s-46
			check(u.feet.x >= 96*s and u.feet.x <= stage._east_road_max(u.lane)
				and u.feet.x <= center.x-(56 if u.lane == 0 else 44)*s
				and absf(u.feet.y-center.y) <= (24 if west else 26)*s
				and is_equal_approx(stage._east_road_max(u.lane),limit),"bounded road file "+str(u.uid))
			if west:
				check(u.feet.x-40 > 107 or u.lane == 1,"upper bodies clear city button")
			if absf(u.feet.x-(stage._road_start(u.lane) if west else limit)) < 1:
				front[u.lane] = true
			check(feet.all(func(p): return u.feet.distance_to(p) >= 36),"distinct dense road feet")
			feet.append(u.feet)
			var screen := stage.world_to_screen(u.display_pos)
			check(screen.distance_to(u.feet) < 0.001 and stage.unit_at_screen(screen-Vector2(0,u.height*0.46)).get("id") == u.uid,
				"pause inspection follows road rank")
		check(front == [true,true] and b.state_hash() == before,"front touches apron without moving simulation")
		for lane in 2:
			var drop := Vector2(C.DROP_MIN,C.LANE_Y[lane])
			var pixel := stage.world_to_screen(drop)
			check(stage.pick_lane(pixel) == lane and stage.screen_to_world(pixel).distance_to(drop) < 0.001
				and b.preview_summon("s1",lane,drop.x).ok,"road ranks leave summon zone intact")
		if render:
			await _capture("v114-road-"+str(spec[2]))
		if west:
			check(b.issue_transfer(0,"half").ok,"redirect half the retreat")
			stage.sync_state()
			stage.tick_visual(C.STEP,false)
			check(stage._state.units.all(func(u): return u.feet.x >= stage.gate_road_min and \
				absf(u.feet.y-stage._map(Vector2(u.x,C.LANE_Y[u.lane])).y) <= 24*s),
				"transfer leaves along road")
		else:
			var boss := _place(b,"boss_monarch",0,C.CAMP_X-100,0)
			boss.slam_tick = b.d.tick+9
			stage.sync_state()
			stage.tick_visual(C.STEP,false)
			for u in stage._state.units:
				if not u.enemy:
					check(stage._fx.in_warning(u.display_pos) == stage._fx.in_warning(Vector2(u.x,u.y))
						and u.feet.x <= stage._east_road_max(u.lane),"siege warning membership")
			b.d.camp_hp = 0
			stage.sync_state()
			check(is_equal_approx(stage._east_road_max(0),viewport.size.x-68*s),"rubble apron opens")
	stage.bind(null)


func _marchers() -> Array:
	return Citadel.rally(stage._state,stage._city_projection(),maxf(0,stage._march_fraction))


func _dispatch_frame(b: Battle, opening: bool, expected: int) -> Array:
	var queue := _marchers()
	var preview := Citadel.march(queue,stage._fx,b.d.tick,stage._visible_area(),stage._visual_variants)
	check(queue.size() == (0 if opening else expected) and preview.size() == queue.size(),
		"all scheduled members visible once before dispatch")
	var events := b.step()
	var before := b.state_hash()
	stage.consume_events(events)
	var spawned: Array = stage._state.units.filter(func(u): return stage._exiting.has(u.uid))
	spawned.sort_custom(func(a,b): return a.uid < b.uid)
	check(spawned.size() == expected and stage._by_id.size() == b.d.units.size(),
		"only new automatic UIDs inherit couriers")
	for i in spawned.size():
		var u: Dictionary = spawned[i]
		var batch: Dictionary = stage._state.batches[u.batch_id]
		var motion: Dictionary = stage._actors.motion[u.uid]
		check(batch.source == "auto" and batch.tick == b.d.tick-1 and u.height == Actors.HEIGHT[u.kind]
			and motion.weight == 1.0 and u.pose.facing == 1,"full-height seeded stride")
		if opening:
			check(u.feet.x == (-46 if i == 1 else -12) and motion.distance == 0,"opening file inside arch")
		elif i < queue.size():
			var prior: Dictionary = queue[i]
			var body: Dictionary = preview[i]
			check(is_equal_approx(body.pose.walk_phase,Rig.walk_phase(body.kind,prior.distance,body.height,body.organs))
				and body.pose.move_weight == 1 and body.pose.facing == 1,"rig phase follows real travel")
			check(batch.card_id == prior.card.id and batch.lane == prior.lane and batch.tick == prior.tick
				and u.organs == body.organs and u.height == body.height,"card, lane, grafts and scale retained")
			if b.d.has("supply"):
				print("HANDOFF ",i," prior=",prior.feet," new=",u.feet," phase=",body.pose.walk_phase," -> ",u.pose.walk_phase)
			check(u.feet.distance_to(prior.feet) < 0.001 and (b.d.has("supply") or absf(u.feet.x+14+prior.index*38) < 0.001)
				and motion.dir == prior.dir and is_equal_approx(motion.distance,prior.distance)
				and is_equal_approx(u.pose.walk_phase,body.pose.walk_phase),"no jump or missing tail at handoff")
			check(body.pose.get("variants",{}) == u.pose.get("variants",{}),"same graft variant on both sides")
			if "web_silk" in u.organs and u.kind == "skeleton":
				check(u.pose.variants.get("web_silk") == "wrist","registered wrist variant survives dispatch")
	var frozen := stage._smooth_feet.duplicate()
	var gait := stage._actors.motion.duplicate(true)
	stage.tick_visual(1,true)
	stage.sync_state()
	check(frozen == stage._smooth_feet and gait == stage._actors.motion and _marchers().is_empty(),
		"pause and duplicate refresh do not move, reseed or replay the batch")
	stage.tick_visual(1.0/60,false)
	for u in spawned:
		var step: float = u.feet.distance_to(stage._by_id[u.uid].feet)
		check(step > 0 and step < 8 and stage._actors.motion[u.uid].distance > gait[u.uid].distance,
			"first running step advances stride continuously")
	check(before == b.state_hash(),"handoff is view only")
	return spawned


func _supply_dispatches() -> void:
	var c := preload("res://army/sim/army_campaign.gd").new(1214,"default","fog_valley")
	check(preload("res://army/sim/army_city.gd").confirm_upgrade(c.d.city,"barrack_0").ok,"upgrade storage")
	c.d.city.barracks[0].policy = "stock"
	c.d.city.barracks[1].policy = "stop"
	check(c.start_battle(),"begin supply run")
	var b := c.battle
	for i in 350:
		b.step()
	check(b.configure_supply(0,"stop",1),"preserve six in stock")
	var order := b.issue_dispatch(0,0,"s1",2,0,C.NEAR_END,true)
	check(order.ok and b.cancel_dispatch(order.seq) and b.d.reserved == 0,"cancel before split")
	stage.set_camera_x(-456)
	var routes := {}
	var ticket := 1
	for count in [4,2]:
		check(b.issue_dispatch(ticket,0,"s1",count,0).ok,"split march")
		ticket += 1
		stage.bind(b)
		var due: int = b.d.supply.marches[0].next_tick
		while b.d.tick < due:
			stage.consume_events(b.step())
			stage.tick_visual(C.STEP,false)
		var state := stage._state.duplicate(true)
		var row: Dictionary = state.supply.marches[0]
		var xf := stage._city_projection()
		for duration in [C.COURTYARD_TICKS,2*C.COURTYARD_TICKS]:
			row.march_ticks = duration
			var cached := Citadel.rally(state,xf,0.01,routes)
			check(cached == Citadel.rally(state,xf,0.01) and cached.size() == count
				and routes.size() == 1 and not routes.barrack_0.has("card"),"fresh march geometry without card references")
		_dispatch_frame(b,false,count)
		for i in 40:
			stage.consume_events(b.step())
			stage.tick_visual(C.STEP,false)
	check(b.d.city.barracks[0].stock.is_empty() and b.d.supply.marches.is_empty(),"six assigned once")


func _dispatches(render: bool) -> void:
	var b := Battle.new()
	stage.set_camera_x(-456)
	stage.bind(b)
	stage.consume_events(b.step())
	var due: int = b.d.city.barracks[0].next_tick
	stage.tick_visual(C.STEP,false)
	while b.d.tick < due:
		stage.consume_events(b.step())
		stage.tick_visual(C.STEP,false)
	var prior := _marchers()
	stage.tick_visual(C.STEP*.5,false)
	var now := _marchers()
	check(prior.size() == 3 and now.size() == 3,"whole file present during final partial tick")
	stage.consume_events(b.step())
	var spawned_file: Array = stage._state.units.filter(func(unit):
		return not unit.enemy and stage._state.batches[unit.batch_id].tick == due)
	spawned_file.sort_custom(func(a,b): return a.uid < b.uid)
	check(spawned_file.size() == now.size(),"one UID per marcher")
	for i in now.size():
		var u: Dictionary = spawned_file[i]
		check(u.id == now[i].card.id and now[i].feet.x > prior[i].feet.x and u.feet.is_equal_approx(now[i].feet)
			and is_equal_approx(stage._actors.motion[u.uid].distance,now[i].distance),
			"last fractional stride before dispatch continues into the matching UID")
	b = Battle.new()
	for row in b.d.wave.plan:
		row.due_tick += 500
	stage.set_camera_x(-456)
	stage.bind(b)
	for cycle in 3:
		var spawned := _dispatch_frame(b,cycle == 0,3)
		if spawned.size() != 3:
			break
		var ordered := false
		var continuous := true
		while b.d.tick < b.d.city.barracks[0].next_tick and b.d.result == "":
			var previous := stage._smooth_feet.duplicate()
			stage.consume_events(b.step())
			stage.tick_visual(C.STEP,false)
			for u in spawned:
				var live: Dictionary = stage._by_id[u.uid]
				continuous = continuous and live.feet.distance_to(previous[u.uid]) < 24 \
					and stage._map(live.display_pos).distance_to(live.feet) < 0.001
			if not stage._exiting.has(spawned[0].uid) and stage._exiting.has(spawned[1].uid):
				ordered = true
		check(continuous and ordered and stage._exiting.is_empty(),"head then tail take the lane without snapping")
		if cycle == 0 and render:
			await _capture("v114-arch")
			await _measure("v114-arch")
			stage.tick_visual(0,false)
		if cycle == 1:
			check(b.set_barrack_lane(0,1),"change road at threshold")
			stage.sync_state()
			var redirected := _marchers()
			check(redirected.all(func(e): return e.lane == 1) and redirected.size() == 3
				and redirected[0].feet.distance_to(redirected[2].feet) > 10,
				"same-lane batches keep distinct tracks after redirect")
	var restored := Battle.new()
	check(restored.restore(b.snapshot()),"restore after dispatch")
	stage.bind(restored)
	check(stage._exiting.is_empty() and stage._smooth_feet.is_empty(),"no historical auto batches replayed")
	for plot in 3:
		b = _fixture()
		b.d.city.gold = 300
		b.d.city.cards.extra = U.card("extra","skeleton")
		b.d.city.cards.extra.grafts.web_silk = "fixture"
		b.d.city.cards.next = U.card("next","wolf")
		check(b.confirm_build(plot,"barrack").ok and b.confirm_assign_barrack(2,"extra",1).ok
			and b.confirm_upgrade("barrack_2").ok,"third barrack on each real plot")
		var third: Dictionary = b.d.city.barracks[2]
		b.d.tick = third.next_tick
		check(b.confirm_assign_barrack(2,"next").ok,"switch card at next dispatch")
		stage.set_camera_x(-735)
		stage.set_visual_variants({"skeleton|web_silk":{"web_silk":"wrist"}})
		stage.bind(b)
		var slot: Dictionary = stage._state.city.barracks[2]
		var info := Citadel.route(slot,Citadel.PLOTS[plot],stage._city_projection())
		check(info.path[0] == stage._map(Citadel.PLOTS[plot]) and info.path[-1].x == -14
			and info.lead <= 0.90*slot.get("cycle_ticks",slot.interval_ticks)*C.STEP+0.001,
			"real doorstep and safe lead time")
		var speed := maxf(42,slot.card.speed*stage._city_projection().x.x)
		var cycle: float = slot.get("cycle_ticks",slot.interval_ticks)*C.STEP
		check(is_equal_approx(info.lead,minf(info.length/speed,cycle*0.90)) and
			Citadel.member(info,0,info.lead+C.STEP).is_empty(),"no early or overlapping cycle")
		var pair := []
		var sample := slot.duplicate()
		sample.remaining_ticks = 2
		Citadel._rally(pair,sample,Citadel.PLOTS[plot],stage._city_projection(),C.STEP*0.5)
		check(pair.size() == 2 and is_equal_approx(pair[0].distance-pair[1].distance,38)
			and is_equal_approx(pair[0].distance,info.length-info.pace*C.STEP*1.5),
			"sub-tick march uses arc length and preserves spacing")
		var spawned := _dispatch_frame(b,false,2)
		check(third.card_id == "next" and spawned.all(func(u): return u.id == "extra"),
			"pending card does not replace the outgoing batch")
		stage.set_viewport_size(viewport.size)
		check(stage._exiting.is_empty() and _marchers().is_empty(),"resize clears obsolete path")
	stage.set_visual_variants({})
	b = Battle.new()
	_place(b,"armored",0,108,0)
	stage.bind(b)
	stage.consume_events(b.step())
	var near: Array = stage._state.units.filter(func(u): return not u.enemy and u.lane == 0)
	check(near.size() == 2 and near.all(func(u): return u.feet.x == -6 and stage._exiting[u.uid].urgent),
		"gate-side enemy triggers threshold shortcut")
	for i in 10:
		stage.tick_visual(1.0/60,false)
	check(near.all(func(u): return not stage._exiting.has(u.uid) and u.feet.x >= stage.gate_road_min),
		"defenders reach threatened road immediately")
	stage.set_camera_x(0)
	stage.bind(null)


func _living_street(render: bool) -> void:
	var town := Citadel.new()
	var roads := Citadel.road_segments()
	var xf := stage._city_projection()
	var mask := Citadel._roads(xf)
	var s := viewport.size.x/1280.0
	for y in Citadel.ROWS:
		var cross := xf*Vector2(Citadel.ALLEY,y)
		var plain := xf*Vector2(-555,y)
		var a := Citadel._wash(Citadel._road_edge(mask,cross)/s,cross/s)
		var b := Citadel._wash(Citadel._road_edge(mask,plain)/s,plain/s)
		check(a == b and a.a <= 0.34,"single road wash at cross streets")
		var approach := Citadel._approach(y)
		for j in range(1,approach.size()):
			check([approach[j-1],approach[j]] in roads,"continuous approach to arch")
	check(absf((xf*Citadel.ARCH).x) < 0.001 and Citadel._wash(-20,xf*Citadel.ARCH).a < 0.001,
		"street fades into gate masonry")
	for key in Stage.ARCH_FRONT:
		var clip := PackedVector2Array(Stage.ARCH_FRONT[key])
		var rect: Rect2 = ArmyTheme.CELLS.structures_wc[key][0]
		check(Geometry2D.triangulate_polygon(clip).size() > 0 and Stage.ARCH_FRONT[key].all(func(p): return rect.has_point(p))
			and Geometry2D.is_point_in_polygon(rect.end-Vector2(153,156),clip)
			and Geometry2D.is_point_in_polygon(rect.end-Vector2(84,185),clip)
			and not Geometry2D.is_point_in_polygon(rect.end-Vector2(84,84),clip)
			and not Geometry2D.is_point_in_polygon(rect.end-Vector2(200,142),clip),
			"arch clip leaves tunnel open "+key)
	for spot in Citadel.FIXED.values()+Citadel.PLOTS:
		var row := Vector2(spot.x,Citadel._row(spot))
		var junction := Vector2(Citadel.CROSS,row.y)
		check([spot,row] in roads and Citadel._approach(row.y)[-1] == Citadel.ARCH and
			roads.any(func(edge): return edge[1] == junction and edge[0].x <= row.x),
			"door joins gate street "+str(spot))
	town.update(0.1,false,1)
	check(town.plot_light == [0.0,0.5,0.0] and Citadel.EMPTY.v < 0.7,"only selected plot brightens")
	town.update(0.2,false)
	check(town.plot_light == [0.0,0.0,0.0],"release dims plot")
	town.busy(Citadel.PLOTS[0])
	for i in 28:
		town.update(0.1,false)
	check(town.residents.all(func(a): return a.mood == "busy" and a.p.distance_to(Citadel.PLOTS[0]) < 60),
		"whole crew reaches work site")
	town.update(1,true)
	var cart: Vector2 = town.residents[1].p
	town.update(3,true)
	check(town.residents[1].p == cart and cart.y < Citadel.ROWS[0] and town.residents[0].out
		and town.residents[0].mood == "alert","sustained danger clears traffic")
	if render:
		stage.bind(_fixture())
		stage.set_camera_x(stage.min_camera_x())
		await _capture("v114-ground")
		await _measure("v114-ground")
	var b := _city_fixture(false)
	var place: Dictionary = Citadel._display_sites(b.d.city).filter(func(s): return s.get("kind") == "morgue")[0]
	check(place.occupied == 2 and b.d.city.buildings[place.id].capacity == 3,"two occupied, one dark niche")
	stage.set_camera_x(stage.min_camera_x())
	stage.bind(b)
	var queue := []
	var slot: Dictionary = stage._state.city.barracks[0]
	Citadel._rally(queue,slot,Citadel.FIXED.barrack_0,stage._city_projection())
	check(not queue.is_empty() and queue[0].feet.x > stage._map(Citadel.FIXED.barrack_0).x,
		"production clock moves preview east")
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if render:
		await _capture("v113-street")
		await _measure("v113-street")
	else:
		await process_frame
		await process_frame
	var forge := _chapter_battle("n2a",3)
	_furnaces(forge)
	stage.bind(forge)
	stage._citadel.flare_furnace()
	stage.tick_visual(1,true)
	check(stage._citadel.furnace_flare == Citadel.FLARE_SECONDS,"pause freezes flare")
	stage.tick_visual(0.96,false)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if render:
		await _capture("v113-distill")
		await _measure("v113-distill")
	else:
		await process_frame
		await process_frame
	stage.tick_visual(2,false)
	check(stage._citadel.furnace_flare == 0,"flare settles without another event")
	stage.set_camera_x(0)
	stage.bind(null)


# Render the same poses and architecture to separate transparent layers.
# Exclude shadows, meters, FX and the traversable ruins of a broken post.
func _east_pixels(tag: String, strike := Vector2.INF) -> void:
	var mask := SubViewport.new()
	mask.transparent_bg = true
	mask.disable_3d = true
	mask.size = Vector2i(560,960)
	var origin := Vector2(viewport.size.x-mask.size.x,144)
	root.add_child(mask)
	var actors := Node2D.new()
	var walls := Node2D.new()
	for layer in [actors,walls]:
		layer.texture_filter = stage._field.texture_filter
		mask.add_child(layer)
	actors.position = -origin
	actors.draw.connect(func():
		for u in stage._state.units:
			if u.feet.x >= origin.x-110:
				Actors._body_wc(actors,u.kind,u.pose.duplicate(),u.part))
	walls.position = Vector2(0,480)-origin
	walls.draw.connect(func():
		var kind := stage._camp_kind()
		ArmyTheme.draw_landmark_wc(walls,kind,stage._camp_rect(kind))
		for lane in 2:
			if stage._post_kind(lane) == "barrack":
				ArmyTheme.draw_camp_wc(walls,"barrack",stage._post_rect(lane,"barrack")))
	mask.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var pixels := mask.get_texture().get_image()
	mask.queue_free()
	var data := pixels.get_data()
	var half := mask.size.x*480*4
	var collisions := 0
	var nearest := INF
	var painted := 0
	var stone := 0
	for i in range(3,half,4):
		stone += int(data[i+half] >= 32)
		if data[i] < 32:
			continue
		painted += 1
		if data[i+half] >= 32:
			collisions += 1
		if strike.is_finite():
			var at := Vector2((i>>2)%mask.size.x,floori(i/(4.0*mask.size.x)))+origin
			nearest = minf(nearest,at.distance_to(strike))
	print("EAST ",tag," body=",painted," wall=",stone," overlap=",collisions,
		" strike_px=%.2f" % nearest if strike.is_finite() else "")
	check(painted > 1000 and stone > 1000 and collisions == 0,"no painted bodies inside masonry "+tag)
	if strike.is_finite():
		check(pixels.get_pixelv(Vector2i(strike-origin)+Vector2i(0,480)).a > 0.95 and nearest <= 32,
			"strike on solid paint within melee arc "+tag)


func _east_assault(render: bool) -> void:
	# 6 and 7 share the fortress. The crowned mausoleum in wave 9 is king.
	for spec in [["n2a",1,6,1,"wolf"],["n2a",2,7,0,"skeleton"],["n3",1,9,0,"wolf"]]:
		var b := _chapter_battle(spec[0],spec[1])
		var lane: int = spec[3]
		var tag := "v114-east-%d" % spec[2]
		b.d.lanes[lane].post_hp = 0
		for i in 12:
			_friendly(b,spec[4] if i < 6 else "archer",lane,C.CAMP_X-28,i%3*8-8)
		for i in 4:
			_place(b,"armored",1-lane,C.BARRACKS_X,i%2*14-7)
		stage.bind(b)
		stage.consume_events(b.step())
		stage.tick_visual(0.01,false)
		check(stage._camp_kind() == ("king" if spec[2] == 9 else "iron") and
			b.d.wave.wave_index == spec[2],"campaign art "+tag)
		var hits := _effects("spark").filter(func(f): return f.siege == "camp")
		check(not hits.is_empty(),"live camp strikes "+tag)
		if hits.is_empty():
			continue
		var strike := stage._map(hits[0].p)
		var front := 0.0
		for u in stage._state.units:
			var y := stage._map(Vector2(u.x,C.LANE_Y[u.lane])).y
			check(u.feet.x <= stage._east_road_max(u.lane) and absf(u.feet.y-y) <= viewport.size.x*26/1280.0,
				"two grounded files "+tag)
			if u.enemy:
				check(u.feet.x+40 < stage._post_rect(u.lane,"barrack").position.x,"guard outside wood "+tag)
			else:
				front = maxf(front,u.feet.x)
		check(strike.x-front > 0 and strike.x-front <= (82 if spec[4] == "wolf" else 62),
			"contact by front rank "+tag)
		if render:
			await _capture(tag)
			await _east_pixels(tag,strike+stage._fx.shake("camp"))
			await _measure(tag)
	# Also expose the other regional silhouettes without a wooden post.
	for theme in ["silk_forest","bone_tomb","wolf_valley"]:
		var b := _fixture()
		b.d.wave.theme = theme
		for lane in 2:
			b.d.lanes[lane].post_hp = 0
			_friendly(b,"wolf",lane,C.CAMP_X-28,0)
			_friendly(b,"skeleton",lane,C.CAMP_X-28,0)
		stage.bind(b)
		stage.consume_events(b.step())
		stage.tick_visual(0.01,false)
		for u in stage._state.units:
			check(u.feet.x <= stage._east_road_max(u.lane),"regional approach "+theme)
		if render:
			await _east_pixels(theme)
	stage.bind(null)


func _east_replay() -> void:
	# Optional local first-hit saves from the emulator. The tests above also
	# run in a clean checkout without any external campaign files.
	var fixtures := OS.get_environment("ARMY_EAST_FIXTURES")
	if fixtures.is_empty():
		return
	for n in [6,7,9]:
		var c := preload("res://army/sim/army_campaign.gd").new()
		var save := preload("res://army/sim/army_store.gd")._read(fixtures.path_join("east%d.dat" % n))
		if not save.ok or not c.restore(save.snapshot) or c.battle == null:
			check(false,"east replay %d" % n)
			continue
		var b: Battle = c.battle
		check(b.d.wave.wave_index == n and b.d.tick == (528 if n == 7 else 247),"first hit %d" % n)
		stage.bind(b)
		stage.tick_visual(0,true)
		print("REPLAY ",n," ",b.d.wave.theme," ",stage._camp_kind()," ",b.d.tick)
		b.paused = false
		# The armored reinforcements arrive after the initial camp strike.
		var steps := [41,57,61] if n == 6 else [13,21]
		for i in steps.back():
			var events := b.step()
			stage.consume_events(events)
			stage.tick_visual(C.STEP,false)
			if i+1 in steps:
				await _capture("east%d-t%d" % [n,i+1])
				await _east_pixels("replay-%d-%d" % [n,i+1])
	stage.bind(null)


func _run() -> void:
	# The dummy renderer cannot read pixels or measure draw calls. Run the actual
	# projection, picking and simulation-isolation checks on both drivers.
	var renders := DisplayServer.get_name() != "headless"
	var combat_only := renders and "combat" in OS.get_cmdline_user_args()
	if renders and OS.get_cmdline_user_args().size():
		folder = OS.get_cmdline_user_args()[0]
	var render_log := RenderLog.new()
	OS.add_logger(render_log)
	DirAccess.make_dir_recursive_absolute(folder)
	viewport.disable_3d = true
	root.add_child(viewport)
	viewport.add_child(stage)
	await _audio()
	_roster()
	_boss_clocks()
	if not renders:
		await _growth_headless()
	if renders and not combat_only:
		var screen := Sprite2D.new()
		screen.centered = false
		screen.texture = viewport.get_texture()
		root.add_child(screen)
		await _building_sheet()
		await _portraits()
		await _boards()
		_atlas_edges()
		await _chapter_portraits()
	check(not stage._font.allow_system_fallback,"bundled font only")
	for code in "封锁中即时灵·× +0123456789.s".to_utf32_buffer().to_int32_array():
		check(stage._font.has_char(code),"stage glyph U+%04X" % code)
	for width in [1280,1600]:
		if not combat_only and OS.get_cmdline_user_args().size() > 1 and str(width) != OS.get_cmdline_user_args()[1]:
			continue
		viewport.size = Vector2i(width,720)
		root.size = viewport.size
		await process_frame
		print("WINDOW ",root.size," stage=",viewport.size," driver=",DisplayServer.get_name())
		check(root.size == viewport.size,"window size")
		stage.set_viewport_size(viewport.size)
		_tick_cache()
		await _panels()
		await _road_crowd(renders)
		await _east_assault(renders)
		if renders:
			await _east_replay()
		await _dispatches(renders)
		_supply_dispatches()
		await _living_street(renders)
		await _regions(renders)
		_ranks_and_orders()
		_crossing()
		_boss_clearance()
		await _danger_crowd(renders)
		await _gate_stack(renders)
		_camera_contract()
		if combat_only:
			await _draw_siege(true)
			await _preview_world(true)
			await _inspection(true)
			await _mid()
			await _chapter_combat(true,true)
			continue
		await _check_siege_contacts(renders)
		await _draw_siege(renders)
		await _preview_world(renders)
		await _inspection(renders)
		await _colossus(renders)
		await _chapter_city(renders)
		await _chapter_combat(renders,false)
		await _chapter_monarch(renders)
		await _chapter_hold(renders)
		await _chapter_combat(renders,true)
		if renders and width == 1600:
			await _reviews()
		await _new_combat(renders)
		for lane in 2:
			for x in [0,80,95,450,550,800,920,1000]:
				var p := Vector2(x,C.LANE_Y[lane])
				var s := stage.world_to_screen(p)
				check(p.distance_to(stage.screen_to_world(s)) < 0.001,"round-trip")
				check(stage.pick_lane(s) == (lane if x > 0 else -1),"lane")
		for p in [Vector2(-1,245),Vector2(500,350),Vector2(1001,455),Vector2(500,50),Vector2(500,650)]:
			check(stage.pick_lane(stage.world_to_screen(p)) == -1,"outside")
		if not renders:
			for third in [false,true]:
				var b := _city_fixture(third)
				var before := b.state_hash()
				stage.set_camera_x(stage.min_camera_x())
				stage.bind(b)
				_check_slots(b.d.city)
				stage.set_camera_x(stage.max_camera_x())
				stage.tick_visual(0.5,true)
				check(before==b.state_hash(),"camera and paused visuals preserve simulation")
			continue
		await _citadel()
		await _reference()
		await _mid()
		await _zones()
		await _instant_paused()
		await _transfer()
		await _exits()
		await _recycle()
		await _waves()
		await _dense()
		await _dense(true)
	OS.remove_logger(render_log)
	check(render_log.problems == 0,"no errors or warnings in any rendered scene")
	print("ARMY_STAGE checks=%d failures=%d rendered=%s" % [checks,failures,renders])
	quit(1 if failures else 0)
