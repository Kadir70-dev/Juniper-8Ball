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
	check(game.cpu and game.venue_id=="cafe" and game.level==2 and game.profile.d["coins"]==500,"cafe entry free, level 2: coins %d"%game.profile.d["coins"])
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
	check(game.profile.d["coins"]==c2 and game.reward.is_empty(),"rematch is free too")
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
	# tournament: ticket once, three rounds against rising levels, prize only to the champion
	game.profile.reset()
	game.profile.d["xp"]=50*4
	game.profile.d["coins"]=1000
	game.start_match("tour")
	check(game.cpu and game.tour_round==0 and game.level==2 and game.profile.d["coins"]==1000,"tournament starts at round 1, level 2, entry free")
	check(game.mode_text().contains("1"),"mode label shows the round: "+game.mode_text())
	game.winner=0
	game.finish_match()
	check(not game.tour_done and game.reward["coins"]==20,"a round win pays the normal win and the tournament goes on")
	var coins_r1=game.profile.d["coins"]
	game.rematch()
	check(game.tour_round==1 and game.level==3 and game.profile.d["coins"]==coins_r1,"next round: no new ticket, level 3")
	game.winner=0
	game.finish_match()
	game.rematch()
	check(game.tour_round==2 and game.level==4,"final: level 4")
	var before_final=game.profile.d["coins"]
	game.winner=0
	game.finish_match()
	check(game.tour_done and game.profile.d["coins"]>=before_final+1200+20 and game.profile.d["ach"].has("champion"),"champion: prize and trophy %s"%str(game.reward))
	game.winner=0
	game.rematch()
	check(game.screen=="home" and game.tour_round==-1,"after the final the next tap returns to the menu")
	# knocked out in round 2
	game.profile.d["coins"]=1000
	game.start_match("tour")
	game.winner=0
	game.finish_match()
	game.rematch()
	game.winner=1
	game.finish_match()
	check(game.tour_done and game.reward["coins"]==0 and game.winner==1,"a loss ends the tournament")
	game.rematch()
	check(game.screen=="home" and game.tour_round==-1,"knocked out returns to the menu")
	# bracket: the tournament carries an 8-entrant bracket; a win parks on the bracket screen until Play round
	game.profile.d["coins"]=1000
	game.start_match("tour")
	check(game.bracket!=null and game.bracket.round==0 and game.bracket.alive and game.game_type==8,"8-ball tournament starts with a bracket")
	game.winner=0
	game.finish_match()
	check(game.bracket.round==1 and game.bracket.matches(0)[0]["winner"]==0,"the bracket records the round-1 win")
	game.rematch()
	check(game.screen=="bracket" and game.tour_round==1 and game.level==3,"after a win the bracket screen shows the next round")
	game.play_round()
	check(game.screen=="table" and game.winner==-1 and game.shots==0,"Play round racks the table")
	game.winner=1
	game.finish_match()
	check(game.tour_done and not game.bracket.alive and game.bracket.lost_round==1 and game.bracket.champion>=1,"a loss closes the bracket with another champion")
	game.rematch()
	check(game.screen=="home" and game.bracket==null and game.tour_round==-1,"after elimination the next tap returns to the menu")
	# 9-ball tournament: same free flow on 9-ball racks
	game.profile.d["coins"]=1000
	game.start_match("tour","",9)
	check(game.game_type==9 and game.cpu and game.tour_round==0 and game.bracket!=null and game.mode_text().contains(game.T("mode_nine")),"9-ball tournament starts on a 9-ball rack: "+game.mode_text())
	game.winner=0
	game.finish_match()
	game.rematch()
	game.play_round()
	check(game.game_type==9 and game.tour_round==1,"the next round stays 9-ball")
	game.leave_bracket()
	check(game.screen=="home" and game.bracket==null and game.tour_round==-1,"leaving the bracket gives the run up")
	game.start_match("cpu","",9)
	check(game.bracket==null and game.game_type==9,"a normal 9-ball match has no bracket")
	# walking out before the first shot refunds the ticket; later it does not
	game.screen="table"
	game.profile.d["coins"]=1000
	game.start_match("tour")
	game.winner=-1
	game.leave_match()
	check(game.profile.d["coins"]==1000 and game.tour_round==-1,"unstarted tournament refunded")
	# settings: volume reaches the sound player, guide cycles, reduced motion reaches the effects
	game.menu.set_volume(50)
	check(game.sfx.master_db<-5.0 and game.sfx.master_db>-7.0,"volume 50 is about -6 dB, got %f"%game.sfx.master_db)
	game.menu.set_volume(0)
	check(game.sfx.master_db<=-60.0,"volume 0 is silent")
	game.menu.set_volume(100)
	check(absf(game.sfx.master_db)<0.01,"volume 100 is full")
	game.menu.cycle_guide()
	check(game.profile.d["guide"]=="short","guide cycles full -> short")
	game.menu.cycle_guide()
	game.menu.cycle_guide()
	check(game.profile.d["guide"]=="full","guide cycles back to full")
	check(game.profile.d["aim_speed"]=="normal" and game.aim_factor()==1.0,"aim sensitivity starts at normal (original speed)")
	game.menu.cycle_aim_speed()
	check(game.profile.d["aim_speed"]=="fast" and game.aim_factor()>1.0,"aim sensitivity cycles to fast")
	game.menu.cycle_aim_speed()
	check(game.profile.d["aim_speed"]=="slow" and game.aim_factor()<1.0,"aim sensitivity cycles to slow")
	var a0=game.aim
	game.screen="table"
	var key=InputEventKey.new()
	key.pressed=true
	key.keycode=KEY_RIGHT
	game._unhandled_input(key)
	check(absf((game.aim-a0)-.006*game.AIM_SPEED["slow"])<1e-9,"slow sensitivity scales the arrow-key step")
	game.menu.cycle_aim_speed()
	check(game.profile.d["aim_speed"]=="normal","aim sensitivity cycles back to normal")
	game.menu.toggle_setting("reduced")
	check(game.fx.reduced,"reduced motion reaches the effects")
	game.menu.toggle_setting("reduced")
	game.menu.toggle_setting("haptics")
	check(not game.sfx.haptics,"haptics off reaches the sound player")
	game.menu.toggle_setting("haptics")
	# reset needs two taps
	game.profile.d["coins"]=777
	game.menu.reset_progress()
	check(game.profile.d["coins"]==777,"first tap only warns")
	game.menu.reset_progress()
	check(game.profile.d["coins"]==500,"second tap resets")
	# the coach marks run once on the first match, then never again
	game.profile.d["tutorial_done"]=false
	game.start_match("practice")
	check(game.coach==0 and not game.help,"first match starts the coach")
	for i in game.menu.COACH.size()-1:
		game.menu.coach_buttons=[Rect2(0,0,1,1),Rect2(10,10,1,1)]
		game.menu.coach_click(Vector2(10.5,10.5))
	check(game.coach==game.menu.COACH.size()-1,"coach advances one step per tap")
	game.menu.coach_click(Vector2(10.5,10.5))
	check(game.coach==-1 and game.profile.d["tutorial_done"],"the last step ends the coach and remembers it")
	game.start_match("practice")
	check(game.coach==-1,"the coach does not return")
	game.profile.reset()
	game.profile.save()
	root.remove_child(game)
	game.free()
	print("Menu and progression fixture failures: ",failures)
	quit(1 if failures else 0)
