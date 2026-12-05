extends SceneTree
# Online account against a real server (scripts/account-proof.sh starts juniperd with PostgreSQL): register, sign in,
# profile, global and regional leaderboards, name validation, and the WebSocket refusing a missing/forged token.
const ACCOUNT = preload("res://account.gd")
var failures=0
func check(ok:bool,msg:String):
	print(("PASS " if ok else "FAIL ")+msg)
	if not ok: failures+=1
func _initialize(): call_deferred("run")
func ws_opens(url:String) -> bool:
	var ws=WebSocketPeer.new()
	if ws.connect_to_url(url)!=OK: return false
	for i in 200:
		ws.poll()
		var s=ws.get_ready_state()
		if s==WebSocketPeer.STATE_OPEN:
			ws.close()
			return true
		if s==WebSocketPeer.STATE_CLOSED: return false
		await create_timer(0.02).timeout
	return false
func run():
	var ws_url=OS.get_environment("JUNIPER_WS")
	var a=ACCOUNT.new()
	root.add_child(a)
	a.forget()
	a.base=ACCOUNT.http_base(ws_url)
	check(a.base.begins_with("http://127.0.0.1:"),"http base from %s is %s"%[ws_url,a.base])
	check(not await a.register_account("   ","eu") and a.status=="acc_name","an empty name is refused (%s)"%a.status)
	check(await a.register_account("Ana","eu"),"register Ana in EU (%s)"%a.status)
	check(a.signed_up() and a.token!="" and a.me.get("region","")=="eu","id, secret, token and region kept")
	var b=ACCOUNT.new()
	root.add_child(b)
	check(b.signed_up() and b.id==a.id,"credentials reload from user://account.cfg")
	b.base=a.base
	check(await b.login() and b.token!="","sign in with the saved id and secret")
	b.token="forged"
	check(await b.refresh_me() and b.me.get("name","")=="Ana","an expired or bad token signs in again and loads /me")
	check(await a.load_board("") and typeof(a.board)==TYPE_ARRAY,"global leaderboard loads (%d rows)"%a.board.size())
	check(await a.load_board("eu") and a.board_region=="eu","regional leaderboard loads (%d rows)"%a.board.size())
	check(not await ws_opens(ws_url),"/ws refuses a connection without a token")
	check(not await ws_opens(ws_url+"?token=forged"),"/ws refuses a forged token")
	check(await ws_opens(ws_url+"?token="+a.token.uri_encode()),"/ws accepts the account's token")
	var bad=ACCOUNT.new()
	root.add_child(bad)
	bad.base=a.base
	bad.id=a.id
	bad.secret="wrong"
	check(not await bad.login() and bad.status=="acc_error" and bad.token=="","a wrong secret does not sign in (%s)"%bad.status)
	a.forget()
	print("Account fixture failures: ",failures)
	quit(1 if failures else 0)
