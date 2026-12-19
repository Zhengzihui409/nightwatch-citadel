extends Node
## Immutable PCM is shared by scenes. Each cue owns a short rotation of
## players, independent of the four stereo beds and the simulation RNG.
const FX = preload("res://army/view/army_fx.gd")
const RATE := 22000
const LOOP_RATE := 16000
const LOOP_SECONDS := 6
const NOTES := {
	"relic":[659.26,0.84], "enrage":[85.0,1.65], "build":[164.81,0.36],
	"boss":[61.74,1.1], "click":[630.0,0.075], "forge":[440.0,0.58],
	"start":[196.0,0.42], "hit":[96.0,0.11], "summon":[784.0,0.30],
	"gate":[73.0,0.36], "win":[523.25,1.26], "lose":[98.0,1.34],
	"arrow":[1100.0,0.19], "bone":[305.0,0.22], "slam":[53.0,0.68],
	"raid":[110.0,1.45], "wood":[230.0,0.14], "danger":[293.66,0.55],
	"heavy_hit":[62.,.39], "web_snap":[315.,.23], "frost_shatter":[1350.,.52],
	"venom_hiss":[670.,.41], "shield_clang":[510.,.55], "altar_chime":[880.,1.15],
	"boss_howl":[72.,1.52], "command_select":[1175.,.087], "command_move":[784.,.145],
	"command_focus":[988.,.19], "rally_horn":[293.66,.48]
}
const TRACKS := ["hearth","valley","drums","brass"]
const CRITICAL := ["danger","gate","boss","slam","enrage","boss_howl"]
static var _clips := {}
var muted := false:
	set(value):
		muted = value
		if muted:
			_last.clear()
			_hold = 0.
			_skirmish = 0.
			for pool in _pools.values():
				for player in pool:
					player.stop()
			for id in loops:
				loops[id].stop()
				loops[id].volume_db = -80
				gains[id] = 0.0
var voices := {}
var loops := {}
var gains := {}
var _duck := 1.0
var _hold := 0.0
var _pause_gain := 1.0
var _kinds := {}
var _pools := {}
var _next := {}
var _last := {}
var _pitch := RandomNumberGenerator.new()
var _skirmish := 0.


