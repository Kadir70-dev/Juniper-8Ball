extends RefCounted
# Online play for Table.gd: lobby (create room / join by code), turn handling and results from the authoritative server.
# Every shot, from either player, is applied to the local engine only when the server sends it (the same input on the same
# engine gives the same table), then the server's ruling replaces the local rules. Cue-ball placement and the called pocket
# use the table's own touch handlers; the shot is sent instead of struck.
const PREMIUM = preload("res://premium.gd")
const ONLINE = preload("res://online.gd")
const DEFAULT_URL = "ws://127.0.0.1:7778/ws"
const DEFAULT_PORT = 7778
const SERVER_FILE = "user://online_server.txt"
const DIAG_FILE = "user://online_diag.txt"
const CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
var t: Node2D
var active = false
var screen = "lobby"        # lobby, waiting, play
var net = ONLINE.new()
var server_edit: LineEdit
var code_edit: LineEdit
var message = ""            # status or error line in the lobby
var queue: Array = []       # accepted shots waiting to be animated
var current: Dictionary = {}
var applied = 0             # shots applied to the local table (the next seq)
var awaiting = false        # my shot is sent; its result has not come back
var net_hand = false        # the server says the next shooter has ball in hand
var placed = false          # I placed the cue ball and must send the position with the shot
var peer_online = true
var final_digest = ""
var desync = false
var last_seq = -1           # sequence number of the last accepted shot applied here
var last_digest = ""       # the server's table digest after that shot
var show_diag = false
var diag_clock = 0.0
var last_written = ""
var clock_seat = -1         # seat on the shot clock (server "clock" message), -1 = no clock
var clock_left = 0.0
var clock_total = 45.0
var rematch_me = false
var rematch_peer = false
var pending_over: Dictionary = {}   # a gameover (resign, abandon, timeouts) waiting for the shots still being animated
var http: HTTPRequest
var lift = 0.0              # how far the lobby is raised so the on-screen keyboard does not cover its fields and buttons

func _init(table:Node2D):
	t=table
	http=HTTPRequest.new()
	http.timeout=40.0
	t.add_child(http)
	http.request_completed.connect(on_queue_reply)
	for e in 2:
		var edit=LineEdit.new()
		edit.add_theme_font_override("font",t.font)
		edit.add_theme_font_size_override("font_size",18)
		var box=StyleBoxFlat.new()
		box.bg_color=Color("#0b1715")
		box.border_color=Color("#42554d")
		box.set_border_width_all(2)
		box.set_corner_radius_all(6)
		box.content_margin_left=10
		edit.add_theme_stylebox_override("normal",box)
		edit.add_theme_stylebox_override("focus",box)
		edit.add_theme_color_override("font_color",t.INK)
		edit.add_theme_color_override("caret_color",t.GOLD)
		edit.visible=false
		t.add_child(edit)
		if e==0:
			server_edit=edit
			edit.position=Vector2(280,276)
			edit.size=Vector2(480,38)
			edit.text=arg("server",saved_server())
			edit.placeholder_text="192.168.1.23"
		else:
			code_edit=edit
			edit.position=Vector2(280,346)
			edit.size=Vector2(230,40)
			edit.max_length=8
			edit.placeholder_text="ABCD"

# What people type on a phone: "192.168.1.23", "192.168.1.23:7778" or a full ws:// address all work.
static func normalize_url(raw:String) -> String:
	var s=raw.strip_edges()
	if s=="": return DEFAULT_URL
	if not s.contains("://"): s="ws://"+s
	var i=s.find("://")+3
	var scheme=s.substr(0,i)
	var rest=s.substr(i)
	var slash=rest.find("/")
	var hostport=rest if slash<0 else rest.substr(0,slash)
	var path="/ws" if slash<0 or rest.substr(slash)=="/" else rest.substr(slash)
	if not hostport.contains(":"): hostport+=":%d" % DEFAULT_PORT
	return scheme+hostport+path

