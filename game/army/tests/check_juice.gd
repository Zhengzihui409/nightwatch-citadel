extends "res://army/tests/check_command_ui.gd"
## Real command HUD and render tree. The isolated fixture feeds deterministic
## presentation events; the combat probe below also uses a real battle step.
const FX = Main.Stage.Effects
const East = Main.Stage.OpenField
const CENTER := Vector2(645,616)
var steady := 0
var peak := 0
var caches := []


func run() -> void:
	out = OS.get_environment("ARMY_UI_OUT")
	if out:
		DirAccess.make_dir_recursive_absolute(out)
	_contract()
	_atlas()
	_mix()
	screen = 1920
	root.size = Vector2i(1920,1080)
	slot = "juice_%d"%OS.get_process_id()
	await frame()
	await mount()
	await begin()
	await click("start",true)
	await advance(3)
	caches = u.find_children("*","SubViewport",true,false)
	u.zoom_to(.515,Vector2(640,360))
	u.stage.focus_world(Vector2(376,625))
	await frame()
	for i in 10:
		u._process(.016)
		steady = maxi(steady,await _sample())
	check(caches.size()==4,"only existing UI caches")
	await _weather()
	await _order_sounds()
	await _real_hit()
	# A new battle creates its own top plate. Compare within that battle.
	caches = u.find_children("*","SubViewport",true,false)
	check(caches.size()==4,"same cache count on restart")
	await _bursts()
	await _bridge_battle()
	await _departures()
	await _bosses()
	await _ending()
	check(caches==u.find_children("*","SubViewport",true,false),"no extra viewports")
	if renders:
		check(root.get_texture().get_image().get_size()==Vector2i(1920,1080),"1080p")
		check(steady>0 and steady<=90 and peak>0 and peak<=105,"draw budget")
	u.free()
	cleanup(slot)
	if renders:
		screen = 1280
		root.size = Vector2i(1280,720)
		slot = "juice_small_%d"%OS.get_process_id()
		await frame()
		await mount()
		await begin(C.WALL_RULES)
		await click("start",true)
		await advance(3)
		await _weather()
		u.free()
		cleanup(slot)
	await create_timer(1.4).timeout
	print("JUICE checks=",checks," failures=",failures," rendered=",renders,
		" steady_max=",steady," burst_max=",peak," caches=",caches.size())
	quit(int(failures>0))


func _atlas() -> void:
	var image := East.EAST.get_image()
	check(image.get_size()==Vector2i(896,400) and image.has_mipmaps(),"east atlas and mipmaps")
	for box: Rect2 in [East.SPAN]+East.ROCKS:
		var piece := image.get_region(Rect2i(box))
		check(piece.get_pixelv(piece.get_size()/2).a>.9 and piece.get_pixel(0,0).a==0.,"opaque core and clear corner")
		var fringe := false
		for y in piece.get_height():
			for x in piece.get_width():
				var pixel := piece.get_pixel(x,y)
				if pixel.a>0. and minf(pixel.r,minf(pixel.g,pixel.b))>.88:
					fringe = true
		check(not fringe,"no white matte "+str(box))