static func _synth(key: String, loop: bool) -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	var hz := LOOP_RATE if loop else RATE
	clip.mix_rate = hz
	var frames := hz*LOOP_SECONDS if loop else roundi(hz*NOTES[key][1])
	var frequency: float = 0.0 if loop else NOTES[key][0]
	var pcm := PackedByteArray()
	clip.stereo = loop
	pcm.resize(frames*(4 if loop else 2))
	var random := RandomNumberGenerator.new()
	random.seed = key.hash()
	var low := 0.0
	var body := 0.0
	var air := 0.0
	for i in frames:
		var t := i/float(hz)
		var white := random.randf_range(-1,1)
		low += (white-low)*0.055
		body += (low-body)*0.14
		var phase := t*TAU*frequency
		var value := 0.0
		var side := 0.
		var beat := fmod(t,0.75)
		match key:
			"hearth":
				var wheel := fmod(t+.52,3.)
				var crack := exp(-79.*fmod(t+.035,.375))+.56*exp(-128.*fmod(t+.22,.5))
				value = body*(1.34+.41*sin(t*TAU/3.))+low*.31+white*.24*crack
				value += sin(749.*wheel+5.*sin(61.*wheel))*exp(-8.*wheel)*.105
				value += sin(wheel*367.)*exp(-17.*fmod(wheel,.33))*.065
				side = .16*white*crack*sin(t*17.)+.39*air
			"valley":
				var gust := sin(t*TAU/6.+.67*sin(t*TAU/3.))
				value = body*(1.25+.64*gust)+low*.19
				value += sin(beat*TAU*71.+2.*sin(beat*23.))*exp(-9.*beat)*.18
				value += .052*sin(t*TAU*146.5+gust*3.)*(1.+gust)
				side = air*(.63-.3*gust)+body*.32*gust
			"drums":
				var kick := fmod(t,.5)
				var stick := fmod(t+.125,.375)
				value = sin(TAU*(52.*kick+1.5*(1.-exp(-30.*kick))))*exp(-9.*kick)*.61
				value += (body+.14*white+sin(beat*TAU*104.)*.19)*exp(-22.*beat)
				value += (low+.21*white)*exp(-57.*stick)
				side = sin(t*TAU)*(body+.09*white)*exp(-17.*stick)
			"brass":
				var horn := t*TAU*73.5+.16*sin(TAU*t*2.)
				var swell := .15*(1.-cos(t*TAU/3.))
				value = (sin(horn)+.44*sin(2.*horn)+.26*sin(3.*horn)+.12*sin(5.*horn))*swell
				value += sin(t*TAU*46.)*exp(-12.*beat)*.36
				side = sin(t*TAU*110.+.3*sin(4.*t))*swell*.54
			"raid":
				var note := phase + maxf(0,t-.37)*frequency*TAU*.5
				value = (.41*sin(note)+.25*sin(note*2)+.14*sin(note*3))*minf(1,absf(t-.37)*30)
			"heavy_hit":
				var thud := phase+10.*(1.-exp(-45.*t))
				value = .73*sin(thud)+.22*sin(1.54*thud)+.34*low
				value += (.42*white+.25*sin(t*13230.))*(exp(-85.*t)+exp(-95.*absf(t-.041)))
			"web_snap":
				value = .48*sin(phase+21.*(1.-exp(-57.*t)))+.21*sin(phase*2.13+4.*sin(47.*t))
				value += .31*white*exp(-97.*t)
			"frost_shatter":
				var ice := .31*sin(phase)+.17*sin(phase*1.43)+.15*sin(phase*2.18)
				value = ice*(.67+.28*sin(87.*t))+.26*white*exp(-27.*t)
				value += .26*sin(phase*2.67)*exp(-19.*absf(t-.083))
			"venom_hiss":
				value = (white-low)*(.33+.18*sin(53.*t))+.23*sin(phase*exp(-2.6*t)+low*4.)
			"shield_clang":
				value = .37*sin(phase)+.23*sin(phase*2.71)+.17*sin(phase*4.09)
				value += (.32*white+.34*sin(phase*.36))*exp(-49.*t)
			"altar_chime":
				value = .34*sin(phase)+.19*sin(phase*1.502)+.11*sin(phase*2.008)
				value *= (1.-exp(-64.*t))*(.77+.23*cos(t*12.))
			"boss_howl":
				var howl := phase+29.*(1.-cos(t*3.9))+1.2*sin(t*29.)
				value = (.54*sin(howl)+.27*sin(2.*howl)+.2*sin(3.02*howl)+.59*body)*minf(1.,t*8.)
			"command_select":
				value = .39*sin(phase)+.14*sin(phase*2.)+.12*white*exp(-118.*t)
			"command_move":
				value = .43*sin(phase)+.37*sin(phase*1.5)*smoothstep(.018,.031,t)
			"command_focus":
				value = .35*sin(phase+10.*(1.-exp(-60.*t)))+.29*sin(phase*.75)+.14*white*exp(-45.*t)
			"rally_horn":
				var horn := phase+maxf(0.,t-.105)*TAU*frequency*.5
				value = (.44*sin(horn)+.26*sin(2.*horn)+.17*sin(3.*horn))*minf(1.,45.*absf(t-.105))
			"arrow":
				value = (white-low)*0.3*sin(t*19)+0.11*sin(phase-t*t*12500)
			"slam","boss","gate","hit","enrage":
				value = 0.64*sin(phase+6*(1-exp(-25*t)))+0.31*low+0.16*white*exp(-40*t)
			"click","wood","bone","build":
				value = 0.31*sin(phase)+0.26*sin(phase*1.64)+white*0.21*exp(-39*t)
				if key in ["build","bone"]:
					value += sin(phase*5.7)*0.19+white*0.18*exp(-45*absf(t-0.056))
			"forge":
				value = sin(phase*2.1)*0.3+sin(phase*3.05)*0.09+white*0.19*exp(-40*fmod(t,0.13))
			"lose":
				value = 0.45*sin(phase+sin(11*t))+0.17*sin(phase*2)+0.18*sin(phase*1.5)
			_:
				value = 0.44*sin(phase)+0.21*sin(phase*1.5)+0.16*sin(phase*2.01)
				if key == "win":
					value += 0.19*sin(phase*1.25)
		if loop:
			air += (random.randf_range(-1.,1.)-air)*.043
			var gain := 15400.*minf(1.,minf(i,frames-1-i)/(hz*.014))
			pcm.encode_s16(i*4,roundi((value+side)*gain))
			pcm.encode_s16(i*4+2,roundi((value-side)*gain))
		else:
			var env := minf(t*340.,1.)*pow(1.-i/float(frames),2.3)
			pcm.encode_s16(i*2,clampi(roundi(value*env*15400),-32767,32767))
	if loop:
		# The native WAV interpolator can read the next sample at the wrap.
		# Keep a full interpolation window past the audible six-second loop.
		pcm.append_array(pcm.slice(0,32))
	clip.data = pcm
	if loop:
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clip.loop_end = frames
	return clip


