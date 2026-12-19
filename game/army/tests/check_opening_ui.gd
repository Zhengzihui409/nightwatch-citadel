extends "res://army/tests/check_flags_ui.gd"
## 正式场景，使用独立存档。窗口测试用引擎实时时钟，只有无界面测试手动推进。
const MAT = Campaign.Opening.MATERIAL


func open_scene() -> void:
	u = Scene.instantiate()
	u.slot = slot
	u.profile_slot = slot
	root.add_child(u)
	if not renders:
		u.set_process(false)
	await frame()


func loaded() -> Dictionary:
	var save := Store.load_run(slot)
	check(save.ok and not save.recovered and save.snapshot.run_id==u.run.d.run_id,"durable primary")
	return save.snapshot


func cold_resume() -> void:
	u.free()
	await open_scene()
	await click("continue",true)


func choose() -> String:
	var offer: Dictionary = loaded().opening_offer
	print("OPEN seed=",u.run.d.run_seed," slot=",slot," options=",offer.options)
	check(u.run.d.rules_version==C.COMMAND_RULES and u.run.opening_pending() and not u.sync_pending,"new run")
	var discoveries: Dictionary = u.profile.d.discoveries.duplicate(true)
	var city := u.prep.duplicate(true)
	for id in offer.options:
		await click("offer/"+id,true)
		for host in u.workshop.picker.previews:
			await click("try/"+host,true)
			check(u.workshop.picker.host==host,"switch trial host")
		check("start" not in u.regions and not u.workshop.can_pan(u),"blocks field")
	check(not u.minimap.visible and not u.regions.has("overview"),"map covered")
	check(city==u.prep and discoveries==u.profile.d.discoveries,"inspection is reversible")
	await click("menu",true)
	await click("home",true)
	await click("continue",true)
	await cold_resume()
	check(offer==loaded().opening_offer,"same options on resume")
	var organ: String = offer.options[0]
	for id in ["venom_sac","frost_touch","bat_wing","keen_eye","giant_heart","iron_plate","thorn_shell","wolf_fang","web_silk","leech_fang"]:
		if id in offer.options:
			organ = id
			break
	await click("offer/"+organ,true)
	await shot("04-choice")
	var button: String = "receive/"+organ
	var pos: Vector2 = u.regions[button].get_center()
	touch(pos,true)
	touch(pos,false,0,true)
	await frame()
	check(u.run.opening_pending(),"cancel releases nothing")
	await click(button,true)
	await tap(pos,true)
	var saved := loaded()
	check(saved.opening_offer.picked==organ and saved.city.materials.size()==1 and MAT in saved.city.materials,"one credit")
	check(city.mana==u.prep.mana and city.gold==u.prep.gold and city.cards==u.prep.cards and discoveries==u.profile.d.discoveries,"no side effects")
	await shot("05-receipt")
	return organ


# 可选地读 check_opening_chapter 完整通关得到的档案，写入独立槽再测试。
func unlocked(source: String) -> void:
	var archive := Main.Profile.new()
	check(archive.load_profile(source).ok and archive.save(slot),"copy cleared profile")
	await open_scene()
	print("UNLOCKED ",u.profile.d.unlocked_lords," ",u.profile.d.unlocked_starters)
	await click("depart",true)
	await click("loadout",true)
	await click("lord/stitcher",true)
	await click("lord/harbinger",true)
	await click("hall_tab/starters",true)
	await click("starter/archer_vanguard",true)
	await click("starter/wolf_pack",true)
	await shot("10-unlocked")
	await click("close",true)
	await click("difficulty/blood_moon",true)
	await shot("11-team")
	await click("embark",true)
	var d := loaded()
	check(d.lord_id=="harbinger" and d.starter_id=="wolf_pack" and d.difficulty=="blood_moon","loadout applied")
	await shot("12-wolves")
	await click("menu",true)
	await click("home",true)
	await click("monument",true)
	await click("replay/0",true)
	await click("new",true)
	var replay := loaded()
	check(replay.run_seed==1214 and replay.opening_offer.options==["iron_plate","giant_heart","keen_eye"] and replay.run_id!=d.run_id,"record replay")
	await shot("13-replay")
	print("LOADOUT width=",screen," rendered=",renders," checks=",checks," failures=",failures)
	u.free()
	await create_timer(1.2).timeout
	quit(int(failures>0))


func run() -> void:
	out = OS.get_environment("ARMY_UI_OUT")
	screen = root.size.x if renders else 1280
	root.size = Vector2i(screen,720)
	await frame()
	slot = "opening_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var source := OS.get_environment("OPENING_TEST_PROFILE")
	if source:
		await unlocked(source)
		return
	await open_scene()
	await click("depart")
	await shot("01-world")
	await click("loadout",true)
	check(not u.regions.has("lord/stitcher"),"locked lord")
	await shot("02-lords")
	await click("hall_tab/starters",true)
	check(not u.regions.has("starter/wolf_pack"),"locked starter")
	await shot("03-starters")
	await click("close",true)
	await click("embark",true)
	var organ := await choose()
	if screen==1600:
		await click("keep",true)
		await cold_resume()
		check(not u.run.opening_pending() and u.prep.materials.size()==1,"reload credit")
		await click("page/forge",true)
		await click("pool/1",true)
		await shot("06-kept")
		await click("page/city",true)
	else:
		await click("fit",true)
		var host: String = u.workshop.base
		check(u.workshop.mat==MAT and u.prep.cards.size()==2 and u.profile.d.creations.is_empty(),"normal forge preview")
		await shot("06-fit")
		await click("cancel",true)
		check(u.prep.materials.size()==1 and u.profile.d.creations.is_empty(),"cancel")
		await click("host/"+host,true)
		await click("select/"+MAT,true)
		await click("fuse",true)
		check(not u.prep.materials and u.profile.d.creations.size()==1,"confirm once")
		if renders:
			await create_timer(1.0).timeout
		await shot("07-fused")
		await cold_resume()
		check(not u.prep.materials and not u.run.opening_pending(),"consumption survives")
		await click("page/city",true)
	for i in 2:
		await click("camp/%d"%i,true)
		if u.command_rules():
			await click("field/rally/%d"%i,true)
			u.stage.browse_world(u.prep.field.camp)
			await frame()
			await tap(u.field.screen(u,u.prep.field.camp),true)
			check(u.prep.barracks[i].rally_target==0,"rally at enemy camp")
		else:
			await click("stance/attack",true)
	if u.is_in_city():
		await click("page/scout",true)
	await click("start",true)
	check(u.phase==Campaign.BATTLE and not u.sync_pending,"start")
	await click("pause",true)
	await click("resume",true)
	await click("speed",true)
	for i in 180:
		if u.phase!=Campaign.BATTLE:
			break
		if renders:
			await create_timer(.35).timeout
		else:
			await advance(.7)
		if i==13 and u.phase==Campaign.BATTLE:
			await shot("08-battle")
	if u.phase==Campaign.REWARD:
		await shot("09-first-win")
		var row: Dictionary = u.run.d.history[0]
		print("WIN ",row.result," organ=",organ," triggers=",row.organ_triggers," amounts=",row.organ_amounts," recruit=",u.run.d.reward.choices)
		check(not u.sync_pending and (MAT in u.prep.materials)==(screen==1600),"reward intact")
	else:
		check(false,"first victory")
	print("OPENING_UI width=",screen," rendered=",renders," checks=",checks," failures=",failures)
	u.free()
	await create_timer(1.2).timeout
	quit(int(failures>0))
