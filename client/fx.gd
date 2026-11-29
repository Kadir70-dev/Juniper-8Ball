extends RefCounted
# Visual feedback drawn on top of the table: pocket bursts, impact sparks, floating callouts, a cue strike, confetti and a
# small screen shake. Pure presentation: it never touches the physics, the rules or the online protocol.
const GOLD = Color("#e6bb77")
const INK = Color("#f2ecdc")
var rings: Array = []     # {p, color, age, life, r0, r1, w}
var sparks: Array = []    # {p, v, color, age, life, size}
var texts: Array = []     # {p, s, color, age, life, size}
var confetti: Array = []  # {p, v, color, age, spin, rot, size}
var shake = 0.0
var strike_age = 9.0      # seconds since the cue struck; the cue is drawn lunging for the first moments
var strike_aim = 0.0
var strike_power = 0.0
var rng = RandomNumberGenerator.new()
var turn_age = 9.0        # banner sweep when the turn changes
var turn_text = ""
var reduced = false       # no shake or confetti when true

func _init():
	rng.seed = 11

func active() -> bool:
	return not (rings.is_empty() and sparks.is_empty() and texts.is_empty() and confetti.is_empty()) or shake>0.05 or strike_age<0.4 or turn_age<1.6

func ring(p:Vector2,color:Color,r0:float=6.0,r1:float=44.0,life:float=0.5,w:float=3.0):
	rings.append({"p":p,"color":color,"age":0.0,"life":life,"r0":r0,"r1":r1,"w":w})

func burst(p:Vector2,color:Color,count:int=14,speed:float=170.0,life:float=0.55,size:float=2.6):
	for i in count:
		var a=rng.randf()*TAU
		var s=speed*rng.randf_range(0.35,1.0)
		sparks.append({"p":p,"v":Vector2.from_angle(a)*s,"color":color,"age":0.0,"life":life*rng.randf_range(0.7,1.1),"size":size*rng.randf_range(0.6,1.2)})

func say(p:Vector2,s:String,color:Color=GOLD,size:int=22,life:float=1.1):
	texts.append({"p":p,"s":s,"color":color,"age":0.0,"life":life,"size":size})

func pot(pocket:Vector2,color:Color,streak:int):
	ring(pocket,color,10,52+6*mini(streak,4),0.55,4.0)
	ring(pocket,GOLD,6,34,0.4,2.0)
	burst(pocket,color,12+4*mini(streak,4),190)
	burst(pocket,GOLD,6,120,0.45,2.0)
	if not reduced: shake=maxf(shake,2.0+mini(streak,3))
	if streak>=1: say(pocket+Vector2(0,-34),"x%d"%(streak+1),GOLD,24+2*mini(streak,4),1.0)

func impact(p:Vector2,k:float):
	if k<0.25: return
	burst(p,Color(1,1,1,.9),int(3+8*k),60+140*k,0.28,1.8)
	if k>0.7 and not reduced: shake=maxf(shake,1.5*k)

func strike(aim:float,power:float,is_break:bool):
	strike_age=0.0
	strike_aim=aim
	strike_power=power
	if is_break and not reduced: shake=maxf(shake,5.0)

func turn_banner(s:String):
	turn_text=s
	turn_age=0.0

func celebrate(center:Vector2,mine:bool=true):
	if reduced: return
	var palette=["#e6bb77","#ecad26","#436abc","#bc4544","#73569e","#e78638","#368461","#f2ecdc"]
	for i in (140 if mine else 40):
		confetti.append({"p":center+Vector2(rng.randf_range(-260,260),rng.randf_range(-40,10)),"v":Vector2(rng.randf_range(-70,70),rng.randf_range(-260,-60)),
			"color":Color(palette[rng.randi_range(0,palette.size()-1)]),"age":0.0,"spin":rng.randf_range(-8,8),"rot":rng.randf()*TAU,"size":rng.randf_range(4,8)})