static func saved_server() -> String:
	if FileAccess.file_exists(SERVER_FILE):
		var v=FileAccess.get_file_as_string(SERVER_FILE).strip_edges()
		if v!="": return v
	var env=OS.get_environment("JUNIPER_SERVER")
	return env if env!="" else DEFAULT_URL

static func arg(name:String,fallback:String="") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name): return a.substr(name.length()+3)
	return fallback

func typing() -> bool:
	return active and screen=="lobby" and (server_edit.has_focus() or code_edit.has_focus())

# The table is not mine to act on: not my turn, a shot is in flight or results are still playing.
func locked() -> bool:
	return screen!="play" or net.seat!=t.turn or awaiting or not queue.is_empty() or not peer_online

func hide_cue() -> bool:
	return active and (screen!="play" or net.seat!=t.turn)

func open():
	active=true
	t.cpu=false
	t.practice=false
	var saved=ONLINE.load_saved()
	if not saved.is_empty():
		resume(saved)
	else:
		screen="lobby"
		message=""
	refresh()

func close():
	active=false
	server_edit.visible=false
	code_edit.visible=false

func refresh():
	server_edit.visible=active and screen=="lobby"
	code_edit.visible=active and screen=="lobby"

func resume(saved:Dictionary):
	net.resume(saved)
	screen="waiting"
	message=t.T("reconnecting")
	t.say([["reconnecting",-1]])

func leave():
	if screen=="play" and t.winner<0: net.resign()
	if http!=null: http.cancel_request()
	net.leave()
	queue.clear()
	awaiting=false
	desync=false
	t.reset_game()
	screen="lobby"
	message=""
	refresh()

func new_code() -> String:
	var s=""
	for i in 4: s+=CODE_ALPHABET[t.rng.randi_range(0,CODE_ALPHABET.length()-1)]
	return s

# Quick chat: a fixed phrase list (CHAT_PHRASES keys in i18n_menu.gd); the server relays indexes, never text.
const CHAT_PHRASES = 6
const CHAT_GAP = 2.0
var chat_open = false
var chat_wait = 0.0       # local cooldown, mirrors the server's two seconds
var bubbles = [{}, {}]    # per seat: {"text": String, "t": seconds left}

func chat_rect(i:int) -> Rect2: return Rect2(572,70+i*44,276,38)

func send_chat(i:int):
	chat_open=false
	if chat_wait>0 or i<0 or i>=CHAT_PHRASES: return
	chat_wait=CHAT_GAP
	net.send({"t":"chat","phrase":i})

var game = 8   # chosen in the lobby: 8 or 9 (9-ball); the room's own game comes back in State.game

func create_room():
	connect_to(new_code())

func join_room():
	var code=code_edit.text.strip_edges().to_upper()
	if code=="":
		message=t.T("room_code")
		return
	connect_to(code)

func connect_to(code:String):
	message=t.T("connecting")
	var url=normalize_url(server_edit.text)
	server_edit.text=url
	var f=FileAccess.open(SERVER_FILE,FileAccess.WRITE)   # remembered, so a phone only needs it typed once
	if f:
		f.store_string(url)
		f.close()
	if t.account!=null and t.account.signed_up():
		t.account.base=t.account.http_base(url)
		if t.account.token=="": await t.account.login()
		net.auth_token=t.account.token
	net.create_or_join(url,code,"Player",game)
	screen="waiting"
	refresh()

# Quick match: ask the server's queue for a room; it holds the request until a second player asks, then both get the same code.
func queue_url() -> String:
	var url=normalize_url(server_edit.text)
	url=url.replace("wss://","https://").replace("ws://","http://")
	var slash=url.find("/",url.find("://")+3)
	return url.substr(0,slash)+"/queue?wait=20"+("&game=9" if game==9 else "")

func quick_match():
	message=t.T("searching")
	server_edit.text=normalize_url(server_edit.text)
	screen="searching"
	refresh()
	if http.request(queue_url())!=OK:
		message=t.T("net_error")
		screen="lobby"
		refresh()

