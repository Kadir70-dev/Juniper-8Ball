extends SceneTree
# Each CPU level takes the same seeded single-ball layouts; stronger levels must pot more of them.
const TRIALS = 80
func _initialize():
	call_deferred("run")
func layouts() -> Array:
	var gen=RandomNumberGenerator.new()
	gen.seed=20261129
	var out=[]
	while out.size()<TRIALS:
		var ball=Vector2(gen.randf_range(250,700),gen.randf_range(60,340))
		var cue=Vector2(gen.randf_range(80,600),gen.randf_range(60,340))
		if cue.distance_to(ball)>80: out.append([cue,ball])
	return out
func run():
	var game=load("res://Table.tscn").instantiate()
	root.add_child(game)
	game.sound=false
	game.help=false
	game.set_physics_process(false)
	var spots=layouts()
	var rates=[]
	for level in range(1,5):
		var potted=0
		game.level=level
		game.rng.seed=7000+level
		for spot in spots:
			game.engine.call(0)
			for i in range(2,16): game.engine.call(7,i)
			game.engine.call(6,0,spot[0].x,spot[0].y)
			game.engine.call(6,1,spot[1].x,spot[1].y)
			game.groups=[1,2]
			game.turn=0
			game.opening=false
			game.hand=false
			game.winner=-1
			game.called=-1
			game.running=false
			game.auto_shot()
			var ticks=0
			while game.running and ticks<3600:
				game._physics_process(1.0/120)
				ticks+=1
			if game.running:
				push_error("Level %d shot did not settle"%level)
				quit(1)
				return
			if game.read(2,1)>=0: potted+=1
		rates.append(float(potted)/TRIALS)
		print("CPU level ",level," potted ",potted," of ",TRIALS)
	var failures=0
	for level in range(1,4):
		if rates[level]<rates[level-1]+0.05:
			failures+=1
			push_error("Level %d (%.2f) is not clearly stronger than level %d (%.2f)"%[level+1,rates[level],level,rates[level-1]])
	if rates[3]<rates[0]+0.3:
		failures+=1
		push_error("Expert does not beat Easy by 30 points")
	print("CPU level fixture failures: ",failures)
	quit(1 if failures else 0)
