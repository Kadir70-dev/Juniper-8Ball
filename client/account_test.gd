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
	# friends and an invitation to a private room
	var ana_token=a.token
	var ben=ACCOUNT.new()
	root.add_child(ben)
	ben.base=a.base
	check(await ben.register_account("Ben","as"),"register Ben")
	a.token=ana_token
	check(await a.load_friends() and a.friend_code.length()==10,"friend code %s"%a.friend_code)
	check(await ben.add_friend(a.friend_code) and ben.friends.size()==1 and ben.friends[0]["status"]=="outgoing","Ben asks Ana by code")
	check(await a.load_friends() and a.friends[0]["status"]=="incoming","Ana sees the request")
	check(await a.add_friend(ben.id.substr(0,12)) and a.friends[0]["status"]=="friends","Ana accepts")
	check(await a.load_friends() and a.friends[0]["online"],"Ben shows as online to Ana")
	var room=await a.invite(ben.id,9)
	check(room.begins_with("F") and room.length()==6,"Ana invites Ben to 9-ball: room %s"%room)
	check(await ben.load_invites() and ben.invites.size()==1 and ben.invites[0]["room"]==room and int(ben.invites[0]["game"])==9,"Ben sees the invitation")
	var ben_token=ben.token
	check(await ben.logout(),"Ben logs out")
	ben.token=ben_token
	var after=await ben.call_api(HTTPClient.METHOD_GET,"/me",null,true)
	check(after["code"]==401,"Ben's old token no longer reads /me (%d)"%after["code"])
	ben.forget()
	a.forget()
	print("Account fixture failures: ",failures)
	quit(1 if failures else 0)
