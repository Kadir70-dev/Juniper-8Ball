extends Node
# Sound effects and haptics. The WAV files in res://audio are written by scripts/audio/make_sfx.py. They are read as raw files
# (not imported resources) so tests and exports need no import step. Mute with `enabled`.
const VOICES = 10
var enabled = true
var haptics = true
var master_db = 0.0   # master volume offset in dB (settings)
var streams = {}
var players: Array = []
var next_voice = 0
var rng = RandomNumberGenerator.new()
var last_at = {}
var counts = {}   # how many times each sound was started (tests)

func _init():
	rng.seed = 7
	for i in VOICES:
		var p=AudioStreamPlayer.new()
		players.append(p)
		add_child(p)

static func load_wav(path:String) -> AudioStreamWAV:
	var f=FileAccess.open(path,FileAccess.READ)
	if f==null: return null
	var b=f.get_buffer(f.get_length())
	if b.size()<45 or b.slice(0,4).get_string_from_ascii()!="RIFF": return null
	var rate=b.decode_u32(24)
	var pos=12
	while pos+8<=b.size():
		var id=b.slice(pos,pos+4).get_string_from_ascii()
		var size=b.decode_u32(pos+4)
		if id=="data":
			var w=AudioStreamWAV.new()
			w.format=AudioStreamWAV.FORMAT_16_BITS
			w.mix_rate=rate
			w.stereo=false
			w.data=b.slice(pos+8,pos+8+size)
			return w
		pos+=8+size+(size&1)
	return null

func stream(name:String) -> AudioStreamWAV:
	if not streams.has(name): streams[name]=load_wav("res://audio/%s.wav"%name)
	return streams[name]

func preload_all():
	for n in ["hit_a","hit_b","hit_c","cushion_a","cushion_b","pocket","cue_soft","cue_mid","cue_hard","break","ui_tap","ui_on","ui_off",
			"tick","turn","foul","place","joined","win","lose","pot_0","pot_1","pot_2","pot_3","pot_4","pot_5"]:
		stream(n)

# Plays a named sound at a volume in dB and a pitch ratio; a sound is not repeated within `gap` seconds (a rack of balls
# touching in one frame is one crack, not forty).
func play(name:String,db:float=0.0,pitch:float=1.0,gap:float=0.0) -> bool:
	if not enabled: return false
	var now=Time.get_ticks_msec()/1000.0
	if gap>0 and last_at.get(name,-9.0)+gap>now: return false
	var s=stream(name)
	if s==null: return false
	last_at[name]=now
	counts[name]=counts.get(name,0)+1
	var p:AudioStreamPlayer=players[next_voice]
	next_voice=(next_voice+1)%VOICES
	p.stream=s
	p.volume_db=db+master_db
	p.pitch_scale=pitch
	p.play()
	return true

func vary(names:Array) -> String:
	return names[rng.randi_range(0,names.size()-1)]

# Impact strength is the velocity change in px/s (0..~2500). Louder and a little brighter for harder hits.
func ball_hit(strength:float):
	var k=clampf(strength/1800.0,0.0,1.0)
	play(vary(["hit_a","hit_b","hit_c"]),lerpf(-20.0,-2.0,pow(k,0.6)),rng.randf_range(0.95,1.06)+0.08*k,0.012)

func cushion(strength:float):
	var k=clampf(strength/1500.0,0.0,1.0)
	play(vary(["cushion_a","cushion_b"]),lerpf(-24.0,-5.0,pow(k,0.6)),rng.randf_range(0.94,1.05),0.02)
	if k>0.5: buzz(10)

func cue(power:float,is_break:bool=false):
	if is_break:
		play("break",-1.0)
		buzz(40)
	else:
		play("cue_soft" if power<0.4 else ("cue_mid" if power<0.75 else "cue_hard"),lerpf(-12.0,-3.0,power),rng.randf_range(0.97,1.03))
		buzz(int(8+22*power))

# A pot: the pocket drop, then a chime that climbs a pentatonic step for every ball in the same run (the dopamine ladder).
func pot(streak:int):
	play("pocket",-5.0,rng.randf_range(0.96,1.04),0.04)
	play("pot_%d"%clampi(streak,0,5),-10.0+minf(streak,5)*0.8,1.0)
	buzz(30+10*mini(streak,3))

func foul():
	play("foul",-6.0)
	buzz(70)

func turn_change(mine:bool=true):
	play("turn",-13.0 if mine else -19.0)

func win(mine:bool=true):
	play("win" if mine else "lose",-4.0)
	buzz(120)

func ui(kind:String="tap"):
	match kind:
		"on": play("ui_on",-10.0)
		"off": play("ui_off",-10.0)
		"tick": play("tick",-16.0,rng.randf_range(0.95,1.08),0.03)
		_: play("ui_tap",-12.0,rng.randf_range(0.97,1.04),0.03)

func buzz(ms:int):
	if haptics and enabled and OS.has_feature("android"): Input.vibrate_handheld(ms)
