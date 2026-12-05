extends RefCounted
# Home, venue, profile and shop screens. Drawn by the table node (game); every button is a rect plus an action, so drawing and clicking share one list.
const GOLD = Color("#e6bb77")
const INK = Color("#f2ecdc")
const MUTE = Color("#a5b9b0")
const CARD = Color("#1d3530")
const CARD_HI = Color("#2c4a41")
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
	game.panel(r,col,10)
	game.label(Vector2(r.position.x,r.position.y+r.size.y/2+size*0.35),text,size,Color("#182820") if hot and enabled else (INK if enabled else MUTE),r.size.x-12,true)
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
	if back: button(Rect2(820,86,165,44),"‹ "+T("back"),func(): game.screen="home",false,true,18)

func wallet(x:float, y:float):
	var pr=game.profile
	game.panel(Rect2(x,y,300,64),CARD,12)
	game.label(Vector2(x+16,y+27),T("level")%pr.level(),20,GOLD,120)
	game.panel(Rect2(x+16,y+38,150,8),Color("#101e1e"),4)
	game.panel(Rect2(x+16,y+38,maxf(8.0,150.0*pr.level_progress()),8),GOLD,4)
	game.draw_circle(Vector2(x+198,y+32),9,GOLD,true,-1,true)
	game.label(Vector2(x+214,y+39),str(pr.d["coins"]),22,INK,80)

func draw():
	hits.clear()
	game.draw_rect(Rect2(0,0,1040,690),Color("#101e1e"))
	match game.screen:
		"home": draw_home()
		"venues": draw_venues()
		"profile": draw_profile()
		"shop": draw_shop()
	if toast!="":
		game.panel(Rect2(270,622,500,44),Color("#0b1514"),10)
		game.label(Vector2(270,650),toast,17,GOLD,480,true)

func claim_daily():
	var c=game.profile.claim_daily(today(),yesterday())
	if c>0:
		say(T("coins_gain")%c)
		if game.sfx!=null: game.sfx.play("win",-6.0)

func draw_home():
	var pr=game.profile
	game.label(Vector2(58,76),"JUNIPER",44,GOLD)
	game.label(Vector2(58,106),"BILLIARD CLUB",18,MUTE)
	wallet(682,44)
	var x=58
	button(Rect2(x,150,462,110),T("play"),func(): game.screen="venues",true,true,34)
	button(Rect2(x+486,150,214,110),T("practice"),func(): game.start_match("practice"),false,true,24)
	button(Rect2(x+714,150,210,110),T("two"),func(): game.start_match("two"),false,true,20)
	button(Rect2(x,280,462,70),T("online"),func(): game.start_match("online"),false,true,24)
	button(Rect2(x+486,280,438,70),T("profile"),func(): game.screen="profile",false,true,24)
	button(Rect2(x,370,462,70),T("shop"),func(): game.screen="shop",false,true,24)
	button(Rect2(x+486,370,214,70),T("lang"),func(): game.set_lang(game.I18N.LANGS[(game.I18N.LANGS.find(game.lang)+1)%game.I18N.LANGS.size()]),false,true,18)
	button(Rect2(x+714,370,210,70),T("sound_on" if game.sound else "sound_off"),func(): game.sound=not game.sound,false,true,18)
	# Daily reward card
	var day=game.profile.d["daily_day"]
	var avail=pr.daily_available(today())
	game.panel(Rect2(x,460,924,110),CARD,14)
	game.label(Vector2(x+22,500),T("daily"),24,GOLD,300)
	var next_day=(day+1 if pr.d["daily_date"]==yesterday() else 1)
	if next_day>pr.DAILY.size(): next_day=1
	for i in pr.DAILY.size():
		var on=(i+1)<=day and not avail or ((i+1)<next_day and avail)
		game.panel(Rect2(x+22+i*78,516,70,40),GOLD if on else Color("#101e1e"),8)
		game.label(Vector2(x+22+i*78,542),str(pr.DAILY[i]),16,Color("#182820") if on else INK,70,true)
	if avail: button(Rect2(x+740,486,160,64),T("claim")+" +%d"%pr.DAILY[next_day-1],claim_daily,true,true,18)
	else: game.label(Vector2(x+740,524),T("come_back"),16,MUTE,150,true)
	game.label(Vector2(58,610),T("virtual"),14,MUTE,900)