func on_queue_reply(result:int,code:int,_headers:PackedStringArray,body:PackedByteArray):
	if screen!="searching": return
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200:
		message=t.T("net_error")+" "+server_edit.text
		screen="lobby"
		refresh()
		t.queue_redraw()
		return
	var d=JSON.parse_string(body.get_string_from_utf8())
	var room=d.get("room","") if typeof(d)==TYPE_DICTIONARY else ""
	if room=="":
		message=t.T("no_opponent")
		quick_match()
	else:
		connect_to(room)
	t.queue_redraw()

func request_rematch():
	if rematch_me: return
	rematch_me=true
	net.send({"t":"rematch"})

# ---- input ----------------------------------------------------------------------------
func click(p:Vector2) -> bool:
	if active and show_diag:
		show_diag=false
		t.queue_redraw()
		return true
	if active and screen=="play" and Rect2(430,60,190,56).has_point(p):
		show_diag=true   # tap the room code / turn banner for the diagnostics panel
		write_diag()
		t.queue_redraw()
		return true
	if active and screen=="play" and chat_open:
		for i in CHAT_PHRASES:
			if chat_rect(i).has_point(p):
				send_chat(i)
				t.queue_redraw()
				return true
		chat_open=false
		t.queue_redraw()
		return true
	if active and screen=="play" and t.profile.d["chat"] and p.y<56 and p.x>690 and p.x<=807:
		chat_open=true   # the top bar's "New rack" slot is "Chat" online (leaving is the Menu button)
		t.queue_redraw()
		return true
	if not active or screen=="play": return false
	if screen=="searching":
		if Rect2(405,452,230,44).has_point(p):
			http.cancel_request()
			screen="lobby"
			message=""
			refresh()
		t.queue_redraw()
		return true
	if screen=="waiting":
		if Rect2(405,452,230,44).has_point(p):
			net.leave()
			screen="lobby"
			message=""
			refresh()
		t.queue_redraw()
		return true
	p.y+=lift
	if Rect2(420,190,110,40).has_point(p): game=17-game   # 8 <-> 9
	elif Rect2(540,190,220,40).has_point(p): quick_match()
	elif Rect2(280,404,230,48).has_point(p): create_room()
	elif Rect2(530,346,230,40).has_point(p): join_room()
	elif Rect2(530,404,230,48).has_point(p):
		close()
		t.say([["intro",0]])
	t.queue_redraw()
	return true

# ---- frame ----------------------------------------------------------------------------
# The Android keyboard covers the lower part of the screen and the game does not resize for it, so raise the lobby by
# as much as the keyboard covers of its bottom edge (the message line under the buttons is the lowest thing, at y=492).
static func lift_for(kb:float,win:float) -> float:
	if kb<=0 or win<=0: return 0.0
	return clampf(492.0-(690.0-kb*690.0/win)+12.0,0.0,200.0)

func update_lift():
	var want=0.0
	if screen=="lobby":
		want=lift_for(DisplayServer.virtual_keyboard_get_height(),DisplayServer.window_get_size().y)
	if absf(want-lift)<0.5: return
	lift=want
	server_edit.position=Vector2(280,276-lift)
	code_edit.position=Vector2(280,346-lift)
	t.queue_redraw()

func process(delta:float):
	if chat_wait>0: chat_wait-=delta
	for s in 2:
		if not bubbles[s].is_empty():
			bubbles[s]["t"]-=delta
			if bubbles[s]["t"]<=0: bubbles[s]={}
			t.queue_redraw()
	if not active: return
	update_lift()
	net.poll(delta)
	while not net.events.is_empty():
		handle(net.events.pop_front())
	if not t.running and not queue.is_empty() and screen=="play":
		begin(queue.pop_front())
	if clock_seat>=0 and t.winner<0 and clock_left>0: clock_left=maxf(0.0,clock_left-delta)
	if not pending_over.is_empty() and queue.is_empty() and not t.running: apply_over()
	if not net.events.is_empty() or t.running: t.queue_redraw()
	diag_clock+=delta
	if diag_clock>1.0:
		diag_clock=0.0
		write_diag()

