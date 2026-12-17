extends Node
# Debug-only instrumentation; activated by a flag written by adb run-as on a test device.
# Real touch events are sent by the host, not by this probe.
var game
var samples:Array[float]=[]
var phase=""
var elapsed=0.0
var previous=0
var began=false
var phases:Dictionary={}
var shot_due=-1.0
var shot_name=""
func _init(g):
	game=g
func _ready():
	game.profile.d["tutorial_done"]=true
	game.help=false
	game.coach=-1
	game.set_lang("en")
	game.screen="home"
	game.queue_redraw()
	print("DEVICE_QA READY ",get_viewport().get_visible_rect().size," ",DisplayServer.window_get_size())
	previous=Time.get_ticks_usec()
func _process(_delta):
	var now=Time.get_ticks_usec()
	var ms=(now-previous)/1000.0
	previous=now
	var next_phase=game.screen if game.screen!="table" else ("break" if game.running else "table")
	if next_phase!=phase:
		if not phase.is_empty(): report()
		phase=next_phase
		shot_due=Time.get_ticks_msec()+2500.0
		shot_name=phase if game.game_type==8 else phase+"9"
		samples.clear()
		elapsed=0.0
		print("DEVICE_QA PHASE ",phase," GAME ",game.game_type)
	if ms>0 and ms<1000:
		samples.append(ms)
		elapsed+=ms
	if elapsed>=3000:
		report()
		samples.clear()
		elapsed=0.0
	if shot_due>0 and Time.get_ticks_msec()>=shot_due:
		shot_due=-1.0
		capture(shot_name)
	if game.shots>0 and not began:
		began=true
		print("DEVICE_QA SHOT_ACCEPTED ",game.shots," GAME ",game.game_type)
func report():
	if samples.size()<10: return
	samples.sort()
	var total=0.0
	for ms in samples: total+=ms
	var row={"phase":phase,"frames":samples.size(),"fps":1000.0*samples.size()/total,"p50_ms":samples[int((samples.size()-1)*.50)],"p95_ms":samples[int((samples.size()-1)*.95)]}
	phases[phase]=row
	print("DEVICE_QA PERF ",JSON.stringify(row))
	var f=FileAccess.open("user://device_qa.json",FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(phases,"  "))
		f.close()
# In-app frame grab: independent of the emulator's screencap, which can return a blank GL surface.
func capture(tag):
	var img=get_viewport().get_texture().get_image()
	if img==null: return
	img.save_png("user://qa_%s.png"%tag)
	print("DEVICE_QA CAPTURE ",tag," ",img.get_size())
