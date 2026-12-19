extends "res://army/tests/check_army_v10.gd"
## The chapter runner drives the real campaign, store, player orders and profile.
const M = Campaign.Field
const Combat = Battle.Combat
const Relics = Campaign.Relics


func _resume(c: Campaign) -> Campaign:
	var copy := super(c)
	check(var_to_bytes(copy.snapshot())==var_to_bytes(c.snapshot()),"exact bytes "+c.d.phase)
	return copy


func _choice(c: Campaign, pick: String) -> void:
	if c.d.wave_index==1:
		check(c.claim_opening_organ(c.d.opening_offer.options[0]),"opening organ")
	super(c,pick)
	var wave: Dictionary = c.d.wave
	var flank := M.WATCH
	for row in wave.plan:
		if row.task=="flank":
			flank = Vector2(206,row.pos.y)
			break
	for i in c.d.city.barracks.size():
		var order := {"op":"rally_point","slot":i,"target":0}
		if wave.camp_invulnerable or (i==0 and wave.wave_index in [3,4] and c.d.current_node!="n1b"):
			order = {"op":"rally_point","slot":i,"pos":flank if i%2==0 else M.WATCH}
		check(c.field_issue(order).ok,"deploy at exit or assault camp")


func _prepare(c: Campaign, n: int, card_id: String) -> void:
	if n in [3,4] and c.d.current_node!="n1b":
		var city: Dictionary = c.d.city
		for camp in city.barracks:
			if not city.cards[camp.card_id].grafts and city.cards[camp.card_id].kind!=city.cards[card_id].kind:
				check(c.confirm_fusion(camp.card_id,card_id).ok,"graft recruit")
				break
		while city.gate_hp<650 and City.preview_repair(city).ok:
			City.confirm_repair(city)
		return
	if n==4 and c.d.current_node=="n1b":
		return
	if n==6:
		# Reserve enough for the last furnace upgrade before repairing the wall.
		var city: Dictionary = c.d.city
		check(City.confirm_upgrade(city,"plot_2").ok and city.furnace_mana==2,"upgrade furnace")
		while City.preview_repair(city).ok and city.gold-City.preview_repair(city).cost>=C.PRICES.furnace[2]:
			City.confirm_repair(city)
		return
	super(c,n,card_id)


func _on_battle_step(c: Campaign, tick: int) -> void:
	if tick%20!=0 or c.d.wave.wave_type!="boss_hunt":
		return
	var boss := -1
	var ids := []
	for u in c.battle.d.units:
		if u.is_boss:
			boss = u.uid
		elif not u.enemy and (u.intent.op!="focus" or u.intent.target==0):
			ids.append(u.uid)
	if ids and boss>0:
		check(c.field_issue({"op":"focus","ids":ids,"target":boss}).ok,"focus stage boss")


func _start(relics := [], seed_value := 1214) -> Campaign:
	var c := Campaign.start_chapter(FOG,seed_value,"default","warden",true,"normal",C.COMMAND_RULES)
	check(c.opening_pending() and c.d.opening_offer.options.size()==3 and not c.start_battle(),"opening gate")
	check(c.d.city.field.wall_x==M.GATE.x and c.d.city.field.origins.size()==2 and c.d.wave.plan[0].has("task"),"wall map")
	check(c.claim_opening_organ(c.d.opening_offer.options[0]) and not c.claim_opening_organ(c.d.opening_offer.options[1]),"pick once")
	c.d.roguelike.relics.append_array(relics)
	return c


func _quiet(relics := []) -> Battle:
	var c := _start(relics)
	for i in 2:
		check(c.field_issue({"op":"barrack_pause","slot":i,"paused":true}).ok,"pause before start")
	check(c.start_battle(),"isolated battle")
	for row in c.battle.d.wave.plan:
		row.due_tick += 10000
	return c.battle


func _unit(b: Battle, kind: String, pos: Vector2, enemy := false) -> Dictionary:
	var card := Units.stats(kind)
	card.depart = {"origin":pos,"post":0,"pos":pos}
	b._batch(card,0,pos.x,"enemy" if enemy else "auto",1)
	return b.d.units.back()


func _advance(b: Battle, steps: int) -> void:
	for k in steps:
		b.step()


