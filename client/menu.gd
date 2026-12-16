extends RefCounted
# Home, venue, profile and shop screens. Drawn by the table node (game); every button is a rect plus an action, so drawing and clicking share one list.
const PREMIUM = preload("res://premium.gd")
const GOLD = PREMIUM.GOLD
const INK = Color("#f2ecdc")
const MUTE = Color("#a5b9b0")
const CARD = PREMIUM.SURFACE
const CARD_HI = Color("#293c40")
const VENUE_LEVEL = {"cafe":2,"club":3,"hall":4,"royal":4}   # computer level met in each venue

var game
var hits: Array = []
var tab = "cue"
var toast = ""
var toast_t = 0.0

func _init(g):
	game=g

func T(k:String) -> String: return game.T(k)

func say(s:String):
	toast=s
	toast_t=3.0

func process(delta:float):
	if toast_t>0:
		toast_t-=delta
		if toast_t<=0: toast=""
		game.queue_redraw()

func today() -> String: return Time.get_date_string_from_system()
func yesterday() -> String: return Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system())-86400)

func button(r:Rect2, text:String, action:Callable, hot:bool=false, enabled:bool=true, size:int=20):
	var col=GOLD if hot else CARD_HI
	if not enabled: col=Color("#26332f")
	PREMIUM.surface(game,r,col,12,hot and enabled,enabled)
	game.label(Vector2(r.position.x+6,r.position.y+r.size.y/2+size*0.35),text,size,PREMIUM.DARK_INK if hot and enabled else (INK if enabled else MUTE),r.size.x-12,true)
	if enabled: hits.append({"r":r,"a":action})

func click(p:Vector2) -> bool:
	for h in hits:
		if h["r"].has_point(p):
			if game.sfx!=null: game.sfx.ui()
			h["a"].call()
			game.queue_redraw()
			return true
	return true   # a menu screen swallows every click

func header(title:String, back:bool):
	game.label(Vector2(58,50),"JUNIPER   /   BILLIARD CLUB",18,GOLD)
	game.draw_line(Vector2(55,66),Vector2(985,66),Color("#42554d"))
	game.label(Vector2(58,118),title,34,INK,600)
	if back: button(Rect2(820,86,165,44),"‹ "+T("back"),go_home,false,true,18)

func go_home():
	game.screen="home"
	if name_edit!=null: name_edit.visible=false
	if code_edit!=null: code_edit.visible=false

func wallet(x:float, y:float):
	var pr=game.profile
	PREMIUM.surface(game,Rect2(x,y,300,64),CARD,14)
	game.label(Vector2(x+16,y+27),T("level")%pr.level()+" · "+T("rank_%d"%pr.rank_for(pr.level())),18,GOLD,170)
	game.panel(Rect2(x+16,y+38,150,8),Color("#101e1e"),4)
	game.panel(Rect2(x+16,y+38,maxf(8.0,150.0*pr.level_progress()),8),GOLD,4)
	game.draw_circle(Vector2(x+198,y+32),9,GOLD,true,-1,true)
	game.label(Vector2(x+214,y+39),str(pr.d["coins"]),22,INK,80)

func draw():
	hits.clear()
	if game.screen=="home": PREMIUM.club_background(game)
	else: PREMIUM.background(game)
	match game.screen:
		"home": draw_home()
		"venues": draw_venues()
		"profile": draw_profile()
		"shop": draw_shop()
		"settings": draw_settings()
		"missions": draw_missions()
		"account": draw_account()
		"leaders": draw_leaders()
		"friends": draw_friends()
		"bracket": draw_bracket()
	if toast!="":
		game.panel(Rect2(270,622,500,44),Color("#0b1514"),10)
		game.label(Vector2(270,650),toast,17,GOLD,480,true)

func open_rules():
	game.start_match("practice")
	game.coach=-1
	game.help=true

func claim_daily():
	var c=game.profile.claim_daily(today(),yesterday())
	if c>0:
		say(T("coins_gain")%c)
		if game.sfx!=null: game.sfx.play("win",-6.0)

func home_tile(r:Rect2, title:String, action:Callable, glyph:String, accent:bool=false):
	PREMIUM.surface(game,r,Color("#1a2b2c"),12,accent)
	PREMIUM.icon(game,glyph,r.position+Vector2(30,31))
	game.label(Vector2(r.position.x+54,r.position.y+39),title,19,INK,r.size.x-64)
	hits.append({"r":r,"a":action})

