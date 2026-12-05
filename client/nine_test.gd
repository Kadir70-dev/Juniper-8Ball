extends SceneTree
# 9-ball: the shared vectors (tests/nine_vectors.json, path in NINE_VECTORS) through the pure rules (nine.gd) and through
# the table's own resolve_shot, then the rack, the respot and a whole computer-vs-computer rack on the native engine.
const NINE = preload("res://nine.gd")
const Table = preload("res://Table.gd")
class Fixture extends Table:
	var first_ball = 1
	var rail_hit = true
	var rail_count = 4
	var holes = {}
	func read(f:int,i:int=0)->float:
		match f:
			2:
				if i>NINE.BALLS: return 0   # not racked
				return holes.get(i,-1)
			4:return first_ball
			5:return 1 if rail_hit else 0
			6:return rail_count
		return 0
	func fake_engine(_op=0,_a=0,_b=0,_c=0,_d=0)->float: return 1
	func respot_nine(): respotted=true
	var respotted = false
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func _initialize():
	call_deferred("run")

func vectors():
	var f=FileAccess.open(OS.get_environment("NINE_VECTORS"),FileAccess.READ)
	check(f!=null,"cannot open NINE_VECTORS")
	if f==null: return
	var data=JSON.parse_string(f.get_as_text())
	var n=0
	for c in data["cases"]:
		var e=c["expect"]
		var hole=[]
		for i in 16: hole.append(0 if i>NINE.BALLS else -1)
		for k in c["holes"]: hole[int(k)]=int(c["holes"][k])
		var pots=[]
		for p in c["pots"]: pots.append(int(p))
		# pure rules
		var s={"turn":int(c["turn"]),"opening":c["opening"],"hand":false,"winner":-1}
		var o=NINE.resolve(s,{"first":int(c["first"]),"rail":c["rail"],"rails":int(c["rails"]),"pots":pots,"hole":hole})
		check(s["turn"]==int(e["turn"]) and s["hand"]==e["hand"] and s["winner"]==int(e["winner"]) and o["why"]==e["why"] \
			and o["respot9"]==e["respot9"] and not s["opening"],"pure %s: %s %s"%[c["name"],s,o])
		# the table's resolve_shot in 9-ball mode
		var t=Fixture.new()
		t.engine=Callable(t,"fake_engine")
		t.game_type=9
		t.opening=c["opening"]
		t.turn=int(c["turn"])
		t.first_ball=int(c["first"])
		t.rail_hit=c["rail"]
		t.rail_count=int(c["rails"])
		for k in c["holes"]: t.holes[int(k)]=int(c["holes"][k])
		t.pots=pots.duplicate()
		t.resolve_shot()
		var key=str(t.note_parts[0][0]) if t.note_parts.size()>0 else ""
		var why=key.substr(5) if key.begins_with("foul_") and key!="foul_tail" else ""
		check(t.turn==int(e["turn"]) and t.hand==e["hand"] and t.winner==int(e["winner"]) and why==e["why"] \
			and t.respotted==e["respot9"] and not t.opening,"table %s: turn %d hand %s winner %d why '%s' respot %s"%[c["name"],t.turn,t.hand,t.winner,why,t.respotted])
		t.free()
		n+=1
	print("9-ball vectors: %d cases"%n)

func run():
	vectors()
	var game=load("res://Table.tscn").instantiate()
	root.add_child(game)
	game.sound=false
	game.help=false
	game.set_physics_process(false)
	# Starting a 9-ball game racks nine balls in a diamond; the 8-ball modes are untouched.
	game.start_match("cpu","",9)
	check(game.game_type==9,"cpu free play with type 9 is 9-ball")
	for i in range(1,10): check(game.read(2,i)<0,"ball %d racked"%i)
	for i in range(10,16): check(game.read(2,i)>=0,"ball %d not racked"%i)
	check(game.pos(1)==NINE.APEX,"the 1 on the foot spot")
	check(game.pos(9).x>game.pos(1).x and absf(game.pos(9).y-200)<0.001,"the 9 in the middle of the diamond")
	check(game.nine_ball_on()==1,"the 1 is the ball on")
	for i in range(1,10):
		for j in range(i+1,10): check(game.pos(i).distance_to(game.pos(j))>=19.99,"balls %d and %d do not overlap"%[i,j])
	# Respot: with the foot spot taken, the 9 goes to the next clear spot on the long string.
	game.engine.call(7,9)
	game.respot_nine()
	check(game.read(2,9)<0,"respotted 9 is on the cloth")
	for i in range(0,9):
		if game.read(2,i)<0: check(game.pos(i).distance_to(game.pos(9))>=20.0,"respotted 9 clear of ball %d"%i)
	game.start_match("venue_guard","cafe",9)   # unknown mode: never 9-ball
	check(game.game_type==8,"9-ball only in free play and two-player games")
	game.start_match("two","",9)
	check(game.game_type==9 and not game.cpu,"two-player 9-ball")
	game.start_match("cpu")
	check(game.game_type==8 and game.read(2,15)<0,"plain free play is 8-ball with 15 balls")
	# A whole rack, computer against computer, on the native engine.
	game.start_match("cpu","",9)
	game.level=4
	game.rng.seed=99
	var done=false
	for j in 400:
		var before_on=game.nine_ball_on()
		game.choose_shot()
		game.shoot()
		if not game.running:
			check(false,"shot %d rejected"%(j+1))
			break
		var ticks=0
		while game.running and ticks<4000:
			game._physics_process(1.0/120)
			ticks+=1
		check(not game.running,"shot %d settled"%(j+1))
		check(before_on>0,"a ball was on before shot %d"%(j+1))
		if game.hand: game.choose_shot()   # the computer places the cue ball
		if game.winner>=0:
			print("9-ball rack completed in ",j+1," shots. ",game.note_text())
			done=true
			break
	check(done,"9-ball rack finished")
	print("9-ball fixture failures: ",failures)
	quit(1 if failures else 0)
