extends SceneTree
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		push_error(msg)
func _initialize(): call_deferred("run")
func run():
	var t=load("res://Table.tscn").instantiate()
	root.add_child(t)
	t.help=false
	t.sound=false
	t.set_physics_process(false)
	var c=t.club
	t.click(Vector2(460,84))
	check(c.menu,"Club entry")
	t.click(Vector2(475,215))
	check(c.variant=="nine" and not c.menu,"Nine ball selected from actual menu")
	for i in range(1,16): check((t.read(2,i)<0)==(i<=9),"Nine rack "+str(i))
	t.engine.call(7,9)
	t.pots=[9,0]
	c.resolve_nine(1,true,true)
	check(t.winner==-1 and t.hand and t.read(2,9)<0,"Scratch respots nine")
	t.reset_game()
	t.pots=[9]
	c.resolve_nine(1,true,false)
	check(t.winner==0,"Legal nine combination")
	t.reset_game()
	for n in 200:
		t.auto_shot()
		for tick in 3000:
			t._physics_process(1.0/120)
			if not t.running: break
		if t.winner>=0: break
	check(t.winner>=0,"Full nine-ball match")
	c.select_variant("sprint")
	t.shots=1
	c.score=4
	c.tick(60)
	check(t.winner==0 and c.best>=4,"Sprint high score")
	c.select_variant("target_shot")
	check(t.read(2,2)>=0 and t.read(2,1)<0,"Target rack")
	c.target_result()
	check(c.score==0 and t.winner==0,"Target miss")
	c.select_variant("cup")
	check(t.level==2 and t.cpu,"Cup seed")
	t.winner=0
	t.click(Vector2(500,365))
	check(c.round_index==1 and t.level==3 and t.winner<0,"Cup round advancement")
	var old_xp=c.xp
	c.refresh_day()
	c.daily_pots=0
	c.progress(5)
	c.progress(1)
	check(c.xp==old_xp+16,"Daily mission rewards once")
	var copy=load("res://club.gd").new(t)
	check(copy.xp==c.xp and copy.best==c.best,"Profile survives reopening")
	print("Club fixture failures: ",failures)
	quit(1 if failures else 0)
