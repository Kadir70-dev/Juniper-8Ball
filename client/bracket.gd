extends RefCounted
# Eight-entrant single-elimination bracket for the free tournament: the player (entrant 0) and seven computer entrants.
# The player's matches are played on the table; every other match is settled here from the seed alone, so a bracket is
# reproducible. Pure data, no drawing, no network.
const SIZE = 8
const ROUNDS = 3
const NAMES = ["You","Zara","Omar","Lina","Kofi","Mira","Dev","Sana"]
const RATINGS = [0,1,1,2,2,3,3,4]   # strength used only to settle computer-versus-computer matches

var seed_value = 0
var slots: Array = []        # entrant ids in bracket order; neighbours (0,1) (2,3) ... meet in round 0
var winners: Array = []      # winners[r] = entrant id that won each match of finished round r, in match order
var round = 0                # round the player is playing now (or was knocked out in)
var alive = true             # the player has not lost
var champion = -1            # entrant id of the winner once the final is decided
var lost_round = -1          # round in which the player lost, -1 while alive
var others: Array = []       # decided winners of the current round's computer-only matches (-1 = the player's match)

func _init(s:int=1):
	seed_value=s
	var rng=RandomNumberGenerator.new()
	rng.seed=s
	var rest=range(1,SIZE)
	for i in range(rest.size()-1,0,-1):   # Fisher-Yates with the seeded generator
		var j=rng.randi_range(0,i)
		var t=rest[i]
		rest[i]=rest[j]
		rest[j]=t
	slots=[0]+rest
	others=_decide_others(0)

func entrants_in(r:int) -> Array:
	return slots if r==0 else winners[r-1]

func _p_first_wins(a:int,b:int) -> float:
	# Logistic on the rating gap, so a stronger entrant usually but not always wins.
	return 1.0/(1.0+exp(-(RATINGS[a]-RATINGS[b])*0.9))

func _decide_others(r:int) -> Array:
	var rng=RandomNumberGenerator.new()
	rng.seed=seed_value*131+r
	var e=entrants_in(r)
	var out=[]
	for i in range(0,e.size(),2):
		var a=e[i]
		var b=e[i+1]
		if a==0 or b==0: out.append(-1)
		else: out.append(a if rng.randf()<_p_first_wins(a,b) else b)
	return out

# Matches of round r as {"a","b","winner"} (winner -1 = not played). Empty for rounds whose entrants are not known yet.
func matches(r:int) -> Array:
	var out=[]
	if r<0 or r>winners.size() or r>=ROUNDS: return out
	var e=entrants_in(r)
	for i in range(0,e.size(),2):
		var w=-1
		if r<winners.size(): w=winners[r][i/2]
		elif champion<0 and others[i/2]!=-1: w=others[i/2]
		out.append({"a":e[i],"b":e[i+1],"winner":w})
	return out

func opponent() -> int:
	if champion>=0: return -1
	for m in matches(round):
		if m["a"]==0: return m["b"]
		if m["b"]==0: return m["a"]
	return -1

func name_of(id:int) -> String:
	return NAMES[id]

# Record the player's result for the current round. Returns false when the tournament is already over.
func report(player_won:bool) -> bool:
	if champion>=0: return false
	var e=entrants_in(round)
	var done=[]
	for i in others.size():
		if others[i]!=-1: done.append(others[i])
		elif player_won: done.append(0)
		else: done.append(e[i*2+1] if e[i*2]==0 else e[i*2])
	winners.append(done)
	if player_won:
		if round==ROUNDS-1:
			champion=0
			return true
		round+=1
		others=_decide_others(round)
		return true
	alive=false
	lost_round=round
	# Play the rest of the bracket out so there is always a champion to show.
	var r=round+1
	while r<ROUNDS:
		var o=_decide_others(r)
		winners.append(o)
		r+=1
	champion=winners[ROUNDS-1][0]
	return true
