extends Node2D
const I18N = preload("res://i18n.gd")
const ONLINE = preload("res://online.gd")
const ONLINE_UI = preload("res://online_ui.gd")
const DRIVER = preload("res://online_driver.gd")
const SFX = preload("res://sfx.gd")
const FX = preload("res://fx.gd")
const AIMGUIDE = preload("res://aimguide.gd")
const PROFILE = preload("res://profile.gd")
const MENU = preload("res://menu.gd")
const NINE = preload("res://nine.gd")
const BRACKET = preload("res://bracket.gd")
const ACCOUNT = preload("res://account.gd")
const MONETIZE = preload("res://monetize.gd")
const CLOCK = 30.0   # seconds to take a shot in a venue match
const SETTINGS = "user://settings.cfg"
const REPLAY_EXPECTED = "9385aa2e0f1c1817"  # digest for simulation version REPLAY_VERSION; update with every replay-affecting change
const REPLAY_VERSION = 10
const REPLAY_LOG = "user://replay.txt"
const AIM_SPEED = {"slow":0.4,"normal":1.0,"fast":2.2}   # fine-aim speed setting (arrow buttons and keys); normal is the original speed
const AIM_SIGMA = [0.0,0.006,0.005,0.0018,0.0]
const POWER_SIGMA = [0.0,0.15,0.08,0.04,0.0]
const ORIGIN = Vector2(120,150)
const HOLES = [Vector2(0,0),Vector2(400,0),Vector2(800,0),Vector2(800,400),Vector2(400,400),Vector2(0,400)]
const INK = Color("#f2ecdc")
const GOLD = Color("#e6bb77")
const MUTE = Color("#a5b9b0")
const COLORS = ["#efe9d8","#ecad26","#436abc","#bc4544","#73569e","#e78638","#368461","#924454","#202724"]
var engine: Callable
var turn = 0
var groups = [0,0]
var opening = true
var on_black = false
var hand = false
var running = false
var winner = -1
var called = -1
var aim = 0.0
var power = 0.85
var spin = 0.0   # side spin, -1..1
var vert = 0.0   # top (+) / back (-) spin, -1..1
var before = []
var pots = []
var seen = []
var note_parts = []
var note_sep = ""
var note: String:
	get: return note_text()
var lang = "en"
var level = 4
var rng = RandomNumberGenerator.new()
var replay_lines: Array = []
var nudge_dir = 0.0
var nudge_hold = 0.0
var shots = 0
var dragging = ""
var cpu = false
var practice = false
var cpu_delay = 0.0
var sound = true:
	set(v):
		sound=v
		if sfx!=null: sfx.enabled=v
var sfx = null
var fx = null
var prev_v: Array = []      # ball velocities one physics step ago, to hear impacts as sudden velocity changes
var pot_run = 0             # balls potted so far in the shot that is playing (the streak ladder)
var help = false
var old_first = -1
var rack_confirm = false
var font: Font = ThemeDB.fallback_font
var monetize = MONETIZE.new()   # test-mode monetization only (monetize.gd)
var account = null  # online account and leaderboards (account.gd)
var online = null   # online play (online_ui.gd); null until the scene is ready
var profile = null  # local progression (profile.gd)
var menu = null     # home, venue, profile and shop screens (menu.gd)
var screen = "table"   # "home", "venues", "profile", "shop" or "table"
var venue_id = ""   # the venue of the current computer match ("" = free play, practice, two players, online)
var game_type = 8   # 8 = 8-ball (every mode), 9 = 9-ball (offline free play against the computer or two players)
var reward: Dictionary = {}
var shot_clock = CLOCK
var visit_pots = 0
var prev_place = Vector2.ZERO
var tour_round = -1   # tournament round being played (0-based), -1 = not in a tournament
var tour_done = false # the tournament ended with this result (champion or knocked out)
var bracket = null    # BRACKET of the running tournament (null outside one)
var coach = -1   # first-match coach mark step (menu.gd), -1 = not showing
var best_visit = 0

static func make_font() -> Font:
	var base=FontFile.new()
	base.load_dynamic_font("res://fonts/NotoSans-Regular.ttf")
	var chain:Array[Font]=[]
	for name in ["NotoSansDevanagari-Regular","NotoSansBengali-Regular","NotoSansArabic-Regular"]:
		var extra=FontFile.new()
		extra.load_dynamic_font("res://fonts/%s.ttf"%name)
		chain.append(extra)
	base.fallbacks=chain
	return base

# Debug builds only: tap the title to run the fixed three-shot replay in the packaged native library.
func run_replay() -> Array:
	var version=int(engine.call(8))
	var digest="%08x%08x"%[int(engine.call(9,0)),int(engine.call(9,1))]
	var verdict="PASS" if digest==REPLAY_EXPECTED and version==REPLAY_VERSION else "FAIL"
	var info="unknown"
	if FileAccess.file_exists("res://build_info.txt"): info=FileAccess.get_file_as_string("res://build_info.txt").strip_edges().replace("\n"," ")
	var lines=["REPLAY %s"%verdict,
		"sim_version=%d (expected %d)"%[version,REPLAY_VERSION],
		"digest=%s"%digest,
		"expected=%s"%REPLAY_EXPECTED,
		"cue=(%.12f,%.12f)"%[engine.call(10,0),engine.call(10,1)],
		"ball8=(%.12f,%.12f)"%[engine.call(10,2),engine.call(10,3)],
		"arch=%s os=%s model=%s"%[Engine.get_architecture_name(),OS.get_name(),OS.get_model_name()],
		"build=%s"%info]
	for line in lines: print(line)
	var log=FileAccess.open(REPLAY_LOG,FileAccess.WRITE)
	if log:
		log.store_string("\n".join(lines)+"\n")
		log.close()
	return lines