func draw_home():
	var pr=game.profile
	game.label(Vector2(56,50),"JUNIPER",36,GOLD)
	game.label(Vector2(58,77),"BILLIARD CLUB",16,INK)
	wallet(682,23)
	# The cinematic club is the hero, not a screenshot of a UI. All actions remain live.
	game.label(Vector2(58,133),T("mode_eight")+"  /  "+T("mode_nine"),17,GOLD,310)
	var play=Rect2(58,153,300,72)
	PREMIUM.surface(game,play,GOLD,14,true)
	game.label(Vector2(78,199),T("play"),31,PREMIUM.DARK_INK,224)
	game.label(Vector2(306,199),"›",34,PREMIUM.DARK_INK,34,true)
	hits.append({"r":play,"a":func(): game.screen="venues"})
	var online=Rect2(58,239,300,62)
	PREMIUM.surface(game,online,Color("#162b2b"),13,true)
	game.label(Vector2(78,279),T("online"),24,INK,224)
	game.label(Vector2(306,279),"›",28,GOLD,34,true)
	hits.append({"r":online,"a":func(): game.start_match("online")})
	var ready=0
	for id in pr.d["mission_ids"]:
		if pr.mission_progress(id)>=pr.mission(id)["goal"] and not pr.d["mission_claimed"].has(id): ready+=1
	home_tile(Rect2(58,350,222,62),T("practice"),func(): game.start_match("practice"),"practice")
	home_tile(Rect2(292,350,222,62),T("two"),func(): game.start_match("two"),"two")
	home_tile(Rect2(526,350,222,62),T("profile"),func(): game.screen="profile","profile")
	home_tile(Rect2(760,350,222,62),T("missions")+(" (%d)"%ready if ready>0 else ""),open_missions,"missions",ready>0)
	home_tile(Rect2(58,424,300,62),T("shop"),func(): game.screen="shop","shop")
	home_tile(Rect2(370,424,300,62),T("settings"),func(): game.screen="settings","settings")
	home_tile(Rect2(682,424,300,62),T("rules"),open_rules,"rules")
	var x=58.0
	var day=pr.d["daily_day"]
	var avail=pr.daily_available(today())
	PREMIUM.surface(game,Rect2(x,510,924,116),Color("#142324"),16)
	game.label(Vector2(x+22,548),T("daily"),24,GOLD,300)
	var next_day=(day+1 if pr.d["daily_date"]==yesterday() else 1)
	if next_day>pr.DAILY.size(): next_day=1
	for i in pr.DAILY.size():
		var on=(i+1)<=day and not avail or ((i+1)<next_day and avail)
		var r=Rect2(x+22+i*78,562,70,44)
		PREMIUM.surface(game,r,GOLD if on else Color("#0d191a"),8,on,false)
		game.label(Vector2(r.position.x,r.position.y+28),str(pr.DAILY[i]),16,PREMIUM.DARK_INK if on else INK,70,true)
	if avail: button(Rect2(x+740,536,160,68),T("claim")+" +%d"%pr.DAILY[next_day-1],claim_daily,true,true,18)
	else: game.label(Vector2(x+740,575),T("come_back"),16,MUTE,150,true)
	game.label(Vector2(58,653),T("virtual"),14,MUTE,900)

# ---- online account and leaderboards (account.gd does the HTTP; these screens only draw and dispatch) -----------------------
var name_edit: LineEdit = null
var region_i = 1

func acc():
	var a=game.account
	a.base=a.http_base(game.online.normalize_url(game.online.server_edit.text) if game.online!=null else "")
	return a

func show_name_edit(on:bool):
	if name_edit==null:
		name_edit=LineEdit.new()
		name_edit.add_theme_font_override("font",game.font)
		name_edit.add_theme_font_size_override("font_size",20)
		name_edit.max_length=24
		name_edit.position=Vector2(250,236)
		name_edit.size=Vector2(330,44)
		name_edit.placeholder_text="Name"
		game.add_child(name_edit)
	name_edit.visible=on

