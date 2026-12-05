extends RefCounted
# Local player profile: level, coins, stats, daily reward, achievements and cosmetics.
# Coins are virtual, earned only by playing and daily rewards, cannot be bought with money and cannot be transferred or cashed out.
const START_COINS = 500
const DAILY = [50,75,100,150,200,300,500]
const REFILL = 100
# Venues: entry is free (fee stays 0; there is no coin stake); prize in virtual coins, level needed to enter.
const VENUES = [
	{"id":"cafe","fee":0,"prize":90,"level":1},
	{"id":"club","fee":0,"prize":360,"level":3},
	{"id":"hall","fee":0,"prize":1800,"level":6},
	{"id":"royal","fee":0,"prize":9000,"level":10}]
# Tournament: three knockout rounds against computer players of rising level; entry is free, the prize only to the champion.
const TOURNAMENT = {"fee":0,"prize":1200,"level":3,"rounds":3,"levels":[2,3,4]}
const CUES = [
	{"id":"classic","price":0,"level":1,"color":"#d1ae79","tip":"#9bcbd4"},
	{"id":"ash","price":300,"level":2,"color":"#c9c4b4","tip":"#7fb88a"},
	{"id":"ruby","price":900,"level":4,"color":"#bc4544","tip":"#f2ecdc"},
	{"id":"night","price":2200,"level":7,"color":"#3a4a6a","tip":"#e6bb77"},
	{"id":"gold","price":6000,"level":10,"color":"#e6bb77","tip":"#ffffff"},
	{"id":"jade","price":1400,"level":5,"color":"#4f9a7a","tip":"#e8f0e0"},
	{"id":"ember","price":3200,"level":8,"color":"#c4642f","tip":"#2b1a12"},
	{"id":"aurora","price":8000,"level":12,"color":"#7b6fc4","tip":"#9be3d0"}]
const CLOTHS = [
	{"id":"green","price":0,"level":1,"color":"#237963"},
	{"id":"blue","price":400,"level":2,"color":"#2a6f8f"},
	{"id":"red","price":800,"level":5,"color":"#8f3a3a"},
	{"id":"charcoal","price":1500,"level":8,"color":"#3b4a47"},
	{"id":"teal","price":1100,"level":4,"color":"#1f7d80"},
	{"id":"plum","price":2600,"level":9,"color":"#5e3b5c"}]
const ACHIEVEMENTS = [
	{"id":"first_win","coins":50},{"id":"win3","coins":100},{"id":"play10","coins":100},
	{"id":"break_pot","coins":50},{"id":"streak3","coins":150},{"id":"run_table","coins":200},{"id":"level5","coins":250},{"id":"champion","coins":300}]

var path = "user://profile.cfg"
var d = {}

func _init(p:String="user://profile.cfg"):
	path=p
	reset()
	load_file()

func reset():
	d={"coins":START_COINS,"xp":0,"wins":0,"losses":0,"streak":0,"best_streak":0,"played":0,"pots":0,"fouls":0,
		"daily_day":0,"daily_date":"","refill_date":"","ach":[],"owned_cues":["classic"],"owned_cloths":["green"],
		"cue":"classic","cloth":"green","name":"Player","best_run":0,
		"volume":100,"guide":"full","reduced":false,"haptics":true,"tutorial_done":false,"aim_speed":"normal",
		"mission_date":"","mission_ids":[],"mission_base":{},"mission_claimed":[],"chat":true}

func load_file():
	var cfg=ConfigFile.new()
	if cfg.load(path)!=OK: return
	for k in d.keys(): d[k]=cfg.get_value("p",k,d[k])

func save():
	var cfg=ConfigFile.new()
	for k in d.keys(): cfg.set_value("p",k,d[k])
	cfg.save(path)

static func level_for(xp:int) -> int:
	return int(floor(sqrt(float(xp)/50.0)))+1

static func xp_floor(level:int) -> int:
	return 50*(level-1)*(level-1)

func level() -> int: return level_for(d["xp"])

