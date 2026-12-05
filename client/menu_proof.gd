extends SceneTree
# Renders the home, venue, profile and shop screens (and a venue match with the shot clock) to PNGs in JUNIPER_SHOTS.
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
	game.profile.reset()
	game.profile.d["xp"]=50*5
	game.profile.d["coins"]=1250
	game.profile.d["wins"]=7
	game.profile.d["played"]=11
	game.profile.d["losses"]=4
	game.profile.d["streak"]=2
	game.profile.d["best_streak"]=4
	game.profile.d["ach"]=["first_win","win3","play10"]
	game.screen="home"
	for lang in ["en","hi","ar"]:
		game.set_lang(lang)
		game.screen="home"
		await snap("m_home_"+lang)
	game.set_lang("en")
	game.screen="venues"
	await snap("m_venues")
	game.start_match("tour","",9)   # bracket after a round-1 win, in the round-2 view
	game.set_physics_process(false)
	game.winner=0
	game.finish_match()
	game.rematch()
	await snap("m_bracket")
	game.set_lang("ar")
	await snap("m_bracket_ar")
	game.set_lang("en")
	game.leave_bracket()
	game.screen="profile"
	await snap("m_profile")
	game.screen="shop"
	await snap("m_shop")
	game.menu.tab="cloth"
	await snap("m_shop_tables")
	game.screen="settings"
	await snap("m_settings")
	game.set_physics_process(false)
	game.profile.d["tutorial_done"]=false
	game.start_match("cpu","club")
	for step in 5:
		game.coach=step
		await snap("m_coach_%d"%(step+1))
	game.coach=-1
	game.profile.d["tutorial_done"]=true
	game.shot_clock=6.0
	await snap("m_match_clock")
	game.winner=0
	game.finish_match()
	await snap("m_reward")
	quit()