func open_account():
	game.screen="account"
	var a=acc()
	show_name_edit(not a.signed_up())
	if a.signed_up():
		await a.refresh_me()
		game.queue_redraw()

func do_register():
	var a=acc()
	var n=name_edit.text.strip_edges() if name_edit!=null else ""
	if await a.register_account(n,a.REGIONS[region_i]):
		show_name_edit(false)
		say(T("acc_welcome")%a.player_name)
	game.queue_redraw()

func sign_out():
	game.account.forget()
	show_name_edit(true)

func open_leaders(reg:String=""):
	show_name_edit(false)
	game.screen="leaders"
	await acc().load_board(reg)
	game.queue_redraw()

func acc_status(a) -> String:
	if a.status=="busy": return T("acc_busy")
	if a.status.begins_with("acc_"): return T(a.status)
	return ""

func cycle_region():
	region_i=1+(region_i%(game.account.REGIONS.size()-1))

func draw_account():
	header(T("account"),true)
	var a=game.account
	game.panel(Rect2(58,160,924,330),CARD,14)
	if not a.signed_up():
		game.label(Vector2(80,200),T("acc_none"),17,MUTE,860)
		game.label(Vector2(80,266),T("acc_name_label"),18,INK,160)
		game.label(Vector2(80,330),T("acc_region"),18,INK,160)
		button(Rect2(250,304,170,40),a.REGIONS[region_i].to_upper(),cycle_region,false,true,18)
		button(Rect2(250,380,330,52),T("acc_register"),do_register,true,a.status!="busy",20)
	else:
		var m=a.me
		game.label(Vector2(80,210),str(m.get("name",a.player_name)),30,GOLD,500)
		game.label(Vector2(80,244),T("acc_region")+": "+str(m.get("region",a.region)).to_upper()+"   ·   ID "+a.id.substr(0,8),15,MUTE,600)
		var stats=[["acc_rating",m.get("rating","–")],["acc_games",m.get("games","–")],["wins_l",m.get("wins","–")],["losses_l",m.get("losses","–")]]
		for i in stats.size():
			var x=80+i*220
			game.label(Vector2(x,300),T(stats[i][0]),15,MUTE,200)
			game.label(Vector2(x,340),str(stats[i][1]),30,INK,200)
		button(Rect2(80,400,220,48),T("leaderboard"),open_leaders,true,true,18)
		button(Rect2(320,400,220,48),T("acc_signout"),sign_out,false,true,18)
		button(Rect2(560,400,220,48),T("friends"),open_friends,true,true,18)
	game.label(Vector2(80,470),acc_status(a),16,GOLD,860)
	game.label(Vector2(58,560),T("acc_note"),14,MUTE,920)

func draw_leaders():
	header(T("leaderboard"),true)
	var a=game.account
	var i=0
	for r in a.REGIONS:
		var reg=r
		button(Rect2(58+i*116,150,108,38),T("lb_global") if r=="" else r.to_upper(),func(): open_leaders(reg),a.board_region==r,true,15)
		i+=1
	game.panel(Rect2(58,200,924,410),CARD,14)
	for j in mini(a.board.size(),12):
		var row=a.board[j]
		var y=236+j*31
		var mine=str(row.get("id",""))==a.id and a.id!=""
		var c=GOLD if mine else INK
		game.label(Vector2(80,y),str(row.get("pos",j+1)),17,c,50)
		game.label(Vector2(140,y),str(row.get("name","")),17,c,420)
		game.label(Vector2(600,y),str(row.get("region","")).to_upper(),15,MUTE,60)
		game.label(Vector2(700,y),str(row.get("rating","")),17,c,100)
		game.label(Vector2(820,y),T("acc_games_n")%int(row.get("games",0)),15,MUTE,140)
	if a.board.is_empty(): game.label(Vector2(80,260),acc_status(a) if acc_status(a)!="" else T("lb_empty"),17,MUTE,860)

# ---- friends, invitations and private matches --------------------------------------------------------------------------
var code_edit: LineEdit = null
var friends_game = 8

func show_code_edit(on:bool):
	if code_edit==null:
		code_edit=LineEdit.new()
		code_edit.add_theme_font_override("font",game.font)
		code_edit.add_theme_font_size_override("font_size",18)
		code_edit.max_length=32
		code_edit.position=Vector2(58,172)
		code_edit.size=Vector2(300,40)
		code_edit.placeholder_text="Friend code"
		game.add_child(code_edit)
	code_edit.visible=on