# Rank title index 0..5 for a level: Rookie, Amateur, Regular, Pro, Master, Legend.
static func rank_for(level:int) -> int:
	if level<3: return 0
	if level<5: return 1
	if level<8: return 2
	if level<11: return 3
	if level<15: return 4
	return 5

# Progress inside the current level, 0..1.
func level_progress() -> float:
	var l=level()
	var lo=xp_floor(l)
	var hi=xp_floor(l+1)
	return float(d["xp"]-lo)/float(hi-lo)

func venue(id:String) -> Dictionary:
	for v in VENUES: if v["id"]==id: return v
	return {}

func can_enter(id:String) -> bool:
	var v=venue(id)
	return not v.is_empty() and level()>=v["level"] and d["coins"]>=v["fee"]

# Pay the entry ticket. Returns false (and charges nothing) if the venue is locked or the player cannot afford it.
func enter(id:String) -> bool:
	if not can_enter(id): return false
	d["coins"]-=venue(id)["fee"]
	save()
	return true

# A finished rack. venue_id "" = no ticket was paid (practice, two players, computer without a venue).
func record_result(won:bool, venue_id:String="", run_len:int=0) -> Dictionary:
	var before=level()
	var xp=60 if won else 20
	var coins=0
	d["played"]+=1
	if won:
		d["wins"]+=1
		d["streak"]+=1
		d["best_streak"]=maxi(d["best_streak"],d["streak"])
		xp+=mini(d["streak"]-1,5)*10
		if venue_id!="": coins=venue(venue_id)["prize"]
		else: coins=20
		if run_len>0: d["best_run"]=maxi(d["best_run"],run_len)
	else:
		d["losses"]+=1
		d["streak"]=0
	d["xp"]+=xp
	d["coins"]+=coins
	var new_ach=[]
	if won: new_ach+=unlock("first_win")
	if d["wins"]>=3: new_ach+=unlock("win3")
	if d["played"]>=10: new_ach+=unlock("play10")
	if d["streak"]>=3: new_ach+=unlock("streak3")
	if won and run_len>=7: new_ach+=unlock("run_table")
	if level()>=5: new_ach+=unlock("level5")
	save()
	return {"xp":xp,"coins":coins,"level_up":level()>before,"level":level(),"ach":new_ach}

func can_enter_tournament() -> bool:
	return level()>=TOURNAMENT["level"] and d["coins"]>=TOURNAMENT["fee"]

func enter_tournament() -> bool:
	if not can_enter_tournament(): return false
	d["coins"]-=TOURNAMENT["fee"]
	save()
	return true

func refund_tournament():
	d["coins"]+=TOURNAMENT["fee"]
	save()

# The final was won: pay the prize and the achievement. (Each round win was already paid by record_result.)
func finish_tournament() -> Dictionary:
	d["coins"]+=TOURNAMENT["prize"]
	d["xp"]+=100
	var got=unlock("champion")
	save()
	return {"coins":TOURNAMENT["prize"],"xp":100,"ach":got,"level":level(),"level_up":false}

func record_pot(n:int=1):
	d["pots"]+=n

func record_break_pot():
	var a=unlock("break_pot")
	save()
	return a

func record_foul():
	d["fouls"]+=1

# Returns [id] if newly unlocked (and pays its coins), else [].
func unlock(id:String) -> Array:
	if d["ach"].has(id): return []
	for a in ACHIEVEMENTS:
		if a["id"]==id:
			d["ach"].append(id)
			d["coins"]+=a["coins"]
			return [id]
	return []

# Daily reward. today = "YYYY-MM-DD". Claimed once a day; a missed day restarts the 7-day ladder.
# ---- daily missions: three a day, picked from the date, measured against the profile's own counters ----------------------
# Free to everyone, paid in virtual coins and xp only. Progress is the counter now minus its value when the day's missions
# were drawn, so nothing outside the profile has to report events.
const MISSIONS = [
	{"id":"win1","stat":"wins","goal":1,"coins":60,"xp":30},
	{"id":"win3","stat":"wins","goal":3,"coins":180,"xp":80},
	{"id":"play3","stat":"played","goal":3,"coins":80,"xp":40},
	{"id":"play5","stat":"played","goal":5,"coins":140,"xp":60},
	{"id":"pot10","stat":"pots","goal":10,"coins":70,"xp":30},
	{"id":"pot25","stat":"pots","goal":25,"coins":160,"xp":70},
]
const MISSIONS_PER_DAY = 3