func aim_factor() -> float:
	return AIM_SPEED.get(profile.d.get("aim_speed","normal"),1.0) if profile!=null else 1.0

func T(key:String) -> String:
	return I18N.text(lang,key)

func rtl() -> bool:
	return I18N.is_rtl(lang)

func say(parts:Array,sep:String=""):
	note_parts=parts
	note_sep=sep

func note_text() -> String:
	var out=[]
	for part in note_parts:
		var s=T(part[0])
		if part[1]>=0: s=s%player(part[1])
		out.append(s)
	return note_sep.join(out)

func mode_text() -> String:
	if is_online(): return T("online")+(" · "+T("mode_nine") if game_type==9 else "")
	if tour_round>=0: return (T("mode_nine")+" · " if game_type==9 else "")+T("tournament")+" · "+T("tour_round")%[tour_round+1,profile.TOURNAMENT["rounds"]]
	if practice: return T("practice")
	var base=T("vs")+" · "+T("lv%d"%level) if cpu else T("two")
	return T("mode_nine")+" · "+base if game_type==9 else base

func set_lang(code:String):
	lang=code
	var cfg=ConfigFile.new()
	cfg.set_value("ui","lang",lang)
	cfg.set_value("ui","level",level)
	cfg.set_value("ui","seen_help",not help)
	cfg.save(SETTINGS)
	queue_redraw()

func _ready():
	engine = Engine.get_meta("pool_native")
	font=make_font()
	var cfg=ConfigFile.new()
	if cfg.load(SETTINGS)==OK:
		lang=cfg.get_value("ui","lang","en")
		level=clampi(int(cfg.get_value("ui","level",4)),1,4)
		help=not cfg.get_value("ui","seen_help",false)
	else:
		lang=I18N.from_locale(OS.get_locale_language())
		help=true
	rng.randomize()
	sfx=SFX.new()
	add_child(sfx)
	sfx.enabled=sound
	sfx.preload_all()
	fx=FX.new()
	fx.reduced=OS.get_environment("JUNIPER_REDUCED_MOTION")!=""
	reset_game()
	account=ACCOUNT.new()
	add_child(account)
	online=ONLINE_UI.new(self)
	profile=PROFILE.new()
	menu=MENU.new(self)
	apply_settings()
	profile.claim_refill(menu.today())
	profile.refresh_missions(menu.today())
	if not ONLINE.load_saved().is_empty(): online.open()   # a saved seat: take it back
	elif DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--table") and ONLINE_UI.arg("drive")=="": screen="home"
	if OS.is_debug_build() and ONLINE_UI.arg("drive")!="": add_child(DRIVER.new(self))

func read(field:int,i:int=0) -> float:
	return engine.call(3,field,i)

func pos(i:int) -> Vector2:
	return Vector2(read(0,i),read(1,i))

func kind(i:int) -> int:
	return 1 if i < 8 else 2

func player(i:int) -> String:
	if is_online() and i==online.net.seat: return T("player")%(i+1)+" · "+T("you")
	return T("computer") if cpu and i==1 else T("player")%(i+1)

func is_online() -> bool:
	return online!=null and online.active

# True while the table must not take input: the computer's turn, or in online play not my turn or a shot in flight.
func locked() -> bool:
	return (cpu and turn==1) or (is_online() and online.locked())

func cleared() -> bool:
	if groups[turn]==0: return false
	for i in range(1,16):
		if i!=8 and kind(i)==groups[turn] and read(2,i)<0: return false
	return true

# ---- menu flow, venue matches, shot clock and rewards ---------------------------------------------------------------------
# mode: "practice", "two", "cpu" (venue "" = free play) or "online".
func start_match(mode:String,venue:String="",type:int=8):
	if online!=null and online.active and mode!="online": online.close()
	venue_id=""
	game_type=type if (type==9 and venue=="" and (mode=="cpu" or mode=="two" or mode=="tour")) else 8
	bracket=null
	tour_round=-1
	tour_done=false
	practice=(mode=="practice")
	cpu=(mode=="cpu" or mode=="tour")
	if mode=="tour":
		if not profile.enter_tournament():
			menu.say(T("need_coins"))
			return
		tour_round=0
		level=profile.TOURNAMENT["levels"][0]
		bracket=BRACKET.new(int(Time.get_unix_time_from_system()))
	if mode=="cpu" and venue!="":
		if not profile.enter(venue):
			menu.say(T("need_coins"))
			return
		venue_id=venue
		level=MENU.VENUE_LEVEL[venue]
	reset_game()
	screen="table"
	if not profile.d["tutorial_done"] and mode!="online":
		help=false
		coach=0
	if mode=="online": online.open()
	set_lang(lang)

func apply_settings():
	var v=int(profile.d["volume"])
	if sfx!=null:
		sfx.master_db=-60.0 if v<=0 else linear_to_db(v/100.0)
		sfx.haptics=profile.d["haptics"]
	if fx!=null: fx.reduced=profile.d["reduced"] or OS.get_environment("JUNIPER_REDUCED_MOTION")=="1"