func open_friends():
	show_name_edit(false)
	game.screen="friends"
	var a=acc()
	if not a.signed_up():
		open_account()
		return
	show_code_edit(true)
	await a.load_friends()
	await a.load_invites()
	game.queue_redraw()

func add_friend():
	if await game.account.add_friend(code_edit.text): code_edit.text=""
	game.queue_redraw()

# Both sides end up in the same private room through the normal online flow.
func join_private(room:String, g:int):
	show_code_edit(false)
	game.start_match("online")
	game.online.game=g
	game.online.connect_to(room)

func invite_friend(fid:String):
	var room=await game.account.invite(fid,friends_game)
	if room!="": join_private(room,friends_game)
	game.queue_redraw()

func draw_friends():
	header(T("friends"),true)
	var a=game.account
	button(Rect2(370,172,150,40),T("fr_add"),add_friend,true,true,16)
	game.label(Vector2(540,198),T("fr_your_code")+"  "+a.friend_code.to_upper(),17,GOLD,300)
	button(Rect2(860,172,122,40),T("mode_nine" if friends_game==9 else "mode_eight"),func(): friends_game=17-friends_game,false,true,15)
	var y=228
	for inv in a.invites:
		game.panel(Rect2(58,y,924,44),Color("#2c4a41"),10)
		game.label(Vector2(76,y+29),T("fr_invites")%[str(inv.get("name","")),(T("mode_nine") if int(inv.get("game",8))==9 else T("mode_eight"))],17,INK,640)
		var room=str(inv["room"])
		var g=int(inv.get("game",8))
		button(Rect2(822,y+4,150,36),T("join_room"),func(): join_private(room,g),true,true,15)
		y+=52
	game.panel(Rect2(58,y,924,600-y),CARD,14)
	for i in mini(a.friends.size(),8):
		var f=a.friends[i]
		var ry=y+16+i*44
		game.draw_circle(Vector2(80,ry+16),6,Color("#7fb88a") if f.get("online",false) else Color("#31463f"),true,-1,true)
		game.label(Vector2(98,ry+22),str(f["name"]),18,INK,300)
		game.label(Vector2(420,ry+22),str(f.get("rating","")),16,MUTE,80)
		var fid=str(f["id"])
		match str(f["status"]):
			"friends": button(Rect2(560,ry,180,34),T("fr_invite"),func(): invite_friend(fid),true,true,15)
			"incoming": button(Rect2(560,ry,180,34),T("fr_accept"),func(): game.account.add_friend(fid.substr(0,12)),true,true,15)
			_: game.label(Vector2(560,ry+22),T("fr_pending"),15,MUTE,180)
		button(Rect2(760,ry,180,34),T("fr_remove"),func(): game.account.remove_friend(fid),false,true,15)
	if a.friends.is_empty(): game.label(Vector2(80,y+40),T("fr_none"),16,MUTE,860)
	game.label(Vector2(58,640),acc_status(a),15,GOLD,920)

func open_missions():
	game.profile.refresh_missions(today())
	game.screen="missions"

func claim_mission(id:String):
	var c=game.profile.claim_mission(id)
	if c>0:
		say(T("coins_gain")%c)
		if game.sfx!=null: game.sfx.play("win",-6.0)

func draw_missions():
	header(T("missions"),true)
	wallet(520,70)
	var pr=game.profile
	game.label(Vector2(58,160),T("missions_sub"),17,MUTE,600)
	for i in pr.d["mission_ids"].size():
		var id=pr.d["mission_ids"][i]
		var m=pr.mission(id)
		var y=190+i*120
		var got=pr.mission_progress(id)
		game.panel(Rect2(58,y,924,104),CARD,14)
		game.label(Vector2(80,y+40),T("mission_"+id),24,GOLD,520)
		game.panel(Rect2(80,y+60,420,10),Color("#101e1e"),5)
		game.panel(Rect2(80,y+60,maxf(10.0,420.0*got/m["goal"]),10),GOLD,5)
		game.label(Vector2(512,y+72),"%d / %d"%[got,m["goal"]],16,INK,90)
		game.label(Vector2(610,y+40),"+%d  ·  %s"%[m["coins"],T("xp_gain")%m["xp"]],16,INK,180)
		var claimed=pr.d["mission_claimed"].has(id)
		var done=got>=m["goal"]
		button(Rect2(800,y+28,160,48),T("claimed") if claimed else T("claim"),func(): claim_mission(id),done and not claimed,done and not claimed,18)
	game.label(Vector2(58,632),T("virtual"),14,MUTE,900)

