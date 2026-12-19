extends Node2D
const Ink = preload("res://army/view/army_ink.gd")
const C = preload("res://army/data/config.gd")
const Campaign = preload("res://army/sim/army_campaign.gd")
const RewardUI = preload("res://army/view/army_reward_ui.gd")
const Battle = preload("res://army/sim/army_battle.gd")
const Store = preload("res://army/sim/army_store.gd")
const Profile = preload("res://army/sim/army_profile.gd")
const Hub = preload("res://army/view/army_hub_ui.gd")
const Starters = preload("res://army/data/starters.gd")
const WorldUI = preload("res://army/view/army_world_ui.gd")
const MapUI = preload("res://army/view/army_map_ui.gd")
const PrepUI = preload("res://army/view/army_prep_ui.gd")
const BattleCity = preload("res://army/view/army_battle_city_ui.gd")
const Hud = preload("res://army/view/army_hud.gd")
const Sound = preload("res://army/view/army_sound.gd")
const Stage = preload("res://army/view/army_stage.gd")
const Actors = preload("res://army/view/army_actors.gd")
const RogueUI = preload("res://army/view/army_roguelike_ui.gd")
const RECYCLE_SECONDS := 1.8
var SANS := preload("res://art/type/watch-sans.otf").duplicate() as FontFile
var SERIF := preload("res://art/type/watch-serif.otf").duplicate() as FontFile
const ArmyTheme = preload("res://army/view/army_theme.gd")
const Units = preload("res://army/data/units.gd")
const HALO = preload("res://art/halo.svg")
const INK := ArmyTheme.INK
const PANEL := ArmyTheme.SLATE_GLASS
const EDGE := ArmyTheme.HAIRLINE
const CREAM := ArmyTheme.CREAM
const MUTED := ArmyTheme.MUTED
const ICE := ArmyTheme.ICE
const GOLD := ArmyTheme.GOLD
const RED := Color("ff9386")
const LANES := Hud.LANES
const BATTLE := Campaign.BATTLE
const PREP := Campaign.PREP
const HUB := "HUB"
const WORLD := "WORLD"
var world: WorldUI
var route := MapUI.new()
var migration_left := 0.0
var profile := Profile.new()
var profile_slot := "profile"
var hub := Hub.new()
var in_hub := true
var has_run := false
var archive_error := ""
var sync_pending := false
var replay := {}
var run := Campaign.new()
var battle: Battle:
	get: return run.battle
var prep: Dictionary:
	get: return run.d.city
var phase: String:
	get: return WORLD if world else (HUB if in_hub else run.d.phase)
var unfinished: bool:
	get: return has_run and run.d.phase in [PREP, BATTLE, Campaign.REWARD, Campaign.MAP]
var confirm_reset := false
var reward := RewardUI.new()
var skip_guard_frame := -1
var visual_time := 0.0
var actors_script: Script = Actors
var visual_variants := {}
var reveal := {}
var reveal_left := 0.0
var finale_left := 0.0
var first_boss := ""
var hp_mode := "smart"
var shaking := true
var touches := {}
var pinching := false
var pinch_span := 0.0
var last_tap := -1000
var last_point := Vector2.ZERO
const WIN_SECONDS := 2.6
const LOSS_SECONDS := 2.0
# The prep tray stays in screen space. Only scout marks move with the map.
var scout_marks: Node2D
var _tray_page := ""
var _scout_bounds := Rect2()
var view := {}
var workshop := PrepUI.new()
var rogue := RogueUI.new()
var hud := Hud.new()
var camp_art := preload("res://army/view/army_camp_art.gd").new()
const FlagsUI = preload("res://army/view/army_flags_ui.gd")
var teams := FlagsUI.new()
const FieldTouch = preload("res://army/view/army_field_touch.gd")
var field := FieldTouch.new()
const TacticsUI = preload("res://army/view/army_tactics_ui.gd")
var tactics := TacticsUI.new()
var precision := ""
var sound := Sound.new()
var stage = Stage.new()
var minimap := preload("res://army/view/army_minimap.gd").new()
var city := BattleCity.new()
const DRAG_THRESHOLD := 16.0
const PAN_SECONDS := 0.22
var drag_started := false
var map_press := false
var pan_elapsed := PAN_SECONDS
var pan_from := 0.0
var pan_to := 0.0

var next_sample_ms := 0
var bound_battle: Battle
var width := 1280.0
var slot := "campaign"
var accumulator := 0.0
var speed := 1
var regions := {}
var pointer := Vector2(-100, -100)
var finger := -1
var origin := Vector2.ZERO
var pressed := ""
var message := ""
var message_time := 0.0
var last_back_ms := -1000
var recycle_time := 0.0


# Own the viewport caches even in lightweight views that override _ready.
func _init() -> void:
	add_child(camp_art)
	add_child(minimap)


func _ready() -> void:
	SANS.allow_system_fallback = false
	SERIF.allow_system_fallback = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(sound)
	add_child(stage)
	stage.show_behind_parent = true
	scout_marks = Node2D.new()
	scout_marks.visible = false
	scout_marks.show_behind_parent = true
	add_child(scout_marks)
	scout_marks.draw.connect(_draw_scout_marks)
	move_child(camp_art,-1)
	hud.attach_top(self)
	move_child(minimap,-1)
	get_viewport().size_changed.connect(_resize)
	_resize()
	var archive := profile.load_profile(profile_slot)
	if archive.recovered:
		tell("已从备份恢复领主档案")
	elif not archive.ok and archive.reason != "missing":
		archive_error = "档案版本不兼容" if archive.reason == "incompatible" else "领主档案无法读取"
		archive_error += "，已保留原档"
	sound.muted = profile.d.get("muted", false)
	var saved := Store.load_run(slot)
	if saved.ok and run.restore(saved.snapshot):
		has_run = true
		sound.muted = saved.snapshot.get("muted", sound.muted)
		# Campaign.restore retains unknown top-level fields. Keep appearance out of its snapshots.
		run.d.erase("visual_variants")
		run.d.erase("wall_selection_v1")
		if battle and prep.get("field",{}).has("wall_x"):
			# Save only membership, never a half gesture or unconfirmed order.
			# The first live sync also drops any team that no longer exists.
			field.restore_selection(saved.snapshot.get("wall_selection_v1"),battle.d.units)
			field.command_mode = command_rules() and not field.ids.is_empty()
		var choices = saved.snapshot.get("visual_variants",{})
		if choices is Dictionary:
			visual_variants = choices.duplicate(true)
		if saved.snapshot.get("prep_page")=="forge":
			workshop.page = "forge"
		if battle and battle.d.result != "":
			run.commit_battle_result()
		hud.menu = run.d.phase == BATTLE
		if (prep.has("flags") or prep.has("field")) and hud.menu and saved.snapshot.get("play_speed",1) in [1,2]:
			speed = saved.snapshot.get("play_speed",1)
		if saved.recovered:
			tell("已从备份恢复远征进度")
		if not archive_error:
			checkpoint()
	elif saved.reason != "missing":
		archive_error = "战局无法读取，已保留原档"
	refresh()
	_trace("ready")


