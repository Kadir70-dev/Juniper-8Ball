extends SceneTree
# Quick chat on the client: a relayed phrase shows as a bubble over the sender's name, muting hides it, the local cooldown
# matches the server's two seconds, and only the fixed phrases exist.
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func _initialize(): call_deferred("run")
func run():
	var game=load("res://Table.tscn").instantiate()
	root.add_child(game)
	game.help=false
	game.set_lang("en")
	var o=game.online
	o.handle({"t":"chat_seen","seat":1,"phrase":2})
	check(o.bubbles[1].get("text","")=="Well played!","phrase 2 shows over seat 1: %s"%o.bubbles[1])
	o.process(3.1)
	check(o.bubbles[1].is_empty(),"the bubble goes after three seconds")
	o.handle({"t":"chat_seen","seat":0,"phrase":99})
	check(o.bubbles[0].is_empty(),"an unknown phrase index shows nothing")
	game.profile.d["chat"]=false
	o.handle({"t":"chat_seen","seat":0,"phrase":1})
	check(o.bubbles[0].is_empty(),"muted chat shows nothing")
	game.profile.d["chat"]=true
	o.send_chat(0)
	check(o.chat_wait>1.9,"sending starts the cooldown")
	var w=o.chat_wait
	o.send_chat(1)
	check(o.chat_wait==w,"a second phrase inside the cooldown is not sent")
	for i in o.CHAT_PHRASES: check(game.T("chat_%d"%i)!="chat_%d"%i,"phrase %d has a string"%i)
	print("Chat fixture failures: ",failures)
	quit(1 if failures else 0)