# Share of the shot clock left for seat i (0..1), or -1 when no clock is running for that seat: a venue match against the
# computer, or an online rack whose server clock is on that seat.
func clock_fraction(i:int) -> float:
	if is_online():
		if online.clock_seat!=i or winner>=0 or online.screen!="play": return -1.0
		return clampf(online.clock_left/online.clock_total,0.0,1.0)
	if venue_id!="" and turn==i and not locked(): return clampf(shot_clock/CLOCK,0.0,1.0)
	return -1.0

func clock_on() -> bool:
	return venue_id!="" and cpu and winner<0 and not running and not hand

func time_up():
	shot_clock=CLOCK
	turn=1-turn
	hand=true
	called=-1
	spin=0
	vert=0
	visit_pots=0
	say([["time_up",-1],["foul_tail",turn]]," · ")
	profile.record_foul() if turn==1 else null
	outcome_fx(true,true)
	cpu_delay=.55
	queue_redraw()

# Leave for the home screen. Quitting a venue match that has started counts as a loss.
func leave_match():
	if is_online(): online.leave()
	elif cpu and winner<0 and shots>0:
		reward=profile.record_result(false,venue_id,best_visit)
		venue_id=""
		tour_round=-1
	elif tour_round==0 and winner<0 and shots==0:
		profile.refund_tournament()   # walked out before the first shot: the ticket comes back
		tour_round=-1
	screen="home"
	reward={}
	queue_redraw()

# Called from the bracket screen: rack the next tournament round.
func play_round():
	if tour_round<0: return
	reset_game()
	screen="table"

# Leaving the bracket screen mid-tournament gives the run up (the ticket is free, nothing is refunded or paid).
func leave_bracket():
	tour_round=-1
	tour_done=false
	bracket=null
	screen="home"

func rematch():
	if tour_round>=0:
		if winner==0 and not tour_done:
			tour_round+=1
			level=profile.TOURNAMENT["levels"][tour_round]
			screen="bracket"   # the bracket shows who is next; its Play button racks the table
		else:
			tour_round=-1
			tour_done=false
			bracket=null
			screen="home"
			reward={}
		return
	if venue_id!="" and not profile.enter(venue_id):
		menu.say(T("need_coins"))
		screen="home"
		return
	reset_game()

# A computer match was decided: pay xp, coins and achievements. Two-player, practice and online games pay nothing.
func finish_match():
	if not cpu or practice or is_online(): return
	reward=profile.record_result(winner==0,venue_id,best_visit)
	if tour_round>=0:
		if bracket!=null: bracket.report(winner==0)
		if winner!=0: tour_done=true
		elif tour_round>=profile.TOURNAMENT["rounds"]-1:
			tour_done=true
			var champ=profile.finish_tournament()
			reward["coins"]+=champ["coins"]
			reward["xp"]+=champ["xp"]
			reward["ach"]+=champ["ach"]
			reward["level"]=profile.level()
	for a in reward["ach"]: menu.say(T("ach_unlocked")%T("ach_"+a))

func reset_game():
	engine.call(0)
	if game_type==9: rack_nine()
	turn=0
	groups=[0,0]
	opening=true
	running=false
	hand=false
	winner=-1
	called=-1
	shots=0
	aim=0
	power=.85
	spin=0
	vert=0
	rack_confirm=false
	reward={}
	shot_clock=CLOCK
	visit_pots=0
	best_visit=0
	say([["nine_intro",-1]] if game_type==9 else [["intro",0]])
	queue_redraw()

# 9-ball: balls 10-15 leave the table (the engine reports them in pocket 0; the 9-ball rules never look past the 9) and
# balls 1-9 form a diamond with the 1 on the foot spot. Uses the engine's set/remove hooks, so the physics is unchanged.
func rack_nine():
	for i in range(NINE.BALLS+1,16): engine.call(7,i)
	var spots=NINE.rack_positions()
	for b in spots: engine.call(6,b,spots[b][0],spots[b][1])

func respot_nine():
	var occupied=[]
	for i in 16:
		if i!=9 and read(2,i)<0: occupied.append([read(0,i),read(1,i)])
	var spot=NINE.respot_spot(occupied)
	if not spot.is_empty(): engine.call(6,9,spot[0],spot[1])

func nine_ball_on() -> int:
	var hole=[]
	for i in 16: hole.append(int(read(2,i)))
	return NINE.lowest([],hole)

func resolve_nine():
	var turn_before=turn
	var hole=[]
	for i in 16: hole.append(int(read(2,i)))
	var s={"turn":turn,"opening":opening,"hand":hand,"winner":winner}
	var o=NINE.resolve(s,{"first":int(read(4)),"rail":read(5)!=0,"rails":int(read(6)),"pots":pots,"hole":hole})
	turn=s["turn"]
	opening=s["opening"]
	called=-1
	spin=0
	vert=0
	shot_clock=CLOCK
	if s["winner"]>=0:
		winner=s["winner"]
		say([["wins_rack",winner]])
		finish_match()
		outcome_fx(false,false)
		queue_redraw()
		return
	hand=s["hand"]
	if o["respot9"]: respot_nine()
	if turn_before==0 and o["keep"]:
		visit_pots+=pots.size()
		best_visit=maxi(best_visit,visit_pots)
	if turn!=turn_before: visit_pots=0
	if o["foul"]:
		say([["foul_"+o["why"],-1],["foul_tail",turn]]+([["nine_respot",-1]] if o["respot9"] else [])," · ")
	else:
		say([["continues" if o["keep"] else "to_shoot",turn]])
	outcome_fx(o["foul"],turn!=turn_before)
	cpu_delay=.55
	queue_redraw()

