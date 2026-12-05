extends Node
# Debug builds only (needs --drive=NAME after the engine's "--"): plays one side of an online rack by pressing the same
# buttons a person would, through Table.click, so the whole path (lobby, WebSocket, protobuf, server rulings, animation,
# reconnect) is exercised in a real window. Used by scripts/online-ui-proof.sh; it is not part of a release.
#   --drive=quick1|quick2  both press Quick match and are paired by the server queue
#   --drive=host|guest   host creates a room, guest joins --room=CODE
#   --shots=DIR          save screenshots at key moments
#   --freeze-after=N     after sending my Nth shot, stop reading the socket (as if the app were dying)
const ONLINE_UI = preload("res://online_ui.gd")
var t: Node2D
var role = ""
var shots_dir = ""
var freeze_after = 0
var sent = 0
var wait = 0.0
var step = "start"
var last_screen = ""
var taken = {}
var settle = 0.0
var mid_done = {}

func _init(table:Node2D):
	t=table
	role=ONLINE_UI.arg("drive")
	shots_dir=ONLINE_UI.arg("shots")
	freeze_after=int(ONLINE_UI.arg("freeze-after","0"))
	if shots_dir!="": DirAccess.make_dir_recursive_absolute(shots_dir)

func shot(name:String):
	if shots_dir=="" or taken.has(name): return
	taken[name]=true
	await RenderingServer.frame_post_draw
	var img=get_viewport().get_texture().get_image()
	img.save_png("%s/%s_%s.png" % [shots_dir,role,name])
	print("DRIVER screenshot %s" % name)

func _process(delta:float):
	if t.online==null: return
	var o=t.online
	if o.final_digest!="":
		settle+=delta
		if settle>1.0:
			shot("final")
		if settle>3.0:
			print("DRIVER done role=%s winner=%d digest=%s shots=%d" % [role,t.winner,o.final_digest,o.applied])
			get_tree().quit(0)
		return
	wait-=delta
	if wait>0: return
	match step:
		"start":
			if not o.active:
				t.online.open()   # same as choosing the online mode
			if o.screen=="lobby" and o.active:
				if ONLINE_UI.arg("game","8")=="9" and o.game!=9:
					t.click(Vector2(475,210))   # the lobby's 8-Ball / 9-Ball toggle
				shot("lobby")
				if role.begins_with("quick"):
					t.click(Vector2(650,210))   # Quick match
				elif role=="host":
					t.click(Vector2(395,430))   # Create room
				else:
					o.code_edit.text=ONLINE_UI.arg("room")
					t.click(Vector2(645,366))   # Join by code
				step="lobby_done"
				wait=0.3
			elif o.screen=="waiting" or o.screen=="play":
				step="play"   # resumed from a saved seat
		"lobby_done":
			if o.screen=="waiting" or o.screen=="searching": shot("waiting")
			if o.screen=="play": step="play"
		"play":
			if ONLINE_UI.arg("chat")=="1" and role=="quick1" and not taken.has("chat_sent"):
				taken["chat_sent"]=true
				t.click(Vector2(745,30))     # top bar "Chat"
				t.click(o.chat_rect(1).get_center())   # "Nice shot!"
				print("DRIVER chat sent phrase 1")
			play_step()
	if o.screen=="play" and t.running and o.current.has("seq"):
		# a shot is animating: capture the first moments of its motion
		var key="shot%d_moving" % o.current["seq"]
		if not mid_done.has(key) and (o.current["seq"]==1 or o.current["seq"]==3):
			mid_done[key]=true
			await get_tree().create_timer(0.35).timeout
			shot(key)

func play_step():
	var o=t.online
	if o.screen!="play": return
	shot("play_start")
	if t.running or t.winner>=0 or o.locked():
		return
	# My turn and the table is still: ball in hand first, then call the pocket on the 8, then aim and press Shoot.
	if t.hand:
		shot("ball_in_hand")
		for y in [202,100,300,50,350]:
			for x in range(80,750,55):
				t.click(t.ORIGIN+Vector2(x,y))
				if not t.hand: break
			if not t.hand: break
		wait=0.4
		shot("placed")
		return
	t.on_black=t.cleared()
	t.choose_shot()   # sets aim, power and (on the 8) the called pocket
	if t.on_black:
		var h=t.called
		t.called=-1
		t.click(t.ORIGIN+t.HOLES[h])   # tap the pocket
		shot("call_pocket")
	if freeze_after>0 and sent+1==freeze_after:
		o.net.frozen=false
	t.click(Vector2(855,635))   # the Shoot button
	if o.awaiting:
		sent+=1
		print("DRIVER shot %d sent (seq %d)" % [sent,o.applied])
		if freeze_after>0 and sent==freeze_after:
			o.net.ws.poll()           # flush the shot to the socket without dispatching any reply that already arrived ...
			o.net.frozen=true         # ... then never read again: the app is "dying" before it hears the reply
			print("DRIVER frozen after shot %d: waiting to be killed" % sent)
			set_process(false)
	wait=0.3
