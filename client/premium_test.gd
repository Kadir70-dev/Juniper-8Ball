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
	check(PREMIUM.lounge_texture()!=null,"cinematic asset decodes")
	check(PREMIUM.felt_texture()!=null and PREMIUM.wood_texture()!=null,"material textures generated")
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
	var bounds=Rect2(0,0,1040,690)
	for i in game.menu.hits.size():
		var hit:Rect2=game.menu.hits[i]["r"]
		check(bounds.encloses(hit),"home hit area stays inside logical canvas")
		for j in range(i+1,game.menu.hits.size()):
			check(not hit.intersects(game.menu.hits[j]["r"]),"home hit areas do not overlap")
	for lang in ["en","ar","hi","ur","bn"]:
		game.set_lang(lang)
		game.queue_redraw()
		await process_frame
		await process_frame
		check(game.menu.hits.size()>=9,"navigation available in "+lang)
	game.set_lang("en")
	game.menu.click(Vector2(70,175))
	check(game.screen=="venues","hero opens venues")
	game.screen="home"
	game.queue_redraw()
	await process_frame
	await process_frame
	game.menu.click(Vector2(70,270))
	check(game.is_online(),"online button starts online mode")
	game.online.close()
	game.screen="home"
	game.queue_redraw()
	await process_frame
	await process_frame
	game.menu.click(Vector2(70,450))
	check(game.screen=="shop","shop button remains reachable")
	for screen in ["venues","profile","shop","settings","missions"]:
		game.screen=screen
		game.queue_redraw()
		await process_frame
		await process_frame
		check(game.menu.hits.size()>0,screen+" is interactive")
	# Every cosmetic card bounds excludes both the debug reward row and footer.
	var shop_bounds=Rect2(58,226,924,332)
	for i in range(8):
		var r=game.menu.shop_card_rect(i)
		check(shop_bounds.encloses(r),"shop card %d fits"%i)
		for j in range(i+1,8):
			check(not r.intersects(game.menu.shop_card_rect(j)),"shop cards do not overlap")
	var green=Color("#237963")
	var cloth=PREMIUM.felt_texture(green)
	var middle=cloth.get_image().get_pixel(256,128)
	check(middle.g>middle.r*2.0 and middle.g>middle.b,"felt preserves emerald hue")
	check(cloth==PREMIUM.felt_texture(green),"felt texture cached")
	var prior_reduced=game.profile.d["reduced"]
	game.profile.d["reduced"]=true
	game.apply_settings()
	game.screen="home"
	await process_frame
	await process_frame
	check(game.transition_left==0.0,"reduced motion disables the screen fade")
	game.profile.d["reduced"]=prior_reduced
	game.apply_settings()
	game.start_match("two")
	game.help=false
	game.coach=-1
	game.click(Vector2(70,35))
	check(game.screen=="home","back in debug build is not intercepted by replay")
	print("Premium UI fixture failures: ",failures)
	quit(1 if failures>0 else 0)
