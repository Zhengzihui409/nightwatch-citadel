extends "res://army/tests/check_field_orders.gd"
## Real root input. Natural first wave for the HUD, factory, legacy comparison
## and render sample. Fixed spawn positions isolate target and healing checks.
const M = Campaign.Field
const MAP = preload("res://army/view/army_minimap.gd")


func run() -> void:
	out = OS.get_environment("ARMY_UI_OUT")
	if renders and not out:
		quit(2)
		return
	for width in [1280,1600]:
		screen = width
		root.size = Vector2i(width,720)
		await frame()
		slot = "command_ui_%d_%d"%[OS.get_process_id(),width]
		await mount(true)
		await new_run()
		await prepare()
		await natural()
		await command_gestures()
		await altar()
		await compare_old()
		u.free()
		cleanup(slot)
	if renders:
		await panorama()
	print("COMMAND_UI checks=",checks," failures=",failures," rendered=",renders)
	await create_timer(1.2).timeout
	quit(int(failures>0))


func new_run() -> void:
	await click("depart")
	await click("embark",true)
	check(u.command_rules() and u.run.opening_pending(),"default campaign rule 17")
	var tip := u.rogue.description(u,"lantern_path")
	check(tip==Campaign.Relics.effect("lantern_path",17) and "回复" in tip and "占领" in tip,"current relic")
	await click("receive/"+u.workshop.picker.organ,true)
	await click("keep",true)


func begin(rules := C.COMMAND_RULES) -> void:
	u._depart({"chapter_id":"fog_valley","seed":1214,"starter_id":"default","lord_id":"warden","rules_version":rules})
	await frame()
	await click("receive/"+u.workshop.picker.organ,true)
	await click("keep",true)


func check_panel(prep: bool) -> void:
	var bounds: Rect2 = u.regions.camp_panel if prep else u.city.bounds
	check(bounds.size.x<=400 and bounds.size.y<360,"tight barracks")
	check("field/rally/0" in u.regions and "field/production/0/stop" in u.regions,"rally and pause")
	check(u.stage._overlay.has("flag_pos") and u.stage._overlay.flag_from==u.prep.field.origins[0],"real factory origin")
	for key in u.regions:
		check(key.get_slice("/",0) not in ["stance","prep_policy","prep_priority"] and not key.begins_with("field/supply") and not key.begins_with("field/roster"),"no old production UI "+key)
	check(u.get("labels").keys().any(func(text): return text.begins_with("升级")),"upgrade quote")


func prepare() -> void:
	u.zoom_to(.74,Vector2(screen*.5,360))
	u.stage.focus_world(Vector2(-30,625))
	await frame()
	await tap(u.stage.city_slot_screen_rect("barrack_0").get_center(),true)
	check(u.workshop.modal=="camp" and u.workshop.camp==0,"touch building in prep")
	check_panel(true)
	await shot("prep")
	await click("field/production/0/stop",true)
	check(u.prep.barracks[0].policy=="stop","prep stopped")
	await click("field/production/0/play",true)
	await click("field/rally/0",true)
	var goal := Vector2(375,520)
	var at := world(goal)
	touch(at,true)
	move(at+Vector2(0,36))
	check(u.field.quote.ok and u.stage._overlay.flag_path.size()>=2,"live rally path")
	await shot("flag")
	touch(at,false)
	await frame()
	check(not u.field.aim and u.prep.barracks[0].pos.distance_to(goal)<1,"touch flag direct placement")
	await click("camp/0")
	await right(world(M.WATCH))
	check(u.prep.barracks[0].pos.distance_to(M.WATCH)<1,"prep right sets factory")
	await click("field/rally/0")
	await right(at)
	check(not u.field.aim and u.prep.barracks[0].pos.distance_to(M.WATCH)<1,"right cancels aim")
	await click("camp/0")
	await click("field/rally/0")
	motion(at)
	check(u.field.quote.ok and u.stage._overlay.flag_pos.distance_to(goal)<1,"mouse preview")
	await tap(at)
	check(not u.field.aim and u.prep.barracks[0].pos.distance_to(goal)<1,"left sets rally")
	u.field.tick(u,.71)
	check(not u.field.receipt and not u.stage._overlay.has("pulse"),"receipt expires")
	# Use a real idle card and a funded upgrade. Confirmation must be separate.
	u.prep.cards.a3 = Units.card("a3","archer")
	u.prep.next_id = 4
	u.prep.gold = 120
	u.refresh()
	await click("camp/0",true)
	var old: String = u.prep.barracks[0].card_id
	await click("change/a3",true)
	check(u.prep.barracks[0].card_id==old and "assign/a3" in u.regions,"preview change only")
	await click("assign/a3",true)
	check(u.prep.barracks[0].card_id=="a3","change prep")
	await click("camp/0",true)
	await click("upgrade/barrack_0",true)
	check(u.prep.buildings.barrack_0.level==2,"upgrade prep")
	await click("close",true)
	await click("start",true)
	await click("field/manage/0",true)
	await click("city/pick/"+old,true)
	check(u.view.city.barracks[0].card_id=="a3" and "city/assign" in u.regions,"battle preview")
	await click("city/assign",true)
	check(u.view.city.barracks[0].card_id==old,"battle change")
	await click("city/upgrade",true)
	check(u.view.city.buildings.barrack_0.level==3 and "city/upgrade" not in u.regions,"battle max upgrade hidden")


