extends RefCounted
# Offline table variants and device-local cosmetic progress.
const FILE = "user://club.cfg"
const FELTS = ["#237963","#31587b","#883d52"]
const CUES = ["#d1ae79","#d2dce0","#875b38"]
const VARIANTS = ["eight","nine","sprint","cup","target_shot"]
var t
var menu = false
var variant = "eight"
var guide = true
var felt = 0
var cue = 0
var xp = 0
var best = 0
var today = ""
var daily_pots = 0
var remaining = 0.0
var score = 0
var round_index = 0
var target = 1
var target_point = Vector2(615,275)

func _init(table):
	t=table
	var c=ConfigFile.new()
	if c.load(FILE)==OK:
		guide=c.get_value("club","guide",true)
		felt=clampi(c.get_value("club","felt",0),0,2)
		cue=clampi(c.get_value("club","cue",0),0,2)
		xp=maxi(c.get_value("club","xp",0),0)
		best=maxi(c.get_value("club","best",0),0)
		today=c.get_value("club","day","")
		daily_pots=clampi(c.get_value("club","pots",0),0,5)

func save():
	var c=ConfigFile.new()
	var values={"guide":guide,"felt":felt,"cue":cue,"xp":xp,"best":best,"day":today,"pots":daily_pots}
	for k in values: c.set_value("club",k,values[k])
	c.save(FILE)

func refresh_day():
	var day=Time.get_date_string_from_system()
	if day!=today:
		today=day
		daily_pots=0

func rack():
	target=1
	score=0
	remaining=60.0
	if variant=="cup":
		t.cpu=true
		t.practice=false
		t.level=[2,3,4][round_index]
	if variant=="target_shot":
		for i in range(1,16): t.engine.call(7,i)
		t.engine.call(6,1,440,235)
	if variant=="nine":
		var order=[1,3,4,2,9,5,6,7,8]
		var n=0
		for i in range(1,16): t.engine.call(7,i)
		for col in 5:
			var rows=3-absi(2-col)
			for row in rows:
				t.engine.call(6,order[n],560+17.4*col,200+20.1*(row-(rows-1)*0.5))
				n+=1

func before_shot():
	if variant=="nine":
		for i in range(1,10):
			if t.read(2,i)<0:
				target=i
				break

func progress(count:int):
	if t.is_online() or (t.cpu and t.turn==1) or count<=0: return
	refresh_day()
	var was=daily_pots
	daily_pots=mini(5,was+count)
	xp+=count
	if was<5 and daily_pots==5: xp+=10
	save()

func resolve_nine(first:int,made:bool,scratch:bool):
	var old=t.turn
	var bad_break=t.opening and not made and t.read(6)<4
	var foul=scratch or first!=target or bad_break or (not made and t.read(5)==0)
	if 9 in t.pots:
		if foul: t.engine.call(12)
		else: t.winner=t.turn
	if not foul: progress(t.pots.size())
	t.opening=false
	t.hand=foul
	t.called=-1
	t.spin=0
	t.vert=0
	if t.winner>=0:
		t.say([["wins_rack",t.winner]])
	elif foul:
		t.turn=1-t.turn
		var reason="foul_scratch" if scratch else ("foul_first" if first!=target else ("foul_break" if bad_break else "foul_rail"))
		t.say([[reason,-1],["foul_tail",t.turn]]," · ")
	else:
		if not made: t.turn=1-t.turn
		t.say([["continues" if made else "to_shoot",t.turn]])
	before_shot()
	t.cpu_delay=.55
	t.outcome_fx(foul,t.turn!=old)
	t.queue_redraw()

func tick(delta):
	if variant!="sprint" or t.shots==0 or t.winner>=0: return
	remaining=maxf(0,remaining-delta)
	if remaining==0 and not t.running:
		t.winner=0
		best=maxi(score,best)
		save()
	t.queue_redraw()

func sprint_shot(scratch:bool):
	if not scratch:
		score+=t.pots.size()
		progress(t.pots.size())
	t.resolve_practice(scratch)

func select_variant(id:String):
	variant=id
	round_index=0
	t.practice=id in ["sprint","target_shot"]
	t.cpu=id=="cup"
	t.reset_game()
	menu=false

func clicked(p:Vector2) -> bool:
	if t.is_online() or t.help or t.rack_confirm or not t.replay_lines.is_empty(): return false
	if not menu:
		if Rect2(385,61,193,48).has_point(p) and not t.running and t.winner<0:
			menu=true
			t.queue_redraw()
			return true
		return false
	if t.shots==0:
		for i in VARIANTS.size():
			if Rect2(244+182*(i%3),188+60*floori(i/3.0),174,52).has_point(p):
				select_variant(VARIANTS[i])
				return true
	if Rect2(250,323,540,46).has_point(p): guide=not guide
	elif Rect2(250,378,255,48).has_point(p): felt=(felt+1)%3
	elif Rect2(520,378,270,48).has_point(p): cue=(cue+1)%mini(3,2+int(xp>=25))
	elif Rect2(250,496,540,50).has_point(p): menu=false
	save()
	t.queue_redraw()
	return true

func button(rect:Rect2,title:String,enabled=true):
	t.panel(rect,Color("#324c42") if enabled else Color("#233830"),7)
	t.label(rect.position+Vector2(6,31),title,17,t.INK if enabled else t.MUTE,rect.size.x-12,true)

func draw_menu():
	t.panel(Rect2(0,0,1040,690),Color(0,0,0,.75),0)
	t.panel(Rect2(218,117,604,450),Color("#1d3530"))
	t.label(Vector2(250,161),t.T("club"),26,t.GOLD,540,true)
	for i in VARIANTS.size():
		button(Rect2(244+182*(i%3),188+60*floori(i/3.0),174,52),t.T(VARIANTS[i]),t.shots==0)
	button(Rect2(250,323,540,46),t.T("guide_on" if guide else "guide_off"))
	button(Rect2(250,378,255,48),t.T("felt")+"  %d / 3"%(felt+1))
	button(Rect2(520,378,270,48),t.T("cue")+"  %d / %d"%[cue+1,mini(3,2+int(xp>=25))])
	refresh_day()
	t.label(Vector2(248,461),t.T("mission")%[daily_pots,xp],16,t.GOLD,544,true)
	t.label(Vector2(248,484),t.T("best")%best,14,t.MUTE,544,true)
	button(Rect2(250,496,540,50),t.T("back"))

func target_result():
	var distance=t.pos(1).distance_to(target_point)
	score=0
	if t.read(2,1)<0 and t.read(4)==1 and 0 not in t.pots:
		for radius in [50,32,16]:
			if distance<=radius: score+=1
	t.winner=0
	t.queue_redraw()