func _factory() -> void:
	var c := _start()
	var f: Dictionary = c.d.city.field
	check(not c.d.city.mana_floor and not f.teams,"no reserve or teams")
	for camp in c.d.city.barracks:
		check(camp.pos==M.WATCH and camp.rally_target==-1 and camp.policy=="advance" and camp.priority==1,"zero input default")
	var bad := c.snapshot()
	bad.city.mana_floor = 1
	check(not Campaign.new().restore(bad),"reject reserve in save")
	bad = c.snapshot()
	bad.city.barracks[0].policy = "stock"
	check(not Campaign.new().restore(bad),"reject stock in save")
	bad = c.snapshot()
	bad.city.field.teams.append({"id":1})
	check(not Campaign.new().restore(bad),"reject saved teams")
	check(c.start_battle(),"zero input")
	var b := c.battle
	b.step()
	var recruits: Array = b.d.units.filter(func(u):return not u.enemy)
	check(recruits.size()==3 and b.d.report.free_batches==2,"free opening batches")
	var held := false
	var fought := false
	var crossed := false
	var retaliation := false
	for k in 500:
		for u in recruits:
			crossed = crossed or (u.deployed and u.x>M.GATE.x)
			held = held or (u.intent.op=="hold" and u.intent.pos==M.WATCH and M.point(u).distance_to(u.intent.slot)<=Combat.ARRIVE)
			fought = fought or u.engaged
		retaliation = b.d.units.any(func(u):return not u.enemy and u.retaliate_uid>0)
		if held and fought and crossed and retaliation:
			break
		b.step()
	print("ZERO tick=",b.d.tick," crossed=",crossed," held=",held," fought=",fought," counter=",retaliation)
	check(crossed and held and fought and retaliation,"zero input walk, hold, battle and hit")
	var copy := _resume(c)
	var tampered := b.snapshot()
	tampered.battle.units[0].retaliate_uid = b.d.uid+1
	check(not Battle.new().restore(tampered),"reject impossible counter UID")
	for k in 30:
		check(b.step()==copy.battle.step(),"reloaded battle events")
	check(b.state_hash()==copy.battle.state_hash(),"reloaded pursuit stays deterministic")
	c = _start()
	for op in ["team_save","team_update","team_auto","team_disband","dispatch","stance"]:
		check(not c.field_issue({"op":op,"slot":0,"behavior":"attack"}).ok,"no prep "+op)
	for pos in [Vector2(900,180),M.ALTAR,Vector2(-420,600)]:
		var order := {"op":"rally_point","slot":0,"pos":pos}
		var before := c.snapshot()
		var p := c.field_preview(order)
		check(p.ok and p.target==-1 and p.path==M.route(c.d.city.field,c.d.city.field.origins[0],pos) \
			and p.path.front()==c.d.city.field.origins[0] and p.path.back()==pos and c.snapshot()==before,"rally preview "+str(pos))
		check(c.field_issue(order).ok and c.d.city.barracks[0].pos==pos,"commit rally")
	for order in [{"op":"rally_point","slot":0,"pos":Vector2(810,410)},{"op":"rally_point","slot":0,"pos":M.SITES[0]},
			{"op":"rally_point","slot":-1,"pos":M.WATCH},{"op":"rally_point","slot":0,"target":3},
			{"op":"rally_point","slot":1,"pos":Vector2.INF},{"op":"barrack_pause","slot":0,"paused":1}]:
		check(not c.field_issue(order).ok,"reject illegal rally or pause")
	check(c.field_issue({"op":"barrack_pause","slot":1,"paused":true}).ok,"pause second barrack")
	c = _resume(c)
	check(c.start_battle(),"start after changing rally")
	b = c.battle
	b.step()
	var veteran: Dictionary = b.d.units[0]
	check(veteran.intent.pos==Vector2(-420,600) and b.d.report.free_batches==1,"hold in yard, no paused production")
	for op in ["team_save","team_auto","team_update","team_disband","team_depart","team_reinforce","team_star","dispatch","attack_move","follow","stance"]:
		var before := b.state_hash()
		check(not b.field_issue({"op":op,"ids":[veteran.uid],"pos":M.WATCH,"slot":0,"behavior":"attack"}).ok and b.state_hash()==before,"no battle "+op)
	check(not b.set_floor_mana(1) and not b.configure_supply(0,"stock",1) and not b.configure_supply(0,"advance",2) \
		and not b.issue_dispatch(0,0,"s1",1,0).ok,"no legacy supply APIs")
	check(b.field_issue({"op":"rally_point","slot":1,"target":0}).pos==M.CAMP and b.d.city.barracks[1].rally_target==0,"rally at camp")
	check(b.configure_supply(1,"advance",1),"resume opening batch")
	b.step()
	check(b.d.units.any(func(u):return not u.enemy and u.intent.op=="focus" and u.intent.target==0) and b.d.report.free_batches==2,"camp focus on spawn")
	check(c.field_issue({"op":"rally_point","slot":0,"pos":M.ALTAR}).ok and veteran.intent.pos==Vector2(-420,600),"new rally only affects future units")
	check(b.field_issue({"op":"barrack_pause","slot":0,"paused":true}).ok,"pause production")
	var remaining: int = b.d.city.barracks[0].next_tick-b.d.tick
	_advance(b,150)
	check(b.d.city.barracks[0].next_tick-b.d.tick==remaining and b.d.supply.made.s1==2,"production clock frozen")
	check(b.field_issue({"op":"barrack_pause","slot":0,"paused":false}).ok,"resume production")
	_advance(b,remaining+2)
	check(b.d.supply.made.s1==4 and b.d.units.any(func(u):return u.intent.pos==M.ALTAR and not u.enemy),"walk to new altar rally")
	check(b.d.city.barracks.all(func(camp):return not camp.stock and camp.priority==1) and not b.d.city.field.teams,"no stock or squads")
	c = _resume(c)
	b = c.battle
	b.d.wave.camp_invulnerable = true
	check(not b.field_preview({"op":"rally_point","slot":0,"target":0}).ok and not b.field_preview({"op":"focus","ids":[veteran.uid],"target":0}).ok,"locked camp")
	c = _start()
	check(c.start_battle(),"round robin")
	b = c.battle
	for turn in 6:
		for camp in b.d.city.barracks:
			camp.next_tick = b.d.tick
		b.d.regen = 0
		b.d.city.mana = C.SUPPLY_COST.skeleton if turn%2==0 else C.SUPPLY_COST.spider
		b.step()
		check(b.d.supply.cursor[1]==turn%2 and b.d.city.mana==0 and b.d.report.paid_batches==turn+1,"fair last mana")
	print("COMMAND factory checks=",checks," failures=",failures)


