extends RefCounted
# 9-ball house rules for offline play. Port of server/game/nine.go; tests/nine_vectors.json keeps both in step
# (client/nine_test.gd, server/game/nine_test.go). Written from the public description of the mode, not from any
# other game's code: lowest ball first, pot the 9 on a shot without a foul to win, a 9 potted on a foul is respotted,
# ball in hand after every foul. Called pockets, push out and three-foul loss are not modelled.

const BALLS = 9
# Diamond rack: [ball, row, offset across the row]. The 1 sits on the foot spot (the 8-ball apex), the 9 in the middle.
const RACK = [[1,0,0.0],[2,1,-0.5],[3,1,0.5],[4,2,-1.0],[9,2,0.0],[5,2,1.0],[6,3,-0.5],[7,3,0.5],[8,4,0.0]]
const APEX = Vector2(560,200)
const ROW = 17.4
const GAP = 20.1

# Table positions [x, y] for the nine racked balls, keyed by ball number. Plain 64-bit floats in the same order of
# operations as server/game/nine.go NineRack (560 + row*17.4, 200 + offset*20.1): Vector2 is 32-bit and would not match.
static func rack_positions() -> Dictionary:
	var out={}
	for r in RACK: out[int(r[0])]=[560.0+float(r[1])*ROW,200.0+float(r[2])*GAP]
	return out

# Lowest-numbered ball that was on the table when the shot was taken. hole[i] is the pocket after the shot (-1 on the cloth).
static func lowest(pots:Array, hole:Array) -> int:
	for i in range(1,BALLS+1):
		if int(hole[i])<0 or i in pots: return i
	return 0

# s: {"turn","opening","hand","winner"} (updated in place). f: {"first","rail","rails","pots","hole"}.
# Returns {"foul","why","keep","respot9","ball_on"}.
static func resolve(s:Dictionary, f:Dictionary) -> Dictionary:
	var pots:Array=f["pots"]
	var o={"foul":false,"why":"","keep":false,"respot9":false,"ball_on":lowest(pots,f["hole"])}
	var scratch=0 in pots
	var made=false
	for p in pots:
		if p>0 and p<=BALLS: made=true
	var bad_break=s["opening"] and not made and int(f["rails"])<4
	var first=int(f["first"])
	var wrong=first<1 or first!=o["ball_on"]
	var foul=scratch or wrong or bad_break or (not made and not f["rail"])
	o["foul"]=foul
	if scratch: o["why"]="scratch"
	elif bad_break: o["why"]="break"
	elif wrong: o["why"]="first"
	elif foul: o["why"]="rail"
	if 9 in pots:
		if not foul:
			s["winner"]=s["turn"]
			s["opening"]=false
			o["why"]=""
			return o
		o["respot9"]=true
	o["keep"]=not foul and made
	if not o["keep"]: s["turn"]=1-s["turn"]
	s["opening"]=false
	s["hand"]=foul
	return o

# First clear spot for the 9 on the long string, from the foot spot towards the foot rail, then back towards the head.
# occupied: [x, y] of balls on the cloth (64-bit floats). Returns [x, 200.0], or [] if the whole line is blocked.
# Same search and arithmetic as server/game/nine.go NineRespotSpot, so online respots stay bit-identical.
static func respot_spot(occupied:Array) -> Array:
	var xs=[]
	for x in range(560,780): xs.append(x)
	for x in range(559,200,-1): xs.append(x)
	for x in xs:
		var ok=true
		for q in occupied:
			var dx=float(q[0])-float(x)
			var dy=float(q[1])-200.0
			if sqrt(dx*dx+dy*dy)<20.01:
				ok=false
				break
		if ok: return [float(x),200.0]
	return []