func _mix() -> void:
	var audio := Main.Sound.new()
	root.add_child(audio)
	for loop in audio.loops.values():
		var clip: AudioStreamWAV = loop.stream
		var end := 4*clip.loop_end
		var data := clip.data
		check(clip.stereo and clip.mix_rate==16000 and data.slice(end)==data.slice(0,32),"stereo loop guard")
		var width := false
		for i in range(0,end,400):
			if data.decode_s16(i)!=data.decode_s16(i+2):
				width = true
				break
		check(width,"independent left and right")
	audio.restore([{"uid":1,"kind":"brute"}])
	audio.consume([_event(1,2,18),{"type":"spawn","uid":3,"kind":"boss_monarch","is_boss":true},
		{"type":"web_root"},{"type":"frost_apply"},{"type":"poison_apply"},{"type":"plate_block"},{"type":"altar_pulse"}])
	var cues := ["heavy_hit","boss_howl","web_snap","frost_shatter","venom_hiss","shield_clang","altar_chime"]
	check(audio._last.has_all(cues),"organ and impact events")
	for key in cues+["command_select","command_move","command_focus","rally_horn"]:
		var group: Array = audio._pools[key]
		var clip: AudioStreamWAV = group[0].stream
		check(group.size() in [2,3] and clip.format==AudioStreamWAV.FORMAT_16_BITS and clip.mix_rate==22000,key+" pool and PCM")
		var peak_sample := 0
		var data := clip.data
		for i in range(0,data.size(),2):
			peak_sample = maxi(peak_sample,absi(data.decode_s16(i)))
		check(peak_sample>1200 and peak_sample<32767,key+" non-silent and unclipped")
		for i in group.size()+1:
			audio._last[key] = Time.get_ticks_usec()-81000
			var next: int = audio._next[key]
			audio.play(key)
			var voice: AudioStreamPlayer = audio.voices[key]
			check(voice==group[next] and voice.pitch_scale>=.93 and voice.pitch_scale<=1.07,key+" rotation and pitch")
			audio.play(key)
			check(audio._next[key]==(next+1)%group.size(),key+" coalesces simultaneous duplicates")
	audio.consume([_event(1,2,12),_event(1,2,12),_event(1,2,12)])
	audio.update_ambience(.15,{"phase":"BATTLE","intensity":1.})
	check(audio.gains.drums>0.,"battle rhythm without boss")
	var players := audio.get_children()
	audio.toggle()
	audio.play("heavy_hit")
	check(audio._last.is_empty() and players.all(func(v):return not v.playing),"muted whole pool")
	audio.toggle()
	audio.play("command_move")
	root.remove_child(audio)
	check(audio._pools.is_empty() and players.all(func(v):return not v.stream and not v.playing),"release all streams")
	audio.free()
	check(players.all(func(v):return not is_instance_valid(v)),"free players")


func _order_sounds() -> void:
	u.stage.focus_gate()
	await click("field/select_camp/0",true)
	check(u.sound._last.has("command_select"),"touch selection cue")
	await right(world(M.WATCH))
	check(u.sound._last.has("command_move"),"mouse order cue")
	u.stage.focus_world(M.CAMP)
	await frame()
	await tap(world(M.CAMP),true)
	check(u.sound._last.has("command_focus"),"touch focus cue")
	await click("field/manage/0",true)
	await right(world(M.CAMP))
	check(u.sound._last.has("rally_horn"),"mouse flag cue")


func _weather() -> void:
	u.zoom_to(1.,Vector2(640,360))
	var field: East = u.stage._open
	check(field.wall.visible and field._streams.size()==2 and field.solids.size()>=2,"continuous stream and rubble")
	check(is_equal_approx(u.zoom_level(),1.),"east comparison zoom")
	var views := {"bridge":M.BRIDGE.get_center(),"rocks":Vector2(1530,795),"shore":Vector2(150,1220),
		"gate":M.GATE,"altar":M.ALTAR,"camp":M.CAMP}
	for key in views:
		u.stage.focus_world(views[key])
		await _capture("%s-%d"%[key,screen],0.)
		var stamp: float = u.stage._fx.clock
		u.stage.tick_visual(.9,true)
		await frame()
		check(u.stage._fx.clock==stamp,"frozen "+key)
		if not renders:
			u.stage.tick_visual(.47,false)
			check(u.stage._fx.clock>stamp,"moving "+key)
			continue
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		check(image.get_size()==Vector2i(screen,screen*9/16),"native weather capture")
		if key=="bridge":
			field._deck.hide()
			await frame()
			await RenderingServer.frame_post_draw
			check(image.get_data()!=root.get_texture().get_image().get_data(),"bridge appears")
			field._deck.show()
			field._deck.queue_redraw()
			field._detail.queue_redraw()
			check(field._bank.retained.size()==1,"merged bank mesh")
		u.stage.tick_visual(1.,true)
		await frame()
		await RenderingServer.frame_post_draw
		check(image.get_data()==root.get_texture().get_image().get_data(),"paused pixel repeat "+key)
		if key=="rocks":
			var mesh: ArrayMesh = field.solids[1].rubble
			check(mesh.surface_get_array_len(0)==24 and mesh.surface_get_array_index_len(0)==36,"six rubble quads in one draw")
		u.stage.tick_visual(.47,false)
		await frame()
		await RenderingServer.frame_post_draw
		# Sample the actual river, torch or altar in logical 1280 x 720 space.
		# Keep the HUD, travelling units and the animated minimap out of the probe.
		var regions := {"bridge":Rect2(546,198,185,85),"rocks":Rect2(480,230,360,230),
			"shore":Rect2(602,570,510,89),"gate":Rect2(555,239,78,80),
			"altar":Rect2(580,225,120,84),"camp":Rect2(830,196,210,148)}
		var rect := Rect2i(Transform2D.IDENTITY.scaled(Vector2.ONE*(screen/1280.))*regions[key])
		check(image.get_region(rect).get_data()!=root.get_texture().get_image().get_region(rect).get_data(),"animation "+key)
		print("AMBIENT ",screen," ",key," clock=",stamp," draws=",int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))


