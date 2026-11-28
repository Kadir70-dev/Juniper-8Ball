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
func fresh(opening:bool,groups:Array=[0,0],turn:int=0)->Fixture:
	var t=Fixture.new()
	t.engine=Engine.get_meta("pool_native")
	t.opening=opening
	t.groups=groups
	t.turn=turn
	return t
func done(t:Fixture):
	t.tone.free()
	t.free()
func edge_cases():
	# Break: four rails with no pot is legal, three is not; no contact is a foul.
	var t=fresh(true); t.rails=4; t.pots=[]; t.resolve_shot()
	check(not t.hand and t.turn==1 and not t.opening,"Legal dry break passes the turn without ball in hand"); done(t)
	t=fresh(true); t.rails=3; t.pots=[]; t.resolve_shot()
	check(t.hand and t.turn==1,"Dry break with three rails is a foul"); done(t)
	t=fresh(true); t.first=-1; t.rail=0; t.rails=0; t.pots=[]; t.resolve_shot()
	check(t.hand and t.turn==1,"Break with no contact is a foul"); done(t)
	t=fresh(true); t.rails=1; t.pots=[3]; t.resolve_shot()
	check(not t.hand and t.turn==0 and t.groups==[0,0],"Legal pot on the break keeps the turn and leaves the table open"); done(t)
	t=fresh(true); t.rails=1; t.pots=[3,0]; t.resolve_shot()
	check(t.hand and t.turn==1 and t.groups==[0,0],"Scratch on the break loses the turn and does not assign groups"); done(t)
	t=fresh(true); t.rails=4; t.pots=[8]; t.resolve_shot()
	check(t.winner==-1 and not t.hand and t.turn==0,"Legal 8 on the break is respotted without a result"); done(t)
	t=fresh(true); t.rails=4; t.pots=[8,0]; t.resolve_shot()
	check(t.winner==-1 and t.hand and t.turn==1,"8 plus scratch on the break respots and fouls"); done(t)
	# Open table.
	t=fresh(false); t.first=8; t.pots=[]; t.resolve_shot()
	check(t.hand and t.turn==1,"Hitting the 8 first on an open table is a foul"); done(t)
	t=fresh(false); t.first=3; t.pots=[10,3]; t.resolve_shot()
	check(t.groups==[2,1] and t.turn==0,"First potted ball assigns groups (stripe first)"); done(t)
	t=fresh(false); t.first=3; t.pots=[3,0]; t.resolve_shot()
	check(t.groups==[0,0] and t.hand,"Scratch pot does not assign groups"); done(t)
	t=fresh(false); t.pots=[8]; t.resolve_shot()
	check(t.winner==1,"8 pocketed on an open table loses"); done(t)
	# Closed table.
	t=fresh(false,[1,2]); t.first=3; t.pots=[12]; t.resolve_shot()
	check(t.turn==1 and not t.hand,"Potting only the opponent's ball passes the turn without a foul"); done(t)
	t=fresh(false,[1,2]); t.first=3; t.pots=[3,12]; t.resolve_shot()
	check(t.turn==0 and not t.hand,"Own ball plus opponent ball keeps the turn"); done(t)
	t=fresh(false,[1,2]); t.first=3; t.pots=[3,0]; t.resolve_shot()
	check(t.turn==1 and t.hand,"Own ball plus scratch passes the turn with ball in hand"); done(t)
	t=fresh(false,[1,2]); t.first=3; t.rail=0; t.pots=[]; t.resolve_shot()
	check(t.turn==1 and t.hand,"No rail after contact and no pot is a foul"); done(t)
	# Eight ball.
	t=fresh(false,[1,2]); t.on_black=true; t.first=8; t.called=3; t.holes[8]=3; t.pots=[8]; t.resolve_shot()
	check(t.winner==0,"Called eight in the called pocket wins"); done(t)
	t=fresh(false,[1,2]); t.on_black=true; t.first=3; t.called=3; t.holes[8]=3; t.pots=[8]; t.resolve_shot()
	check(t.winner==1,"Eight pocketed after hitting another ball first loses"); done(t)
	t=fresh(false,[1,2]); t.first=8; t.holes[8]=3; t.pots=[8]; t.resolve_shot()
	check(t.winner==1,"Eight pocketed before the group is cleared loses"); done(t)
	t=fresh(false,[1,2]); t.on_black=true; t.first=8; t.called=3; t.pots=[]; t.resolve_shot()
	check(t.winner==-1 and t.turn==1 and not t.hand,"Missing the called eight just passes the turn"); done(t)
	# Practice: the turn never passes, a scratch gives ball in hand, no result is declared.
	t=fresh(false); t.practice=true; t.first=3; t.pots=[3,12]; t.resolve_shot()
	check(t.turn==0 and not t.hand and t.winner==-1 and t.groups==[0,0],"Practice shot keeps the turn and assigns nothing"); done(t)
	t=fresh(false); t.practice=true; t.first=3; t.pots=[0]; t.resolve_shot()
	check(t.turn==0 and t.hand and t.winner==-1,"Practice scratch gives ball in hand"); done(t)
	t=fresh(false); t.practice=true; t.first=8; t.holes[8]=3; t.pots=[8]; t.resolve_shot()
	check(t.winner==-1 and not t.hand,"Practice never ends on the 8"); done(t)
	t=fresh(false); t.practice=true
	for i in range(1,16): t.holes[i]=0
	t.pots=[1]; t.resolve_shot()
	check(t.winner==-1 and t.note==t.T("practice_clear"),"Practice re-racks when the table is cleared"); done(t)
	# Group cleared detection.
	t=fresh(false,[1,2])
	for i in range(1,8): t.holes[i]=0
	check(t.cleared(),"Group clear is detected when balls 1-7 are down")
	t.holes.erase(5)
	check(not t.cleared(),"Group is not clear while a ball remains"); done(t)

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
	edge_cases()
	print("Rule fixture failures: ",failures)
	quit(1 if failures else 0)
