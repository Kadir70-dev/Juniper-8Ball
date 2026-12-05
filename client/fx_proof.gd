extends SceneTree
# Renders the table with sound off and saves screenshots of the feedback moments (break, pot, foul, turn banner, win) to the
# directory in JUNIPER_SHOTS. Needs a display (scripts/ux-proof.sh runs it under Xvfb).
var out=""
var saved: Dictionary = {}
func _initialize():
	call_deferred("run")
func snap(game,name:String,after:int=2):
	if saved.has(name): return
	saved[name]=true
	for i in after:
		game.fx.update(1.0/60)
		game.queue_redraw()
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out,name])
func run():
	out=OS.get_environment("JUNIPER_SHOTS")
	DirAccess.make_dir_recursive_absolute(out)
	var game=load("res://Table.tscn").instantiate()
	root.add_child(game)
	game.screen="table"
	game.help=false
	game.sound=false
	game.set_physics_process(false)
	game.rng.seed=4
	game.cpu=true
	game.level=3
	await process_frame
	await snap(game,"1_table",1)
	for j in 120:
		game.auto_shot()
		var ticks=0
		var potted=0
		while game.running and ticks<3600:
			game._physics_process(1.0/120)
			ticks+=1
			game.fx.update(1.0/120)
			if j==0 and ticks==14: await snap(game,"2_break_strike",0)
			if j==0 and ticks==60: await snap(game,"3_break_scatter",0)
			if game.pots.size()>potted:
				potted=game.pots.size()
				if potted>=2: await snap(game,"4_pot_streak",3)
				else: await snap(game,"4a_pot",3)
		await process_frame
		if game.fx.texts.any(func(x): return x["s"]==game.T("fx_foul")): await snap(game,"5_foul",4)
		if game.fx.turn_age<0.2: await snap(game,"6_turn_banner",14)
		if game.winner>=0:
			await snap(game,"7_win",2)
			break
	print("UX proof screenshots: ",saved.keys())
	quit()
