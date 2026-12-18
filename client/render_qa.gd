extends SceneTree
# Desktop visual QA: actual viewport pixels and rendered-frame timings, not headless simulation.
var output=""
var failures=0
var game
func _initialize():
	call_deferred("run")

func expect(ok:bool,msg:String):
	if not ok:
		failures+=1
		push_error(msg)

func snapshot(name:String):
	for j in 4:
		game.queue_redraw()
		await process_frame
	await RenderingServer.frame_post_draw
	var tex=root.get_texture()
	var im=tex.get_image()
	if im==null or im.is_empty():
		expect(false,"No rendered pixels for "+name)
		return
	expect(im.save_png(output+"/"+name+".png")==OK,"Cannot write PNG "+name)
	print("QA_SCREEN ",name," ",im.get_size())

func click(local:Vector2):
	# Events traverse the normal viewport input path, including the expanded-canvas offset.
	var point=game.get_global_transform_with_canvas()*local
	for pressed in [true,false]:
		var e=InputEventMouseButton.new()
		e.position=point
		e.global_position=point
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=pressed
		root.push_input(e,true)
		await process_frame

func perf(label:String, seconds:float):
	var samples:Array[float]=[]
	var ends_at=Time.get_ticks_usec()+int(seconds*1000000)
	var prev=Time.get_ticks_usec()
	while Time.get_ticks_usec()<ends_at:
		game.queue_redraw()
		await RenderingServer.frame_post_draw
		var now=Time.get_ticks_usec()
		samples.append((now-prev)/1000.0)
		prev=now
	if samples.is_empty():
		expect(false,"No rendered frames")
		return {}
	samples.sort()
	var total=0.0
	for v in samples: total+=v
	var row={"phase":label,"frames":samples.size(),"fps":1000.0*samples.size()/total,"p50_ms":samples[int((samples.size()-1)*.50)],"p95_ms":samples[int((samples.size()-1)*.95)],"p99_ms":samples[int((samples.size()-1)*.99)]}
	print("QA_PERF ",JSON.stringify(row))
	return row

func run():
	if DisplayServer.get_name()=="headless":
		push_error("Render QA requires a real display; refusing dummy renderer")
		quit(2)
		return
	output=OS.get_environment("JUNIPER_SHOTS")
	if output.is_empty(): output=ProjectSettings.globalize_path("user://render-qa")
	DirAccess.make_dir_recursive_absolute(output)
	game=load("res://Table.tscn").instantiate()
	root.add_child(game)
	game.sound=false
	game.help=false
	game.profile.reset()
	game.profile.d["tutorial_done"]=true
	game.profile.d["xp"]=250
	game.profile.d["coins"]=1250
	game.set_lang("en")
	game.screen="home"
	await snapshot("home_en")
	var result:Array=[]
	result.append(await perf("home",3.0))
	for lang in ["ar","hi","bn","ur"]:
		game.set_lang(lang)
		await snapshot("home_"+lang)
	game.set_lang("en")
	await click(Vector2(180,187))
	expect(game.screen=="venues","Play click did not open venues")
	await snapshot("venues")
	for screen in ["profile","shop","settings","missions","leaders","friends"]:
		game.screen=screen
		await snapshot(screen)
	game.menu.tab="cloth"
	game.screen="shop"
	await snapshot("shop_tables")
	game.screen="home"
	await snapshot("home_return")
	await click(Vector2(400,380))
	expect(game.screen=="table" and not game.cpu,"Two players click did not start a local match")
	game.help=false
	game.coach=-1
	await snapshot("match_8ball")
	result.append(await perf("aim_idle",3.0))
	await click(Vector2(850,635))
	expect(game.running or game.shots>0,"Shoot click did not strike")
	await snapshot("break")
	result.append(await perf("live_break",5.0))
	game.start_match("two","",9)
	game.help=false
	game.coach=-1
	await snapshot("match_9ball")
	# Rules / practice help overlay, tournament bracket, and a finished rack.
	game.menu.open_rules()
	await process_frame
	await snapshot("rules_practice")
	game.profile.d["coins"]=5000
	game.start_match("tour")
	await snapshot("tournament_bracket")
	game.screen="bracket"
	await snapshot("tournament_bracket_screen")
	# Potted-ball trays: play computer-chosen shots until both players have potted something.
	game.start_match("two","",8)
	game.help=false
	game.coach=-1
	game.rng.seed=20261218
	for shot in 60:
		if not game.potted[0].is_empty() and not game.potted[1].is_empty(): break
		game.auto_shot()
		var frames=0
		while game.running and frames<1800:
			await process_frame
			frames+=1
	expect(not game.potted[0].is_empty() or not game.potted[1].is_empty(),"No potted balls reached the player cards")
	await snapshot("potted_trays")
	game.winner=0
	game.note="Player 1 wins the rack"
	await snapshot("rack_won_overlay")
	game.winner=-1
	var f=FileAccess.open(output+"/frame-times.json",FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"backend":RenderingServer.get_video_adapter_name(),"display":DisplayServer.get_name(),"viewport":str(root.get_visible_rect().size),"samples":result,"failures":failures},"  "))
		f.close()
	else: expect(false,"Cannot save frame-times.json")
	print("Render QA failures: ",failures)
	game.free()
	await process_frame
	quit(1 if failures else 0)
