extends RefCounted
# Match-screen chrome, drawn in code from original shapes: player cards, coin chip, power rail, spin ball, cue, felt shading.
# Pure presentation: it reads the table's state and never changes it. Layout constants are shared with Table.gd's hit tests.
const PREMIUM = preload("res://premium.gd")
const RAIL_X = 987.0
const RAIL_TOP = 146.0
const RAIL_BOTTOM = 562.0
const SPIN_C = Vector2(130,636)
const SPIN_R = 22.0
const CARD_W = 345.0
const CARD_Y = 60.0
const CARD_H = 54.0
const AVATAR = ["#4f8f7a","#b8734a","#6a79b8","#a85a7a","#8c9a45","#4a8fa8"]

static func avatar_color(name:String) -> Color:
	var h=0
	for c in name.to_utf8_buffer(): h=(h*31+c)%1000003
	return Color(AVATAR[h%AVATAR.size()])

static func star_points(c:Vector2,r_out:float,r_in:float) -> PackedVector2Array:
	var pts=PackedVector2Array()
	for k in 10:
		var r=r_out if k%2==0 else r_in
		var a=-PI/2+k*PI/5
		pts.append(c+Vector2(cos(a),sin(a))*r)
	return pts

static func power_from_y(y:float) -> float:
	return clampf((RAIL_BOTTOM-y)/(RAIL_BOTTOM-RAIL_TOP),0.03,1.0)

static func spin_from_point(p:Vector2) -> Vector2:
	# x = side spin, y = top (+) / back (-) spin, limited to the unit circle like a real cue-ball face.
	var d=(p-SPIN_C)/SPIN_R
	d=d.limit_length(1.0)
	return Vector2(d.x,-d.y)

static func over_rail(p:Vector2) -> bool:
	return Rect2(962,RAIL_TOP-20,70,RAIL_BOTTOM-RAIL_TOP+40).has_point(p)

static func over_spin(p:Vector2) -> bool:
	return p.distance_to(SPIN_C)<=SPIN_R+14.0

# Two cards (left and right) and the coin chip between them.
static func draw_cards(g:Node):
	for i in 2:
		if g.practice and i==1: continue
		var x=100.0 if i==0 else 595.0
		var active=(g.turn==i and g.winner<0)
		PREMIUM.surface(g,Rect2(x,CARD_Y,CARD_W,CARD_H),Color("#223437") if active else Color("#19272d"),14,active)
		var name=g.player(i)
		var c=Vector2(x+30,CARD_Y+27)
		g.draw_circle(c,23,Color("#0b1514"),true,-1,true)
		g.draw_circle(c,20,avatar_color(name),true,-1,true)
		g.draw_circle(c+Vector2(0,-5),6.5,Color(1,1,1,.6),true,-1,true)          # head
		var cap=PackedVector2Array()                                              # shoulders: the lower cap of the disc
		for k in 13: cap.append(c+Vector2.from_angle(deg_to_rad(28+k*10.5))*18.0)
		g.draw_colored_polygon(cap,Color(1,1,1,.6))
		if active:
			var frac=g.clock_fraction(i)
			if frac>=0.0:
				var col=Color("#d9634e") if frac<=0.18 else Color("#7fb88a")
				g.draw_arc(c,25,-PI/2,-PI/2+TAU*frac,40,col,3.5,true)
			else:
				g.draw_arc(c,25,0,TAU,40,g.GOLD,2.5,true)
		var badge=-1
		if i==0 and not g.is_online() and g.profile!=null: badge=g.profile.level()
		elif i==1 and g.cpu and not g.practice: badge=g.level
		if badge>=0:
			var sc=c+Vector2(17,-17)
			g.draw_colored_polygon(star_points(sc,14,7),Color("#0b1514"))
			g.draw_colored_polygon(star_points(sc,12.5,6.2),g.GOLD)
			g.label(Vector2(sc.x-12,sc.y+5),str(badge),12,Color("#182820"),24,true)
		g.label(Vector2(x+62,CARD_Y+25),name,19,g.GOLD if active else g.INK,140)
		if g.game_type==9:
			if active:
				var on=g.nine_ball_on()
				g.label(Vector2(x+62,CARD_Y+45),g.T("ball_on")%on,13,g.MUTE,110)
				if on>0: g.draw_ball(on,Vector2(x+190,CARD_Y+39))
			draw_potted(g,i,x)
			continue
		var group=g.T(["open","solids","stripes"][g.groups[i]])
		g.label(Vector2(x+62,CARD_Y+45),group,13,g.MUTE,110)
		draw_potted(g,i,x)
	# coin chip
	PREMIUM.surface(g,Rect2(455,CARD_Y,130,CARD_H),Color("#19272d"),14)
	if g.is_online(): return   # the online overlay writes the room code and whose turn it is in the chip
	var cc=Vector2(485,CARD_Y+27)
	g.draw_circle(cc,14,Color("#8d6a2c"),true,-1,true)
	g.draw_circle(cc,11.5,g.GOLD,true,-1,true)
	g.draw_arc(cc,7,0,TAU,24,Color("#8d6a2c"),1.6,true)
	if g.profile!=null: g.label(Vector2(505,CARD_Y+34),str(g.profile.d["coins"]),19,g.INK,72)

