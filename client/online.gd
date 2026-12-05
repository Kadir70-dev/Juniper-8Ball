extends RefCounted
# Online session: one WebSocket (binary protobuf, see pb.gd) to the authoritative server, with automatic reconnect and a saved
# session so a restarted client takes its seat back. The session never decides anything about the game: it moves messages.
# Table drains `events` every frame; each is a decoded message plus {"t":"net","state":...} connection changes.
const PB = preload("res://pb.gd")
const SESSION_FILE = "user://online_session.json"
const RETRY_SECONDS = 1.0
var url = ""
var room = ""
var player_name = "Player"
var token = ""
var seat = -1
var players = ["",""]
var status = "idle"   # idle, connecting, waiting, playing, reconnecting, closed
var events: Array = []
var pending: Dictionary = {}   # shot sent but not yet seen in a result: {"seq":n,"shot":{...}}
var frozen = false             # debug driver only: stop reading, as if the app were suspended or dying
var ws: WebSocketPeer = null
var intent: Dictionary = {}
var retry = 0.0
var opened = false
var log_enabled = true
var last_error = ""           # last server error or connection problem, for the diagnostics panel

func note(msg:String):
	if log_enabled: print("ONLINE ",msg)

var auth_token = ""   # session token from account.gd, when the player has an online account

func create_or_join(server_url:String,room_code:String,name:String,game:int=8):
	url=server_url
	room=room_code
	player_name=name
	token=""
	seat=-1
	pending={}
	intent={"t":"join","room":room,"name":player_name,"game":(9 if game==9 else 0)}
	connect_now("connecting")

# Take a saved seat back (after the app was closed or killed).
func resume(saved:Dictionary):
	url=saved["url"]
	room=saved["room"]
	token=saved["token"]
	seat=int(saved["seat"])
	player_name=saved.get("name","Player")
	pending=saved.get("pending",{})
	intent={"t":"rejoin","room":room,"token":token}
	connect_now("reconnecting")

func connect_now(state:String):
	status=state
	opened=false
	ws=WebSocketPeer.new()
	# Wi-Fi drops and sleeping phones leave half-open sockets: ping every 5 s and close when unanswered, then reconnect.
	ws.heartbeat_interval=5.0
	# A rejoin sends the whole shot history in one message; the 64 KB default would silently drop a long game.
	ws.inbound_buffer_size=1<<20
	ws.max_queued_packets=4096
	var target=url
	if auth_token!="": target+=("&" if "?" in url else "?")+"token="+auth_token.uri_encode()   # accounts: the server binds the seat to this player
	var err=ws.connect_to_url(target)
	if err!=OK:
		note("connect failed to start: %s" % error_string(err))
		last_error="cannot connect to %s: %s" % [url,error_string(err)]
		lost()
	else:
		note("connecting to %s as %s (%s)" % [url,player_name,intent["t"]])
	events.append({"t":"net","state":state})

func lost():
	ws=null
	if token=="":
		status="closed"   # never got a seat: report, do not loop
		events.append({"t":"net","state":"closed"})
		return
	status="reconnecting"
	retry=RETRY_SECONDS
	events.append({"t":"net","state":"reconnecting"})

func poll(delta:float):
	if ws==null:
		if status=="reconnecting" and not frozen:
			retry-=delta
			if retry<=0:
				intent={"t":"rejoin","room":room,"token":token}
				connect_now("reconnecting")
		return
	if frozen: return
	ws.poll()
	match ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not opened:
				opened=true
				send(intent)
			while ws!=null and ws.get_available_packet_count()>0:
				handle(PB.decode(ws.get_packet()))
		WebSocketPeer.STATE_CLOSED:
			note("connection closed (code %d)" % ws.get_close_code())
			if not opened: last_error="could not reach %s" % url
			lost()

func send(m:Dictionary):
	if ws!=null and ws.get_ready_state()==WebSocketPeer.STATE_OPEN:
		ws.send(PB.encode(m))

func send_shot(seq:int,shot:Dictionary):
	# Saved before it is sent: if the app dies after the server accepts the shot, the next start can tell it was applied.
	pending={"seq":seq,"shot":shot}
	save()
	note("sending shot seq=%d" % seq)
	send({"t":"shot","seq":seq,"shot":shot})

func handle(m:Dictionary):
	match m.get("t",""):
		"joined":
			token=m["token"]
			seat=m["seat"]
			players=m["players"]
			status="waiting"
			save()
			note("joined room %s as seat %d, rack digest %s, sim %d" % [room,seat,m["digest"],m["sim"]])
		"start":
			players=m["players"]
			status="playing"
			note("start: %s vs %s" % [players[0],players[1]])
		"sync":
			players=m["players"]
			status="playing" if players[0]!="" and players[1]!="" else "waiting"
			var applied=false
			if not pending.is_empty():
				applied=m["history"].size()>int(pending["seq"])
				note("rejoined; server history has %d shots; pending shot seq=%d %s" % [m["history"].size(),pending["seq"],"is already applied, not resent" if applied else "was not applied, resending"])
			else:
				note("rejoined; server history has %d shots" % m["history"].size())
			events.append(m)
			if not pending.is_empty():
				if applied: pending={}
				else: send({"t":"shot","seq":pending["seq"],"shot":pending["shot"]})
				save()
			return
		"result":
			if not pending.is_empty() and m["seq"]==int(pending["seq"]) and m["seat"]==seat:
				pending={}
				save()
			if m["result"]["winner"]>=0: clear_saved()
		"error":
			note("server error %s: %s" % [m["code"],m["text"]])
			last_error="%s: %s" % [m["code"],m["text"]]
			if m["code"]=="duplicate_seq" and not pending.is_empty() and m["seq"]==int(pending["seq"]):
				pending={}   # the server already has this shot
				save()
		"gameover":
			clear_saved()
		"badversion":
			note("server speaks another protocol version")
			return
		"":
			return
	events.append(m)

func save():
	if token=="": return
	var f=FileAccess.open(SESSION_FILE,FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"url":url,"room":room,"token":token,"seat":seat,"name":player_name,"pending":pending}))
		f.close()

func clear_saved():
	if FileAccess.file_exists(SESSION_FILE): DirAccess.remove_absolute(ProjectSettings.globalize_path(SESSION_FILE))

static func load_saved() -> Dictionary:
	if not FileAccess.file_exists(SESSION_FILE): return {}
	var d=JSON.parse_string(FileAccess.get_file_as_string(SESSION_FILE))
	if typeof(d)==TYPE_DICTIONARY and d.has("token") and d.has("room") and d.has("url"): return d
	return {}

# Give the rack up: tell the server, flush the message, then leave.
func resign():
	if ws!=null and ws.get_ready_state()==WebSocketPeer.STATE_OPEN:
		send({"t":"resign"})
		ws.poll()

func leave():
	if ws!=null: ws.close()
	ws=null
	status="idle"
	token=""
	pending={}
	clear_saved()