func _stationary(b: Battle, pos: Vector2, kind := "bone_guard") -> Dictionary:
	var enemy := _unit(b,kind,pos,true)
	enemy.root_until = 10000
	enemy.ready_tick = 10000
	return enemy


func _commands() -> void:
	var b := _quiet()
	var u := _unit(b,"skeleton",Vector2(300,620))
	var archer := _unit(b,"archer",Vector2(240,620))
	var dest := Vector2(1080,620)
	check(b.field_issue({"op":"move","ids":[archer.uid,u.uid],"pos":dest}).ok,"group move")
	check(u.intent.slot==dest and archer.intent.slot==dest-Vector2.RIGHT*C.REAR_GAP,"front and rear slots")
	var enemy := _stationary(b,Vector2(590,740))
	_advance(b,50)
	check(enemy.hp<enemy.current_max_hp and u.intent.op=="move" and u.intent.pos==dest,"engage during march")
	_advance(b,255)
	check(enemy.hp<=0 and u.intent.op=="hold" and archer.intent.op=="hold" and M.point(u).distance_to(dest)<=Combat.ARRIVE,"resume after kill")
	enemy = _stationary(b,dest+Vector2(0,180))
	_advance(b,15)
	check(u.y>dest.y+30 and u.intent.pos==dest,"hold intercepts near guard point")
	_advance(b,130)
	check(enemy.hp<=0 and M.point(u).distance_to(dest)<=Combat.ARRIVE,"return to hold slot")

	b = _quiet()
	u = _unit(b,"skeleton",Vector2(400,620))
	enemy = _stationary(b,Vector2(400,920),"archer")
	enemy.reach = 320.0
	enemy.ready_tick = 0
	check(b.field_issue({"op":"move","ids":[u.uid],"pos":dest}).ok,"march while under fire")
	b.step()
	check(u.retaliate_uid==enemy.uid and u.retaliate_until==5*C.TICK_HZ and u.retaliate_switch==C.RETALIATE_CD,"ranged hit acquires target")
	enemy.ready_tick = 10000
	var other := _stationary(b,Vector2(500,740),"archer")
	other.ready_tick = 1
	b.step()
	check(u.y>620 and u.retaliate_uid==enemy.uid,"chase beyond guard, ignore second attacker during cooldown")
	other.ready_tick = C.RETALIATE_CD
	_advance(b,C.RETALIATE_CD-1)
	check(u.retaliate_uid==other.uid and u.retaliate_until==C.RETALIATE_CD+C.RETALIATE_TICKS,"switch only after cooldown")
	other.x = 1000.0
	b.step()
	check(u.retaliate_uid==-1 and u.intent.pos==dest,"release target beyond leash")
	_advance(b,300)
	check(enemy.hp<=0 and u.intent.op=="hold" and M.point(u).distance_to(dest)<=Combat.ARRIVE,"counterattack then resume")

	b = _quiet()
	u = _unit(b,"skeleton",Vector2(460,620))
	enemy = _stationary(b,Vector2(490,620))
	enemy.ready_tick = 0
	b.step()
	check(u.retaliate_uid==enemy.uid,"melee hit")
	u.root_until = 1000
	u.ready_tick = 1000
	enemy.ready_tick = 1000
	_advance(b,C.RETALIATE_TICKS)
	check(u.retaliate_uid==-1,"retaliation expires")
	var boss := _stationary(b,Vector2(510,670),"boss_monarch")
	boss.slam_tick = b.d.tick
	check(b.step().any(func(e):return e.type=="boss_slam") and u.retaliate_uid==boss.uid,"boss area hit")

	b = _quiet()
	u = _unit(b,"skeleton",Vector2(490,625))
	enemy = _stationary(b,Vector2(520,625))
	enemy.ready_tick = 0
	var point := Vector2(640,625)
	check(b.field_issue({"op":"rush","ids":[u.uid],"pos":point}).ok,"rush")
	b.step()
	check(u.hp<u.initial_max_hp and not u.engaged and u.intent.op=="rush","rush ignores hits")
	for k in 60:
		if u.intent.op=="hold":
			break
		check(not u.engaged and enemy.hp==enemy.initial_max_hp,"no attacks during rush")
		b.step()
	check(u.intent.op=="hold" and u.intent.pos==point and M.point(u).distance_to(point)<=Combat.ARRIVE+u.speed*C.STEP,"rush reaches hold")
	_advance(b,35)
	check(enemy.hp<enemy.initial_max_hp,"rush restores counterattack")
	var hp: int = enemy.hp
	var home := Vector2(-345,615)
	check(b.field_issue({"op":"retreat","ids":[u.uid],"pos":home}).ok,"retreat to selected position")
	_advance(b,215)
	check(enemy.hp==hp and u.intent.op=="hold" and u.x<M.GATE.x and M.point(u).distance_to(home)<=Combat.ARRIVE,"retreat crosses wall and stays safe")
	check(b.field_issue({"op":"move","ids":[u.uid],"pos":Vector2(-50,175)}).ok and u.intent.op=="retreat","ground inside selects retreat")
	check(b.field_issue({"op":"retreat","ids":[u.uid]}).pos.x<M.GATE.x,"fallback retreat")
	check(not b.field_issue({"op":"retreat","ids":[u.uid],"pos":M.WATCH}).ok,"retreat rejects outside")
	print("COMMAND orders checks=",checks," failures=",failures)