func _trace(action: String) -> void:
	if OS.is_debug_build() and OS.has_feature("android"):
		print("ARMY_UI action=%s phase=%s tick=%d paused=%s legend=%s mode=%s result=%s" % [
			action, phase, view.get("tick", 0), phase == BATTLE and battle.paused,
			hud.legend, hud.mode, view.get("result", "")])
		if action in ["transition","ready","continue","home","recap","fuse","detach","claim","new"]:
			print("ARMY_META seed=%d starter=%s wave=%d gate=%d gold=%d mana=%d camps=%s cards=%d parts=%d creations=%d runs=%d medals=%s unlocked=%s" % [
				run.d.run_seed, run.d.starter_id, run.d.wave_index, prep.gate_hp, prep.gold, prep.mana,
				prep.barracks.map(func(b): return b.card_id), prep.cards.size(), prep.materials.size(),
				profile.d.creations.size(), profile.d.stats.total_runs, profile.d.medals, profile.d.unlocked_starters])
			if run.d.mode == Campaign.CHAPTER:
				print("ARMY_ROUTE phase=%s visited=%s step=%s next=%s plots=%s migration=%s" % [
					run.d.phase, run.d.visited_nodes, run.d.wave.stage_wave_key, run.available_next_nodes(),
					prep.plots, run.d.last_migration])
			if run.d.phase == Campaign.REWARD:
				print("ARMY_DRAFT choices=%s remains=%d picked=%s" % [
					run.d.reward.choices, run.d.reward.remains.size(), run.d.reward.picked])


func _resize() -> void:
	_cancel_press()
	width = get_viewport_rect().size.x
	stage.set_viewport_size(get_viewport_rect().size)
	regions.clear()
	queue_redraw()


func save_run() -> bool:
	if not has_run:
		return true
	if archive_error:
		tell(archive_error)
		return false
	var data := run.snapshot()
	data.muted = sound.muted
	if (prep.has("flags") or prep.has("field")):
		data.play_speed = speed
		if run.d.phase==BATTLE and prep.get("field",{}).has("wall_x") and (field.ids or field.group):
			data.wall_selection_v1 = {"ids":field.ids.duplicate(),"team":field.group}
	data.prep_page = workshop.page
	data.visual_variants = visual_variants.duplicate(true)
	if Store.save(data, slot):
		return true
	tell("未能保存进度")
	return false


# The first snapshot fixes the legacy ID and journals the action. Only the
# durable profile can acknowledge it. Replaying either snapshot is safe.
func checkpoint() -> bool:
	if not has_run:
		return true
	sync_pending = true
	if not save_run():
		return false
	var previous: Dictionary = run.d.meta_log.profile_receipt
	if unfinished:
		profile.sync_campaign_progress(run.d)
	else:
		profile.settle_campaign(run.d)
	if not profile.save(profile_slot):
		run.d.meta_log.profile_receipt = previous
		tell("档案未保存，请重试")
		return false
	sync_pending = not save_run()
	return not sync_pending


func wave_position(wave: Dictionary) -> String:
	if wave.get("node_id","classic") == "classic":
		return "第 %d/%d 波" % [wave.wave_index, Campaign.Waves.NAMES.size()]
	return "第 %d/%d 关 · %s · 波 %d/%d" % [
		wave.stage_index, wave.total_stages, wave.node_name, wave.stage_wave, wave.stage_waves]


func route_text(record: Dictionary) -> String:
	var names := PackedStringArray()
	for id in record.route:
		names.append(Campaign.Chapters.FOG_NODES[id].name)
	return " → ".join(names)


func _depart(record := {}, retry := false) -> void:
	if archive_error:
		tell(archive_error)
		return
	if sync_pending and not checkpoint():
		return
	if retry:
		if not run.retry():
			return
	elif record:
		if not run.start(record.seed, record.starter_id, record.chapter_id, RogueUI.lord(record),
				null, record.get("difficulty","normal"), record.get("rules_version",10)):
			return
	elif world == null:
		world = WorldUI.new()
		return
	elif not world.can_depart(self, world.selected) or not run.start(
			Campaign.pick_random_seed(run.d.run_seed), profile.d.selected_starter, "fog_valley",
			profile.d.selected_lord, null, profile.d.selected_difficulty, C.COMMAND_RULES):
		return
	world = null
	if (prep.has("flags") or prep.has("field")):
		prep.precise = profile.d.get("precise",true)
	in_hub = false
	has_run = true
	visual_variants = {}
	hub = Hub.new()
	transition()


func _home() -> void:
	if not checkpoint():
		return
	workshop.clear_draft()
	workshop.modal = ""
	reward.modal = ""
	route.menu = false
	city.close()
	hub = Hub.new()
	in_hub = true
	_cancel_press()


func begin_field_aim(order: Dictionary) -> void:
	if phase in [PREP,BATTLE] and prep.has("field"):
		field.start_aim(self,order)


