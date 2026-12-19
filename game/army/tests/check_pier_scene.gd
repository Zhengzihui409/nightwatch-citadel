extends "res://army/tests/check_wall_controls.gd"
## Natural first wave. Only player actions change the campaign. Stop production
## after the first batch and observe the same hit at three camera scales.
func run() -> void:
	out = OS.get_environment("ARMY_UI_OUT")
	if renders and not out:
		quit(2)
		return
	for width in [1280,1600]:
		screen = width
		root.size = Vector2i(width,720)
		slot = "pier_scene_%d_%d"%[OS.get_process_id(),width]
		await frame()
		await mount()
		await _south()
		u.free()
		cleanup(slot)
	print("PIER_SCENE checks=",checks," failures=",failures," render=",renders)
	# Let the audio thread release the last impact before ObjectDB shutdown.
	await create_timer(1.2).timeout
	quit(int(failures>0))


func _south() -> void:
	u._depart({"chapter_id":"fog_valley","seed":1214,"starter_id":"default","lord_id":"warden","rules_version":16})
	await frame()
	await click("receive/"+u.workshop.picker.organ,true)
	await click("keep",true)
	await click("start",true)
	await advance(2)
	for k in 2:
		await click("field/manage/%d"%k,true)
		await click("city/details",true)
		await click("field/supply/policy/stop",true)
		await click("city/close",true)
	await advance((850-u.view.tick)*C.STEP)
	check(u.phase==Main.BATTLE and u.view.tick==850,"campaign reaches the attack")
	var before := u.battle.state_hash()
	var hits: Array = u.view.report.gate_hits
	var damage := 0
	for hit in hits:
		check(hit.pos==Vector2(80,hit.from.y) and hit.from.x>=94,"projected hit")
		damage += hit.amount
	check(hits.size()==14 and u.view.city.gate_hp==C.GATE_HP-damage,"same southern assault")
	for zoom in [.515,1.,1.85]:
		u.zoom_to(zoom,Vector2(screen*.5,360))
		u.stage.browse_world(Vector2(130,1550))
		await frame()
		var toe := world(Vector2(80,625+904/1.04))
		var target := Rect2(0,65,screen,655)
		check(is_equal_approx(u.zoom_level(),zoom) and target.has_point(toe),"pier in frame")
		# At maximum zoom the waterline and the first hit span more than
		# the usable viewport. Pan back up without stepping the battle.
		if zoom>1:
			await shot("waterline-1850")
			u.stage.browse_world(Vector2(130,1170))
			await frame()
		var mark := world(Vector2(80,1128.125))
		check(target.has_point(mark),"first contact in frame")
		check(u.battle.state_hash()==before,"camera leaves battle unchanged")
		if zoom<1:
			check(target.has_point(world(Vector2(80,625))),"gate in long shot")
		var n := 0
		for unit in u.view.units:
			if unit.enemy and unit.y>1050 and unit.x<250:
				n += 1
				var feet := u.stage.unit_feet(unit.uid)
				var p := Vector2(unit.x,unit.y)
				check(p.x>=94 and u.stage.screen_to_world(feet).distance_to(p)<.01,"attacker on ground")
		check(n>=3,"south melee group")
		print("SOUTH ",screen," zoom=",zoom," toe=",toe," mark=",mark," melee=",n," hp=",u.view.city.gate_hp)
		await shot("south-%d"%roundi(zoom*1000))