func shoot():
	if running or winner>=0 or hand or help or (is_online() and online.locked()): return
	on_black=cleared()
	if on_black and called<0:
		say([["call_pocket",-1]])
		queue_redraw()
		return
	if is_online():
		online.send_shot()
		return
	before.clear()
	for i in 16: before.append(int(read(2,i)))
	seen=before.duplicate()
	pots.clear()
	if engine.call(2,aim,power,spin,vert)>0:
		running=true
		shots+=1
		old_first=-1
		say([["moving",-1]])
		shot_started()
	queue_redraw()

# ---- sound and visual feedback (presentation only; none of this feeds the physics or the rules) -----------------------------
# The cue struck the ball: called right after the engine took the shot, for offline play and for every animated online shot.
func shot_started(shot_aim=null,shot_power=null):
	if sfx==null: return
	var a=aim if shot_aim==null else float(shot_aim)
	var w=power if shot_power==null else float(shot_power)
	sfx.cue(w,opening)
	fx.strike(a,w,opening)
	pot_run=0
	prev_v.clear()
	for i in 16: prev_v.append(Vector2(read(7,i),read(8,i)))

# The engine reports no collision events, so impacts are heard as sudden velocity changes (friction changes velocity slowly).
func hear_impacts():
	if sfx==null: return
	var hit=0.0
	var hit_at=Vector2.ZERO
	var rail=0.0
	var rail_at=Vector2.ZERO
	var now:Array=[]
	for i in 16:
		now.append(Vector2(read(7,i),read(8,i)) if read(2,i)<0 else Vector2.ZERO)
	if prev_v.size()==16:
		for i in 16:
			var dv=(now[i]-prev_v[i]).length()
			if dv<90.0 or read(2,i)>=0: continue
			var p=pos(i)
			var touching=false
			for j in 16:
				if j!=i and read(2,j)<0 and pos(j).distance_to(p)<21.5:
					touching=true
					break
			var near_rail=p.x<14.0 or p.x>786.0 or p.y<14.0 or p.y>386.0
			if near_rail and not touching:
				if dv>rail:
					rail=dv
					rail_at=p
			elif dv>hit:
				hit=dv
				hit_at=p
	prev_v=now
	if hit>0.0:
		sfx.ball_hit(hit)
		fx.impact(ORIGIN+hit_at,clampf(hit/1800.0,0.0,1.0))
	if rail>0.0:
		sfx.cushion(rail)
		fx.impact(ORIGIN+rail_at,clampf(rail/1500.0,0.0,1.0)*0.6)

func on_pot(i:int):
	if sfx==null: return
	var at=ORIGIN+HOLES[int(read(2,i))]
	if i==0:
		sfx.play("pocket",-5.0)
		fx.ring(at,Color("#d9534f"),8,46,0.5,4.0)
		fx.burst(at,Color("#d9534f"),10,150)
		return
	pot_run+=1
	sfx.pot(pot_run-1)
	fx.pot(at,Color(COLORS[i if i<=8 else i-8]),pot_run-1)

# The shot has been ruled on: win, foul or the turn changing hands.
func outcome_fx(foul:bool,turn_changed:bool):
	if sfx==null: return
	if winner>=0:
		var mine=(winner==online.net.seat) if is_online() else (winner==0 or not cpu)
		sfx.win(mine)
		fx.celebrate(Vector2(520,320),mine)
	elif foul:
		sfx.foul()
		fx.say(Vector2(520,300),T("fx_foul"),Color("#e0736c"),34,1.3)
		fx.shake=maxf(fx.shake,0.0 if fx.reduced else 3.0)
	elif turn_changed:
		var mine=(turn==online.net.seat) if is_online() else true
		sfx.turn_change(mine)
		fx.turn_banner(T("your_turn" if turn==online.net.seat else "their_turn") if is_online() else T("to_shoot")%player(turn))

func resolve_shot():
	running=false
	var turn_before=turn
	var first=int(read(4))
	var scratch=0 in pots
	var made=false
	for i in pots:
		if i!=0: made=true
	if practice:
		resolve_practice(scratch)
		return
	var bad_break=opening and not made and read(6)<4
	if cpu and not practice and turn==0:
		profile.record_pot(pots.size()-(1 if scratch else 0))
		if opening and made: for a in profile.record_break_pot(): menu.say(T("ach_unlocked")%T("ach_"+a))
	if game_type==9:
		resolve_nine()
		return
	var wrong=first<1
	if not opening and first>0:
		wrong=(first!=8 if on_black else (first==8 or (groups[turn]!=0 and kind(first)!=groups[turn])))
	var foul=scratch or wrong or bad_break or (not made and read(5)==0)
	if 8 in pots and not opening:
		winner=turn if on_black and not foul and called==int(read(2,8)) else 1-turn
		say([["wins_rack",winner]])
		finish_match()
		outcome_fx(false,false)
		queue_redraw()
		return
	if 8 in pots: engine.call(5)
	if not opening and not foul and groups[turn]==0:
		for i in pots:
			if i!=0 and i!=8:
				groups[turn]=kind(i)
				groups[1-turn]=3-kind(i)
				break
	var keep=false
	for i in pots:
		if i>0 and (opening or kind(i)==groups[turn]): keep=true
	if turn==0 and not foul and keep:
		visit_pots+=pots.size()
		best_visit=maxi(best_visit,visit_pots)
	if foul or not keep:
		turn=1-turn
		visit_pots=0
	shot_clock=CLOCK
	opening=false
	hand=foul
	called=-1
	spin=0
	vert=0
	if foul:
		var why="foul_scratch" if scratch else ("foul_break" if bad_break else ("foul_first" if wrong else "foul_rail"))
		say([[why,-1],["foul_tail",turn]]," · ")
	else:
		say([["continues" if keep else "to_shoot",turn]]+([["call8",-1]] if cleared() else []))
	outcome_fx(foul,turn!=turn_before)
	cpu_delay=.55
	queue_redraw()