func _bridge_battle() -> void:
	_reset_fixture()
	var pos := M.BRIDGE.get_center()
	u.stage.focus_world(pos-Vector2(0,33))
	var brute := _place("brute",pos-Vector2(29,0))
	var guard := _place("armored",pos+Vector2(31,0),true)
	_place("skeleton",pos-Vector2(83,12))
	_place("wolf",pos+Vector2(89,17),true)
	u.refresh()
	u.stage.consume_events([_event(brute,guard,56)])
	await _capture("bridge-battle",.067)
	for owner in ["neutral","ally","enemy"]:
		u.battle.d.city.field.posts[0].owner = owner
		u.battle.d.city.field.posts[0].active = owner=="ally"
		u.stage.sync_state()
		u.stage.focus_world(M.ALTAR)
		await _capture("souls-"+owner,.26)
		check(u.stage._layout.posts[0].owner==owner,"live shrine "+owner)


func _sample() -> int:
	if not renders:
		await process_frame
		return 0
	await RenderingServer.frame_post_draw
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


func _capture(key: String, dt: float) -> void:
	u.stage.tick_visual(dt,false)
	u.queue_redraw()
	await frame()
	if renders:
		await RenderingServer.frame_post_draw
		if out:
			check(root.get_texture().get_image().save_png(out.path_join("j1-"+key+".png"))==OK,key)


func _event(id: int, victim: int, amount: int) -> Dictionary:
	return {"type":"hit","uid":id,"target":victim,"tick":1,"amount":amount}


func _contract() -> void:
	var fx := FX.new()
	var source := {"uid":1,"kind":"skeleton","organs":[],"x":100.,"y":580.,"enemy":false}
	var target := {"uid":2,"kind":"wolf","x":138.,"y":580.,"enemy":true,"hp":90,"initial_max_hp":100}
	fx.remember([source,target])
	for value in [10,17,25,39,40,41]:
		fx.consume([_event(1,2,value)])
		check(fx.popups.is_empty() and fx.hitstop.is_empty(),"routine damage %d"%value)
		check(fx.pool[fx.cursor-2].power==float(value>=40),"impact threshold %d"%value)
		check(fx.pool[fx.cursor-1].power in [36.,39.,42.],"ordinary crescent")
	fx.consume([_event(1,2,42)])
	check(fx.popups.back().text=="-42!","high damage")
	source.organs = ["wolf_fang"]
	fx.consume([_event(1,2,21)])
	check(fx.popups.size()==1,"no premature finisher")
	target.hp = 3
	fx.consume([_event(1,2,21)])
	check(fx.popups.back().text=="★-21!","fang threshold")
	source.organs.clear()
	for kind in FX.HEAVIES:
		source.kind = kind
		fx.consume([_event(1,2,22)])
		check(fx.popups.back().text=="-22!" and fx.pool[fx.cursor-1].power>=56.,kind+" heavy")
		var duration: float = fx.hitstop[1]-fx.clock
		check(duration>=.055 and duration<=.07501,kind+" hold")
		fx.advance(.05)
		check(fx.attack_phase(1,kind)==1.,kind+" peak")
		fx.advance(.04)
		check(fx.attack_phase(1,kind)<1. and not fx.hitstop.has(1),kind+" release")
	source.kind = "boss_monarch"
	source.enraged = true
	fx.consume([_event(1,2,72)])
	check(fx.pool[fx.cursor-1].style=="rage" and fx.pool[fx.cursor-1].power==88.,"blood gold double arc")
	for kind in ["archer","spider","enemy_spider","boss_broodmother","enemy_mage","necromancer","boss_crypt_lich"]:
		source.kind = kind
		fx.consume([_event(1,2,20)])
		var missile: Dictionary = fx.pool[fx.cursor-1]
		check(missile.type==("arrow" if kind=="archer" else "shot"),kind+" projectile")
		check(missile.style==("arrow" if kind=="archer" else ("venom" if kind in ["spider","enemy_spider","boss_broodmother"] else "soul")),kind+" style")
	for i in 48:
		fx.consume([_event(1,2,60+i)])
	check(fx.popups.size()==16 and fx.popups.any(func(row):return row.text=="-107!"),"bounded ring")
	fx.advance(.5)
	fx.consume([_event(1,2,110)])
	fx.advance(.4)
	check(fx.popups.size()==1 and fx.popups[0].text=="-110!","ring partial expiry")
	fx.advance(2.)
	check(fx.popups.is_empty() and fx._active.is_empty() and not fx.shake("screen"),"bounded cleanup")


