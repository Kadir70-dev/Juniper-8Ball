extends SceneTree
# Player control and shot input for top/back spin: touching the cue-ball pad sets side and vertical spin, the strike
# carries both into the engine, and a new rack resets them.
func _initialize():
	call_deferred("run")
func run():
	var fails=0
	var game=load("res://Table.tscn").instantiate()
	root.add_child(game)
	game.sound=false
	game.help=false
	game.cpu=false
	game.set_physics_process(false)
	# Pad spans x 518..662 (side) and y 609..657 (vertical), centre (590,633).
	game.click(Vector2(590+36,633-12))
	game.adjust(Vector2(590+36,633-12))
	if absf(game.spin-.5)>1e-6 or absf(game.vert-.5)>1e-6:
		fails+=1
		print("FAIL pad: spin %f vert %f" % [game.spin,game.vert])
	game.adjust(Vector2(590,633+60))
	if game.vert!=-1.0:
		fails+=1
		print("FAIL pad clamp: vert %f" % game.vert)
	game.dragging=""
	game.aim=0.0
	game.power=.5
	game.spin=0.0
	game.vert=-1.0
	game.shoot()
	if not game.running or absf(game.read(10,0)-game.read(7,0)*-1.25)>1e-6:
		fails+=1
		print("FAIL shot: running %s wx %f vx %f" % [game.running,game.read(10,0),game.read(7,0)])
	game.reset_game()
	if game.vert!=0.0 or game.spin!=0.0:
		fails+=1
		print("FAIL reset: spin %f vert %f" % [game.spin,game.vert])
	print("Spin control fixture failures: %d" % fails)
	quit(1 if fails else 0)