func handle(m:Dictionary):
	match m["t"]:
		"net":
			match m["state"]:
				"closed":
					message=t.T("net_error")+" "+net.url
					screen="lobby"
					refresh()
				"reconnecting":
					if screen=="play" or screen=="waiting": t.say([["reconnecting",-1]])
		"joined":
			screen="waiting"
			message=""
		"start":
			begin_match(m)
		"clock":
			clock_seat=m["seat"]
			clock_left=float(m["secs"])
			clock_total=maxf(clock_left,1.0) if m["secs"]>0 else clock_total
		"timeout":
			var s=m["state"]
			t.turn=s["turn"]
			net_hand=s["hand"]
			t.hand=net_hand and t.turn==net.seat
			t.called=-1
			awaiting=false
			t.say([["time_up",-1],[("foul_tail" if t.hand else "to_shoot"),t.turn]]," · ")
			t.outcome_fx(true,true)
		"gameover":
			pending_over=m
		"rematch_state":
			rematch_me=m["ready"][net.seat]
			rematch_peer=m["ready"][1-net.seat]
		"result":
			queue.append(m["result"])
		"sync":
			restore(m)
		"peer":
			if m["seat"]!=net.seat:
				peer_online=m["online"]
				t.say([["opp_offline",-1]] if not peer_online else [[("your_turn" if t.turn==net.seat else "their_turn"),-1]])
		"error":
			on_error(m)
		"chat_seen":
			if t.profile.d["chat"] and m["seat"]>=0 and m["seat"]<2 and m["phrase"]<CHAT_PHRASES:
				bubbles[m["seat"]]={"text":t.T("chat_%d"%m["phrase"]),"t":3.0}
			net.note("CHAT seat=%d phrase=%d" % [m["seat"],m["phrase"]])
	t.queue_redraw()

# The server ended the rack outside the table: a resignation, a player who stayed away, or three timeouts in a row.
func apply_over():
	var m=pending_over
	pending_over={}
	t.winner=m["state"]["winner"]
	awaiting=false
	clock_seat=-1
	var loser=1-t.winner
	var why=m["text"]
	if why=="resign": t.say([["reason_resign",loser]])
	elif why=="abandoned": t.say([["reason_abandoned",-1]])
	elif why=="timeouts": t.say([["reason_timeouts",-1],["wins_rack",t.winner]]," ")
	else: t.say([["wins_rack",t.winner]])
	net.clear_saved()
	t.outcome_fx(false,false)
	record_reward()
	t.queue_redraw()

# Online games pay the same xp and coins as a computer game, but only once the rack was really played (5 or more shots).
func record_reward():
	if applied>=5 and net.seat>=0: t.reward=t.profile.record_result(t.winner==net.seat,"",0)

func on_error(m:Dictionary):
	var code=m["code"]
	match code:
		"room_full","no_room":
			message=t.T(code)
			screen="lobby"
			net.leave()
			refresh()
		"bad_token":
			message=t.T("no_room")
			screen="lobby"
			net.leave()
			refresh()
		"duplicate_seq","slow_down":
			pass
		_:
			if awaiting:
				# The server did not take my shot. My local cue-ball move (if any) must not stay: reload the server's table.
				awaiting=false
				placed=false
				if net.ws!=null: net.ws.close()
			t.say([["net_rejected",-1]])

# ---- table state ------------------------------------------------------------------------
func digest() -> String:
	var h=1469598103934665603
	var raw=PackedByteArray()
	raw.resize(8)
	for i in 16:
		for f in 3:
			raw.encode_double(0,t.engine.call(3,f,i))
			h=(h^raw.decode_s64(0))*1099511628211
	var s=""
	for shift in range(60,-1,-4): s+="0123456789abcdef"[(h>>shift)&15]
	return s

