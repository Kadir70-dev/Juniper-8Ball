extends Node
# Online account: device-held credentials (random id + secret issued by the server, never a password the player types),
# session tokens, the player's server profile and the global/regional leaderboards. Talks to server/api over HTTP(S) on the
# same host and port as the game WebSocket. Nothing here is needed for offline play.
const FILE = "user://account.cfg"
const REGIONS = ["", "eu", "na", "sa", "as", "af", "oc", "me"]   # "" = global board; codes match server cleanRegion

var id = ""
var secret = ""
var player_name = ""
var region = ""
var token = ""
var me: Dictionary = {}      # server Player: id, name, region, rating, games, wins, losses, xp, coins
var board: Array = []        # leaderboard rows: pos, id, name, rating, games, region
var board_region = ""
var status = ""              # last result for the UI: "", "busy", "ok", or an error key
var base = ""                # http(s)://host:port

func _ready():
	load_saved()

func signed_up() -> bool: return id!="" and secret!=""

func load_saved():
	var c=ConfigFile.new()
	if c.load(FILE)!=OK: return
	id=c.get_value("a","id","")
	secret=c.get_value("a","secret","")
	player_name=c.get_value("a","name","")
	region=c.get_value("a","region","")

func save():
	var c=ConfigFile.new()
	c.set_value("a","id",id)
	c.set_value("a","secret",secret)
	c.set_value("a","name",player_name)
	c.set_value("a","region",region)
	c.save(FILE)

func forget():
	id=""
	secret=""
	token=""
	me={}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))

# ws://host:port/ws -> http://host:port (wss -> https)
static func http_base(ws_url:String) -> String:
	var u=ws_url.strip_edges().replace("wss://","https://").replace("ws://","http://")
	var slash=u.find("/",u.find("://")+3)
	return u if slash<0 else u.substr(0,slash)

# One HTTP call. Returns {"code": HTTP status or 0 on a network failure, "data": parsed JSON or null}.
func call_api(method:int, path:String, body=null, auth:bool=false) -> Dictionary:
	var req=HTTPRequest.new()
	req.timeout=10.0
	add_child(req)
	var headers=PackedStringArray(["Content-Type: application/json"])
	if auth and token!="": headers.append("Authorization: Bearer "+token)
	var err=req.request(base+path,headers,method,JSON.stringify(body) if body!=null else "")
	if err!=OK:
		req.queue_free()
		return {"code":0,"data":null}
	var res=await req.request_completed
	req.queue_free()
	if res[0]!=HTTPRequest.RESULT_SUCCESS: return {"code":0,"data":null}
	return {"code":res[1],"data":JSON.parse_string(res[3].get_string_from_utf8())}

func fail(code:int) -> bool:
	status="acc_net" if code==0 else ("acc_slow" if code==429 else ("acc_banned" if code==403 else ("acc_name" if code==400 else "acc_error")))
	return false

func register_account(name:String, reg:String) -> bool:
	status="busy"
	var r=await call_api(HTTPClient.METHOD_POST,"/auth/register",{"Name":name,"Region":reg})
	if r["code"]!=201 or typeof(r["data"])!=TYPE_DICTIONARY: return fail(r["code"])
	id=r["data"]["player"]["id"]
	secret=r["data"]["secret"]
	token=r["data"]["token"]
	me=r["data"]["player"]
	player_name=me["name"]
	region=me["region"]
	save()
	status="ok"
	return true

func login() -> bool:
	if not signed_up(): return fail(400)
	status="busy"
	var r=await call_api(HTTPClient.METHOD_POST,"/auth/login",{"ID":id,"Secret":secret})
	if r["code"]!=200 or typeof(r["data"])!=TYPE_DICTIONARY: return fail(r["code"])
	token=r["data"]["token"]
	me=r["data"]["player"]
	status="ok"
	return true

# The profile from the server; signs in again once if the token has expired.
func refresh_me() -> bool:
	if token=="" and not await login(): return false
	var r=await call_api(HTTPClient.METHOD_GET,"/me",null,true)
	if r["code"]==401 and await login(): r=await call_api(HTTPClient.METHOD_GET,"/me",null,true)
	if r["code"]!=200 or typeof(r["data"])!=TYPE_DICTIONARY: return fail(r["code"])
	me=r["data"]["player"]
	status="ok"
	return true

func load_board(reg:String) -> bool:
	status="busy"
	var r=await call_api(HTTPClient.METHOD_GET,"/leaderboard?limit=20"+("&region="+reg if reg!="" else ""))
	if r["code"]!=200: return fail(r["code"])
	var rows=r["data"]
	if typeof(rows)==TYPE_DICTIONARY: rows=rows.get("top",rows.get("players",[]))
	board=rows if typeof(rows)==TYPE_ARRAY else []
	board_region=reg
	status="ok"
	return true

# ---- friends and invitations --------------------------------------------------------------------------------------------
var friends: Array = []     # {id, name, rating, status: friends|incoming|outgoing, online}
var friend_code = ""        # my code to give to friends (start of my player id)
var invites: Array = []     # {id, from, name, room, game, expires}

func authed(method:int, path:String, body=null) -> Dictionary:
	if token=="" and not await login(): return {"code":401,"data":null}
	var r=await call_api(method,path,body,true)
	if r["code"]==401 and await login(): r=await call_api(method,path,body,true)
	return r

func load_friends() -> bool:
	var r=await authed(HTTPClient.METHOD_GET,"/friends")
	if r["code"]!=200: return fail(r["code"])
	friends=r["data"]["friends"]
	friend_code=r["data"]["code"]
	status="ok"
	return true

func add_friend(code:String) -> bool:
	var r=await authed(HTTPClient.METHOD_POST,"/friends/add",{"Code":code})
	if r["code"]!=200: return fail(r["code"])
	return await load_friends()

func remove_friend(fid:String) -> bool:
	var r=await authed(HTTPClient.METHOD_POST,"/friends/remove",{"ID":fid})
	if r["code"]!=200: return fail(r["code"])
	return await load_friends()

# Returns the private room code to join, or "" on failure.
func invite(fid:String, game:int) -> String:
	var r=await authed(HTTPClient.METHOD_POST,"/invite",{"ID":fid,"Game":game})
	if r["code"]!=201:
		fail(r["code"])
		return ""
	status="ok"
	return r["data"]["room"]

func load_invites() -> bool:
	var r=await authed(HTTPClient.METHOD_GET,"/invites")
	if r["code"]!=200: return fail(r["code"])
	invites=r["data"]["invites"]
	return true

func logout() -> bool:
	var r=await call_api(HTTPClient.METHOD_POST,"/auth/logout",null,true)
	token=""
	return r["code"]==200