func _place(kind: String, at: Vector2, enemy := false) -> int:
	var card := Units.stats(kind) if enemy else Units.resolve_card(Units.card(kind,kind))
	card.depart = {"origin":at,"pos":at,"post":0,"start":u.battle.d.units.size(),"landings":[at]}
	u.battle._batch(card,0,at.x,"enemy" if enemy else "auto",1)
	return u.battle.d.uid


func _reset_fixture() -> void:
	u.battle.d.units.clear()
	u.stage.bind(u.battle)
	u.stage.set_shake_enabled(true)
	u.zoom_to(1.34,Vector2(640,360))
	u.stage.focus_world(CENTER-Vector2(0,55))
	u.message_time = 0.


func _real_hit() -> void:
	await fixed_battle()
	var uid := _place("brute",CENTER)
	var victim := _place("bone_guard",CENTER+Vector2(27,0),true)
	var before: int = u.battle.d.units.back().hp
	u.refresh()
	var events: Array = u.battle.step()
	var landed := events.filter(func(e):return e.type=="hit" and e.uid==uid and e.target==victim)
	check(landed.size()==1,"simulated heavy hit")
	if not landed:
		return
	var amount: int = landed[0].amount
	var original := u.battle.state_hash()
	var tick: int = u.battle.d.tick
	u.stage.consume_events(events)
	u.stage.tick_visual(.042,false)
	check(u.stage._fx.last_seen[uid].pose.attack_hit==1.,"pose held")
	var now: float = u.stage._fx.clock
	u.stage.tick_visual(1.,true)
	check(u.stage._fx.clock==now and u.stage._fx.hitstop.has(uid),"pause freezes visual clock")
	u.stage.tick_visual(.04,false)
	check(u.stage._fx.last_seen[uid].pose.attack_hit<1.,"pose resumes")
	check(u.battle.state_hash()==original and u.battle.d.tick==tick and u.battle.d.units.back().hp==before-amount,
		"visual hold does not touch time, HP or simulation")
	u.stage.set_shake_enabled(false)
	var still: Vector2 = u.stage._field.position
	u.stage._position_layers()
	check(still==u.stage._field.position,"shake disabled")
	u.stage.set_shake_enabled(true)
	check(still!=u.stage._field.position,"shake enabled")
	u.battle.step()
	check(u.battle.d.tick==tick+1,"next fixed step")