func update(dt:float):
	for r in rings: r["age"]+=dt
	rings=rings.filter(func(r): return r["age"]<r["life"])
	for s in sparks:
		s["age"]+=dt
		s["p"]+=s["v"]*dt
		s["v"]*=pow(0.06,dt)
	sparks=sparks.filter(func(s): return s["age"]<s["life"])
	for x in texts:
		x["age"]+=dt
		x["p"]+=Vector2(0,-26)*dt
	texts=texts.filter(func(x): return x["age"]<x["life"])
	for c in confetti:
		c["age"]+=dt
		c["v"]+=Vector2(0,340)*dt
		c["v"].x*=pow(0.5,dt)
		c["p"]+=c["v"]*dt
		c["rot"]+=c["spin"]*dt
	confetti=confetti.filter(func(c): return c["p"].y<720 and c["age"]<4.0)
	shake=maxf(0.0,shake-dt*16.0)
	strike_age+=dt
	turn_age+=dt

func shake_offset() -> Vector2:
	if shake<=0.05: return Vector2.ZERO
	return Vector2(rng.randf_range(-1,1),rng.randf_range(-1,1))*shake

# Cue pull-back and strike: 0..1 distance factor to draw the cue with while the shot is leaving (0 = at the ball).
func cue_lunge() -> float:
	if strike_age>=0.18: return -1.0
	var k=strike_age/0.18
	return 1.0-k*k   # starts pulled back, snaps to the ball

func draw(t:CanvasItem,font:Font):
	for r in rings:
		var k=r["age"]/r["life"]
		var e=1.0-pow(1.0-k,3.0)
		var c:Color=r["color"]
		c.a*=1.0-k
		t.draw_arc(r["p"],lerpf(r["r0"],r["r1"],e),0,TAU,40,c,maxf(0.5,r["w"]*(1.0-k)),true)
	for s in sparks:
		var k=s["age"]/s["life"]
		var c:Color=s["color"]
		c.a*=1.0-k
		t.draw_circle(s["p"],s["size"]*(1.0-0.5*k),c)
	for x in texts:
		var k=x["age"]/x["life"]
		var c:Color=x["color"]
		c.a=1.0-pow(k,3.0)
		var size=int(x["size"]*(1.0+0.35*maxf(0.0,1.0-k*6.0)))
		var w=font.get_string_size(x["s"],HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
		t.draw_string_outline(font,x["p"]+Vector2(-w/2,0),x["s"],HORIZONTAL_ALIGNMENT_LEFT,-1,size,4,Color(0,0,0,c.a*0.6))
		t.draw_string(font,x["p"]+Vector2(-w/2,0),x["s"],HORIZONTAL_ALIGNMENT_LEFT,-1,size,c)
	if turn_age<1.6 and turn_text!="":
		var k=turn_age/1.6
		var slide=1.0-pow(1.0-minf(1.0,k*4.0),3.0)
		var fade=1.0 if k<0.7 else 1.0-(k-0.7)/0.3
		var w=font.get_string_size(turn_text,HORIZONTAL_ALIGNMENT_LEFT,-1,26).x+64
		var x=lerpf(-w,520-w/2,slide)
		t.draw_rect(Rect2(x,326,w,52),Color(0.04,0.09,0.08,0.82*fade))
		t.draw_rect(Rect2(x,326,4,52),Color(GOLD.r,GOLD.g,GOLD.b,fade))
		t.draw_string(font,Vector2(x+32,362),turn_text,HORIZONTAL_ALIGNMENT_LEFT,-1,26,Color(INK.r,INK.g,INK.b,fade))

# Confetti is drawn last, over any overlay such as the win panel.
func draw_top(t:CanvasItem):
	for c in confetti:
		var col:Color=c["color"]
		col.a=clampf(2.0-c["age"]*0.5,0.0,1.0)
		var w=c["size"]
		var d=Vector2.from_angle(c["rot"])*w
		t.draw_colored_polygon(PackedVector2Array([c["p"]-d,c["p"]+d.orthogonal()*0.5,c["p"]+d,c["p"]-d.orthogonal()*0.5]),col)
