extends SceneTree
const PROFILE = preload("res://profile.gd")
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func _initialize():
	call_deferred("run")
func run():
	var path="user://profile_test.cfg"
	DirAccess.remove_absolute(path)
	var p=PROFILE.new(path)
	check(p.d["coins"]==500 and p.level()==1,"new profile starts with 500 coins at level 1")
	check(PROFILE.level_for(0)==1 and PROFILE.level_for(49)==1 and PROFILE.level_for(50)==2 and PROFILE.level_for(200)==3,"level thresholds")
	check(p.level_progress()==0.0,"progress at zero xp")
	check(PROFILE.rank_for(1)==0 and PROFILE.rank_for(3)==1 and PROFILE.rank_for(7)==2 and PROFILE.rank_for(10)==3 and PROFILE.rank_for(14)==4 and PROFILE.rank_for(40)==5,"rank titles")
	# venues
	check(not p.can_enter("club"),"club is locked at level 1")
	check(p.can_enter("cafe") and p.enter("cafe") and p.d["coins"]==500,"cafe entry is free")
	var coins=p.d["coins"]
	check(not p.enter("royal") and p.d["coins"]==coins,"a locked venue charges nothing")
	check(not p.enter("nope"),"unknown venue refused")
	# result: win pays the prize, xp, unlocks first_win
	var r=p.record_result(true,"cafe")
	check(r["coins"]==90 and r["xp"]==60 and r["ach"].has("first_win"),"win result "+str(r))
	check(p.d["coins"]==500+90+50,"coins include prize and achievement")
	check(p.d["wins"]==1 and p.d["streak"]==1 and p.d["played"]==1,"stats after a win")
	r=p.record_result(false,"cafe")
	check(r["coins"]==0 and r["xp"]==20 and p.d["streak"]==0 and p.d["losses"]==1,"a loss pays xp only and resets the streak")
	# streak achievement and bonus xp
	for i in 3: r=p.record_result(true,"")
	check(p.d["streak"]==3 and p.d["ach"].has("streak3") and p.d["ach"].has("win3"),"three wins in a row")
	check(p.d["best_streak"]==3,"best streak")
	check(r["xp"]==60+20,"streak bonus xp is 10 per previous win")
	check(not p.unlock("first_win").size()>0,"an achievement pays once")
	# daily reward ladder
	var q=PROFILE.new("user://profile_test2.cfg")
	q.reset()
	check(q.claim_daily("2026-12-05","2026-12-04")==50,"first daily is 50")
	check(q.claim_daily("2026-12-05","2026-12-04")==0,"daily only once a day")
	check(q.claim_daily("2026-12-06","2026-12-05")==75,"next day continues the ladder")
	check(q.claim_daily("2026-12-09","2026-12-08")==50,"a missed day restarts the ladder")
	for day in range(10,16): q.claim_daily("2026-12-%02d"%day,"2026-12-%02d"%(day-1))
	check(q.d["daily_day"]==7 or q.d["daily_day"]==1,"ladder wraps after day 7")
	# refill only when broke, once a day
	q.d["coins"]=10
	check(q.claim_refill("2026-12-20")==100 and q.claim_refill("2026-12-20")==0,"refill once a day")
	q.d["coins"]=500
	check(q.claim_refill("2026-12-21")==0,"no refill when the player can afford a game")
	# shop
	var s=PROFILE.new("user://profile_test3.cfg")
	s.reset()
	check(not s.buy("cue","ruby"),"ruby needs level 4")
	s.d["xp"]=50*9
	s.d["coins"]=1000
	check(s.buy("cue","ruby") and s.d["coins"]==100 and s.d["owned_cues"].has("ruby"),"buy ruby")
	check(not s.buy("cue","ruby"),"cannot buy twice")
	check(s.equip("cue","ruby") and s.cue_color()==Color("#bc4544"),"equip ruby")
	check(not s.equip("cue","gold"),"cannot equip what is not owned")
	check(not s.buy("cue","gold"),"cannot afford gold")
	# tournament
	var tp=PROFILE.new("user://profile_test4.cfg")
	tp.reset()
	check(not tp.can_enter_tournament() and not tp.enter_tournament(),"tournament is locked below level 3")
	tp.d["xp"]=50*4
	check(tp.can_enter_tournament() and tp.enter_tournament() and tp.d["coins"]==500,"tournament entry is free")
	tp.d["coins"]=0
	check(tp.enter_tournament() and tp.d["coins"]==0,"free entry needs no coins")
	tp.refund_tournament()
	check(tp.d["coins"]==0,"refund of a free entry is nothing")
	var prize=tp.finish_tournament()
	check(prize["coins"]==1200 and prize["ach"].has("champion") and tp.d["coins"]==1200+300 and tp.d["ach"].has("champion"),"champion prize and achievement: "+str(prize))
	check(tp.finish_tournament()["ach"].is_empty(),"the champion achievement pays once")
	DirAccess.remove_absolute("user://profile_test4.cfg")
	# persistence
	s.save()
	var s2=PROFILE.new("user://profile_test3.cfg")
	check(s2.d["cue"]=="ruby" and s2.d["coins"]==100 and s2.level()==s.level(),"saved profile reloads")
	check(PROFILE.new("user://missing_profile.cfg").d["coins"]==500,"missing file gives defaults")
	# daily missions
	var mp=PROFILE.new("user://profile_test5.cfg")
	var ids=PROFILE.missions_for("2026-12-06")
	check(ids.size()==3 and ids[0]!=ids[1] and ids[1]!=ids[2] and ids[0]!=ids[2],"three different missions a day: "+str(ids))
	check(PROFILE.missions_for("2026-12-06")==ids,"the same date gives the same missions")
	var differs=false
	for day in ["2026-12-07","2026-12-08","2026-12-09","2026-12-10"]:
		if PROFILE.missions_for(day)!=ids: differs=true
	check(differs,"other days give other missions")
	mp.d["wins"]=4
	mp.refresh_missions("2026-12-06")
	var wid=""
	for id in mp.d["mission_ids"]: if mp.mission(id)["stat"]=="wins" or wid=="": wid=id
	var m=mp.mission(wid)
	check(mp.mission_progress(wid)==0,"progress starts at zero whatever the old totals")
	check(mp.claim_mission(wid)==0,"an unfinished mission pays nothing")
	var coins0=mp.d["coins"]
	mp.d[m["stat"]]+=m["goal"]+5
	check(mp.mission_progress(wid)==m["goal"],"progress is capped at the goal")
	check(mp.claim_mission(wid)==m["coins"] and mp.d["coins"]==coins0+m["coins"],"a finished mission pays its coins")
	check(mp.claim_mission(wid)==0,"a mission pays once")
	check(mp.claim_mission("not_today")==0,"only today's missions pay")
	mp.refresh_missions("2026-12-07")
	check(mp.d["mission_claimed"].is_empty() and mp.d["mission_date"]=="2026-12-07","a new day draws new missions")
	DirAccess.remove_absolute("user://profile_test5.cfg")
	for f in ["profile_test","profile_test2","profile_test3"]: DirAccess.remove_absolute("user://%s.cfg"%f)
	print("Profile fixture failures: ",failures)
	quit()