func _focus() -> void:
	for kind in ["bone_guard","boss_alpha_wolf","camp"]:
		var b := _quiet()
		var goal := M.CAMP if kind=="camp" else Vector2(1060,620)
		var u := _unit(b,"archer",goal-Vector2(450,0))
		var block := _stationary(b,goal-Vector2(380,0))
		block.hp = 1
		var mark := {}
		var id := 0
		if kind=="camp":
			b.d.wave.plan.clear() # The wave continues while surviving enemies remain.
			b.d.camp_hp = 1
		else:
			mark = _stationary(b,goal,kind)
			mark.hp = 1
			id = mark.uid
		var bystander := _stationary(b,goal+Vector2(-5,50))
		var order := {"op":"focus","ids":[u.uid],"target":id}
		check(b.field_issue(order).ok,"focus "+kind)
		b.step()
		check(block.hp<=0 and u.target==block.uid and u.intent.target==id,"clear blocker "+kind)
		var destroyed := false
		for k in 130:
			b.step()
			if (id==0 and b.d.camp_hp==0) or (id>0 and mark.hp<=0):
				destroyed = true
				break
		check(destroyed and bystander.hp==bystander.initial_max_hp,"focus takes priority "+kind)
		var at := M.point(u)
		b.step()
		check(u.intent.op=="hold" and u.intent.pos==at and not b.field_issue(order).ok,"guard after target lost "+kind)
		_advance(b,35)
		check(bystander.hp<bystander.initial_max_hp,"guard engages after focus "+kind)
	print("COMMAND focus checks=",checks," failures=",failures)