func clean_hud() -> void:
	check(u.hud._controls.has("pause") and u.hud._controls.has("speed"),"speed and pause")
	for key in ["floor","help","mute","field/assist","field/team_save","field/clear","field/retreat"]:
		check(key not in u.regions,"no "+key)
	check(not u.get("labels").keys().any(func(text): return "留" in text or "0.25×" in text or "0.35×" in text),"no reserve or slowdown")
	check("field/command" in u.regions and u.regions["field/command"].size.y==86,"command switch")
	var card: Rect2 = u.regions["field/select_camp/0"]
	check(card.size.y==86 and card.encloses(u.regions["field/manage/0"]),"one card with corner")
	check(not u.regions.keys().any(func(key):return key.begins_with("field/team") or key.begins_with("field/roster")),"no squads")


func natural() -> void:
	await begin()
	await click("start",true)
	await advance(3)
	clean_hud()
	await shot("hud")
	var start_x := u.stage.camera_x()
	var drag := Vector2(screen*.5,300)
	hold(drag)
	move(drag+Vector2(130,25))
	touch(drag+Vector2(130,25),false)
	check(start_x!=u.stage.camera_x() and not u.field.ids and not u.field.command_mode,"browse pans without command")
	u.stage.focus_gate()
	await click("field/select_camp/0",true)
	check(u.field.ids==active(0) and u.field.command_mode and not u.field.ids.is_empty(),"all from camp")
	await click("field/retreat",true)
	check(u.field.by_id[u.field.ids[0]].intent.op=="retreat","retreat button")
	await click("field/clear",true)
	check(not u.field.ids and not u.field.command_mode,"clear exits")
	await click("field/manage/0",true)
	check_panel(false)
	check(u.playback_speed()==1,"no city slowdown")
	await shot("factory")
	await click("field/production/0/stop",true)
	check(u.view.city.barracks[0].policy=="stop","battle stopped")
	await shot("stopped")
	await click("field/production/0/play",true)
	await click("field/rally/0",true)
	await tap(world(Vector2(356,554)),true)
	check(not u.field.aim and u.view.city.barracks[0].pos.distance_to(Vector2(356,554))<1,"battle touch flag")
	u.stage.focus_world(Vector2(-270,625))
	await frame()
	await tap(u.stage.city_slot_screen_rect("barrack_0").get_center())
	check(u.city.id=="barrack_0","physical barracks")
	await right(world(Vector2(12,445)))
	check(u.view.city.barracks[0].pos.distance_to(M.floor_point(u.view.field,Vector2(12,445)))<1,"battle right sets factory")
	u.stage.focus_world(M.CAMP)
	await frame()
	await right(world(M.CAMP))
	check(u.view.city.barracks[0].rally_target==0 and u.stage._overlay.flag_attack,"assault flag")
	await shot("assault")
	keyboard(KEY_ESCAPE)
	await frame()
	check(not u.city.open(),"esc closes building")
	u.stage.focus_gate()
	await click("speed",true)
	await click("field/skill",true)
	touch(world(M.WATCH),true)
	u.field.tick(u,.45)
	check(u.playback_speed()==2 and not u.precision,"aim without slowdown")
	touch(world(M.WATCH),false)
	await right(world(M.WATCH))
	check(not u.field.aim and not u.view.skill.used,"right cancels skill")
	await click("speed",true)
	await pause_card()


