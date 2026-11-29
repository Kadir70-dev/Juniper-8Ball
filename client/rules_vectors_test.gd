extends SceneTree
# Runs tests/rules_vectors.json through the offline rules (Table.gd resolve_shot). The Go server runs the same file
# (server/game/vectors_test.go); both must give the same rulings. Path: RULES_VECTORS environment variable.
const Table = preload("res://Table.gd")
class Fixture extends Table:
	var first_ball = 1
	var rail_hit = true
	var rail_count = 4
	var holes = {}
	var respots = 0
	func read(f:int,i:int=0)->float:
		match f:
			2:return holes.get(i,-1)
			4:return first_ball
			5:return 1 if rail_hit else 0
			6:return rail_count
		return 0
	func fake_engine(op=0,_a=0,_b=0,_c=0,_d=0)->float:
		if op==5: respots+=1
		return 1
var failures=0
func _initialize():
	var path=OS.get_environment("RULES_VECTORS")
	var f=FileAccess.open(path,FileAccess.READ)
	if f==null:
		print("Cannot open ",path)
		quit(1)
		return
	var data=JSON.parse_string(f.get_as_text())
	var n=0
	for c in data["cases"]:
		var t=Fixture.new()
		t.engine=Callable(t,"fake_engine")
		t.opening=c["opening"]
		t.groups=[int(c["groups"][0]),int(c["groups"][1])]
		t.turn=int(c["turn"])
		t.on_black=c["on_black"]
		t.called=int(c["called"])
		t.first_ball=int(c["first"])
		t.rail_hit=c["rail"]
		t.rail_count=int(c["rails"])
		for k in c["holes"]: t.holes[int(k)]=int(c["holes"][k])
		t.pots=[]
		for p in c["pots"]: t.pots.append(int(p))
		t.resolve_shot()
		var e=c["expect"]
		# The foul reason is the key of the first note part ("foul_scratch" and so on); no foul note means no reason.
		var key=str(t.note_parts[0][0]) if t.note_parts.size()>0 else ""
		var why=key.substr(5) if key.begins_with("foul_") and key!="foul_tail" else ""
		var ok=t.turn==int(e["turn"]) and t.hand==e["hand"] and t.winner==int(e["winner"]) \
			and t.groups==[int(e["groups"][0]),int(e["groups"][1])] and why==e["why"] and (t.respots>0)==e["respot8"] and not t.opening
		if not ok:
			failures+=1
			print("MISMATCH %s: turn %d hand %s winner %d groups %s why '%s' respot %s | want turn %d hand %s winner %d groups %s why '%s' respot %s" % [c["name"],t.turn,t.hand,t.winner,t.groups,why,t.respots>0,int(e["turn"]),e["hand"],int(e["winner"]),e["groups"],e["why"],e["respot8"]])
		n+=1
		t.tone.free()
		t.free()
	print("Shared ruling vectors: %d cases, failures: %d" % [n,failures])
	quit(1 if failures else 0)
