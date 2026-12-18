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
static var style_cache: Dictionary = {}
static var lounge: Texture2D
static var cloth_cache: Dictionary = {}
static var club_scrim: Texture2D
static var panel_cache: Dictionary = {}
static var shadow: Texture2D
static var timber: Texture2D
const LOUNGE_PATH = "res://art/club_lounge.webp.bin"

static func lounge_texture() -> Texture2D:
	if lounge==null and FileAccess.file_exists(LOUNGE_PATH):
		var im=Image.new()
		if im.load_webp_from_buffer(FileAccess.get_file_as_bytes(LOUNGE_PATH))==OK:
			lounge=ImageTexture.create_from_image(im)
	return lounge

static func cover(g, tex: Texture2D, r: Rect2, modulate: Color=Color.WHITE):
	if tex==null or r.size.x<=0 or r.size.y<=0: return
	var ts=tex.get_size()
	var scale=maxf(r.size.x/ts.x,r.size.y/ts.y)
	var crop=r.size/scale
	g.draw_texture_rect_region(tex,r,Rect2((ts-crop)*.5,crop),modulate)

# One full-viewport image plus one cached opacity texture. No per-frame gradient strips.
static func club_background(g):
	var r=Rect2(-g.position,g.get_viewport_rect().size)
	var room=lounge_texture()
	if room==null:
		background(g)
		return
	cover(g,room,r)
	if club_scrim==null:
		var im=Image.create(256,170,false,Image.FORMAT_RGBA8)
		for y in 170:
			for x in 256:
				var u=x/255.0
				var v=y/169.0
				var left=.80*pow(1.0-u,1.6)
				var bottom=.93*pow(clampf((v-.40)/.60,0.0,1.0),1.25)
				var top=.42*pow(maxf(0.0,1.0-v*7.0),1.5)
				im.set_pixel(x,y,Color(.018,.034,.038,1.0-(1.0-left)*(1.0-bottom)*(1.0-top)))
		club_scrim=ImageTexture.create_from_image(im)
	g.draw_texture_rect(club_scrim,r,false)

# Keep the selected cloth's actual hue. Baked weave, light falloff and nap in one
# opaque texture instead of stacking grey translucent passes over a solid fill.
static func felt_texture(cloth:Color=Color("#237963")) -> Texture2D:
	var key=cloth.to_html(false)
	if cloth_cache.has(key): return cloth_cache[key]
	var im=Image.create(512,256,false,Image.FORMAT_RGB8)
	for y in 256:
		for x in 512:
			var u=x/511.0
			var v=y/255.0
			var dist=Vector2((u-.47)*1.2,(v-.42)*1.45).length()
			var edge=pow(clampf(dist,0.0,1.0),2.0)
			var n=float((x*379+y*173+x*y*29)%41)/40.0-.5
			var weave=sin(x*2.7)*sin(y*2.2)*.028
			var shade=1.11-edge*.48+n*.12+weave
			var c=cloth*shade
			im.set_pixel(x,y,Color(c.r,c.g,c.b,1.0))
	var tex=ImageTexture.create_from_image(im)
	if cloth_cache.size()>=12: cloth_cache.clear()
	cloth_cache[key]=tex
	return tex

static func arena_background(g):
	var room=lounge_texture()
	if room==null:
		background(g)
		return
	var r=Rect2(-g.position,g.get_viewport_rect().size)
	# Opaque darkened room in one draw; no fullscreen alpha overdraw.
	cover(g,room,r,Color(.18,.21,.23,1.0))

static func plain_panel(g,r:Rect2,col:Color,radius:int):
	var key="%s:%d"%[col.to_html(),radius]
	var style:StyleBoxFlat=panel_cache.get(key)
	if style==null:
		style=StyleBoxFlat.new()
		style.bg_color=col
		style.set_corner_radius_all(radius)
		if panel_cache.size()>=128: panel_cache.clear()
		panel_cache[key]=style
	g.draw_style_box(style,r)

static func wood_texture() -> Texture2D:
	if timber==null:
		var im=Image.create(512,64,false,Image.FORMAT_RGB8)
		for y in 64:
			for x in 512:
				var wave=sin(y*.8+sin(x*.035)*1.4+sin(x*.011+y*.13)*1.7)
				var grain=sin(y*2.7+sin(x*.06)*.8)
				var n=float((x*71+y*97+x*y*17)%67)/66.0-.5
				var s=clampf(.48+wave*.19+grain*.075+n*.07,0.0,1.0)
				var c=Color("#2b1916").lerp(Color("#a36536"),s)
				c=c.lerp(Color("#ecb87d"),pow(maxf(0.0,1.0-absf(y-12.0)/12.0),4)*.30)
				im.set_pixel(x,y,c)
		timber=ImageTexture.create_from_image(im)
	return timber

