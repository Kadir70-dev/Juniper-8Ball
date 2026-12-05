extends SceneTree
# Test-mode monetization: off by default, debug builds only, ads grant capped virtual coins, sample purchases grant only
# cosmetics with a receipt marked TEST, and nothing else is reachable.
const MONETIZE = preload("res://monetize.gd")
const PROFILE = preload("res://profile.gd")
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func _initialize():
	var m=MONETIZE.new()
	var p=PROFILE.new("user://monetize_test.cfg")
	var c0=p.d["coins"]
	check(not m.enabled and not m.personalised,"off by default, personalised ads off by default")
	check(m.rewarded("shop_bonus",p,"2026-12-06")==0 and p.d["coins"]==c0,"no reward while disabled")
	check(m.purchase("bundle_aurora",p).is_empty(),"no purchase while disabled")
	m.enabled=true
	check(MONETIZE.available()==OS.is_debug_build(),"available only in debug builds")
	var total=0
	for i in 8: total+=m.rewarded("shop_bonus",p,"2026-12-06")
	check(total==m.DAILY_AD_CAP*25 and p.d["coins"]==c0+total,"rewarded ads capped at %d a day (%d coins)"%[m.DAILY_AD_CAP,total])
	check(m.rewarded("shop_bonus",p,"2026-12-07")==25,"cap resets the next day")
	check(m.rewarded("unknown",p,"2026-12-07")==0,"unknown placement pays nothing")
	var coins=p.d["coins"]
	var r=m.purchase("bundle_aurora",p)
	check(r.get("test",false) and r["provider"]=="test" and str(r["price"]).begins_with("TEST"),"receipt marked TEST: %s"%r)
	check(p.d["owned_cues"].has("aurora") and p.d["coins"]==coins,"purchase grants the cosmetic and never coins")
	check(m.purchase("coins_1000",p).is_empty(),"no coin bundles exist")
	for item in m.CATALOGUE:
		check(item["cue"]=="" or p.CUES.any(func(c): return c["id"]==item["cue"]),"bundle cue %s exists"%item["cue"])
		check(item["cloth"]=="" or p.CLOTHS.any(func(c): return c["id"]==item["cloth"]),"bundle cloth %s exists"%item["cloth"])
	var col=p.collection()
	check(col.y==p.CUES.size()+p.CLOTHS.size() and col.x>=3,"collection progress %s"%col)
	DirAccess.remove_absolute("user://monetize_test.cfg")
	print("Monetization fixture failures: ",failures)
	quit(1 if failures else 0)