func draw_venues():
	header(T("choose_venue"),true)
	wallet(520,70)
	var pr=game.profile
	for i in pr.VENUES.size():
		var v=pr.VENUES[i]
		var r=Rect2(58+(i%2)*466,160+(i/2)*140,458,120)
		var locked=pr.level()<v["level"]
		PREMIUM.surface(game,r,CARD,14,not locked)
		var venue_colors=[Color("#1e644f"),Color("#28426a"),Color("#7a303d"),Color("#24564a")]
		PREMIUM.mini_table(game,Rect2(r.position+Vector2(310,12),Vector2(124,40)),venue_colors[i])
		game.label(Vector2(r.position.x+20,r.position.y+38),T("venue_"+v["id"]),26,MUTE if locked else GOLD,260)
		game.label(Vector2(r.position.x+20,r.position.y+70),T("free_entry"),17,INK,200)
		game.label(Vector2(r.position.x+20,r.position.y+96),T("prize")+"  "+str(v["prize"]),17,INK,200)
		var ok=pr.can_enter(v["id"])
		var label=T("lock_level")%v["level"] if locked else (T("need_coins") if not ok else T("play"))
		var id=v["id"]
		button(Rect2(r.position.x+288,r.position.y+60,150,44),label,func(): game.start_match("cpu",id),true,ok,16)
	button(Rect2(58,440,450,60),T("free_play"),func(): game.start_match("cpu"),false,true,22)
	button(Rect2(520,440,226,60),T("nine_cpu"),func(): game.start_match("cpu","",9),false,true,17)
	button(Rect2(756,440,226,60),T("nine_two"),func(): game.start_match("two","",9),false,true,17)
	var tr=pr.TOURNAMENT
	var tok=pr.can_enter_tournament()
	game.panel(Rect2(58,512,924,86),CARD,14)
	game.label(Vector2(78,546),T("tournament"),26,GOLD if pr.level()>=tr["level"] else MUTE,260)
	game.label(Vector2(78,576),T("tour_sub")+"  ·  "+T("free_entry")+"  ·  "+T("prize")+" "+str(tr["prize"]),15,INK,500)
	var tlabel=[T("lock_level")%tr["level"],T("lock_level")%tr["level"]] if pr.level()<tr["level"] else ([T("need_coins"),T("need_coins")] if not tok else [T("mode_eight"),T("mode_nine")])
	button(Rect2(600,528,170,52),tlabel[0],func(): game.start_match("tour"),true,tok,16)
	button(Rect2(782,528,180,52),tlabel[1],func(): game.start_match("tour","",9),true,tok,16)
	game.label(Vector2(58,630),T("virtual"),14,MUTE,900)