func _ready() -> void:
	for id in NOTES.keys()+TRACKS:
		var loop: bool = id in TRACKS
		if not _clips.has(id):
			_clips[id] = _synth(id,loop)
		var count := 1 if loop else (3 if id in ["hit","heavy_hit","arrow","bone","shield_clang"] else 2)
		for i in count:
			var player := AudioStreamPlayer.new()
			player.stream = _clips[id]
			add_child(player)
			if loop:
				loops[id] = player
				player.volume_db = -80
				gains[id] = 0.
			else:
				if i==0:
					_pools[id] = []
					_next[id] = 0
					voices[id] = player
				_pools[id].append(player)
				player.volume_db = -3. if id in CRITICAL else (-10. if count==3 else -6.)


func _exit_tree() -> void:
	for player in get_children():
		player.stop()
		player.stream = null
	voices.clear()
	_pools.clear()
	_next.clear()
	_last.clear()
	loops.clear()
	gains.clear()
	_kinds.clear()


func toggle() -> void:
	muted = not muted


func restore(units: Array) -> void:
	# Restored actors may never emit another spawn. Recover timbres silently.
	_kinds.clear()
	_skirmish = 0.
	for row in units:
		_kinds[row.uid] = row.kind


func play(key: String) -> void:
	if muted or not _pools.has(key):
		return
	var now := Time.get_ticks_usec()
	var interval := 45000 if key.begins_with("command_") else (60000 if key in ["hit","arrow","heavy_hit"] else 80000)
	if now-_last.get(key,-interval)<interval:
		return
	_last[key] = now
	if key in CRITICAL:
		_hold = .48
	var pool: Array = _pools[key]
	var index: int = _next[key]
	var player: AudioStreamPlayer = pool[index]
	_next[key] = (index+1)%pool.size()
	voices[key] = player
	player.pitch_scale = _pitch.randf_range(.93,1.07)
	player.play()


func consume(events: Array) -> void:
	for event in events:
		var id: int = event.get("uid",-1)
		match event.type:
			"spawn":
				_kinds[id] = event.kind
				if event.get("is_boss",false):
					play("boss_howl")
			"gate_hit","camp_hit": play("gate")
			"hit","post_hit":
				var kind: String = _kinds.get(id,event.get("kind",""))
				var heavy := kind in FX.HEAVIES or kind.begins_with("boss_") or int(event.get("amount",0))>=40
				play("heavy_hit" if heavy else ("arrow" if kind=="archer" else "hit"))
				if not muted:
					_skirmish = minf(1.,_skirmish+.16)
			"summon_land": play("summon")
			"web_root": play("web_snap")
			"frost_apply": play("frost_shatter")
			"poison_apply": play("venom_hiss")
			"plate_block": play("shield_clang")
			"altar_pulse": play("altar_chime")
			"raid_warning": play("raid")
			"wolf_ready": play("danger")
			"lord_skill": play("raid" if event.lord=="harbinger" else "relic")
			"boss_warning": play("boss")
			"boss_enrage": play("enrage")
			"volatile_blast","boss_slam": play("slam")
			"city_build","city_upgrade","city_repair": play("build")
			"barrack_assign","barrack_switch": play("wood")
			"kill","despawn","recycle":
				_kinds.erase(id)
				if event.type == "kill":
					play("bone")
			"wave_end": restore([])


func update_ambience(delta: float, context: Dictionary) -> void:
	if muted or loops.is_empty():
		return
	var dt := maxf(delta,0)
	var phase := str(context.get("phase","BATTLE")).to_upper()
	var battle := phase == "BATTLE"
	var city := clampf(context.get("city_ratio",0.0 if battle else 1.0),0,1)
	if phase == "HUB" or context.get("in_workshop",false):
		city = 1
	var force := clampf(context.get("intensity",0.0),0,1)
	var boss := float(context.get("boss_active",false) and battle)
	# Actual contact, rather than the number of waiting units, starts the drums.
	var clash := smoothstep(.25,.9,_skirmish)*(.24+.18*force) if battle else 0.
	_skirmish = move_toward(_skirmish,0.,dt*.54)
	var target := [.51*city,(1.-city)*(.26+.21*force if battle else .16),
		maxf(clash,boss*.46)*(1.-.55*city),boss*(.55 if context.get("boss_enraged",false) else .23)]
	var danger: bool = bool(context.get("danger",false)) or _hold > 0
	_hold = maxf(0,_hold-dt)
	_duck = lerpf(_duck,0.65 if danger else 1.0,1-exp(-dt*(22 if danger else 3.4)))
	_pause_gain = lerpf(_pause_gain,0.26 if context.get("paused",false) else 1.0,1-exp(-dt*6))
	for i in TRACKS.size():
		var id: String = TRACKS[i]
		var player: AudioStreamPlayer = loops[id]
		var gain: float = lerpf(gains[id],target[i],1-exp(-dt*3.1))
		gains[id] = gain
		var level := gain*_duck*_pause_gain
		player.volume_db = linear_to_db(maxf(level,0.0001))
		if level > 0.0001 and not player.playing:
			player.play()
		elif level <= 0.0001 and player.playing:
			player.stop()
