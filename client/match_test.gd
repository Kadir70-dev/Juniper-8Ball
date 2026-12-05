extends SceneTree
func _initialize():
	call_deferred("run")
func capture(name):
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://"+name+".png")

func run():
	var game=load("res://Table.tscn").instantiate()
	root.add_child(game)
	game.sound=false
	game.help=false
	# Pin the aim noise: earlier scenes can leave another computer level saved, and _ready randomizes the generator.
	game.level=4
	game.rng.seed=20261206
	game.set_physics_process(false)
	var trace=FileAccess.open("user://match.tsv",FileAccess.WRITE)
	trace.store_line("shot\tshooter\tfirst\tpotted\truling")
	await capture("opening")
	for j in 350:
		var shooter=game.turn
		game.auto_shot()
		if not game.running:
			push_error("Shot rejected")
			quit(1)
			return
		var ticks=0
		while game.running and ticks<3600:
			game._physics_process(1.0/120)
			ticks+=1
			if j==0 and ticks==70: await capture("break")
		if game.running:
			push_error("Shot did not settle")
			quit(1)
			return
		trace.store_line("%d\t%d\t%d\t%s\t%s"%[j+1,shooter+1,game.read(4),game.pots,game.note])
		if game.winner>=0:
			print("Rack completed from break in ",j+1," shots. ",game.note)
			await capture("result")
			trace.close()
			quit()
			return
	push_error("Rack did not finish")
	quit(1)