static func missions_for(date:String) -> Array:
	var order=[]
	for m in MISSIONS: order.append(m["id"])
	var h=0
	for c in date.to_utf8_buffer(): h=(h*31+c)%1000003
	var out=[]
	while out.size()<MISSIONS_PER_DAY:
		var k=h%order.size()
		out.append(order[k])
		order.remove_at(k)
		h=(h*7+13)%1000003
	return out

func mission(id:String) -> Dictionary:
	for m in MISSIONS:
		if m["id"]==id: return m
	return {}

func refresh_missions(today:String):
	if d["mission_date"]==today: return
	d["mission_date"]=today
	d["mission_ids"]=missions_for(today)
	var base={}
	for id in d["mission_ids"]: base[mission(id)["stat"]]=int(d[mission(id)["stat"]])
	d["mission_base"]=base
	d["mission_claimed"]=[]
	save()

func mission_progress(id:String) -> int:
	var m=mission(id)
	return clampi(int(d[m["stat"]])-int(d["mission_base"].get(m["stat"],d[m["stat"]])),0,m["goal"])

func claim_mission(id:String) -> int:
	var m=mission(id)
	if m.is_empty() or not d["mission_ids"].has(id) or d["mission_claimed"].has(id) or mission_progress(id)<m["goal"]: return 0
	d["mission_claimed"].append(id)
	d["coins"]+=m["coins"]
	d["xp"]+=m["xp"]
	save()
	return m["coins"]

func daily_available(today:String) -> bool:
	return d["daily_date"]!=today

func claim_daily(today:String, yesterday:String) -> int:
	if not daily_available(today): return 0
	var day=d["daily_day"]+1 if d["daily_date"]==yesterday else 1
	if day>DAILY.size(): day=1
	d["daily_day"]=day
	d["daily_date"]=today
	var c=DAILY[day-1]
	d["coins"]+=c
	save()
	return c

# A player who cannot afford the cheapest venue gets a small refill once per day.
const REFILL_BELOW=50

func claim_refill(today:String) -> int:
	if d["coins"]>=REFILL_BELOW or d["refill_date"]==today: return 0
	d["refill_date"]=today
	d["coins"]+=REFILL
	save()
	return REFILL

func buy(kind:String, id:String) -> bool:
	var list=CUES if kind=="cue" else CLOTHS
	var key="owned_cues" if kind=="cue" else "owned_cloths"
	for it in list:
		if it["id"]!=id: continue
		if d[key].has(id): return false
		if level()<it["level"] or d["coins"]<it["price"]: return false
		d["coins"]-=it["price"]
		d[key].append(id)
		save()
		return true
	return false

func equip(kind:String, id:String) -> bool:
	var key="owned_cues" if kind=="cue" else "owned_cloths"
	if not d[key].has(id): return false
	d[kind]=id
	save()
	return true

func cue_color() -> Color:
	for c in CUES: if c["id"]==d["cue"]: return Color(c["color"])
	return Color(CUES[0]["color"])

func cue_tip() -> Color:
	for c in CUES: if c["id"]==d["cue"]: return Color(c["tip"])
	return Color(CUES[0]["tip"])

func cloth_color() -> Color:
	for c in CLOTHS: if c["id"]==d["cloth"]: return Color(c["color"])
	return Color(CLOTHS[0]["color"])

# Collection progress shown in the shop: cosmetics owned out of all there are (cues and cloths together).
func collection() -> Vector2i:
	return Vector2i(d["owned_cues"].size()+d["owned_cloths"].size(),CUES.size()+CLOTHS.size())

func win_rate() -> float:
	return 0.0 if d["played"]==0 else float(d["wins"])/float(d["played"])