# Practice: no opponent, no fouls except a scratch, which gives ball in hand. The 8 is respotted until the rest are down.
func resolve_practice(scratch:bool):
	var rest=true
	for i in range(1,16):
		if i!=8 and read(2,i)<0: rest=false
	if 8 in pots and not rest: engine.call(5)
	var left=false
	for i in range(1,16):
		if read(2,i)<0: left=true
	opening=false
	called=-1
	spin=0
	vert=0
	cpu_delay=.55
	if not left:
		engine.call(0)
		hand=false
		say([["practice_clear",-1]])
	elif scratch:
		hand=true
		say([["foul_scratch",-1],["foul_tail",0]]," · ")
	else:
		hand=false
		say([["practice_ready",-1]])
	queue_redraw()

func _process(delta):
	if menu!=null: menu.process(delta)
	if online!=null: online.process(delta)
	if fx!=null:
		fx.update(delta)
		if fx.active(): queue_redraw()

func _physics_process(delta):
	if screen!="table": return
	if dragging=="nudge" and not running:
		nudge_hold+=delta
		if nudge_hold>.3:
			aim+=nudge_dir*.0012*aim_factor()
			queue_redraw()
	if running:
		engine.call(1)
		for i in 16:
			if seen[i]<0 and read(2,i)>=0:
				pots.append(i)
				seen[i]=int(read(2,i))
				on_pot(i)
		if old_first<0 and read(4)>=0: old_first=int(read(4))
		hear_impacts()
		if read(3)==0:
			if is_online(): online.finish()
			else: resolve_shot()
		queue_redraw()
	elif clock_on() and not locked() and not help and not rack_confirm:
		shot_clock-=delta
		if shot_clock<=0: time_up()
		queue_redraw()
	elif cpu and turn==1 and winner<0 and not help and not rack_confirm:
		cpu_delay-=delta
		if cpu_delay<=0: auto_shot()

func path_clear(a:Vector2,b:Vector2,ignore:int) -> bool:
	for i in range(1,16):
		if i==ignore or read(2,i)>=0: continue
		if Geometry2D.get_closest_point_to_segment(pos(i),a,b).distance_to(pos(i))<20.1: return false
	return true

# Shot power comes from the native engine (pool_shot_power, extension op 11), which owns the friction constants.
func power_for(cue:Vector2,ghost:Vector2,ball:Vector2,pocket:Vector2) -> float:
	var alignment=cue.direction_to(ghost).dot(ball.direction_to(pocket))
	return engine.call(11,cue.distance_to(ghost),ball.distance_to(pocket),alignment)

# Picks aim, power and, on the 8, the called pocket (and places the cue ball when in hand). The computer and the online driver use it.
func choose_shot():
	if hand:
		for y in [202,100,300,50,350]:
			for x in range(80,750,55):
				if engine.call(4,x,y)>0:
					hand=false
					break
			if not hand: break
	var cue=pos(0)
	var best=-INF
	var target=cue+Vector2.RIGHT
	var pocket=-1
	var target_ball=0
	var black=cleared()
	var options=[]
	var ball_on=nine_ball_on() if game_type==9 else -1
	for i in range(1,16):
		if read(2,i)>=0: continue
		if game_type==9:
			if i!=ball_on: continue   # 9-ball: only the lowest ball is a legal first contact
		elif ((i==8)!=black) or (not black and groups[turn]!=0 and groups[turn]!=kind(i)): continue
		var ball=pos(i)
		for h in 6:
			var direction=ball.direction_to(HOLES[h])
			var ghost=ball-direction*20
			var alignment=cue.direction_to(ghost).dot(direction)
			var score=alignment*4-cue.distance_to(ghost)/1600.-ball.distance_to(HOLES[h])/1000.
			if level>=2 and not path_clear(cue,ghost,i): score-=8
			if level>=3 and not path_clear(ball,HOLES[h],i): score-=6
			options.append([score,ghost,h,i])
			if score>best:
				best=score
				target=ghost
				pocket=h
				target_ball=i
	# Easy picks any legal ball and pocket; the other levels take the best-scoring one.
	if level==1 and options.size()>0:
		var pick=options[rng.randi_range(0,options.size()-1)]
		target=pick[1]
		pocket=pick[2]
		target_ball=pick[3]
	if black and pocket>=0: called=pocket
	aim=cue.angle_to_point(target)
	power=.97 if opening else (power_for(cue,target,pos(target_ball),HOLES[pocket]) if pocket>=0 and target_ball>0 else .5)
	if AIM_SIGMA[level]>0:
		aim+=rng.randfn(0.0,AIM_SIGMA[level])
		power=clampf(power*(1.0+rng.randfn(0.0,POWER_SIGMA[level])),.1,1.0)