func _altar() -> void:
	for lamp in [false,true]:
		var b := _quiet(["lantern_path"] if lamp else [])
		var u := _unit(b,"skeleton",M.ALTAR)
		var p: Dictionary = b.d.city.field.posts[0]
		var ticks := ceili(M.CAPTURE/1.4) if lamp else M.CAPTURE
		_advance(b,ticks-1)
		check(not p.active and p.claim=="ally" and p.progress<1.0,"unfinished claim")
		check(b.step().any(func(e):return e.type=="captured") and p.active and p.owner=="ally","capture at tick %d"%ticks)
		var age: int = u.age
		var stable: int = u.stable_ticks_left
		b.d.city.mana = 0
		b.d.regen = 0
		_advance(b,4*C.SUPPLY_PERIOD)
		check(b.d.city.mana==5 and b.d.regen==0,"exact +25 percent over four ordinary periods")
		check(u.age==age and u.stable_ticks_left==stable,"stable time paused")
		while b.d.tick%C.TICK_HZ:
			b.step()
		u.hp -= 30
		var gain := 8 if lamp else 5
		var hp: int = u.hp
		var pulses := b.step().filter(func(e):return e.type=="altar_pulse")
		check(pulses.size()==1 and pulses[0].uid==u.uid and pulses[0].amount==gain and u.hp==hp+gain and b.d.report.altar_heals==gain,"altar healing")
		u.age = u.stable_ticks+C.TICK_HZ-1
		u.stable_ticks_left = 0
		u.hp = u.current_max_hp-1
		_advance(b,C.TICK_HZ)
		check(u.hp==u.initial_max_hp and u.age==u.stable_ticks+C.TICK_HZ-1 and b.d.report.altar_heals==gain+1,"cap healing and pause ongoing decay")
		var other := _unit(b,"skeleton",M.ALTAR+Vector2(0,160))
		other.hp -= 10
		_advance(b,C.TICK_HZ)
		check(other.age==C.TICK_HZ and other.hp==other.current_max_hp-10,"no aura outside")
		var foe := _stationary(b,M.ALTAR+Vector2(-115,0))
		b.step()
		check(p.contested and not p.active and u.current_max_hp<u.initial_max_hp,"contest disables healing and decay protection")
		b.d.city.mana = 0
		b.d.regen = 0
		u.root_until = 10000
		_advance(b,4*C.SUPPLY_PERIOD)
		check(b.d.city.mana==4 and b.d.regen==0,"contested natural regen")
		foe.y = 1200.0
		b.step()
		check(p.active,"resume uncontested aura")
	var b := _quiet(["lantern_path"])
	var u := _unit(b,"skeleton",M.ALTAR)
	u.root_until = 10000
	b.step()
	var p: Dictionary = b.d.city.field.posts[0]
	var fraction: int = p.remainder
	var progress: int = p.elapsed
	_stationary(b,M.ALTAR+Vector2(90,0))
	_advance(b,12)
	check(fraction==80 and p.contested and p.elapsed==progress and p.remainder==fraction,"freeze fractional capture")
	print("COMMAND altar checks=",checks," failures=",failures)


func _bell() -> void:
	for op in ["move","rush","focus","retreat"]:
		var b := _quiet(["soul_bell"])
		var origin := Vector2(380,620)
		var u := _unit(b,"skeleton",origin)
		check(b.field_issue({"op":"hold","ids":[u.uid]}).ok and not b.d.roguelike.battle_used.has("soul_bell"),"hold preserves bell")
		var order := {"op":op,"ids":[u.uid],"pos":Vector2(-110,620) if op=="retreat" else Vector2(770,630)}
		check(b.field_preview(order).ok and not u.intent.has("bell") and b.field_issue(order).ok and u.intent.bell,"first "+op)
		b.step()
		check(is_equal_approx(M.point(u).distance_to(origin),u.speed*C.STEP*1.5),"bell stride "+op)
		check(b.field_issue(order).ok and not u.intent.has("bell"),"no repeat "+op)
	check("40%" in Relics.effect("lantern_path",17) and "50%" in Relics.effect("lantern_path",17) \
		and "50%" in Relics.effect("soul_bell",17) and Relics.effect("lantern_path",16)==Relics.DEFS.lantern_path.effect,"rule-specific descriptions")