# The room's game decides the rack: State.game is 9 for 9-ball, 0 for 8-ball.
func set_game_from(state):
	t.game_type=9 if typeof(state)==TYPE_DICTIONARY and int(state.get("game",0))==9 else 8

func fresh_table():
	t.engine.call(0)
	if t.game_type==9: t.rack_nine()
	t.running=false
	t.winner=-1
	t.called=-1
	t.shots=0
	t.opening=true
	t.hand=false
	t.turn=0
	t.groups=[0,0]
	t.aim=0
	t.power=.85
	t.spin=0
	t.vert=0
	queue.clear()
	applied=0
	awaiting=false
	net_hand=false
	placed=false
	desync=false

func begin_match(m:Dictionary={}):
	set_game_from(m.get("state",{}))
	fresh_table()
	rematch_me=false
	rematch_peer=false
	clock_seat=-1
	pending_over={}
	t.reward={}
	screen="play"
	peer_online=true
	refresh()
	net.status="playing"
	t.say([[("your_turn" if t.turn==net.seat else "their_turn"),-1]])
	if t.sfx!=null: t.sfx.play("joined",-8.0)
	net.note("match started; local rack digest %s" % digest())

# Reconnect: rebuild the table from the server's history and check the digest before acting.
func restore(m:Dictionary):
	set_game_from(m.get("state",{}))
	fresh_table()
	for res in m["history"]: fast_apply(res)
	var s=m["state"]
	t.turn=s["turn"]
	t.groups=[s["groups"][0],s["groups"][1]]
	t.opening=s["opening"]
	t.winner=s["winner"]
	net_hand=s["hand"]
	t.hand=net_hand and t.turn==net.seat
	applied=m["history"].size()
	last_seq=applied-1
	last_digest=m["digest"]
	screen="play" if m["players"][0]!="" and m["players"][1]!="" else "waiting"
	peer_online=true
	refresh()
	var local=digest()
	net.note("restored %d shots; seat %d, turn %d; local digest %s, server digest %s: %s" % [applied,net.seat,t.turn,local,m["digest"],"OK" if local==m["digest"] else "MISMATCH"])
	if local!=m["digest"]:
		desync=true
		t.say([["out_of_sync",-1]])
	elif t.winner>=0:
		t.say([["wins_rack",t.winner]])
	else:
		t.say([[("your_turn" if t.turn==net.seat else "their_turn"),-1]])

func strike(res:Dictionary):
	var i=res["input"]
	if i.has("place"): t.engine.call(4,i["place"][0],i["place"][1])
	t.engine.call(2,i["angle"],i["power"],i["spin"],i["vert"])

func fast_apply(res:Dictionary):
	strike(res)
	for n in 20000:
		if t.engine.call(3,3,0)==0: break
		t.engine.call(1)
	if res["respot8"]: t.engine.call(5)
	if res.get("respot9",false): t.respot_nine()
	t.shots+=1

# Animate one accepted shot, mine or the opponent's: the engine runs in the table's physics loop.
func begin(res:Dictionary):
	current=res
	t.before.clear()
	for i in 16: t.before.append(int(t.read(2,i)))
	t.seen=t.before.duplicate()
	t.pots.clear()
	strike(res)
	t.running=true
	t.shots+=1
	t.old_first=-1
	t.hand=false
	t.say([["moving",-1]])
	t.shot_started(res["input"]["angle"],res["input"]["power"])