func draw_venues():
	header(T("choose_venue"),true)
	wallet(520,70)
	var pr=game.profile
	for i in pr.VENUES.size():
		var v=pr.VENUES[i]
		var r=Rect2(58+(i%2)*466,160+(i/2)*140,458,120)
		var locked=pr.level()<v["level"]
		game.panel(r,CARD,14)
		game.label(Vector2(r.position.x+20,r.position.y+38),T("venue_"+v["id"]),26,MUTE if locked else GOLD,260)
		game.label(Vector2(r.position.x+20,r.position.y+70),T("fee")+"  "+str(v["fee"]),17,INK,200)
		game.label(Vector2(r.position.x+20,r.position.y+96),T("prize")+"  "+str(v["prize"]),17,INK,200)
		var ok=pr.can_enter(v["id"])
		var label=T("lock_level")%v["level"] if locked else (T("need_coins") if not ok else T("play"))
		var id=v["id"]
		button(Rect2(r.position.x+288,r.position.y+60,150,44),label,func(): game.start_match("cpu",id),true,ok,16)
	button(Rect2(58,440,924,70),T("free_play"),func(): game.start_match("cpu"),false,true,24)
	game.label(Vector2(58,610),T("virtual"),14,MUTE,900)

func draw_profile():
	header(T("profile"),true)
	var pr=game.profile
	wallet(58,150)
	var stats=[["played","played"],["wins","wins_l"],["losses","losses_l"],["streak","streak"],["best_streak","best_streak"],["best_run","best_run"]]
	for i in stats.size():
		var r=Rect2(58+(i%3)*190,236+(i/3)*90,176,76)
		game.panel(r,CARD,12)
		game.label(Vector2(r.position.x+14,r.position.y+26),T(stats[i][1]),14,MUTE,150)
		game.label(Vector2(r.position.x+14,r.position.y+58),str(pr.d[stats[i][0]]),26,INK,150)
	game.panel(Rect2(58,426,556,70),CARD,12)
	game.label(Vector2(72,452),T("winrate"),14,MUTE,150)
	game.label(Vector2(72,484),"%d%%"%int(round(pr.win_rate()*100.0)),26,INK,150)
	game.label(Vector2(650,150),T("achievements"),22,GOLD,330)
	for i in pr.ACHIEVEMENTS.size():
		var a=pr.ACHIEVEMENTS[i]
		var got=pr.d["ach"].has(a["id"])
		var y=186+i*54
		game.panel(Rect2(650,y,335,46),CARD if got else Color("#14231f"),10)
		game.draw_circle(Vector2(674,y+23),9,GOLD if got else Color("#31463f"),true,-1,true)
		game.label(Vector2(692,y+29),T("ach_"+a["id"]),16,INK if got else MUTE,200)
		game.label(Vector2(895,y+29),"+%d"%a["coins"],15,GOLD if got else MUTE,80)
	game.label(Vector2(58,610),T("virtual"),14,MUTE,900)

func draw_shop():
	header(T("shop"),true)
	wallet(520,70)
	var pr=game.profile
	button(Rect2(58,160,200,44),T("cues"),func(): tab="cue",tab=="cue",true,18)
	button(Rect2(268,160,200,44),T("cloths"),func(): tab="cloth",tab=="cloth",true,18)
	var list=pr.CUES if tab=="cue" else pr.CLOTHS
	var owned=pr.d["owned_cues"] if tab=="cue" else pr.d["owned_cloths"]
	for i in list.size():
		var it=list[i]
		var r=Rect2(58+(i%3)*312,226+(i/3)*160,300,146)
		game.panel(r,CARD,14)
		if tab=="cue":
			game.draw_line(Vector2(r.position.x+24,r.position.y+30),Vector2(r.position.x+272,r.position.y+30),Color(it["color"]),7,true)
			game.draw_line(Vector2(r.position.x+24,r.position.y+30),Vector2(r.position.x+36,r.position.y+30),Color(it["tip"]),7,true)
		else:
			game.panel(Rect2(r.position.x+24,r.position.y+16,252,28),Color(it["color"]),8)
		game.label(Vector2(r.position.x+20,r.position.y+72),T(("cue_" if tab=="cue" else "cloth_")+it["id"]),20,GOLD,236)
		var have=owned.has(it["id"])
		var cur=pr.d[tab]==it["id"]
		var id=it["id"]
		var kind=tab
		if have:
			button(Rect2(r.position.x+20,r.position.y+90,260,40),T("in_use") if cur else T("equip"),func(): pr.equip(kind,id),not cur,not cur,16)
		else:
			var locked=pr.level()<it["level"]
			var can=not locked and pr.d["coins"]>=it["price"]
			var txt=T("lock_level")%it["level"] if locked else (T("buy")+"  "+str(it["price"]))
			button(Rect2(r.position.x+20,r.position.y+90,260,40),txt,func(): pr.buy(kind,id),true,can,16)
	game.label(Vector2(58,610),T("virtual"),14,MUTE,900)

# Result panel extras: what the match paid.
func draw_reward():
	var r=game.reward
	if r.is_empty(): return
	var s=T("xp_gain")%r["xp"]
	if r["coins"]>0: s+="   "+T("coins_gain")%r["coins"]
	game.label(Vector2(290,425),s,16,GOLD,460,true)
	if r["level_up"]: game.label(Vector2(290,205),T("level_up")+"  "+T("level")%r["level"],20,GOLD,460,true)