func transition() -> void:
	_cancel_press()
	teams.clear()
	field = FieldTouch.new()
	city.close()
	route = MapUI.new()
	migration_left = 0
	recycle_time = 0
	reveal_left = 0
	finale_left = 0
	first_boss = ""
	reset_zoom()
	inspect({})
	if phase in [BATTLE,PREP]:
		stage.set_camera_x(_limit(phase==PREP))
	accumulator = 0
	speed = 1
	workshop = PrepUI.new()
	rogue = RogueUI.new()
	rogue.expanded = phase == PREP and rogue.pending(self)
	reward = RewardUI.new()
	if hud.top_plate:
		hud.top_plate.free()
	hud = Hud.new()
	hud.attach_top(self)
	message_time = 0
	regions.clear()
	if phase == BATTLE:
		next_sample_ms = Time.get_ticks_msec() + 1000
		sound.play("start")
	elif phase in [Campaign.REWARD, Campaign.CAMPAIGN_WIN, Campaign.CAMPAIGN_LOSS]:
		var won := phase != Campaign.CAMPAIGN_LOSS
		# Read the previous kill count before checkpoint settles this wave.
		var row: Dictionary = run.d.history.back()
		var boss: String = row.get("boss_kind","")
		if boss and row.result==Battle.VICTORY_BOSS and not profile.d.discoveries.enemies.get(boss,{}).get("kills",0):
			first_boss = boss
		if phase==Campaign.REWARD:
			if first_boss:
				recycle_time = RECYCLE_SECONDS
		else:
			finale_left = WIN_SECONDS if won else LOSS_SECONDS
		sound.play("win" if won else "lose")
	checkpoint()
	refresh()
	_trace("transition")


func refresh(sync_stage := true, snapshot := {}) -> void:
	if stage.has_method("set_visual_variants"):
		stage.set_visual_variants(visual_variants)
	stage.visible = phase in [PREP,BATTLE,Campaign.REWARD] or finale_left>0
	if phase == BATTLE:
		view = snapshot if snapshot else battle.ui_state()
		if view.has("field"):
			field.sync(self)
		if battle != bound_battle:
			bound_battle = battle
			sound.restore(view.units)
			stage.bind(battle)
			if continuous_field() and field.ids:
				stage.focus_world(field.center(field.ids,view.field.gate))
			elif view.has("field") and stage.has_method("focus_gate"):
				stage.focus_gate()
		if sync_stage:
			stage.tick_visual(0.0, battle.paused)
		stage.set_overlay(hud.overlay(self))
	elif phase == PREP:
		if prep.has("field") and prep.field.teams:
			field.roster.prep_view = run.ui_state()
		if bound_battle:
			bound_battle = null
			stage.bind(null)
		if stage.has_method("set_preview_state"):
			var wave: Dictionary = run.d.wave
			stage.set_overlay(field.overlay(self,{"show_world_bars":false,"tray_height":0}) if prep.has("field") else {"show_world_bars":false,"tray_height":0})
			stage.set_preview_state({"city":prep,"gate_hp":prep.gate_hp,"gate_max_hp":C.GATE_HP,
				"theme":wave.get("theme",""),"wave_spec":wave,"enemy_preview":wave.plan})
	elif phase==HUB and run.d.phase in [BATTLE,Campaign.REWARD]:
		# Park the bound scene with its snapshot when only the hub covers it.
		pass
	elif phase!=Campaign.REWARD and finale_left<=0 and bound_battle:
		bound_battle = null
		stage.bind(null)
	queue_redraw()


func _finish_film() -> void:
	# Ignore the matching emulated mouse/touch pair even after the next redraw.
	skip_guard_frame = Engine.get_process_frames()+1
	reveal_left = 0
	reveal = {}
	finale_left = 0
	recycle_time = 0
	migration_left = 0
	_cancel_press()
	regions.clear()
	refresh()


func _film() -> bool:
	return reveal_left>0 or finale_left>0 or migration_left>0 or recycle_time>0


func command_rules() -> bool:
	return run.d.get("rules_version",0)==C.COMMAND_RULES


# 共用精确手势入口，不改玩家倍速。松手、模式切换和平台中断均清空。
func begin_precision(kind: String) -> void:
	if command_rules():
		return
	if phase==BATTLE and (prep.has("flags") or prep.has("field")):
		precision = kind
		stage.set_overlay(hud.overlay(self))


func end_precision() -> void:
	if precision:
		precision = ""
		if phase==BATTLE and view:
			stage.set_overlay(hud.overlay(self))


func continuous_field() -> bool:
	var state := view if phase==BATTLE else prep
	return state.has("field") and state.field.has("wall_x")


func city_slow() -> bool:
	if command_rules():
		return false
	return city.open() if continuous_field() else is_in_city()


func playback_speed() -> float:
	return Battle.effective_speed(speed,city_slow(),battle.paused or hud.legend,
			not command_rules() and precision!="" and prep.get("precise",prep.has("field")))


func _cancel_press() -> void:
	minimap.clear_press()
	field.cancel(self)
	tactics.cancel()
	end_precision()
	teams.cancel()
	touches.clear()
	pinching = false
	last_tap = -1000
	finger = -1
	pressed = ""
	map_press = false
	drag_started = false
	pan_elapsed = PAN_SECONDS


func interrupt() -> void:
	_cancel_press()
	teams.clear()
	if in_hub:
		return
	if phase==PREP:
		queue_redraw()
	city.close()
	if phase == BATTLE:
		inspect({})
		hud.lane = -1
		battle.paused = true
		hud.menu = true
		hud.legend = false
		hud.cancel()
		regions.clear()
		refresh()
		_trace("background")
	if sync_pending:
		checkpoint()
	else:
		save_run()


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST:
			interrupt()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			# A single Android gesture can deliver more than one notification.
			var now := Time.get_ticks_msec()
			if now - last_back_ms >= 300:
				last_back_ms = now
				back()