# Small stroke icons independent of font availability and locale.
static func icon(g, name:String, c:Vector2, col:Color=GOLD):
	var w=1.8
	match name:
		"practice":
			for r in [11,6,2]: g.draw_arc(c,r,0,TAU,28,col,w,true)
		"two":
			for x in [-6,6]:
				g.draw_circle(c+Vector2(x,-5),3.3,col,false,w,true)
				g.draw_arc(c+Vector2(x,6),6,PI,TAU,18,col,w,true)
		"profile":
			g.draw_circle(c,11,col,false,w,true)
			g.draw_circle(c+Vector2(0,-4),3.4,col,false,w,true)
			g.draw_arc(c+Vector2(0,7),6,PI,TAU,18,col,w,true)
		"missions":
			g.draw_rect(Rect2(c-Vector2(8,10),Vector2(16,20)),col,false,w)
			for yy in [-5,2,8]:
				g.draw_line(c+Vector2(-4,yy),c+Vector2(4,yy),col,w,true)
		"shop":
			g.draw_rect(Rect2(c-Vector2(9,4),Vector2(18,13)),col,false,w)
			g.draw_arc(c+Vector2(0,-4),5,PI,TAU,20,col,w,true)
		"settings":
			g.draw_circle(c,8,col,false,w,true)
			g.draw_circle(c,3,col,false,w,true)
			for j in 8:
				var d=Vector2.from_angle(TAU*j/8.0)
				g.draw_line(c+d*8,c+d*11,col,w,true)
		"rules":
			g.draw_arc(c+Vector2(0,-4),5,PI,TAU+.8,26,col,w,true)
			g.draw_line(c+Vector2(0,0),c+Vector2(0,4),col,w,true)
			g.draw_circle(c+Vector2(0,9),1.5,col,true,-1,true)

static func result_trim(g):
	# Side accents keep the result headline and action buttons unobstructed.
	for sign_x in [-1,1]:
		var c=Vector2(520+sign_x*190,280)
		g.draw_arc(c,21,PI*.12,PI*.88,30,Color("#8c7753"),1.5,true)
		for j in 5:
			var theta=PI*.17+j*.16
			var point=c+Vector2(cos(theta)*sign_x,sin(theta))*21
			g.draw_circle(point,2.0,GOLD,true,-1,true)

static func mini_table(g, r:Rect2, cloth:Color):
	surface(g,r,Color("#513727"),7,false,false)
	var inner=r.grow(-5)
	g.draw_texture_rect(felt_texture(cloth),inner,false)
	for x in [inner.position.x,inner.get_center().x,inner.end.x]:
		for y in [inner.position.y,inner.end.y]:
			g.draw_circle(Vector2(x,y),3,Color("#080b0d"),true,-1,true)
	ball(g,0,inner.position+Vector2(inner.size.x*.24,inner.size.y*.5),3.8)
	ball(g,8,inner.position+Vector2(inner.size.x*.70,inner.size.y*.5),3.8)
	ball(g,1,inner.position+Vector2(inner.size.x*.77,inner.size.y*.37),3.8)
	ball(g,10,inner.position+Vector2(inner.size.x*.77,inner.size.y*.63),3.8)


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
	var key="%s:%d:%s:%s"%[str(col),radius,str(selected),str(raised)]
	var style:StyleBoxFlat=style_cache.get(key)
	if style==null:
		style=StyleBoxFlat.new()
		style.bg_color=col
		style.set_corner_radius_all(radius)
		style.set_border_width_all(1)
		style.border_color=GOLD.lightened(.12) if selected else BORDER.lerp(col,.48)
		style.shadow_color=Color(0,0,0,.40)
		style.shadow_size=5 if raised else 0
		style.shadow_offset=Vector2(0,3)
		if style_cache.size()>=128: style_cache.clear()
		style_cache[key]=style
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
			var c=base*(.40+.60*lam)
			var secondary=Vector3(.66,.15,.68).normalized()
			var bounce=pow(maxf(n.dot(secondary),0.0),8.0)*.17
			c=c.lerp(Color("#d4e9da"),bounce)
			var spec=pow(maxf(0.0,n.dot(light)),65.0)*.89
			var softbox=pow(maxf(0.0,n.dot(light)),11.0)*.12
			c=c.lerp(Color("#fff8e8"),minf(1.0,spec+softbox))
			c.a=clampf((1.0-d)*40.0,0.0,1.0)
			im.set_pixel(x,y,c)
	var tex=ImageTexture.create_from_image(im)
	ball_cache[i]=tex
	return tex

static func ball(g, i: int, p: Vector2, radius: float=10.0):
	if shadow==null:
		var im=Image.create(48,48,false,Image.FORMAT_RGBA8)
		for y in 48:
			for x in 48:
				var d=Vector2((x+.5)/24.0-1.0,(y+.5)/24.0-1.0).length()
				im.set_pixel(x,y,Color(0,0,0,.58*pow(maxf(0.0,1.0-d*d),2.0)))
		shadow=ImageTexture.create_from_image(im)
	var sr=radius*1.48
	g.draw_texture_rect(shadow,Rect2(p+Vector2(radius*.24,radius*.38)-Vector2.ONE*sr,Vector2.ONE*sr*2),false)
	g.draw_texture_rect(ball_texture(i),Rect2(p-Vector2.ONE*radius,Vector2.ONE*radius*2),false)
	if i:
		var size=maxi(4,roundi(radius*.76))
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
	var wood=wood_texture()
	g.draw_texture_rect(wood,Rect2(112,122,816,18),false)
	g.draw_texture_rect(wood,Rect2(112,560,816,18),false)
	for x in [93,937]:
		g.draw_texture_rect(wood,Rect2(x,142,11,416),false)
	for yy in [122,577]:
		g.draw_line(Vector2(114,yy),Vector2(926,yy),Color("#e2b77e"),1.5,true)
	surface(g,Rect2(102,132,836,436),Color("#20523f"),15,false,false)
	# Bevel lighting along the rail, outside the playing surface.
	for yy in [135,565]:
		g.draw_line(Vector2(121,yy),Vector2(919,yy),Color("#4a8b6b"),1.2,true)
	for xx in [105,935]:
		g.draw_line(Vector2(xx,150),Vector2(xx,550),Color("#19392f"),1.2,true)