func pause_card() -> void:
	await click("pause",true)
	check(u.regions.pause_panel.size.y<=430 and u.playback_speed()==0,"compact pause")
	check("field/assist" not in u.regions and u.regions.size()==10,"nine actions only")
	for key in u.regions:
		check(u.regions.pause_panel.encloses(u.regions[key]),"inside pause "+key)
	await shot("pause")
	var health := u.stage.hp_bar_mode()
	var shaking := u.stage.shake_enabled()
	var muted := u.sound.muted
	await click("health",true)
	await click("shake",true)
	await click("mute",true)
	check(u.stage.hp_bar_mode()!=health and u.stage.shake_enabled()!=shaking and u.sound.muted!=muted,"switches")
	await click("health",true)
	await click("health",true)
	await click("shake",true)
	await click("mute",true)
	check(u.stage.hp_bar_mode()==health and u.stage.shake_enabled()==shaking and u.sound.muted==muted,"switches reset")
	for touch_mode in [true,false]:
		await click("help",touch_mode)
		var guide: Array = u.hud.field_ui.COMMAND_TOUCH if touch_mode else u.hud.field_ui.COMMAND_PC
		check(guide.size()==4 and guide.all(func(row):return row[1] in u.get("labels")),"four relevant lines")
		await click("dismiss",touch_mode)
		check(u.hud.menu and u.battle.paused,"back to pause")
	await click("observe",true)
	check(not u.hud.menu and u.battle.paused,"observe")
	var id: int = active(0)[0]
	u.stage.focus_world(u.field.position(u.field.by_id[id]))
	await frame()
	await tap(pick(id),true)
	check(u.hud.inspected.get("uid")==id,"inspect while paused")
	await click("resume",true)
	keyboard(KEY_ESCAPE)
	await frame()
	check(u.hud.menu,"escape pauses")
	keyboard(KEY_ESCAPE)
	await frame()
	check(not u.battle.paused,"escape resumes")


func fixed_battle() -> void:
	await begin()
	for i in 2:
		check(u.run.field_issue({"op":"barrack_pause","slot":i,"paused":true}).ok,"quiet factory")
	await click("start",true)
	for row in u.battle.d.wave.plan:
		row.due_tick += 10000