func _assault(c: Campaign) -> bool:
	for i in 2:
		check(c.field_issue({"op":"rally_point","slot":i,"target":0}).ok,"assault rally")
	check(c.start_battle(),"assault")
	for k in 2500:
		c.battle.step()
		if c.battle.d.result:
			break
	return c.commit_battle_result() and c.d.phase==Campaign.REWARD


func _other_relics() -> void:
	# Fork one real reward into reproducible drafts, one for each relic.
	var base := _start()
	var seed_value := 1214
	while base._stream("remains").randi_range(0,C.REMAINS_MAX)==0:
		seed_value += 1
		base = _start([],seed_value)
	check(City.confirm_build(base.d.city,0,"morgue").ok,"morgue")
	if not _assault(base) or not base.d.reward.remains:
		check(false,"first wave remains")
		return
	var corpse: String = base.d.reward.remains[0].id
	check(base.confirm_remains(corpse,"store").ok and base.finish_reward(true),"store remains")
	for id in Relics.DEFS:
		var c := Campaign.new()
		check(c.restore(base.snapshot()),"fork for "+id)
		var graft := c.confirm_fusion("s1","p2")
		check(graft.ok,"one grafted camp for "+id)
		var rng := RandomNumberGenerator.new()
		rng.seed = 17
		c.d.roguelike.choice = Campaign.Rogue.empty_choice()
		for n in 100:
			var draft := Campaign.Rogue._offer_relics(c.d,rng)
			if id in draft.options:
				c.d.roguelike.choice = draft
				break
		check(c.choose_relic(id).ok and not c.choose_relic(id).ok,"acquire "+id)
		c = _resume(c)
		check(id in c.d.roguelike.relics,"saved "+id)
		match id:
			"empty_coffin_drum":
				var due := c.preview_opening()
				check(due.advance_ticks==40 and c.field_issue({"op":"barrack_pause","slot":0,"paused":true}).ok and c.start_battle(),"drum active")
				_advance(c.battle,10)
				check(c.field_issue({"op":"barrack_pause","slot":0,"paused":false}).ok,"drum resume")
				var tick: int = c.battle.d.tick+c.battle.barrack_interval_ticks(0)-due.advance_ticks
				_advance(c.battle,tick+2-c.battle.d.tick)
				check(c.battle.d.batches.any(func(row):return row.source=="auto" and row.tick==tick+1) \
					and c.battle.d.roguelike.battle_used.empty_coffin_drum.second_tick==tick,"second batch advanced")
			"stitch_needle":
				var p := Forge.detach(c.d.city,graft.product.id,"web_silk")
				check(p.ok and p.discount==2 and p.cost==C.REMOVE_COST-2,"needle discount")
			"blank_deed":
				var p := City.confirm_upgrade(c.d.city,"plot_0")
				check(p.ok and p.discount==2 and City.preview_upgrade(c.d.city,"plot_0").discount==0,"deed once")
			"vigil_candle":
				check(c.preview_remains(corpse,"revive").discount==0,"candle delayed")
				check(_assault(c) and c.finish_reward(true) and c.choose_node("n1b").ok,"carry stored remains")
				var p := c.confirm_remains(corpse,"revive")
				check(p.ok and p.discount==3 and p.cost==C.REVIVE-3,"candle discount")
		_resume(c)
	print("COMMAND relics checks=",checks," failures=",failures)


func _initialize() -> void:
	var log := TestLog.new()
	OS.add_logger(log)
	_factory()
	_commands()
	_focus()
	_altar()
	_bell()
	_other_relics()
	if "quick" in OS.get_cmdline_user_args():
		print("COMMAND quick checks=",checks," failures=",failures," errors=",log.problems)
		quit(int(failures+log.problems>0))
		return
	_route(B,1214,"normal","elite",C.COMMAND_RULES)
	_route(A,1184898622,"normal","elite",C.COMMAND_RULES)
	check(wins==2,"both normal routes")
	_route(B,1214,"blood_moon","standard",C.COMMAND_RULES)
	check(wins==3,"blood moon")
	check(profile.save(slot),"save command archive")
	var loaded := Profile.new()
	check(loaded.load_profile(slot).ok and loaded.d.runs[0].rules_version==C.COMMAND_RULES,"read rule 17 archive")
	check(log.problems==0,"no engine errors")
	print("COMMAND checks=",checks," failures=",failures," wins=",wins," resumes=",resumes)
	quit(int(failures>0))