func auto_shot():
	choose_shot()
	shoot()

func _unhandled_input(event):
	if screen!="table":
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE and screen!="home": screen="home"
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed: click(event.position)
		queue_redraw()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_ESCAPE:
			help=false
			rack_confirm=false
		elif not (help or rack_confirm or locked() or (is_online() and online.typing())):
			match event.keycode:
				KEY_SPACE: shoot()
				KEY_LEFT: aim-=.006*aim_factor()
				KEY_RIGHT: aim+=.006*aim_factor()
				KEY_UP: power=minf(1,power+.03)
				KEY_DOWN: power=maxf(.03,power-.03)
		queue_redraw()
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed: click(event.position)
		else: dragging=""
	if event is InputEventMouseMotion and dragging!="": adjust(event.position)
# Godot emulates mouse events from the primary touch by default.
func adjust(p:Vector2):
	match dragging:
		"power":
			var before_step=int(power*20)
			power=clampf((p.x-185)/213,.03,1)
			if sfx!=null and int(power*20)!=before_step: sfx.ui("tick")
		"spin":
			spin=clampf((p.x-590)/72,-1,1)
			vert=clampf((633-p.y)/24,-1,1)
		"aim": aim=pos(0).angle_to_point(p-ORIGIN)
		"replace":
			var local=p-ORIGIN
			if not running and engine.call(4,local.x,local.y)>0 and sfx!=null and int(local.x/40)!=int(prev_place.x/40): sfx.ui("tick")
			prev_place=local
	queue_redraw()

func click(p:Vector2):
	if screen!="table":
		menu.click(p)
		return
	if coach>=0:
		menu.coach_click(p)
		queue_redraw()
		return
	if fx!=null and not running: fx.ring(p,Color(1,1,1,.4),3,24,0.28,2.0)
	if not replay_lines.is_empty():
		replay_lines=[]
	elif OS.is_debug_build() and p.y<56 and p.x<395 and not running:
		replay_lines=run_replay()
	elif is_online() and online.click(p):
		pass
	elif help:
		help=false
		set_lang(lang)
	elif rack_confirm:
		if Rect2(520,355,165,50).has_point(p):
			if is_online(): online.leave()
			else: reset_game()
		rack_confirm=false
	elif p.y<56 and p.x<270:
		leave_match()
	elif p.y<56 and p.x>906:
		help=true
		if sfx!=null: sfx.ui()
	elif p.y<56 and p.x>807:
		if sound and sfx!=null: sfx.ui("off")
		sound=not sound
		if sound and sfx!=null: sfx.ui("on")
	elif p.y<56 and p.x>690:
		rack_confirm=true
		if sfx!=null: sfx.ui()
	elif p.y<56 and p.x>395 and p.x<=485:
		if sfx!=null: sfx.ui()
		set_lang(I18N.LANGS[(I18N.LANGS.find(lang)+1)%I18N.LANGS.size()])
	elif p.y<56 and p.x>485 and shots==0 and venue_id=="" and tour_round<0 and game_type==8:
		if sfx!=null: sfx.ui()
		# Two players, Practice, then the four computer levels.
		if is_online():
			online.close()
			say([["intro",0]])
		elif cpu:
			if level<4: level+=1
			else:
				cpu=false
				online.open()
		elif practice:
			practice=false
			cpu=true
			level=1
		else: practice=true
		set_lang(lang)
	elif winner>=0:
		if Rect2(400,335,240,65).has_point(p):
			if is_online(): online.request_rematch()
			else: rematch()
		elif is_online() and Rect2(400,466,240,34).has_point(p): online.leave()
	elif not running and not locked():
		if Rect2(770,605,171,60).has_point(p): shoot()
		elif Rect2(676,612,44,48).has_point(p) or Rect2(724,612,44,48).has_point(p):
			if sfx!=null: sfx.ui("tick")
			nudge_dir=-1.0 if p.x<722 else 1.0
			nudge_hold=0.0
			aim+=nudge_dir*.003*aim_factor()
			dragging="nudge"
		elif Rect2(166,605,250,55).has_point(p): dragging="power"
		elif Rect2(495,605,188,55).has_point(p): dragging="spin"
		elif Rect2(ORIGIN-Vector2(20,20),Vector2(840,440)).has_point(p):
			var local=p-ORIGIN
			if hand:
				if engine.call(4,local.x,local.y)>0:
					hand=false
					dragging="replace"   # keep dragging to slide the cue ball before letting go
					if sfx!=null: sfx.play("place",-8.0)
					if is_online(): online.placed_ball()
					say([["aim_shoot",turn]])
				else: say([["bad_place",-1]])
			else:
				if cleared():
					for h in 6:
						if local.distance_to(HOLES[h])<22:
							called=h
							say([["pocket_called",-1]])
							queue_redraw()
							return
				dragging="aim"
		if dragging!="": adjust(p)
	queue_redraw()

func fit_size(s:String,size:int,w:float) -> int:
	while size>10 and font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>w: size-=1
	return size