func _bursts() -> void:
	_reset_fixture()
	var brute := _place("brute",CENTER-Vector2(38,0))
	var v := _place("armored",CENTER+Vector2(22,0),true)
	var archer := _place("archer",CENTER-Vector2(162,36))
	var spider := _place("spider",CENTER+Vector2(-156,83))
	var mage := _place("enemy_mage",CENTER+Vector2(175,89),true)
	var soul := _place("necromancer",CENTER+Vector2(177,-44))
	u.refresh()
	var fx = u.stage._fx
	var hits := [_event(brute,v,68),_event(archer,v,13),_event(spider,v,11),_event(mage,brute,22),_event(soul,v,21)]
	u.stage.consume_events(hits)
	await _capture("cut",.053)
	check(fx.popups.size()==1 and fx.popups[0].text=="-68!","volley popup filter")
	await _capture("missiles",.086)
	u.stage.tick_visual(1.,false)
	var a := _place("bone_guard",CENTER+Vector2(-70,-105),true)
	var b := _place("wolf",CENTER+Vector2(87,108),true)
	var h := _place("iron_guard",CENTER+Vector2(118,-65))
	u.refresh()
	var effects := [{"type":"web_root","uid":spider,"target":a},
		{"type":"poison_apply","uid":spider,"target":b},
		{"type":"frost_apply","uid":soul,"target":v},
		{"type":"leech_heal","uid":brute,"tick":1,"amount":18},_event(brute,b,21),
		{"type":"siphon_heal","uid":soul,"target":h,"amount":15},
		{"type":"altar_pulse","uid":archer,"pos":CENTER,"amount":6},
		{"type":"plate_block","uid":h,"amount":4},
		{"type":"thorn_reflect","uid":mage,"target":brute,"amount":8},
		{"type":"split_spawn","uid":spider,"parent_uid":999}]
	u.stage.consume_events(effects)
	await _capture("grafts",.158)
	for tag in ["net","thread","frost_apply","poison_apply","leech_heal","siphon_heal","altar_pulse","plate_block","thorn_reflect","split"]:
		check(fx._active.any(func(i):return fx.pool[i].type==tag),tag)
	for heal in ["+18","+15","+6"]:
		check(fx.popups.any(func(row):return row.text==heal),heal)
	await _capture("heal",.094)
	var core := {"type":"volatile_blast","uid":brute,"x":CENTER.x,"y":CENTER.y,"radius":95.,"amount":45,"targets":[v,a,b]}
	u.stage.consume_events([core])
	check(fx.popups.back().text=="爆裂!" and fx._quake>=7.,"core and quake")
	await _capture("blast",.137)
	u.stage.tick_visual(1.5,false)
	u.zoom_to(.515,Vector2(640,360))
	u.stage.focus_world(Vector2(376,625))
	var king := _place("boss_monarch",CENTER+Vector2(268,0),true)
	u.refresh()
	await frame()
	var boss := {"type":"spawn","kind":"boss_monarch","x":CENTER.x+268,"y":CENTER.y,"uid":king,"enemy":true,"is_boss":true}
	var slam := {"type":"boss_slam","uid":king,"x":boss.x,"y":boss.y,"radius":125.,"amount":52,"targets":[h]}
	u.stage.consume_events([boss,slam,core]+hits+effects)
	check(fx.popups.any(func(row):return row.text=="-52!" and row.tint==FX.RED),"slam")
	check(is_equal_approx(u.zoom_level(),.515),"panorama zoom")
	for i in 24:
		if i%5==0:
			u.stage.consume_events(hits)
		u.stage.tick_visual(.017,false)
		u.queue_redraw()
		peak = maxi(peak,await _sample())
	await _capture("panorama",.01)


func _departures() -> void:
	_reset_fixture()
	var ids := []
	var kinds := ["skeleton","iron_guard","wraith","wolf","archer","spider","bat","necromancer"]
	for i in kinds.size():
		ids.append(_place(kinds[i],CENTER+Vector2(-170.+(i%4)*115.,-82.+floor(i/4.)*142.)))
	u.refresh()
	var fx = u.stage._fx
	var events := []
	for uid in ids:
		events.append(_event(ids[0],uid,17))
	u.stage.consume_events(events)
	await _capture("hurt",.025)
	for uid in ids:
		check(fx.last_seen[uid].pose.hurt>.8,"hurt response "+str(uid))
	for i in [3,5,6]:
		check(fx.last_seen[ids[i]].pose.root_xf.y.length()<.85,"squash "+kinds[i])
	await _capture("spring",.071)
	for i in [3,5,6]:
		check(fx.last_seen[ids[i]].pose.root_xf.y.length()>1.1,"rebound "+kinds[i])
	u.stage.tick_visual(.45,false)
	u.battle.d.units.clear()
	u.stage.consume_events(ids.map(func(uid):return {"type":"kill","uid":uid}))
	check(fx.exits.size()==ids.size() and fx.exits.all(func(e):return e.duration==.53 and e.reason=="kill"),"death timing")
	for style in ["bone","beast","spirit"]:
		check(fx._active.any(func(i):return fx.pool[i].type=="death" and fx.pool[i].style==style),style)
	await _capture("death",.158)
	await _capture("fall",.18)
	u.stage.tick_visual(.5,false)
	check(fx.exits.is_empty() and fx._active.is_empty(),"departure cleanup")