func command_gestures() -> void:
	await begin()
	await click("start",true)
	await advance(C.STEP)
	# Keep the real factory ledger and unit IDs so saves also validate.
	var ids := []
	var positions := [Vector2(320,520),Vector2(400,620),Vector2(240,525)]
	for row in u.battle.d.units:
		if not row.enemy:
			var pos: Vector2 = positions[ids.size()]
			row.x = pos.x
			row.y = pos.y
			row.deployed = true
			ids.append(row.uid)
	check(ids.size()==3,"opening roster")
	var enemy := spawn("archer",Vector2(400,920),true)
	var hostile: Dictionary = u.battle.d.units.back()
	hostile.reach = 320.
	hostile.ready_tick = 0
	u.refresh()
	await frame()
	var a := world(Vector2(160,448))
	var b := world(Vector2(475,736))
	await click("field/command",true)
	touch(a,true)
	move(b)
	check(u.field.mode=="box" and u.field.command_mode,"immediate drag")
	await shot("box")
	touch(b,false)
	await frame()
	check(u.field.ids==ids,"mixed selection")
	var goal := world(Vector2(650,625))
	await tap(goal,true)
	check(u.field.by_id[ids.back()].intent.op=="move" and u.field.receipt_left>0,"tap move")
	await advance(C.STEP)
	check(u.field.by_id[ids[1]].retaliate_uid==enemy,"automatic retaliation")
	hostile.ready_tick = 10000
	await tap(pick(enemy),true)
	check(u.field.by_id[ids[0]].intent.target==enemy,"touch enemy focus")
	check(u.save_run() and Store.load_run(slot).ok,"battle order persists")
	await shot("focus")
	touch(a,true)
	move(b)
	await shot("focus-box")
	touch(b,false)
	await frame()
	await tap(world(Vector2(12,612)),true)
	check(u.field.by_id[ids[0]].intent.op=="retreat","touch inside wall")
	for where in [goal,goal+Vector2(14,5)]:
		touch(where,true)
		touch(where,false)
	await frame()
	check(u.field.by_id[ids[0]].intent.op=="rush","touch double ground")
	await shot("rush")
	var before: int = u.battle.d.sequence
	var camera := u.stage.camera_x()
	touch(a,true)
	touch(b,true,1)
	move(a-Vector2(170,0))
	touch(a,false)
	touch(b,false,1)
	check(u.zoom_level()>1 and u.stage.camera_x()!=camera and u.field.ids==ids and u.battle.d.sequence==before,"pinch keeps selection")
	await frame()
	await click("zoom_reset",true)
	var to: Vector2 = u.minimap.position+u.minimap.projection*M.CAMP
	touch(u.regions[MAP.KEY].get_center(),true)
	move(to)
	touch(to,false)
	await frame()
	check(u.field.ids==ids and u.battle.d.sequence==before,"map preserves selection")
	await tap(world(M.CAMP),true)
	check(u.field.by_id[ids[0]].intent.op=="focus" and u.field.by_id[ids[0]].intent.target==0,"touch camp focus")
	await shot("camp-focus")
	u.stage.focus_gate()
	await frame()
	await click("field/command",true)
	check(not u.field.command_mode and not u.field.ids,"switch to browse")
	await tap(pick(ids[1]),true)
	check(u.field.command_mode and u.field.ids==[ids[1]],"quick selection")
	await tap(pick(ids[1]),true)
	check(u.field.ids.size()==2 and not ids[2] in u.field.ids,"same kind touch")
	await tap(pick(ids[2]),true)
	check(u.field.ids.size()==3,"add one")
	var key: String = "field/face/"+u.field.shape(u.field.by_id[ids[2]])
	hold(u.regions[key].get_center())
	check(u.field.mode=="portrait" and u.playback_speed()==1,"no count drag")
	touch(u.regions[key].get_center(),false)
	await frame()
	check(u.field.ids==[ids[2]],"filter one shape")
	await click("field/clear",true)
	mouse(a,MOUSE_BUTTON_LEFT,true)
	motion(b)
	mouse(b,MOUSE_BUTTON_LEFT,false)
	await frame()
	check(u.field.ids==ids,"PC box")
	for n in [2,3]:
		var p := pick(ids[1])
		mouse(p,MOUSE_BUTTON_LEFT,true,true)
		mouse(p,MOUSE_BUTTON_LEFT,false,true)
		await frame()
		check(u.field.ids.size()==n,"shift toggle")
	for n in [0,3]:
		mouse(a,MOUSE_BUTTON_LEFT,true,true)
		motion(b)
		mouse(b,MOUSE_BUTTON_LEFT,false,true)
		await frame()
		check(u.field.ids.size()==n,"shift box toggle")
	await right(pick(enemy))
	check(u.field.by_id[ids[0]].intent.target==enemy,"right focus")
	await right(world(Vector2(10,625)))
	check(u.field.by_id[ids[0]].intent.op=="retreat","right retreat")
	await right(goal)
	check(u.field.by_id[ids[0]].intent.op=="move","right march")
	await right(goal)
	check(u.field.by_id[ids[0]].intent.op=="rush","right double rush")
	var count: int = u.battle.d.sequence
	keyboard(KEY_1)
	keyboard(KEY_1,false)
	check(u.battle.d.sequence==count and u.field.ids.size()==3,"no team shortcuts")
	keyboard(KEY_ESCAPE)
	await frame()
	check(not u.field.ids and not u.battle.paused,"escape clears")
	await tap(pick(ids[1]))
	await tap(pick(ids[1]))
	check(u.field.ids.size()==2,"PC double click")
	var old := u.stage.camera_x()
	keyboard(KEY_D)
	u.field.tick(u,.16)
	keyboard(KEY_D,false)
	check(u.stage.camera_x()>old,"keyboard pan")
	old = u.stage.camera_x()
	mouse(a,MOUSE_BUTTON_MIDDLE,true)
	motion(a+Vector2(60,0))
	mouse(a+Vector2(60,0),MOUSE_BUTTON_MIDDLE,false)
	check(u.stage.camera_x()!=old,"middle drag")
	mouse(a,MOUSE_BUTTON_WHEEL_UP,true)
	check(u.zoom_level()>1 and u.field.ids.size()==2,"middle and wheel keep selection")
	u.stage.focus_world(M.CAMP)
	await frame()
	await right(world(M.CAMP)+Vector2(12,-21))
	check(u.field.by_id[ids[1]].intent.target==0 and u.field.by_id[ids[1]].intent.op=="focus","right camp")
	u.reset_zoom()
	u.stage.focus_gate()
	await frame()
	var pressed_target := pick(enemy)
	touch(pressed_target,true)
	var seq: int = u.view.sequence
	hostile.hp = 0
	await advance(C.STEP)
	touch(pressed_target,false)
	check(not u.field.by_id.has(enemy) and u.battle.d.sequence==seq,"lost UID never becomes a march")


