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
	# The spin ball is a circle of radius 22 around (130,636); the strike point is limited to the unit circle.
	var c=Vector2(130,636)
	game.click(c+Vector2(11,-11))
	game.adjust(c+Vector2(11,-11))
	if absf(game.spin-.5)>1e-6 or absf(game.vert-.5)>1e-6:
		fails+=1
		print("FAIL pad: spin %f vert %f" % [game.spin,game.vert])
	game.adjust(c+Vector2(0,60))
	if absf(game.vert+1.0)>1e-5 or absf(game.spin)>1e-5:
		fails+=1
		print("FAIL pad clamp: vert %f spin %f" % [game.vert,game.spin])
	game.adjust(c+Vector2(60,-60))
	if Vector2(game.spin,game.vert).length()>1.00001:
		fails+=1
		print("FAIL pad corner stays on the ball: %f" % Vector2(game.spin,game.vert).length())
	game.dragging="power"
	game.adjust(Vector2(987,146))
	if absf(game.power-1.0)>1e-6:
		fails+=1
		print("FAIL rail top is full power: %f" % game.power)
	game.adjust(Vector2(987,562))
	if absf(game.power-.03)>1e-6:
		fails+=1
		print("FAIL rail bottom is minimum power: %f" % game.power)
	game.adjust(Vector2(987,354))
	if absf(game.power-.5)>1e-6:
		fails+=1
		print("FAIL rail middle is half power: %f" % game.power)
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
