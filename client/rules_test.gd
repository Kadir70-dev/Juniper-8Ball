extends SceneTree
const Table = preload("res://Table.gd")
class Fixture extends Table:
	var first = 1
	var rail = 1
	var rails = 4
	var holes = {}
	func read(f:int,i:int=0)->float:
		match f:
			2:return holes.get(i,-1)
			4:return first
			5:return rail
			6:return rails
		return 0
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		push_error(msg)
func _initialize():
	var t=Fixture.new()
	t.engine=Engine.get_meta("pool_native")
	t.opening=true
	t.rails=3
	t.resolve_shot()
	check(t.hand and t.turn==1,"Illegal break")
	t.hand=false
	t.pots=[10]
	t.first=10
	t.resolve_shot()
	check(t.groups==[1,2] and t.turn==1,"Legal group assignment")
	t.pots=[]
	t.first=2
	t.resolve_shot()
	check(t.hand and t.turn==0,"Wrong first contact")
	t.pots=[8]
	t.on_black=false
	t.resolve_shot()
	check(t.winner==1,"Early eight loses")
	t.winner=-1
	t.on_black=true
	t.first=8
	t.called=4
	t.holes[8]=3
	t.resolve_shot()
	check(t.winner==1,"Wrong called pocket loses")
	t.called=3
	t.resolve_shot()
	check(t.winner==0,"Called eight wins")
	t.pots=[8,0]
	t.resolve_shot()
	check(t.winner==1,"Scratch on eight loses")
	t.winner=-1
	t.opening=true
	t.pots=[8]
	t.resolve_shot()
	check(t.winner==-1,"Eight on break respots")
	t.opening=false
	t.pots=[]
	t.on_black=false
	t.groups=[1,2]
	t.turn=0
	t.first=3
	t.rail=0
	t.resolve_shot()
	check(t.hand and t.turn==1,"No rail is foul")
	t.tone.free()
	t.free()
	print("Rule fixture failures: ",failures)
	quit(1 if failures else 0)
