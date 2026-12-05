extends SceneTree
# Tournament bracket fixtures: reproducible from the seed, legal advancement, champion always decided.
const BRACKET = preload("res://bracket.gd")
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func _initialize():
	call_deferred("run")
func run():
	var a=BRACKET.new(7)
	var b=BRACKET.new(7)
	check(a.slots==b.slots,"the same seed gives the same bracket")
	var different=false
	for s in range(1,20):
		if BRACKET.new(s).slots!=a.slots: different=true
	check(different,"different seeds give different brackets")
	var sorted=a.slots.duplicate()
	sorted.sort()
	check(a.slots.size()==8 and sorted==[0,1,2,3,4,5,6,7] and a.slots[0]==0,"eight distinct entrants, the player in the first slot")
	var m0=a.matches(0)
	check(m0.size()==4 and m0[0]["a"]==0 and m0[0]["winner"]==-1,"round 1 has four matches and the player's is open")
	var played=0
	for i in range(1,4):
		if m0[i]["winner"]!=-1 and (m0[i]["winner"]==m0[i]["a"] or m0[i]["winner"]==m0[i]["b"]): played+=1
	check(played==3,"the three computer matches of round 1 are already decided with a real entrant as winner")
	check(a.matches(1).is_empty() and a.matches(2).is_empty(),"later rounds are unknown before they are played")
	var opp=a.opponent()
	check(opp>=1 and opp<=7 and opp==a.slots[1],"the first opponent is the player's neighbour in the bracket")
	# a perfect run
	var w=BRACKET.new(11)
	check(w.report(true) and w.round==1 and w.alive and w.champion==-1,"winning round 1 moves to round 2")
	check(w.matches(0)[0]["winner"]==0 and w.matches(1).size()==2,"round 1 shows the player's win; round 2 has two matches")
	check(w.opponent()!=0 and w.opponent()>=1,"the semi-final has an opponent")
	check(w.report(true) and w.round==2 and w.matches(2).size()==1,"winning round 2 reaches the final")
	check(w.report(true) and w.champion==0 and w.alive and w.winners.size()==3,"winning the final makes the player champion")
	check(not w.report(true),"nothing can be reported once the tournament is over")
	# a loss in the semi-final still produces a full bracket and a champion
	var l=BRACKET.new(11)
	l.report(true)
	l.report(false)
	check(not l.alive and l.lost_round==1 and l.winners.size()==3,"a semi-final loss ends the run and the rest is played out")
	check(l.champion>=1 and l.champion<=7,"someone else is champion after a loss")
	check(l.matches(2).size()==1 and l.matches(2)[0]["winner"]==l.champion,"the final shows the champion")
	check(l.opponent()==-1 or l.opponent()>=1,"opponent query stays valid after elimination")
	# first-round loss
	var f=BRACKET.new(3)
	f.report(false)
	check(f.lost_round==0 and f.winners.size()==3 and f.champion>0,"a first-round loss also plays out the bracket")
	# every winner of a round came from that round's entrants
	var legal=true
	for s in range(1,60):
		var t=BRACKET.new(s)
		t.report(s%3!=0)
		if t.alive: t.report(s%2==0)
		if t.alive: t.report(true)
		for r in t.winners.size():
			var e=t.entrants_in(r)
			for x in t.winners[r]:
				if not e.has(x): legal=false
			if t.winners[r].size()!=e.size()/2: legal=false
	check(legal,"in 59 seeded tournaments every round has half the entrants and winners come from that round")
	# stronger entrants win more often
	var t2=BRACKET.new(1)
	var wins=0
	var rng=RandomNumberGenerator.new()
	rng.seed=5
	for i in 2000:
		if rng.randf()<t2._p_first_wins(7,1): wins+=1
	check(wins>1400 and wins<1990,"a rating-4 entrant beats a rating-1 entrant most of the time but not always (%d/2000)" % wins)
	print("Bracket fixture failures: ",failures)
	quit(1 if failures>0 else 0)