func back() -> void:
	var selected: bool = field.roster.active!=0 or not field.aim.is_empty() or field.mode!="" or tactics.active or teams.flag!=0 or not teams.ids.is_empty() or teams.gesture!=""
	_cancel_press()
	if selected and phase in [PREP,BATTLE]:
		teams.clear()
		refresh()
		return
	if _film():
		_finish_film()
		return
	if confirm_reset:
		confirm_reset = false
		replay = {}
	elif world and world.loadout:
		world.loadout = false
	elif world:
		world = null
	elif phase == Campaign.MAP:
		if route.menu:
			route.menu = false
		else:
			_home()
	elif in_hub:
		if not hub.back():
			get_tree().quit()
	elif phase == BATTLE:
		if hud.legend:
			hud.close_legend(battle)
		elif hud.inspected:
			inspect({})
		elif hud.menu:
			hud.menu = false
			if command_rules():
				battle.paused = false
		elif command_rules() and battle.paused:
			battle.paused = false
		elif city.open():
			city.close()
		elif command_rules() and (field.command_mode or field.ids):
			field.clear_command()
		elif hud.mode != "" or hud.lane >= 0:
			hud.cancel()
			hud.lane = -1
		else:
			interrupt()
	elif phase == PREP:
		if not rogue.back() and not workshop.back():
			workshop.modal = "menu"
	elif not reward.back():
		reward.modal = "menu"
	regions.clear()
	refresh()
	_trace("back")


func _ambience(delta: float) -> void:
	if not sound.has_method("update_ambience"):
		return
	var fighting := phase==BATTLE
	var danger := 0
	var boss := {}
	if fighting:
		if view.has("field"):
			danger = view.field.get("danger",{}).get("level",0)
		else:
			for line in view.lanes:
				danger = maxi(danger,line.danger.level)
		for unit in view.units:
			if unit.is_boss:
				boss = unit
				break
	sound.update_ambience(delta,{"phase":phase,"city_ratio":city_ratio(),
		"intensity":minf(1.0,view.units.size()/28.0) if fighting else 0.0,
		"boss_active":not boss.is_empty(),"boss_enraged":boss.get("enraged",false),
		"danger":danger,"paused":fighting and battle.paused,"in_workshop":phase==PREP and workshop.page=="forge"})


func _tray_mode() -> String:
	if not scout_marks or phase!=PREP or not prep.has("field") or not stage.has_method("visible_world_rect") or not workshop.can_pan(self) \
			or field.aim or field.roster.active or confirm_reset or sync_pending or _film() or world:
		return ""
	return "city" if is_in_city() else "scout"


func _draw_scout_marks() -> void:
	if _tray_mode()!="scout":
		return
	regions.erase("field/locate/camp")
	tactics.draw_field_scout(self,run.d.wave,scout_marks)


func redraw_camera() -> void:
	# Keep issuing full redraws in interactive panels, held previews and legacy runs.
	if not _tray_page or _tray_page!=_tray_mode():
		queue_redraw()
	elif _tray_page=="scout":
		var bounds: Rect2 = stage.visible_world_rect()
		if _scout_bounds!=bounds:
			_scout_bounds = bounds
			scout_marks.queue_redraw()


