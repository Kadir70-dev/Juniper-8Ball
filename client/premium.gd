extends RefCounted
# Original, resolution-independent visual system. No gameplay state or third-party art.
const BASE = Color("#0b1219")
const SURFACE = Color("#19272d")
const BORDER = Color("#47615c")
const GOLD = Color("#eac284")
const DARK_INK = Color("#162019")
const COLORS = ["#f6efda","#e9ad23","#315fba","#c82f45","#7944aa","#f27731","#198568","#922f48","#14191e"]
static var backdrop: Texture2D
static var ball_cache: Dictionary = {}

static func centered_offset(size: Vector2) -> Vector2:
	return ((size-Vector2(1040,690))*0.5).max(Vector2.ZERO)

static func background(g):
	if backdrop == null:
		var im = Image.create(256,170,false,Image.FORMAT_RGB8)
		for y in 170:
			for x in 256:
				var uv = Vector2(x/255.0,y/169.0)
				var glow = maxf(0.0,1.0-uv.distance_to(Vector2(.48,.22))*1.3)
				var shade = BASE.lerp(Color("#23433e"),glow*glow*.80)
				var grain = float((x*31+y*73+x*y*17)%17)/17.0-.5
				im.set_pixel(x,y,shade+Color(grain*.015,grain*.015,grain*.015,0))
		backdrop = ImageTexture.create_from_image(im)
	var offset: Vector2 = g.position
	var extent: Vector2 = g.get_viewport_rect().size
	g.draw_texture_rect(backdrop,Rect2(-offset,extent),false)

static func surface(g, r: Rect2, col: Color, radius: int=12, selected: bool=false, raised: bool=true):
	var style = StyleBoxFlat.new()
	style.bg_color = col
	style.set_corner_radius_all(radius)
	style.set_border_width_all(1)
	style.border_color = GOLD.lightened(.12) if selected else BORDER.lerp(col,.48)
	style.shadow_color = Color(0,0,0,.31)
	style.shadow_size = 4 if raised else 0
	style.shadow_offset = Vector2(0,3)
	g.draw_style_box(style,r)
	if r.size.y > 36:
		g.draw_line(r.position+Vector2(radius,1),Vector2(r.end.x-radius,r.position.y+1),Color(1,1,1,.09),1,true)

static func ball_texture(i: int) -> Texture2D:
	if ball_cache.has(i): return ball_cache[i]
	var im=Image.create(80,80,false,Image.FORMAT_RGBA8)
	var ivory=Color("#f7efd9")
	var hue=Color(COLORS[0 if i==0 else (i if i<=8 else i-8)])
	var light=Vector3(-.42,-.55,.72).normalized()
	for y in 80:
		for x in 80:
			var p=Vector2((x+.5)/40.0-1.0,(y+.5)/40.0-1.0)
			var d=p.length()
			if d>=1.0: continue
			var z=sqrt(maxf(0.0,1.0-d*d))
			var n=Vector3(p.x,p.y,z)
			var lam=maxf(0.0,n.dot(light))
			var base=hue if i<=8 or absf(p.y)<.42 else ivory
			if i>0 and d<.48: base=ivory
			var c=base*(.46+.54*lam)
			var spec=pow(maxf(0.0,n.dot(light)),32.0)*.7
			c=c.lerp(Color.WHITE,spec)
			c.a=clampf((1.0-d)*40.0,0.0,1.0)
			im.set_pixel(x,y,c)
	var tex=ImageTexture.create_from_image(im)
	ball_cache[i]=tex
	return tex

static func ball(g, i: int, p: Vector2, radius: float=10.0):
	g.draw_circle(p+Vector2(radius*.18,radius*.25),radius*1.04,Color(0,0,0,.40),true,-1,true)
	g.draw_texture_rect(ball_texture(i),Rect2(p-Vector2.ONE*radius,Vector2.ONE*radius*2),false)
	if i:
		var size=maxi(8,roundi(radius*.76))
		var s=str(i)
		var w=g.font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
		g.draw_string(g.font,p+Vector2(-w*.5,size*.34),s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,DARK_INK)

static func cue_preview(g, a: Vector2, b: Vector2, col: Color, tip: Color, width: float=6.0):
	var d=(b-a).normalized()
	var mid=a.lerp(b,.6)
	g.draw_line(a+Vector2(0,3),b+Vector2(0,3),Color(0,0,0,.45),width+2,true)
	g.draw_line(a,mid,col,width,true)
	g.draw_line(mid,b,Color("#402b25"),width+2,true)
	g.draw_line(a,a+d*10,tip,width,true)
	for t in [.61,.91]:
		var p=a.lerp(b,t)
		g.draw_line(p,p+d*4,GOLD,width+2,true)
	g.draw_line(a+Vector2(0,-width*.25),mid+Vector2(0,-width*.25),Color(1,1,1,.32),1.0,true)

static func hero_art(g, origin: Vector2):
	# A small original still life, composed entirely within the existing card.
	g.draw_circle(origin+Vector2(99,50),46,Color("#405950"),true,-1,true)
	g.draw_circle(origin+Vector2(99,50),44,Color("#1c3430"),true,-1,true)
	g.draw_arc(origin+Vector2(99,50),45,0,TAU,48,Color("#69816d"),1.2,true)
	cue_preview(g,origin+Vector2(12,86),origin+Vector2(147,17),Color("#e4c890"),Color("#78b6a0"),5.0)
	ball(g,1,origin+Vector2(73,40),17)
	ball(g,8,origin+Vector2(111,58),23)
	ball(g,10,origin+Vector2(140,80),13)

static func table_frame(g):
	# Table dimensions and pockets intentionally remain in the native simulation coordinate system.
	surface(g,Rect2(82,120,876,468),Color("#080c10"),26,false,true)
	surface(g,Rect2(88,118,864,464),Color("#9d754d"),25,false,false)
	surface(g,Rect2(92,122,856,456),Color("#422e28"),22,false,false)
	for j in 5:
		var inset=float(j)*2.0
		var c=Color("#b18b61").lerp(Color("#563b2d"),j/4.0)
		g.draw_line(Vector2(120,126+inset),Vector2(920,126+inset),c,1,true)
		g.draw_line(Vector2(120,574-inset),Vector2(920,574-inset),c,1,true)
	surface(g,Rect2(102,132,836,436),Color("#246351"),15,false,false)
