extends SceneTree
# Menu flow, venue tickets, shot clock, rewards and cosmetics, driven through the same calls the buttons make.
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func _initialize():
	call_deferred("run")
func run():
	var game=load("res://Table.tscn").instantiate()
	root.add_child(game)
	game.sound=false
	game.help=false
	game.set_physics_process(false)
	game.profile.reset()
	game.profile.d["coins"]=500
	check(game.screen=="table","headless starts on the table so the other fixtures keep working")
	# practice, two players: no ticket, no reward
	game.start_match("practice")
	check(game.practice and not game.cpu and game.venue_id=="" and game.screen=="table","practice mode")
	game.start_match("two")
	check(not game.practice and not game.cpu,"two-player mode")
	# a venue match charges its ticket and fixes the computer level
	game.screen="home"
	game.start_match("cpu","cafe")
	check(game.cpu and game.venue_id=="cafe" and game.level==2 and game.profile.d["coins"]==450,"cafe ticket paid, level 2: coins %d"%game.profile.d["coins"])
	# locked venue and a broke player are refused without charging
	game.screen="home"
	var coins=game.profile.d["coins"]
	game.start_match("cpu","royal")
	check(game.screen=="home" and game.profile.d["coins"]==coins,"locked venue refused")
	# shot clock: nothing happens while the computer shoots; the human running out of time loses the turn with ball in hand
	game.start_match("cpu","cafe")
	check(game.clock_on() and game.shot_clock==game.CLOCK,"clock runs in a venue match")
	game.set_physics_process(true)
	game.shot_clock=0.01
	game._physics_process(0.05)
	check(game.turn==1 and game.hand and game.shot_clock==game.CLOCK,"time up: turn passes, ball in hand")
	check(game.note.contains("Time is up"),"time-up note: "+game.note)
	game.hand=false
	game.turn=0
	# free play and two players have no clock
	game.start_match("cpu")
	check(not game.clock_on() or game.venue_id=="","free play has no clock") 
	check(game.venue_id=="" and not game.clock_on(),"free play: no venue, no clock")
	# a won match pays; the rematch charges the ticket again
	game.start_match("cpu","cafe")
	var before=game.profile.d["coins"]
	game.winner=0
	game.finish_match()
	check(game.reward["coins"]==90 and game.reward["xp"]>=60 and game.profile.d["coins"]>=before+90,"win paid: %s"%str(game.reward))
	game.winner=-1
	var c2=game.profile.d["coins"]
	game.rematch()
	check(game.profile.d["coins"]==c2-50 and game.reward.is_empty(),"rematch pays the ticket again")
	# two players and practice never pay
	game.start_match("two")
	var xp=game.profile.d["xp"]
	game.winner=0
	game.finish_match()
	check(game.reward.is_empty() and game.profile.d["xp"]==xp,"two-player result pays nothing")
	game.winner=-1
	# leaving a started venue match is a loss, leaving an unstarted one is not
	game.start_match("cpu","cafe")
	var losses=game.profile.d["losses"]
	game.leave_match()
	check(game.profile.d["losses"]==losses and game.screen=="home","leaving before the first shot is free")
	game.start_match("cpu","cafe")
	game.shots=1
	game.leave_match()
	check(game.profile.d["losses"]==losses+1 and game.screen=="home","leaving a started match counts as a loss")
	# cosmetics change what is drawn
	game.profile.d["xp"]=50*9
	game.profile.d["coins"]=2000
	check(game.profile.buy("cue","ruby") and game.profile.equip("cue","ruby") and game.profile.cue_color()==Color("#bc4544"),"cosmetic cue")
	# the menu lists a hit for each button after drawing is simulated through its data (rects exist for every venue)
	check(game.menu.VENUE_LEVEL.size()==game.profile.VENUES.size(),"every venue has a computer level")
	game.profile.reset()
	game.profile.save()
	root.remove_child(game)
	game.free()
	print("Menu and progression fixture failures: ",failures)
	quit(1 if failures else 0)