func altar() -> void:
	await fixed_battle()
	for delta in [Vector2.ZERO,Vector2(76,-35),Vector2(-76,-35),Vector2(22,72)]:
		spawn("skeleton",M.ALTAR+delta)
		u.battle.d.units.back().hp -= 35
	u.refresh()
	u.stage.focus_world(M.ALTAR)
	await advance(5.15)
	check(u.view.field.posts[0].active and u.view.report.altar_heals>0,"capture and heal")
	var fx = u.stage._fx
	check(fx._active.any(func(i):return fx.pool[i].type=="altar_pulse"),"heal feedback")
	await shot("altar")
	u.zoom_to(.515,Vector2(screen*.5,360))
	u.stage.focus_world(Vector2(1010,640))
	await shot("wide")


func compare_old() -> void:
	await begin(C.WALL_RULES)
	await click("start",true)
	await advance(3)
	await click("field/manage/0",true)
	await click("city/details",true)
	check(u.city.bounds.size.x==646 and u.playback_speed()==.25 and "floor" in u.regions,"legacy factory preserved")
	await shot("old-factory")
	await click("city/close",true)
	await click("pause",true)
	check("field/assist" in u.regions and u.regions.pause_panel.size.y==580,"legacy precision and menu")
	await shot("old-pause")


func panorama() -> void:
	screen = 1920
	root.size = Vector2i(1920,1080)
	slot = "command_panorama_%d"%OS.get_process_id()
	await frame()
	await mount()
	await begin()
	await click("start",true)
	await advance(3)
	var caches := u.find_children("*","SubViewport",true,false)
	u.zoom_to(.515,Vector2(640,360))
	u.stage.focus_world(Vector2(376,625))
	await frame()
	await frame()
	var refreshes := [0]
	for viewport in caches:
		for canvas in viewport.find_children("*","CanvasItem",true,false):
			canvas.draw.connect(func(): refreshes[0] += 1)
	for i in 8:
		u._process(.016)
		await RenderingServer.frame_post_draw
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var image := root.get_texture().get_image()
	check(image.get_size()==Vector2i(1920,1080) and is_equal_approx(u.zoom_level(),.515),"native panorama")
	check(image.save_png(out.path_join("panorama-1920x1080.png"))==OK,"panorama evidence")
	print("PANORAMA size=",image.get_size()," zoom=",u.zoom_level()," draws=",draws," cached_viewports=",caches.size()," units=",u.view.units.size())
	check(draws>0 and draws<=90,"draw budget")
	print("CACHE modes=",caches.map(func(v):return v.render_target_update_mode)," paints=",refreshes[0])
	check(u.find_children("*","SubViewport",true,false)==caches and caches.size()==4 and refreshes[0]==0,"stable cache identities and no repaints")
	check(caches.all(func(v):return v.render_target_update_mode in [SubViewport.UPDATE_DISABLED,SubViewport.UPDATE_ONCE]),"no ongoing viewport updates")
	await click("field/select_camp/0",true)
	await frame()
	await frame()
	await RenderingServer.frame_post_draw
	var selected := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	print("SELECTED draws=",selected," ids=",u.field.ids)
	check(selected>0 and selected<=90,"selected draw budget")
	u.free()
	cleanup(slot)