# Bracket between tournament rounds: three columns of match cards, the player's gold, winners bright, losers dim.
func draw_bracket():
	var b=game.bracket
	if b==null:
		go_home()
		return
	header(game.mode_text(),false)
	button(Rect2(820,86,165,44),"‹ "+T("back"),func(): game.leave_bracket(),false,true,18)
	var xs=[58,368,678]
	for r in b.ROUNDS:
		game.label(Vector2(xs[r],178),T("tour_round")%[r+1,b.ROUNDS],15,MUTE,250)
		var ms=b.matches(r)
		var count=b.SIZE>>(r+1)
		for i in count:
			var cy=230.0+104.0*(i*(1<<r))+52.0*((1<<r)-1)   # centred between the two matches that feed it
			var rect=Rect2(xs[r],cy-32,250,64)
			var m=ms[i] if i<ms.size() else {}
			var own=not m.is_empty() and (m["a"]==0 or m["b"]==0)
			PREMIUM.surface(game,rect,CARD,10,own)
			game.draw_line(Vector2(rect.position.x+10,rect.position.y+32),Vector2(rect.end.x-10,rect.position.y+32),Color("#435856"),1,true)
			for side in 2:
				var id=-1
				if not m.is_empty(): id=m["a"] if side==0 else m["b"]
				var y=rect.position.y+26+side*28
				var nm="—"
				var col=MUTE
				if id>=0:
					nm=T("you").capitalize() if id==0 else b.name_of(id)
					col=GOLD if id==0 else INK
					if m["winner"]!=-1 and m["winner"]!=id: col=MUTE
				game.label(Vector2(rect.position.x+14,y),nm,18,col,220)
			if r<b.ROUNDS-1:
				var next_y=230.0+104.0*((i/2)*(1<<(r+1)))+52.0*((1<<(r+1))-1)
				var middle=rect.end.x+30
				game.draw_line(Vector2(rect.end.x,cy),Vector2(middle,cy),Color("#758e82"),2,true)
				game.draw_line(Vector2(middle,cy),Vector2(middle,next_y),Color("#758e82"),2,true)
				game.draw_line(Vector2(middle,next_y),Vector2(xs[r+1],next_y),Color("#758e82"),2,true)
	var opp=b.opponent()
	if opp>=0 and game.tour_round>=0:
		game.label(Vector2(678,606),b.name_of(opp)+" · "+T("lv%d"%game.level),17,INK,300)
	button(Rect2(678,520,300,64),T("tour_play")%(game.tour_round+1),func(): game.play_round(),true,true,22)

func draw_profile():
	header(T("profile"),true)
	var pr=game.profile
	wallet(58,150)
	var stats=[["played","played"],["wins","wins_l"],["losses","losses_l"],["streak","streak"],["best_streak","best_streak"],["best_run","best_run"]]
	for i in stats.size():
		var r=Rect2(58+(i%3)*190,236+(i/3)*90,176,76)
		PREMIUM.surface(game,r,CARD,12)
		game.label(Vector2(r.position.x+14,r.position.y+26),T(stats[i][1]),14,MUTE,150)
		game.label(Vector2(r.position.x+14,r.position.y+58),str(pr.d[stats[i][0]]),26,INK,150)
	game.panel(Rect2(58,426,556,70),CARD,12)
	game.label(Vector2(72,452),T("winrate"),14,MUTE,150)
	game.label(Vector2(72,484),"%d%%"%int(round(pr.win_rate()*100.0)),26,INK,150)
	game.label(Vector2(650,150),T("achievements"),22,GOLD,330)
	for i in pr.ACHIEVEMENTS.size():
		var a=pr.ACHIEVEMENTS[i]
		var got=pr.d["ach"].has(a["id"])
		var y=186+i*48
		game.panel(Rect2(650,y,335,42),CARD if got else Color("#14231f"),10)
		game.draw_circle(Vector2(674,y+21),9,GOLD if got else Color("#31463f"),true,-1,true)
		game.label(Vector2(692,y+27),T("ach_"+a["id"]),16,INK if got else MUTE,200)
		game.label(Vector2(895,y+27),"+%d"%a["coins"],15,GOLD if got else MUTE,80)
	button(Rect2(478,560,160,44),T("friends"),open_friends,false,true,17)
	button(Rect2(650,560,160,44),T("account"),open_account,false,true,17)
	button(Rect2(822,560,160,44),T("leaderboard"),open_leaders,false,true,17)
	game.label(Vector2(58,610),T("virtual"),14,MUTE,900)

func shop_card_rect(i:int) -> Rect2:
	# Both catalogs fit two rows. Keep the footer and debug reward out of all card bounds.
	return Rect2(58+(i%4)*234,226+(i/4)*174,222,158)

