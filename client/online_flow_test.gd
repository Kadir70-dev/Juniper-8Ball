extends SceneTree
# Server messages for the shot clock, resign, forfeits and rematch, fed to the online UI as the WebSocket would deliver them.
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func state(turn:int,hand:bool,winner:int) -> Dictionary:
	return {"turn":turn,"hand":hand,"on_black":false,"opening":true,"groups":[0,0],"winner":winner,"seq":0}
func _initialize():
	call_deferred("run")
func run():
	var t=load("res://Table.tscn").instantiate()
	root.add_child(t)
	t.sound=false
	t.help=false
	t.screen="table"
	t.set_physics_process(false)
	var o=t.online
	o.net.log_enabled=false
	o.active=true
	o.net.seat=0
	o.net.room="K7Q2"
	o.handle({"t":"start","players":["a","b"],"state":state(0,false,-1),"digest":"x"})
	check(o.screen=="play" and o.clock_seat==-1,"a started rack has no clock until the server sends one")
	# clock
	o.handle({"t":"clock","seat":0,"secs":45})
	check(o.clock_seat==0 and o.clock_left==45.0 and o.clock_total==45.0,"clock message")
	check(t.clock_fraction(0)==1.0 and t.clock_fraction(1)==-1.0,"the bar shows on the seat that is on the clock only")
	o.process(11.25)
	check(absf(t.clock_fraction(0)-0.75)<0.001,"the bar drains with time: %f"%t.clock_fraction(0))
	# my own timeout: the opponent gets ball in hand
	o.handle({"t":"timeout","seat":0,"state":state(1,true,-1)})
	check(t.turn==1 and o.net_hand and not t.hand,"timeout: turn passes; ball in hand belongs to the opponent")
	check(t.note.contains("Time is up"),"timeout note: "+t.note)
	# their timeout: I get ball in hand
	o.handle({"t":"timeout","seat":1,"state":state(0,true,-1)})
	check(t.turn==0 and t.hand,"opponent timeout gives me ball in hand")
	# resignation waits for animations, then ends the rack
	o.handle({"t":"gameover","state":state(0,false,0),"text":"resign"})
	check(t.winner==-1 and not o.pending_over.is_empty(),"gameover is held until nothing is animating")
	o.process(0.01)
	check(t.winner==0 and o.clock_seat==-1 and t.note.contains("resigned"),"gameover applied: "+t.note)
	check(t.clock_fraction(0)==-1.0,"no clock after the rack is over")
	# rematch handshake, then the new rack clears everything
	o.rematch_me=false
	o.handle({"t":"rematch_state","ready":[false,true]})
	check(o.rematch_peer and not o.rematch_me,"opponent asked for a rematch")
	o.handle({"t":"rematch_state","ready":[true,true]})
	check(o.rematch_me,"my request is echoed back")
	o.handle({"t":"start","players":["a","b"],"state":state(1,false,-1),"digest":"x"})
	check(t.winner==-1 and not o.rematch_me and not o.rematch_peer and o.clock_seat==-1 and t.turn==0,"a new rack resets the result panel state")
	# abandon and timeout forfeits
	o.handle({"t":"gameover","state":state(0,false,1),"text":"abandoned"})
	o.process(0.01)
	check(t.winner==1 and t.note.contains("left"),"abandon note: "+t.note)
	o.handle({"t":"start","players":["a","b"],"state":state(0,false,-1),"digest":"x"})
	o.handle({"t":"gameover","state":state(0,false,0),"text":"timeouts"})
	o.process(0.01)
	check(t.winner==0 and t.note.contains("timeouts"),"timeouts note: "+t.note)
	# quick match url from what a person typed
	o.server_edit.text="192.168.1.23"
	check(o.queue_url()=="http://192.168.1.23:7778/queue?wait=20","queue url: "+o.queue_url())
	o.server_edit.text="wss://game.example:443/ws"
	check(o.queue_url()=="https://game.example:443/queue?wait=20","secure queue url: "+o.queue_url())
	# online results pay once the rack was really played
	t.profile.reset()
	o.applied=3
	t.winner=0
	o.record_reward()
	check(t.reward.is_empty() and t.profile.d["played"]==0,"a 3-shot rack pays nothing")
	o.applied=9
	o.record_reward()
	check(t.reward.get("xp",0)==60 and t.profile.d["wins"]==1,"a played rack pays: "+str(t.reward))
	t.profile.reset()
	t.profile.save()
	root.remove_child(t)
	t.free()
	print("Online flow fixture failures: ",failures)
	quit(1 if failures else 0)
