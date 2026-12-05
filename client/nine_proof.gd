extends SceneTree
# Renders the venue screen with the 9-ball buttons and a 9-ball rack (before the break and mid-rack) to JUNIPER_SHOTS.
func _initialize():
	call_deferred("run")
func snap(name:String):
	for i in 3:
		for c in root.get_children(): c.queue_redraw()
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("JUNIPER_SHOTS"),name])
func run():
	DirAccess.make_dir_recursive_absolute(OS.get_environment("JUNIPER_SHOTS"))
	var game=load("res://Table.tscn").instantiate()
	root.add_child(game)
	game.sound=false
	game.help=false
	game.set_physics_process(false)
	game.profile.reset()
	game.profile.d["tutorial_done"]=true
	game.set_lang("en")
	game.screen="venues"
	await snap("nine_venues")
	game.start_match("cpu","",9)
	game.coach=-1
	await snap("nine_rack")
	game.level=4
	game.rng.seed=99
	for j in 3:
		game.choose_shot()
		game.shoot()
		while game.running: game._physics_process(1.0/120)
		if game.hand: game.choose_shot()
		if game.winner>=0: break
	await snap("nine_midrack")
	game.set_lang("ar")
	await snap("nine_midrack_ar")
	quit()