# w>0 draws inside a box of that width: text shrinks to fit (never below 10 px), is centered, or follows the reading direction.
func label(at:Vector2,s:String,size:int=16,c:Color=INK,w:float=0.0,center:bool=false):
	if w<=0:
		draw_string(font,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,c)
		return
	var align=HORIZONTAL_ALIGNMENT_CENTER if center else (HORIZONTAL_ALIGNMENT_RIGHT if rtl() else HORIZONTAL_ALIGNMENT_LEFT)
	draw_string(font,at,s,align,w,fit_size(s,size,w),c,3,TextServer.DIRECTION_RTL if rtl() else TextServer.DIRECTION_LTR)

func panel(rect:Rect2,color:Color,r:int=12):
	var box=StyleBoxFlat.new()
	box.bg_color=color
	box.set_corner_radius_all(r)
	draw_style_box(box,rect)

func draw_ball(i:int,p:Vector2):
	var white=Color("#f2e8ce")
	var col=Color(COLORS[0 if i==0 else (i if i<=8 else i-8)])
	draw_circle(p+Vector2(2,3),10.3,Color(0,0,0,.3),true,-1,true)
	draw_circle(p,10,white if i>8 else col,true,-1,true)
	if i>8:
		for y in range(-4,5):
			var half=sqrt(95-y*y)
			draw_line(p+Vector2(-half,y),p+Vector2(half,y),col,1.3,true)
	if i:
		draw_circle(p,5.55,white,true,-1,true)
		var s=str(i)
		draw_string(font,p+Vector2(-font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x/2,3),s,HORIZONTAL_ALIGNMENT_LEFT,-1,8,Color("#121e19"))
	draw_circle(p+Vector2(-3.7,-4.4),2.1,Color(1,1,1,.52),true,-1,true)