# The engine came to rest after an accepted shot: take the server's ruling and compare tables.
func finish():
	var res=current
	var turn_before=t.turn
	t.running=false
	if res["respot8"]: t.engine.call(5)
	if res.get("respot9",false): t.respot_nine()
	applied+=1
	var local=digest()
	var ok=local==res["digest"]
	last_seq=res["seq"]
	last_digest=res["digest"]
	if not ok:
		desync=true
		net.note("DESYNC at shot %d: server %s, local %s" % [res["seq"],res["digest"],local])
	t.turn=res["turn"]
	t.groups=[res["groups"][0],res["groups"][1]]
	t.opening=false
	net_hand=res["hand"]
	t.hand=net_hand and t.turn==net.seat
	t.winner=res["winner"]
	t.called=-1
	t.spin=0
	t.vert=0
	awaiting=false
	placed=false
	net.note("RESULT seq=%d seat=%d pots=%s foul=%s why=%s turn=%d winner=%d digest=%s local=%s %s" % [res["seq"],res["seat"],res["pots"],res["foul"],res["why"],res["turn"],res["winner"],res["digest"],local,"OK" if ok else "DESYNC"])
	if t.winner>=0:
		final_digest=local
		net.note("FINAL winner=%d seat=%d digest=%s shots=%d" % [t.winner,net.seat,local,applied])
		t.say([["wins_rack",t.winner]])
		net.clear_saved()
		record_reward()
	elif not ok:
		t.say([["out_of_sync",-1]])
		if net.ws!=null: net.ws.close()   # reload the server's table through the rejoin path
	elif res["foul"]:
		t.say([["foul_"+res["why"],-1],[("foul_tail" if t.hand else "to_shoot"),t.turn]]," · ")
	else:
		var keep=t.turn==res["seat"]
		t.say([["continues" if keep else "to_shoot",t.turn]]+([["call8",-1]] if t.cleared() and t.turn==net.seat else []))
	if ok: t.outcome_fx(res["foul"],t.turn!=turn_before)
	t.queue_redraw()

# Table.shoot() in online mode: send the shot instead of striking.
func send_shot():
	var shot={"angle":t.aim,"power":t.power,"spin":t.spin,"vert":t.vert,"called":(t.called if t.on_black else -1)}
	if net_hand:
		if not placed: return
		shot["place"]=[t.read(0,0),t.read(1,0)]
	awaiting=true
	net.send_shot(applied,shot)
	t.say([["moving",-1]])
	t.queue_redraw()

func placed_ball():
	placed=true

# ---- drawing --------------------------------------------------------------------------
func draw():
	if not active: return
	if show_diag:
		draw_diag()
		return
	if screen=="play":
		for s in 2:
			if not bubbles[s].is_empty():
				var x=100+s*505
				t.panel(Rect2(x,118,230,32),Color("#e6bb77"),10)
				t.label(Vector2(x+8,140),bubbles[s]["text"],16,Color("#182820"),214,true)
		if chat_open:
			t.panel(Rect2(560,62,300,CHAT_PHRASES*44+16),Color("#142924"),12)
			for i in CHAT_PHRASES:
				t.panel(chat_rect(i),Color("#2c4a41"),8)
				t.label(Vector2(572,96+i*44),t.T("chat_%d"%i),17,t.INK,276,true)
		t.label(Vector2(448,80),net.room,13,t.MUTE,150,true)
		var mine=t.turn==net.seat
		if t.winner>=0: return
		t.label(Vector2(448,102),t.T("your_turn" if mine else "their_turn"),16,t.GOLD if mine else t.INK,150,true)
		return
	t.draw_rect(Rect2(0,0,1040,690),Color(0,0,0,.62))
	t.draw_set_transform(Vector2(0,-lift))
	PREMIUM.surface(t,Rect2(250,170,540,340),Color("#19272d"),18,true)
	t.label(Vector2(280,222),t.T("online"),28,t.GOLD,480)
	if screen=="waiting":
		t.label(Vector2(280,320),net.room,64,t.INK,480,true)
		t.label(Vector2(280,372),t.T("waiting_for")%net.room,17,t.MUTE,480)
		t.label(Vector2(280,432),message,17,t.GOLD,480)
		PREMIUM.surface(t,Rect2(405,452,230,44),Color("#293c40"),10)
		t.label(Vector2(405,483),t.T("back"),18,t.INK,230,true)
		t.draw_set_transform(Vector2.ZERO)
		return
	if screen=="searching":
		t.label(Vector2(280,330),t.T("searching"),24,t.INK,480,true)
		t.label(Vector2(280,380),message,16,t.GOLD,480,true)
		PREMIUM.surface(t,Rect2(405,452,230,44),Color("#293c40"),10)
		t.label(Vector2(405,483),t.T("back"),18,t.INK,230,true)
		t.draw_set_transform(Vector2.ZERO)
		return
	PREMIUM.surface(t,Rect2(420,190,110,40),Color("#293c40"),10)
	t.label(Vector2(420,217),t.T("mode_nine" if game==9 else "mode_eight"),16,t.INK,110,true)
	PREMIUM.surface(t,Rect2(540,190,220,40),t.GOLD,10,true)
	t.label(Vector2(540,217),t.T("quick_match"),17,Color("#182820"),220,true)
	t.label(Vector2(280,268),t.T("server"),14,t.MUTE,480)
	t.label(Vector2(280,338),t.T("room_code"),14,t.MUTE,230)
	PREMIUM.surface(t,Rect2(530,346,230,40),t.GOLD,10,true)
	t.label(Vector2(530,374),t.T("join_room"),18,Color("#182820"),230,true)
	PREMIUM.surface(t,Rect2(280,404,230,48),Color("#293c40"),10)
	t.label(Vector2(280,436),t.T("create_room"),18,t.INK,230,true)
	PREMIUM.surface(t,Rect2(530,404,230,48),Color("#293c40"),10)
	t.label(Vector2(530,436),t.T("back"),18,t.INK,230,true)
	t.label(Vector2(280,486),message,16,t.GOLD,480)
	t.draw_set_transform(Vector2.ZERO)