func _bosses() -> void:
	for kind in Units.BOSSES:
		_reset_fixture()
		u.zoom_to(1.14,Vector2(640,360))
		u.stage.focus_world(CENTER-Vector2(0,84))
		var uid := _place(kind,CENTER,true)
		u.refresh()
		await frame()
		var fx = u.stage._fx
		var residents: Array = u.stage._citadel.residents
		var original: Array = residents.map(func(r):return [r.p,r.clock])
		var location := Vector2(u.width*.5,102)
		var hit_before: String = u.hit(location)
		var event := {"type":"spawn","uid":uid,"x":CENTER.x,"y":CENTER.y,"kind":kind,"is_boss":true,"enemy":true}
		u.stage.consume_events([event])
		check(fx.boss_arrive[uid]==fx.clock+.68 and fx.boss_omen[uid].kind==kind,"arrival "+kind)
		await _capture(kind,.79)
		check(fx.boss_arrive.is_empty() and u.stage.boss_banner().kind==kind and Main.Hud.BANNERS.has(kind),"long banner "+kind)
		check(u.hit(location)==hit_before and hit_before=="ground","banner input "+kind)
		if kind=="boss_monarch":
			check(residents.all(func(r):return r.out and r.mood=="moon") and original==residents.map(func(r):return [r.p,r.clock]),"residents hold and face east")
			u.stage.focus_world(Vector2(-345,625))
			await _capture("moon-city",.15)
			u.stage.focus_world(CENTER-Vector2(0,84))
		u.stage.tick_visual(1.7,false)
		check(u.stage.boss_banner().is_empty() and residents.all(func(r):return r.mood!="moon"),"omen expires "+kind)
		if kind=="boss_monarch":
			u.battle.d.units.back().enraged = true
			u.stage.consume_events([{"type":"boss_enrage","uid":uid,"x":CENTER.x,"y":CENTER.y}])
			await _capture("rage",.196)
			u.stage.tick_visual(1.,false)
			check(fx.enraged_uid==uid and fx._active.is_empty(),"rage embers persist")
			u.stage.bind(u.battle)
			fx = u.stage._fx
			check(fx.enraged_uid==uid and not fx.boss_omen and fx._active.is_empty(),"restored embers without a second entrance")
		u.battle.d.units.clear()
		u.stage.consume_events([{"type":"kill","uid":uid}])
		check(fx.exits.size()==1 and fx.exits[0].duration==1.05 and fx._active.any(func(i):return fx.pool[i].type=="finale"),"finale "+kind)
		if kind=="boss_monarch":
			await _capture("finale",.56)
		u.stage.tick_visual(1.06,false)
		check(fx.exits.is_empty() and fx._active.is_empty() and not fx.boss_omen and fx.enraged_uid<0,"release "+kind)


func _ending() -> void:
	_reset_fixture()
	var uid := _place("boss_monarch",CENTER,true)
	u.battle.d.wave.wave_type = "boss_hunt"
	u.battle.d.wave.boss_kind = "boss_monarch"
	u.refresh()
	u.battle.events.clear()
	u.battle._casualties({uid:100000})
	u.battle._judge()
	check(u.battle.d.result==B.VICTORY_BOSS,"same-tick boss victory")
	u.stage.consume_events(u.battle.events)
	var nodes := u.stage.get_children().filter(func(node):return node is Main.Stage.LastBurst)
	check(nodes.size()==1 and nodes[0].z_index>0,"burst survives results cut")
	if not nodes:
		return
	var stamp: float = u.stage._fx.clock
	await create_timer(1.13).timeout
	check(not is_instance_valid(nodes[0]) and u.stage._fx.clock==stamp,"automatic release while field is frozen")