func draw_shop():
	header(T("shop"),true)
	wallet(504,78)
	var pr=game.profile
	button(Rect2(58,160,200,44),T("cues"),func(): tab="cue",tab=="cue",true,18)
	button(Rect2(268,160,200,44),T("cloths"),func(): tab="cloth",tab=="cloth",true,18)
	var col=pr.collection()
	game.label(Vector2(490,190),T("collection")%[col.x,col.y],16,GOLD,200)
	var list=pr.CUES if tab=="cue" else pr.CLOTHS
	var owned=pr.d["owned_cues"] if tab=="cue" else pr.d["owned_cloths"]
	for i in list.size():
		var it=list[i]
		var r=shop_card_rect(i)
		var have=owned.has(it["id"])
		var cur=pr.d[tab]==it["id"]
		PREMIUM.surface(game,r,CARD,14,cur)
		if tab=="cue":
			game.panel(Rect2(r.position+Vector2(12,12),Vector2(198,52)),Color("#0e1b1c"),9)
			PREMIUM.cue_preview(game,r.position+Vector2(23,48),r.position+Vector2(199,28),Color(it["color"]),Color(it["tip"]),8)
		else:
			PREMIUM.mini_table(game,Rect2(r.position.x+21,r.position.y+12,180,52),Color(it["color"]))
		game.label(r.position+Vector2(15,91),T(("cue_" if tab=="cue" else "cloth_")+it["id"]),20,GOLD,192)
		var id=it["id"]
		var kind=tab
		var action_rect=Rect2(r.position+Vector2(12,105),Vector2(198,41))
		if have:
			button(action_rect,T("in_use") if cur else T("equip"),func(): pr.equip(kind,id),not cur,not cur,16)
		else:
			var locked=pr.level()<it["level"]
			var can=not locked and pr.d["coins"]>=it["price"]
			var txt=T("lock_level")%it["level"] if locked else (T("buy")+"  "+str(it["price"]))
			button(action_rect,txt,func(): pr.buy(kind,id),true,can,16)
	if game.monetize!=null and game.monetize.enabled and game.monetize.available():
		button(Rect2(58,578,300,44),T("test_ad")%game.monetize.PLACEMENTS["shop_bonus"],func():
			var c=game.monetize.rewarded("shop_bonus",pr,today())
			if c>0: say(T("coins_gain")%c),false,true,15)
	game.label(Vector2(58,655),T("virtual"),14,MUTE,900)

# Result panel extras: what the match paid.
func draw_reward():
	var r=game.reward
	if r.is_empty(): return
	var s=T("xp_gain")%r["xp"]
	if r["coins"]>0: s+="   "+T("coins_gain")%r["coins"]
	game.label(Vector2(290,425),s,16,GOLD,460,true)
	if r["level_up"]: game.label(Vector2(290,205),T("level_up")+"  "+T("level")%r["level"],20,GOLD,460,true)

func toggle_setting(key:String):
	game.profile.d[key]=not game.profile.d[key]
	game.profile.save()
	game.apply_settings()

func set_volume(v:int):
	game.profile.d["volume"]=clampi(v,0,100)
	game.profile.save()
	game.apply_settings()
	if game.sfx!=null: game.sfx.play("ui_tap")

func cycle_aim_speed():
	var order=["normal","fast","slow"]
	game.profile.d["aim_speed"]=order[(order.find(game.profile.d["aim_speed"])+1)%3]
	game.profile.save()

func cycle_guide():
	var order=["full","short","off"]
	game.profile.d["guide"]=order[(order.find(game.profile.d["guide"])+1)%3]
	game.profile.save()

var reset_armed = false
func reset_progress():
	if not reset_armed:
		reset_armed=true
		say(T("reset_confirm"))
		return
	reset_armed=false
	game.profile.reset()
	game.profile.save()
	game.apply_settings()

# Replays the first-match coach marks on the next practice table.
func replay_tutorial():
	game.profile.d["tutorial_done"]=false
	game.profile.save()
	game.start_match("practice")

const SET_Y = 156
const SET_STEP = 58