func _draw():
	if screen!="table":
		menu.draw()
		return
	draw_rect(Rect2(0,0,1040,690),Color("#101e1e"))
	if fx!=null: draw_set_transform(fx.shake_offset())
	label(Vector2(58,38),"‹  "+T("menu"),20,GOLD,200)
	label(Vector2(400,37),T("lang"),15,GOLD,80)
	label(Vector2(490,37),mode_text(),15,INK if shots==0 else MUTE,196)
	label(Vector2(697,37),T("chat") if is_online() and profile.d["chat"] else T("new_rack"),15,INK,105)
	label(Vector2(810,37),T("sound_on" if sound else "sound_off"),15,INK,92)
	label(Vector2(910,37),T("rules"),15,INK,75)
	draw_line(Vector2(55,56),Vector2(985,56),Color("#42554d"))
	for i in 2:
		if practice and i==1: continue
		var x=100+i*505
		label(Vector2(x,100),player(i),25,GOLD if turn==i else INK,150)
		if turn==i and winner<0:
			draw_line(Vector2(x,109),Vector2(x+150,109),GOLD,2.5)   # whose turn it is
			var frac=clock_fraction(i)
			if frac>=0.0:
				draw_line(Vector2(x,114),Vector2(x+150*frac,114),Color("#d9634e") if frac<=0.18 else Color("#7fb88a"),3)
		if game_type==9:
			if turn==i and winner<0:
				var on=nine_ball_on()
				label(Vector2(x+160,98),T("ball_on")%on,14,GOLD,90)
				if on>0: draw_ball(on,Vector2(x+268,92))
			continue
		var group=T(["open","solids","stripes"][groups[i]])
		label(Vector2(x+160,98),group,14,MUTE,68)
		if groups[i]:
			var start=1 if groups[i]==1 else 9
			for j in 7:
				draw_circle(Vector2(x+234+j*14,91),5,Color(COLORS[j+1]) if read(2,start+j)<0 else Color("#31463f"),true,-1,true)
	panel(Rect2(85,121,870,465),Color("#091412"),27)
	panel(Rect2(88,118,864,464),Color("#825738"),25)
	panel(Rect2(93,123,854,454),Color("#513527"),21)
	panel(Rect2(102,132,836,436),Color("#246351"),15)
	draw_rect(Rect2(ORIGIN,Vector2(800,400)),profile.cloth_color())
	draw_line(ORIGIN+Vector2(200,0),ORIGIN+Vector2(200,400),Color(1,1,1,.08),1)
	for h in 6:
		var p=ORIGIN+HOLES[h]
		draw_circle(p,18,Color("#a27b4e"),true,-1,true)
		draw_circle(p,15.7,Color("#101917"),true,-1,true)
		if called==h: draw_arc(p,21,0,TAU,48,GOLD,3,true)
	for j in [1,2,3,5,6,7]:
		for y in [137,562]:
			draw_circle(Vector2(120+j*100,y),2.3,GOLD,true,-1,true)
	for i in 16:
		if read(2,i)<0: draw_ball(i,ORIGIN+pos(i))
	if not running and not hand and winner<0 and not (is_online() and online.hide_cue()):
		var v=Vector2.from_angle(aim)
		var q=ORIGIN+pos(0)
		var on_table=[]
		for i in range(1,16):
			if read(2,i)<0: on_table.append({"id":i,"p":pos(i)})
		var g=AIMGUIDE.compute(pos(0),v,on_table)
		var gm=profile.d["guide"]
		var white=Color(1,1,1,.62)
		if gm=="off": pass
		elif g["kind"]=="ball":
			draw_dashed_line(q+v*11,ORIGIN+g["ghost"],white,1.5,6,true)
			draw_arc(ORIGIN+g["ghost"],10,0,TAU,32,white,1.5,true)
			if gm=="full": draw_line(ORIGIN+pos(g["id"]),ORIGIN+g["obj_end"],Color(1,1,1,.8),2.0,true)
			if gm=="full" and g["cue_dir"]!=Vector2.ZERO: draw_line(ORIGIN+g["ghost"],ORIGIN+g["cue_end"],Color(1,1,1,.4),1.5,true)
		else:
			draw_dashed_line(q+v*11,ORIGIN+g["end"],white,1.5,6,true)
			if gm=="full": draw_line(ORIGIN+g["end"],ORIGIN+g["bounce_end"],Color(1,1,1,.3),1.2,true)
		draw_line(q-v*16,q-v*minf(102,20+power*85),profile.cue_color(),4,true)
		draw_line(q-v*14,q-v*18,profile.cue_tip(),4,true)
	if fx!=null:
		var lunge=fx.cue_lunge()
		if lunge>=0.0 and running:
			var dir=Vector2.from_angle(fx.strike_aim)
			var tip=16.0+(minf(102.0,20.0+fx.strike_power*85.0)-16.0)*lunge
			var base=ORIGIN+pos(0) if lunge>0.02 else ORIGIN+pos(0)
			draw_line(base-dir*(tip+170.0),base-dir*tip,profile.cue_color(),4,true)
			draw_line(base-dir*(tip+2.0),base-dir*tip,profile.cue_tip(),4,true)
		fx.draw(self,font)
	label(Vector2(100,604),note,16,GOLD,650)
	label(Vector2(100,642),T("power"),16,INK,80)
	draw_line(Vector2(185,635),Vector2(398,635),Color("#40554d"),5)
	var cool=Color("#7fb88a")
	var hot=Color("#d9634e")
	for k in 24:   # the fill warms from green through gold to red as the shot gets harder
		var a=k/24.0
		var b=(k+1)/24.0
		if a>=power: break
		var shade=cool.lerp(GOLD,minf(1.0,a*2.0)) if a<0.5 else GOLD.lerp(hot,(a-0.5)*2.0)
		draw_line(Vector2(185+213*a,635),Vector2(185+213*minf(b,power),635),shade,5)
	draw_circle(Vector2(185+213*power,635),8,INK,true,-1,true)
	label(Vector2(447,642),T("spin"),16,INK,65)
	panel(Rect2(518,609,144,48),Color("#2c4a41"),7)   # cue-ball face: x = side spin, y = top (up) / back (down) spin
	draw_line(Vector2(590,611),Vector2(590,655),Color("#40554d"),1.5)
	draw_line(Vector2(520,633),Vector2(660,633),Color("#40554d"),1.5)
	draw_circle(Vector2(590+spin*72,633-vert*24),7,GOLD,true,-1,true)
	for k in 2:
		panel(Rect2(676+k*48,612,44,48),Color("#2c4a41"),7)
		label(Vector2(676+k*48,643),"‹" if k==0 else "›",26,INK,44,true)
	panel(Rect2(770,612,171,48),GOLD,7)
	label(Vector2(770,643),T("shoot"),19,Color("#182820"),171,true)
	if not replay_lines.is_empty():
		panel(Rect2(0,0,1040,690),Color(0,0,0,.7),0)
		panel(Rect2(120,140,800,400),Color("#1d3530"))
		for j in replay_lines.size(): label(Vector2(150,190+j*38),replay_lines[j],22 if j==0 else 17,GOLD if j==0 else INK,740)
		label(Vector2(150,510),"Tap to close",15,MUTE,740)
	elif help or winner>=0 or rack_confirm:
		panel(Rect2(0,0,1040,690),Color(0,0,0,.56),0)
		panel(Rect2(290,209,460,290 if winner>=0 else 230),Color("#1d3530"))
		if help:
			label(Vector2(318,253),T("help_title"),25,GOLD,404)
			for j in 6: label(Vector2(318,284+j*24),T("h%d"%(j+1)),14,INK,404)
		elif rack_confirm:
			label(Vector2(322,280),T("confirm_title"),26,INK,396)
			label(Vector2(322,323),T("confirm_body"),17,MUTE,396)
			label(Vector2(322,386),T("keep"),18,INK,190,true)
			label(Vector2(520,386),T("new_rack"),18,GOLD,165,true)
		else:
			label(Vector2(290,265),T("done"),16,GOLD,460,true)
			label(Vector2(290,314),T("wins")%player(winner),32,INK,460,true)
			panel(Rect2(400,335,240,59),GOLD,8)
			var again=T("rematch")
			if tour_round>=0: again=T("tour_next") if (winner==0 and not tour_done) else T("menu")
			label(Vector2(400,373),again,22,Color("#182820"),240,true)
			if tour_round>=0 and tour_done: label(Vector2(290,205),T("tour_champion") if winner==0 else T("tour_out"),22,GOLD,460,true)
			menu.draw_reward()
			if is_online():
				var wait=T("rematch_wait") if online.rematch_me else (T("opp_rematch") if online.rematch_peer else "")
				label(Vector2(290,458),wait,15,GOLD,460,true)
				label(Vector2(290,488),T("back"),17,INK,460,true)
	if online!=null: online.draw()
	if coach>=0: menu.draw_coach()
	if fx!=null: fx.draw_top(self)