func _process(delta: float) -> void:
	visual_time += delta
	workshop.stitch_left = maxf(0.0,workshop.stitch_left-delta)
	_ambience(delta)
	if _film():
		if recycle_time>0:
			stage.tick_visual(delta,false)
		recycle_time = maxf(0,recycle_time-delta)
		finale_left = maxf(0,finale_left-delta)
		reveal_left = maxf(0,reveal_left-delta)
		migration_left = maxf(0,migration_left-delta)
		if not _film():
			_finish_film()
		queue_redraw()
		return
	if phase==PREP:
		if field.aim or command_rules():
			field.tick(self,delta)
		if stage.has_method("set_preview_state") and workshop.page!="forge":
			stage.tick_visual(delta,false)
		redraw_camera()
	if pan_elapsed < PAN_SECONDS:
		pan_elapsed = minf(PAN_SECONDS, pan_elapsed + delta)
		stage.set_camera_x(lerpf(pan_from, pan_to, smoothstep(0, PAN_SECONDS, pan_elapsed)))
		if phase == BATTLE:
			stage.set_overlay(hud.overlay(self))
		redraw_camera()
	if message_time > 0:
		message_time -= delta
		if message_time <= 0:
			queue_redraw()
	if phase == Campaign.MAP and not route.menu and not confirm_reset:
		route.pulse += delta
		queue_redraw()
	if phase != BATTLE:
		return
	if view.has("field"):
		field.tick(self,delta)
	hud.pulse += delta
	var eff := playback_speed()
	if eff == 0:
		return
	if OS.is_debug_build() and OS.has_feature("android") and Time.get_ticks_msec() >= next_sample_ms:
		next_sample_ms = Time.get_ticks_msec() + 1000
		print("ARMY_PERF tick=%d fps=%d units=%d speed=%.2f draws=%d" % [view.tick, Engine.get_frames_per_second(), view.units.size(), eff,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	hud.enrage_left = maxf(0,hud.enrage_left-delta)
	accumulator += delta * eff
	var events := []
	var stepped := false
	var snapshot := {}
	while accumulator >= C.STEP:
		accumulator -= C.STEP
		stepped = true
		var batch := battle.step()
		# Only the last simulated step also needs a HUD update. Earlier steps
		# still deliver every impact, spawn and death to the stage in order.
		if accumulator < C.STEP and view.has("field"):
			snapshot = battle.ui_state()
		stage.consume_events(batch,snapshot)
		events.append_array(batch)
		for event in batch:
			if event.type=="skill_lost":
				tell("目标失效 · 次数保留")
			if event.type=="lord_skill":
				_trace("cast_"+event.lord)
			if event.type == "target_lost":
				tell("目标离场 · 恢复原令")
			if event.type == "summon_cancel":
				tell("%s · 已退回 %d 灵" % [event.reason, event.cost])
			if event.type == "boss_enrage":
				hud.enrage_left = Hud.ENRAGE_SECONDS
			if event.type == "wave_end":
				sound.consume(events)
				view = battle.ui_state()
				stage.set_overlay({})
				if run.commit_battle_result():
					transition()
				return
	if stepped:
		sound.consume(events)
		refresh(false,snapshot)
	stage.tick_visual(delta * eff, battle.paused)


func _limit(left: bool) -> float:
	if not left and prep.has("field") and stage.has_method("field_camera_x"):
		return stage.field_camera_x()
	return stage.min_camera_x() if left else stage.max_camera_x()


func _camera() -> float:
	return stage.camera_x()


func is_in_city() -> bool:
	return stage.in_city()


func city_ratio() -> float:
	return stage.city_camera_ratio() if stage.has_method("city_camera_ratio") else (1.0 if stage.in_city() else 0.0)


func travel(left: bool) -> void:
	city.close()
	reset_zoom()
	inspect({})
	pan_from = _camera()
	pan_to = _limit(left)
	if left and continuous_field():
		# Only the explicit city shortcut recenters on the buildings.
		stage.focus_world(prep.field.yard.get_center())
		pan_to = _camera()
		stage.set_camera_x(pan_from)
	elif not left and prep.has("field") and not continuous_field() and stage.has_method("focus_gate"):
		stage.focus_gate()
		stage.set_camera_x(pan_from)
	pan_elapsed = 0


func zoom_level() -> float:
	return stage.view_zoom() if stage.has_method("view_zoom") else stage.scale.x


func _constrain() -> void:
	stage.position = stage.position.clamp(Vector2(width,720)*(1.0-stage.scale.x),Vector2.ZERO)


func zoom_to(value: float,focus: Vector2) -> void:
	if stage.has_method("set_view_zoom"):
		stage.set_view_zoom(value,focus)
	else:
		var z := clampf(value,1,2.5)
		stage.position = focus-(focus-stage.position)*z/stage.scale.x
		stage.scale = Vector2.ONE*z
		_constrain()
	if prep.has("field"):
		field.redraw(self)
	else:
		stage.set_overlay(hud.overlay(self))
		queue_redraw()


func reset_zoom() -> void:
	if stage.has_method("reset_view_zoom"):
		stage.reset_view_zoom()
	else:
		stage.scale = Vector2.ONE
		stage.position = Vector2.ZERO
	queue_redraw()


func _local(pos: Vector2) -> Vector2:
	return stage.to_local(pos)


func inspect(unit: Dictionary) -> void:
	hud.inspected = unit
	if stage.has_method("set_inspected_unit"):
		stage.set_inspected_unit(unit.get("uid",-1))


func unit_at(pos: Vector2) -> Dictionary:
	if stage.has_method("unit_at_screen"):
		var picked: Dictionary = stage.unit_at_screen(_local(pos) if prep.has("field") else pos)
		if picked:
			var uid: int = picked.get("uid",picked.get("id",-1))
			for unit in view.units:
				if unit.uid==uid:
					return unit
		return {}
	var best := {}
	var dist := 44.0
	for unit in stage._state.get("units",[]):
		var foot: Vector2 = stage.world_to_screen(unit.get("display_pos",Vector2(unit.x,unit.y)))
		var d := _local(pos).distance_to(foot-Vector2(0,unit.get("height",58)*.45))
		if d<dist:
			best = unit
			dist = d
	return best


func pick(pos: Vector2) -> int:
	return -1 if world_x(pos) < C.DROP_MIN else stage.pick_lane(_local(pos))


func world_x(pos: Vector2) -> float:
	return stage.screen_to_world(_local(pos)).x


func pick_city_slot(pos: Vector2) -> Dictionary:
	if phase==PREP and not stage.has_method("set_preview_state"):
		return workshop.city.pick(pos)
	return stage.pick_city_slot(_local(pos))


func _ground(pos: Vector2) -> void:
	if view.has("field"):
		if hud.menu or hud.legend:
			hud.act(self,"ground",pos)
		elif battle.paused:
			inspect(unit_at(pos))
		else:
			var item := pick_city_slot(pos)
			if item:
				city.select(item)
			else:
				city.close()
		return
	if prep.has("flags") and teams.ground(self,pos):
		return
	if battle.paused and not hud.legend and not hud.mode:
		var unit := unit_at(pos)
		if unit or hud.inspected:
			inspect(unit)
			hud.menu = false
			hud.lane = -1
			return
	if hud.menu or hud.legend:
		hud.act(self, "ground", pos)
		return
	if hud.lane>=0 and hud.mode=="":
		hud.lane = -1
		return
	if hud.mode in ["summon", "flag"] and world_x(pos) < C.DROP_MIN:
		return
	if hud.mode == "":
		var item := pick_city_slot(pos)
		if item:
			city.select(item)
			return
		if city.open():
			city.close()
			return
	hud.act(self, "ground", pos)


func hit(pos: Vector2) -> String:
	for key in regions:
		if regions[key].has_point(pos):
			return key
	if phase == PREP and field.aim and pos.y<68:
		return "blocked"
	if phase == BATTLE and not (hud.legend or hud.menu or confirm_reset):
		if pos.y < 62 or city.bounds.has_point(pos) or hud.transfer_rect.has_point(pos):
			return "blocked"
	return "ground"


func _gesture(e: InputEvent) -> bool:
	if e is InputEventScreenTouch and e.pressed and finger>=0 and finger!=e.index and (tactics.active or teams.gesture or pressed.begins_with("banner/") or precision):
		teams.cancel()
		tactics.cancel()
		end_precision()
		map_press = true
		pressed = ""
		finger = -1
		if phase!=BATTLE:
			_cancel_press()
			return true
		pinching = true
	if phase!=BATTLE or hud.legend or confirm_reset:
		return false
	if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if e.pressed and hit(e.position)=="ground":
			if precision:
				_cancel_press()
			zoom_to(zoom_level()*(1.16 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.16),e.position)
		return true
	if e is InputEventScreenTouch:
		if e.pressed:
			touches[e.index] = e.position
			if touches.size()==2 and pressed=="floor":
				pressed = ""
				finger = -1
				pinching = true
				return true
			if touches.size()==2 and map_press and hit(e.position)=="ground":
				if hud.supply.slot>=0:
					hud.cancel()
					stage.set_overlay(hud.overlay(self))
				var pair := touches.values()
				pinch_span = pair[0].distance_to(pair[1])
				pinching = true
				pressed = ""
				finger = -1
				last_tap = -1000
		else:
			touches.erase(e.index)
			if pinching and touches.is_empty():
				_cancel_press()
				return true
	elif e is InputEventScreenDrag and touches.has(e.index):
		touches[e.index] = e.position
		if pinching and touches.size()==2:
			var pair := touches.values()
			var span: float = pair[0].distance_to(pair[1])
			if pinch_span>=10 and span>=10:
				zoom_to(zoom_level()*span/pinch_span,(pair[0]+pair[1])*.5)
			pinch_span = span
	return pinching


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.is_pressed() and not e.echo and e.keycode == KEY_ESCAPE:
		# Android already delivers its Back key via WM_GO_BACK_REQUEST.
		if not OS.has_feature("android"):
			back()
		return
	if Engine.get_process_frames()<=skip_guard_frame and (e is InputEventScreenTouch or e is InputEventMouseButton):
		return
	if minimap.capture(self,e):
		return
	if phase in [PREP,BATTLE] and prep.has("field") and not (confirm_reset or _film()) \
			and (phase==BATTLE or field.aim or workshop.can_pan(self) or (command_rules() and workshop.modal=="camp")):
		if field.desktop.input(self,e):
			return
		if field.input(self,e):
			return
	if _gesture(e):
		return
	if e is InputEventMouseMotion or e is InputEventScreenDrag:
		if (e is InputEventScreenDrag and e.index != finger) or (e is InputEventMouseMotion and finger >= 0):
			return
		var last := pointer
		pointer = e.position
		if finger != -1 and (drag_started or origin.distance_to(pointer) > DRAG_THRESHOLD):
			if not drag_started:
				last = origin
			drag_started = true
			if tactics.aiming or teams.motion(self):
				queue_redraw()
				return
			if map_press:
				city.close()
				last_tap = -1000
				var movement := pointer-last
				if phase==BATTLE and not is_equal_approx(zoom_level(),1):
					if stage.has_method("pan_view"):
						stage.pan_view(movement)
					else:
						stage.position += movement
						_constrain()
				else:
					stage.pan_camera_by_screen_dx(movement.x)
				if phase==BATTLE:
					stage.set_overlay(hud.overlay(self))
		elif phase == BATTLE and hud.mode != "":
			stage.set_overlay(hud.overlay(self))
		queue_redraw()
		return
	if e is InputEventMouseButton:
		if e.button_index != MOUSE_BUTTON_LEFT:
			return
	elif not e is InputEventScreenTouch:
		return
	var id: int = e.index if e is InputEventScreenTouch else -2
	if e.pressed and finger == -1:
		finger = id
		origin = e.position
		pointer = origin
		pressed = hit(origin)
		if tactics.active and (pressed=="ground" or pressed.begins_with("banner/")):
			tactics.aiming = true
			begin_precision("skill")
		else:
			teams.begin(self,pressed)
		drag_started = false
		map_press = pressed=="ground" and not (confirm_reset or _film()) and (
			(phase==BATTLE and not hud.legend) or (phase==PREP and workshop.can_pan(self)))
		if not map_press:
			last_tap = -1000
		if map_press:
			pan_elapsed = PAN_SECONDS
		if phase == BATTLE and hud.mode != "":
			stage.set_overlay(hud.overlay(self))
		queue_redraw()
	elif not e.pressed and finger == id:
		finger = -1
		pointer = e.position
		var action := hit(pointer)
		if tactics.aiming:
			tactics.release(self,e.canceled)
		elif teams.gesture:
			teams.release(self,e.canceled)
		elif not e.canceled and pressed=="floor" and phase==BATTLE:
			activate("floor",pointer)
		elif not e.canceled and not drag_started and action != "blocked" and action == pressed and origin.distance_to(pointer) <= DRAG_THRESHOLD:
			if phase==BATTLE and action=="ground" and not hud.mode and not hud.legend and not confirm_reset and not unit_at(pointer) and not pick_city_slot(pointer):
				var now := Time.get_ticks_msec()
				if now-last_tap<320 and pointer.distance_to(last_point)<30:
					reset_zoom()
					last_tap = -1000
					return
				last_tap = now
				last_point = pointer
			activate(action, pointer)
		pressed = ""
		map_press = false
		drag_started = false
		queue_redraw()


func _choose_route(action: String) -> void:
	if action == "menu":
		route.menu = true
	elif action == "close":
		route.menu = false
	elif action.begins_with("node/"):
		route.select(self, action.get_slice("/",1))
	elif action == "migrate" and route.preview:
		if sync_pending and not checkpoint():
			return
		var choice := run.choose_node(route.preview.node.id)
		if choice.ok:
			# transition journals the new PREP before the skippable visual.
			transition()
			migration_left = MapUI.SECONDS
			sound.play("start")
		else:
			tell(choice.reason)


func activate(action: String, pos: Vector2) -> void:
	if regions.is_empty():
		return
	if action.begins_with("landmark/"):
		action = action.get_slice("/",1)
	if action != "ground":
		sound.play("click")
	if tactics.active and not action.begins_with("skill/"):
		tactics.cancel()
	if action == "save_again":
		if checkpoint():
			message_time = 0
	elif _film():
		_finish_film()
		return
	elif world:
		if world.loadout or action == "loadout":
			world.act(self,action)
		elif action == "embark":
			_depart()
		elif action == "close":
			world = null
		elif action.begins_with("difficulty/"):
			world.difficulty(self,action.get_slice("/",1))
		elif action.begins_with("chapter/"):
			world.selected = action.get_slice("/",1)

	elif confirm_reset:
		if action == "new":
			_depart(replay)
		replay = {}
		confirm_reset = false
	elif action == "home":
		_home()
	elif action in ["continue", "recap"]:
		in_hub = false
		if phase==PREP:
			stage.set_camera_x(_limit(true))
	elif action == "restart":
		confirm_reset = true
	elif action in ["again","depart"]:
		_depart()
	elif action == "retry":
		_depart({},true)
	elif action.begins_with("replay/"):
		var record: Dictionary = profile.d.runs[int(action.get_slice("/",1))]
		if unfinished:
			replay = record
			confirm_reset = true
		else:
			_depart(record)
	elif action == "exit":
		if in_hub or checkpoint():
			get_tree().quit()
	elif action == "mute":
		sound.toggle()
		if not archive_error:
			if has_run:
				save_run()
			else:
				profile.d.muted = sound.muted
				if not profile.save(profile_slot):
					tell("静音设置未保存")
	elif in_hub:
		hub.act(self, action)
	elif phase == Campaign.MAP:
		_choose_route(action)
	elif action.begins_with("rogue/"):
		if rogue.act(self,action):
			checkpoint()
	elif phase in [PREP,BATTLE] and prep.has("field") and action.begins_with("field/"):
		field.act(self,action)
	elif phase==BATTLE and action.begins_with("skill/"):
		tactics.act(self,action)
	elif action.get_slice("/",0) in ["banner","team","portion","join","redirect"] and prep.has("flags"):
		teams.act(self,action)
	elif phase == PREP:
		teams.clear()
		if action=="journey":
			migration_left = MapUI.SECONDS
		elif action=="ground" and workshop.can_pan(self):
			workshop.city.select(pick_city_slot(pos))
		elif action == "start" and prep.barracks.all(func(b): return b.card_id == ""):
			workshop.modal = "empty"
		elif (action == "start" or (action == "force_start" and workshop.modal == "empty")) and run.start_battle():
			transition()
		elif workshop.act(self, action):
			checkpoint()
	elif phase == BATTLE:
		if action not in ["ground","speed"]:
			teams.clear()
		var changed := false
		var sequence: int = battle.d.sequence
		if action == "ground":
			_ground(pos)
		elif action.begins_with("city/"):
			changed = city.act(self, action)
		else:
			if action not in ["speed","mute","help","resume"]:
				inspect({})
				city.close()
			hud.act(self, action, pos)
		if changed or battle.paused or (view.has("supply") and sequence!=battle.d.sequence):
			save_run()
	elif reward.act(self, action):
		if phase in [PREP, Campaign.MAP]:
			transition()
		else:
			checkpoint()
	regions.clear()
	refresh()
	_trace(action)


func blood_tag(p: Vector2) -> void:
	hud._plate(self,Rect2(p-Vector2(36,16),Vector2(72,32)),Color("411421"),Color("af5653"))
	label("血月",p.x,p.y,18,RED,true)


func tell(s: String) -> void:
	message = s
	message_time = 2.1
	queue_redraw()


func _draw() -> void:
	camp_art.requested = false
	_draw_page()
	camp_art.visible = camp_art.requested
	hud.top_plate.visible = phase==BATTLE and not (world or migration_left>0 or in_hub or _film())


func _draw_page() -> void:
	regions.clear()
	minimap.reserve(self)
	_tray_page = _tray_mode()
	if scout_marks:
		if scout_marks.visible and _tray_page!="scout":
			field.points.clear()
		scout_marks.visible = _tray_page=="scout"
		if scout_marks.visible:
			_scout_bounds = stage.visible_world_rect()
			scout_marks.queue_redraw()
	if finale_left>0:
		reward.finale(self)
		return
	if reveal_left>0:
		workshop.reveal_card(self,reveal)
		return
	if recycle_time>0:
		if first_boss:
			ArmyTheme.draw_boss_splash(self,first_boss,Rect2(width/2-192,76,384,216))
			panel(Rect2(width/2-192,247,384,49))
			label(Units.DEFS[first_boss].name+" · 陨落",width/2,271,26,CREAM,true)
		panel(Rect2(width/2-125,621,250,62))
		icon("soul",Vector2(width/2-84,652),42)
		label("回收 +%d   ·   跳过"%run.d.history.back().recycle.received,width/2+23,651,20,ICE)
		regions.skip = Rect2(0,0,width,720)
		return
	if world:
		world.draw(self)
	elif migration_left > 0:
		route.migration(self, 1.0 - migration_left / MapUI.SECONDS)
	elif in_hub:
		hub.draw(self)
	elif phase == Campaign.MAP:
		route.draw(self)
	elif phase == PREP:
		workshop.draw(self)
		if prep.has("field"):
			if field.aim:
				hud.field_ui.draw_aim(self)
		else:
			teams.draw(self)
	elif phase == BATTLE:
		hud.draw(self)
		if not view.has("field"):
			teams.draw(self)
		tactics.draw(self)
	else:
		reward.draw(self)
	if sync_pending and phase in [Campaign.MAP, PREP] and not archive_error:
		dialog(448, 214)
		label("远征进度未保存",width/2,321,24,RED,true)
		button("save_again",Rect2(width/2-126,375,252,58),"重试保存","gold",22)
	if confirm_reset:
		dialog(590, 266)
		label("将覆盖 · "+wave_position(run.d.wave),width/2,297,23,RED,true)
		if replay.get("difficulty","normal") == "blood_moon":
			blood_tag(Vector2(width/2+209,297))
		var id: String = replay.starter_id if replay else profile.d.selected_starter
		var lord_id: String = RogueUI.lord(replay) if replay else profile.d.selected_lord
		label("%s  ·  %s  ·  "%[RogueUI.Lords.DEFS[lord_id].name,Starters.DEF[id].name] +
			("种子 %d"%replay.seed if replay else "新种子"), width/2, 348, 20)
		button("cancel", Rect2(width/2-235,386,212,58), "取消")
		button("new", Rect2(width/2+23,386,212,58), "同种子再战" if replay else "开始新局", "gold")
	if message_time > 0 and not (phase == BATTLE and hud.mode == "summon" and pick(pointer) >= 0):
		var y := 546 if phase == BATTLE and not hud.menu else 95
		if phase == BATTLE and hud.lane>=0:
			y = 155
		var span := 436.0
		if phase==BATTLE and continuous_field() and not hud.menu:
			# Keep the squad controls and the cost of a change in production visible.
			y = 132 if hud.enrage_left>0 else 74
			span = minf(width-60 if command_rules() else span,SANS.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+46)
		panel(Rect2((width-span)/2,y,span,44),INK,GOLD)
		label(message,width/2,y+22,18,GOLD)
	minimap.sync(self)


func label(s: String, x: float, y: float, size := 18, color := CREAM, title := false, left := false) -> void:
	draw_label_on(self,s,x,y,size,color,title,left)


func draw_label_on(canvas: CanvasItem,s: String,x: float,y: float,size: int,color: Color,title := false,left := false) -> void:
	var font: Font = SERIF if title else SANS
	var offset := 0.0 if left else font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5
	var baseline := (font.get_ascent(size) - font.get_descent(size)) * 0.5
	canvas.draw_string(font, Vector2(roundf(x - offset), roundf(y + baseline)), s,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func panel(r: Rect2, fill := PANEL, border := EDGE, stitched := false) -> void:
	ArmyTheme.thin_plate(self,r,fill,border,10 if stitched else 7)


func diamond(p: Vector2, radius: float, color: Color, canvas: CanvasItem = self) -> void:
	Ink.fill(canvas, PackedVector2Array([p + Vector2.UP * radius, p + Vector2.RIGHT * radius,
		p + Vector2.DOWN * radius, p + Vector2.LEFT * radius]), color)


func button(key: String, r: Rect2, s: String, style := "", size := 18) -> void:
	if style!="off":
		regions[key] = r
	var variant: String = {"gold":"primary","green":"ice","":"thin"}.get(style,style)
	ArmyTheme.btn(self,r,s,SERIF if variant=="primary" else SANS,variant,size,r.has_point(pointer))


func resources(left: float,y: float) -> void:
	icon("shield",Vector2(left+18,y),41)
	label("%d / %d"%[prep.gate_hp,C.GATE_HP],left+101,y,20)
	icon("gold",Vector2(left+202,y),40)
	label(str(prep.gold),left+252,y,21,GOLD)
	icon("soul",Vector2(left+313,y),40)
	label("%d / %d"%[prep.mana,prep.mana_cap],left+388,y,20,ICE)


func shade_foot() -> void:
	draw_primitive([Vector2(0,470),Vector2(width,470),Vector2(width,720),Vector2(0,720)],
		[Color("07132300"),Color("07132300"),Color("050e1bf5"),Color("050e1bf5")],[])


func icon(key: String,p: Vector2,span: float) -> void:
	var box := Rect2(p-Vector2.ONE*span/2,Vector2.ONE*span)
	if key=="tower":
		ArmyTheme.draw_building_wc(self,"gate",box)
	elif key=="bone_marrow":
		ArmyTheme.draw_organ_wc(self,key,box)
	else:
		ArmyTheme.draw_resource_wc(self,key,box)


func glow(p: Vector2, span: float, color: Color) -> void:
	draw_texture_rect(HALO, Rect2(p - Vector2.ONE * span / 2, Vector2.ONE * span), false, color)


func face(card: Dictionary, x: float, y: float, w: float, choices := {}) -> void:
	portrait(card,Rect2(x-w/2,y-w*.56,w,w*1.12),false,[],0.0,choices)


func variant_options(kind: String, organs: Array) -> Array:
	if actors_script.has_method("available_variants"):
		return actors_script.call("available_variants",kind,organs)
	return []


func creation_variants(kind: String, organs: Array) -> Dictionary:
	if not visual_variants:
		return {}
	var choices = visual_variants.get(Profile.creation_key(kind,organs))
	return choices if choices is Dictionary else {}


func portrait(card: Dictionary,box: Rect2,live := false,highlight_organs := [],
		highlight_strength := 0.0,override_variants := {},attack_pulse := 0.0) -> void:
	var kind: String = card.kind
	var organs: Array = card.get("organs",[])
	var choices := override_variants if override_variants else creation_variants(kind,organs)
	if choices and actors_script.has_method("available_variants"):
		if live:
			actors_script.call("draw_live_preview",self,kind,organs,box,visual_time,attack_pulse,highlight_organs,highlight_strength,choices)
		else:
			actors_script.call("draw_portrait",self,kind,organs,box,false,false,choices)
	elif live:
		Actors.draw_live_preview(self,kind,organs,box,visual_time,attack_pulse,highlight_organs,highlight_strength)
	else:
		Actors.draw_portrait(self,kind,organs,box)


func dialog(w: float, h: float) -> void:
	regions.clear()
	draw_rect(Rect2(0,0,width,720), Color("020611a8"))
	panel(Rect2(width/2-w/2,360-h/2,w,h), Color("0c1420f2"), EDGE, true)


func menu() -> void:
	dialog(442,480)
	label("雾谷远征", width/2, 175, 32, GOLD, true)
	for i in 5:
		button(["close","home","mute","exit","restart"][i], Rect2(width/2-160,222+i*70,320,54),
			["继续","返回主城","开声" if sound.muted else "静音","保存退出","重开本局"][i], "gold" if i == 0 else "")


func sigil(p: Vector2, radius: float, tint: Color) -> void:
	draw_arc(p,radius,0,TAU,88,Color(tint,.35),1.0,true)


func _draw_organ_badge(canvas, organ_id: String, rect: Rect2, silhouette := false) -> void:
	ArmyTheme.draw_organ_wc(canvas, organ_id, rect, silhouette)
