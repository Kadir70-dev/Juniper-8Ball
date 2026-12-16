extends SceneTree
const PREMIUM = preload("res://premium.gd")
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func _initialize():
	call_deferred("run")
func run():
	check(PREMIUM.centered_offset(Vector2(1040,690))==Vector2.ZERO,"base layout unchanged")
	check(PREMIUM.centered_offset(Vector2(1495,690))==Vector2(227.5,0),"wide canvas centres without changing table units")
	check(PREMIUM.centered_offset(Vector2(1040,800))==Vector2(0,55),"tall canvas centres")
	for i in 16:
		var tex=PREMIUM.ball_texture(i)
		check(tex!=null and tex.get_width()==80,"ball texture %d"%i)
		check(tex==PREMIUM.ball_texture(i),"texture is cached %d"%i)
	var game=load("res://Table.tscn").instantiate()
	root.add_child(game)
	game.sound=false
	game.help=false
	game.set_physics_process(false)
	game.profile.d["tutorial_done"]=true
	game.screen="home"
	game.queue_redraw()
	await process_frame
	await process_frame
	check(game.menu.hits.size()>=9,"home has all primary navigation actions")
	game.menu.click(Vector2(70,175))
	check(game.screen=="venues","hero opens venues")
	game.screen="home"
	game.queue_redraw()
	await process_frame
	await process_frame
	game.menu.click(Vector2(70,300))
	check(game.is_online(),"online button starts online mode")
	game.online.close()
	game.screen="home"
	game.queue_redraw()
	await process_frame
	await process_frame
	game.menu.click(Vector2(70,400))
	check(game.screen=="shop","shop button remains reachable")
	game.start_match("two")
	game.help=false
	game.coach=-1
	game.click(Vector2(70,35))
	check(game.screen=="home","back in debug build is not intercepted by replay")
	print("Premium UI fixture failures: ",failures)
	quit(1 if failures>0 else 0)