# ---- diagnostics -------------------------------------------------------------------------
# Everything needed to report a problem: tap the room code or turn banner while playing. The same text is written to
# user://online_diag.txt (every second, when it changes) and each event is printed with an ONLINE prefix (adb logcat -s godot).
func diag_lines() -> Array:
	var info="unknown"
	if FileAccess.file_exists("res://build_info.txt"): info=FileAccess.get_file_as_string("res://build_info.txt").strip_edges().replace("\n"," ")
	var local=digest() if t.engine.is_valid() else "-"
	return ["Room code: %s" % (net.room if net.room!="" else "-"),
		"Seat: %s" % (("%d (Player %d)" % [net.seat,net.seat+1]) if net.seat>=0 else "none"),
		"Status: %s   screen: %s   opponent connected: %s" % [net.status,screen,"yes" if peer_online else "NO"],
		"Server: %s" % (net.url if net.url!="" else "-"),
		"Players: %s / %s" % [net.players[0],net.players[1]],
		"Last accepted shot: %s   shots applied here: %d" % [("#%d" % last_seq) if last_seq>=0 else "none yet",applied],
		"Server digest after it: %s" % (last_digest if last_digest!="" else "-"),
		"Local table digest:     %s  %s" % [local,"(matches)" if last_digest=="" or local==last_digest or t.running or not queue.is_empty() else "(MISMATCH)"],
		"Shot waiting for a reply: %s" % (("seq %d" % int(net.pending["seq"])) if not net.pending.is_empty() else "none"),
		"Turn: seat %d   winner: %d   ball in hand: %s" % [t.turn,t.winner,"yes" if net_hand else "no"],
		"Last problem: %s" % (net.last_error if net.last_error!="" else "none"),
		"Build: %s" % info]

func write_diag():
	if not active: return
	var text="\n".join(diag_lines())+"\n"
	if text==last_written: return
	last_written=text
	var f=FileAccess.open(DIAG_FILE,FileAccess.WRITE)
	if f:
		f.store_string(Time.get_datetime_string_from_system(true)+" UTC\n"+text)
		f.close()

func draw_diag():
	t.draw_rect(Rect2(0,0,1040,690),Color(0,0,0,.72))
	t.panel(Rect2(120,120,800,430),Color("#142924"),14)
	t.label(Vector2(150,160),"Diagnostics (tap to close)",22,t.GOLD,740)
	var y=200
	for line in diag_lines():
		t.label(Vector2(150,y),line,16,t.INK,740)
		y+=27