func draw_settings():
	header(T("settings"),true)
	var pr=game.profile
	var rows=[T("settings_volume"),T("settings_guide"),T("settings_motion"),T("settings_haptics"),T("lang"),T("settings_aim_speed"),T("settings_chat")]
	for i in rows.size():
		var y=SET_Y+i*SET_STEP
		game.panel(Rect2(58,y,924,48),CARD,12)
		game.label(Vector2(78,y+31),rows[i],20,INK,300)
	var b=func(i:int) -> float: return SET_Y+i*SET_STEP+5
	# volume: minus, value, plus
	button(Rect2(660,b.call(0),56,38),"–",func(): set_volume(game.profile.d["volume"]-25),false,true,24)
	game.label(Vector2(724,b.call(0)+28),T("vol_pct")%pr.d["volume"],20,GOLD,100,true)
	button(Rect2(830,b.call(0),56,38),"+",func(): set_volume(game.profile.d["volume"]+25),false,true,24)
	button(Rect2(660,b.call(1),226,38),T("guide_"+pr.d["guide"]),cycle_guide,true,true,18)
	button(Rect2(660,b.call(2),226,38),T("on") if pr.d["reduced"] else T("off"),func(): toggle_setting("reduced"),pr.d["reduced"],true,18)
	button(Rect2(660,b.call(3),226,38),T("on") if pr.d["haptics"] else T("off"),func(): toggle_setting("haptics"),pr.d["haptics"],true,18)
	button(Rect2(660,b.call(4),226,38),T("lang"),func(): game.set_lang(game.I18N.LANGS[(game.I18N.LANGS.find(game.lang)+1)%game.I18N.LANGS.size()]),false,true,18)
	button(Rect2(660,b.call(5),226,38),T("speed_"+pr.d["aim_speed"]),cycle_aim_speed,false,true,18)
	button(Rect2(660,b.call(6),226,38),T("on") if pr.d["chat"] else T("off"),func(): toggle_setting("chat"),pr.d["chat"],true,18)
	button(Rect2(58,580,300,44),T("reset_progress"),reset_progress,false,true,16)
	button(Rect2(372,580,300,44),T("replay_tutorial"),replay_tutorial,false,true,16)
	if game.monetize.available():   # debug builds only: the test provider never exists in a release build
		button(Rect2(686,580,296,44),T("test_ads")+": "+(T("on") if game.monetize.enabled else T("off")),func(): game.monetize.enabled=not game.monetize.enabled,game.monetize.enabled,true,16)
	game.label(Vector2(58,656),T("virtual"),14,MUTE,900)

# ---- first-match coach marks -----------------------------------------------------------------------------------------------
const COACH = [Rect2(100,130,840,440),Rect2(962,126,70,456),Rect2(94,600,150,72),Rect2(770,605,171,60),Rect2(95,55,850,63)]

func draw_coach():
	var step=game.coach
	var r:Rect2=COACH[step]
	var dim=Color(0,0,0,.62)
	game.draw_rect(Rect2(0,0,1040,r.position.y),dim)
	game.draw_rect(Rect2(0,r.end.y,1040,690-r.end.y),dim)
	game.draw_rect(Rect2(0,r.position.y,r.position.x,r.size.y),dim)
	game.draw_rect(Rect2(r.end.x,r.position.y,1040-r.end.x,r.size.y),dim)
	game.draw_rect(r,GOLD,false,2.5)
	var box_y=(r.position.y+r.size.y+14) if r.end.y<420 else (r.position.y-168 if r.position.y>300 else 360)
	if step==0 or step==1: box_y=170
	var box=Rect2(220,box_y,600,150)
	game.panel(box,Color("#1d3530"),14)
	game.label(Vector2(box.position.x+22,box.position.y+36),T("step_of")%[step+1,COACH.size()],14,MUTE,200)
	game.label(Vector2(box.position.x+22,box.position.y+70),T("coach_%d"%(step+1)),19,INK,556)
	coach_buttons=[Rect2(box.position.x+22,box.position.y+100,120,38),Rect2(box.end.x-162,box.position.y+100,140,38)]
	game.panel(coach_buttons[0],CARD_HI,8)
	game.label(Vector2(coach_buttons[0].position.x,coach_buttons[0].position.y+26),T("skip"),16,INK,120,true)
	game.panel(coach_buttons[1],GOLD,8)
	game.label(Vector2(coach_buttons[1].position.x,coach_buttons[1].position.y+26),T("got_it") if step==COACH.size()-1 else T("next"),17,Color("#182820"),140,true)

var coach_buttons: Array = []
func coach_click(p:Vector2):
	if coach_buttons.size()==2 and coach_buttons[0].has_point(p): end_coach()
	elif coach_buttons.size()==2 and coach_buttons[1].has_point(p):
		if game.coach>=COACH.size()-1: end_coach()
		else: game.coach+=1
		if game.sfx!=null: game.sfx.ui()

func end_coach():
	game.coach=-1
	game.profile.d["tutorial_done"]=true
	game.profile.save()