# The balls this player has potted, drawn as real balls along the card. Only balls that are still down show (a respotted ball leaves).
static func draw_potted(g:Node,i:int,x:float):
	var shown=[]
	for b in g.potted[i]:
		if g.read(2,b)>=0: shown.append(b)
	var step=minf(21.0,112.0/maxi(1,shown.size()))
	var radius=minf(10.0,step/2.0+1.5)
	for k in shown.size():
		PREMIUM.ball(g,shown[k],Vector2(x+224+k*step,CARD_Y+27),radius)

# Vertical power rail on the right of the table: drag up for a harder shot.
static func draw_rail(g:Node):
	var x=RAIL_X
	PREMIUM.surface(g,Rect2(x-17,RAIL_TOP-11,34,RAIL_BOTTOM-RAIL_TOP+22),Color("#0b1219"),16)
	g.panel(Rect2(x-10,RAIL_TOP-4,20,RAIL_BOTTOM-RAIL_TOP+8),Color("#1c3030"),10)
	var cool=Color("#7fb88a")
	var hot=Color("#d9634e")
	var steps=28
	for k in steps:
		var a=k/float(steps)
		var b=(k+1)/float(steps)
		if a>=g.power: break
		var shade=cool.lerp(g.GOLD,minf(1.0,a*2.0)) if a<0.5 else g.GOLD.lerp(hot,(a-0.5)*2.0)
		var y0=RAIL_BOTTOM-(RAIL_BOTTOM-RAIL_TOP)*a
		var y1=RAIL_BOTTOM-(RAIL_BOTTOM-RAIL_TOP)*minf(b,g.power)
		g.draw_line(Vector2(x,y0),Vector2(x,y1),shade,14)
	for t in [0.25,0.5,0.75]:
		var ty=RAIL_BOTTOM-(RAIL_BOTTOM-RAIL_TOP)*t
		g.draw_line(Vector2(x-9,ty),Vector2(x+9,ty),Color(0,0,0,.35),1.5)
	var hy=RAIL_BOTTOM-(RAIL_BOTTOM-RAIL_TOP)*g.power
	g.draw_circle(Vector2(x,hy),13,Color("#0b1514"),true,-1,true)
	g.draw_circle(Vector2(x,hy),11,PREMIUM.GOLD,true,-1,true)
	g.draw_circle(Vector2(x,hy),5,Color("#21342f"),true,-1,true)
	g.label(Vector2(x-26,RAIL_TOP-18),"%d%%" % roundi(g.power*100.0),14,g.GOLD,52,true)

# Round cue-ball face: tap or drag where the cue should strike.
static func draw_spin(g:Node):
	var c=SPIN_C
	g.draw_circle(c,SPIN_R+5,Color("#0b1514"),true,-1,true)
	PREMIUM.ball(g,0,c,SPIN_R+2)
	g.draw_line(c+Vector2(-SPIN_R,0),c+Vector2(SPIN_R,0),Color(0,0,0,.18),1.2)
	g.draw_line(c+Vector2(0,-SPIN_R),c+Vector2(0,SPIN_R),Color(0,0,0,.18),1.2)
	var dot=c+Vector2(g.spin,-g.vert)*SPIN_R
	g.draw_circle(dot,6.5,Color("#7a2a22"),true,-1,true)
	g.draw_circle(dot,5,Color("#d9634e"),true,-1,true)
	g.label(Vector2(c.x+SPIN_R+16,c.y+6),g.T("spin"),16,g.INK,70)

# A tapered cue: pale shaft, ferrule, tip, dark butt with a gold band. `gap` is the distance from the cue ball centre to the tip.
static func draw_cue(g:Node,base:Vector2,dir:Vector2,gap:float):
	var n=dir.rotated(PI/2)
	var tip=base-dir*gap
	var shaft_len=190.0
	var butt_len=130.0
	var shaft_end=tip-dir*shaft_len
	var butt_end=shaft_end-dir*butt_len
	g.draw_colored_polygon(PackedVector2Array([tip+n*1.7,shaft_end+n*3.2,shaft_end-n*3.2,tip-n*1.7]),g.profile.cue_color())
	g.draw_colored_polygon(PackedVector2Array([shaft_end+n*3.2,butt_end+n*4.8,butt_end-n*4.8,shaft_end-n*3.2]),Color("#2a1a14"))
	g.draw_line(shaft_end-dir*8,shaft_end-dir*12,g.GOLD,6.6,true)
	g.draw_line(butt_end+dir*12,butt_end+dir*16,g.GOLD,9.0,true)
	g.draw_line(tip,tip-dir*5,Color("#f2ecdc"),3.6,true)    # ferrule
	g.draw_line(tip+dir*1.5,tip,g.profile.cue_tip(),3.6,true) # tip
	g.draw_line(tip+n*.9,shaft_end+n*1.7,Color(1,1,1,.38),1,true)
	g.draw_line(shaft_end+n*1.7,butt_end+n*2.5,Color(1,1,1,.22),1,true)

# Soft darkening toward the cushions so the cloth has depth (texture built once).
static func felt_shade() -> Texture2D:
	var grad=Gradient.new()
	grad.set_color(0,Color(1,1,1,0.08))
	grad.set_color(1,Color(0,0,0,0.20))
	var t=GradientTexture2D.new()
	t.gradient=grad
	t.fill=GradientTexture2D.FILL_RADIAL
	t.fill_from=Vector2(0.5,0.5)
	t.fill_to=Vector2(1.0,0.5)
	t.width=256
	t.height=128
	return t
