extends Node2D
const ORIGIN = Vector2(120,150)
const HOLES = [Vector2(0,0),Vector2(400,0),Vector2(800,0),Vector2(800,400),Vector2(400,400),Vector2(0,400)]
const INK = Color("#f2ecdc")
const GOLD = Color("#e6bb77")
const MUTE = Color("#a5b9b0")
const COLORS = ["#efe9d8","#ecad26","#436abc","#bc4544","#73569e","#e78638","#368461","#924454","#202724"]
var engine: Callable
var turn = 0
var groups = [0,0]
var opening = true
var on_black = false
var hand = false
var running = false
var winner = -1
var called = -1
var aim = 0.0
var power = 0.85
var spin = 0.0
var before = []
var pots = []
var seen = []
var note = "Player 1 breaks. Aim at the rack and shoot."
var shots = 0
var dragging = ""
var cpu = false
var cpu_delay = 0.0
var sound = true
var help = false
var tone = AudioStreamPlayer.new()
var old_first = -1
var rack_confirm = false
var font = ThemeDB.fallback_font

func _ready():
	engine = Engine.get_meta("pool_native")
	add_child(tone)
	var wave = AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = 22050
	var data = PackedByteArray()
	data.resize(2200)
	for i in range(1100):
		data.encode_s16(i*2,int(8500*exp(-i/155.0)*sin(i*(0.24+0.002*i))))
	wave.data = data
	tone.stream = wave
	reset_game()

func read(field:int,i:int=0) -> float:
	return engine.call(3,field,i)

func pos(i:int) -> Vector2:
	return Vector2(read(0,i),read(1,i))

func kind(i:int) -> int:
	return 1 if i < 8 else 2

func player(i:int) -> String:
	return "Computer" if cpu and i==1 else "Player %d"%(i+1)

func cleared() -> bool:
	if groups[turn]==0: return false
	for i in range(1,16):
		if i!=8 and kind(i)==groups[turn] and read(2,i)<0: return false
	return true

func reset_game():
	engine.call(0)
	turn=0
	groups=[0,0]
	opening=true
	running=false
	hand=false
	winner=-1
	called=-1
	shots=0
	aim=0
	power=.85
	spin=0
	rack_confirm=false
	note="Player 1 breaks. Aim at the rack and shoot."
	queue_redraw()

func shoot():
	if running or winner>=0 or hand or help: return
	on_black=cleared()
	if on_black and called<0:
		note="Tap the pocket you are calling for the 8-ball."
		queue_redraw()
		return
	before.clear()
	for i in 16: before.append(int(read(2,i)))
	seen=before.duplicate()
	pots.clear()
	if engine.call(2,aim,power,spin)>0:
		running=true
		shots+=1
		old_first=-1
		note="Balls in motion"
		if sound: tone.play()
	queue_redraw()

func resolve_shot():
	running=false
	var first=int(read(4))
	var scratch=0 in pots
	var made=false
	for i in pots:
		if i!=0: made=true
	var bad_break=opening and not made and read(6)<4
	var wrong=first<1
	if not opening and first>0:
		wrong=(first!=8 if on_black else (first==8 or (groups[turn]!=0 and kind(first)!=groups[turn])))
	var foul=scratch or wrong or bad_break or (not made and read(5)==0)
	if 8 in pots and not opening:
		winner=turn if on_black and not foul and called==int(read(2,8)) else 1-turn
		note=player(winner)+" wins the rack."
		queue_redraw()
		return
	if 8 in pots: engine.call(5)
	if not opening and not foul and groups[turn]==0:
		for i in pots:
			if i!=0 and i!=8:
				groups[turn]=kind(i)
				groups[1-turn]=3-kind(i)
				break
	var keep=false
	for i in pots:
		if i>0 and (opening or kind(i)==groups[turn]): keep=true
	if foul or not keep: turn=1-turn
	opening=false
	hand=foul
	called=-1
	spin=0
	if foul:
		var why="Scratch" if scratch else ("Illegal break" if bad_break else ("Wrong first contact" if wrong else "No rail after contact"))
		note=why+" · "+player(turn)+", tap clear felt to place the cue ball."
	else:
		note=player(turn)+(" continues." if keep else " to shoot.")
		if cleared(): note+=" Tap a pocket to call the 8."
	cpu_delay=.55
	queue_redraw()

func _physics_process(delta):
	if running:
		engine.call(1)
		for i in 16:
			if seen[i]<0 and read(2,i)>=0:
				pots.append(i)
				seen[i]=int(read(2,i))
		if old_first<0 and read(4)>=0:
			old_first=int(read(4))
			if sound: tone.play()
		if read(3)==0: resolve_shot()
		queue_redraw()
	elif cpu and turn==1 and winner<0 and not help and not rack_confirm:
		cpu_delay-=delta
		if cpu_delay<=0: auto_shot()

func path_clear(a:Vector2,b:Vector2,ignore:int) -> bool:
	for i in range(1,16):
		if i==ignore or read(2,i)>=0: continue
		if Geometry2D.get_closest_point_to_segment(pos(i),a,b).distance_to(pos(i))<20.1: return false
	return true

func auto_shot():
	if hand:
		for y in [202,100,300,50,350]:
			for x in range(80,750,55):
				if engine.call(4,x,y)>0:
					hand=false
					break
			if not hand: break
	var cue=pos(0)
	var best=-INF
	var target=cue+Vector2.RIGHT
	var black=cleared()
	for i in range(1,16):
		if read(2,i)>=0 or ((i==8)!=black) or (not black and groups[turn]!=0 and groups[turn]!=kind(i)): continue
		var ball=pos(i)
		for h in 6:
			var direction=ball.direction_to(HOLES[h])
			var ghost=ball-direction*20
			var alignment=cue.direction_to(ghost).dot(direction)
			var score=alignment*4-cue.distance_to(ghost)/1600.-ball.distance_to(HOLES[h])/1000.
			if not path_clear(cue,ghost,i): score-=8
			if not path_clear(ball,HOLES[h],i): score-=6
			if score>best:
				best=score
				target=ghost
				if black: called=h
	aim=cue.angle_to_point(target)
	power=.97 if opening else clampf(.34+cue.distance_to(target)/1800.,.34,.74)
	shoot()

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_ESCAPE:
			help=false
			rack_confirm=false
		elif not (help or rack_confirm or (cpu and turn==1)):
			match event.keycode:
				KEY_SPACE: shoot()
				KEY_LEFT: aim-=.006
				KEY_RIGHT: aim+=.006
				KEY_UP: power=minf(1,power+.03)
				KEY_DOWN: power=maxf(.03,power-.03)
		queue_redraw()
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed: click(event.position)
		else: dragging=""
	if event is InputEventMouseMotion and dragging!="": adjust(event.position)
# Godot emulates mouse events from the primary touch by default.
func adjust(p:Vector2):
	match dragging:
		"power": power=clampf((p.x-185)/213,.03,1)
		"spin": spin=clampf((p.x-590)/72,-1,1)
		"aim": aim=pos(0).angle_to_point(p-ORIGIN)
	queue_redraw()

func click(p:Vector2):
	if help:
		help=false
	elif rack_confirm:
		if Rect2(520,355,165,50).has_point(p): reset_game()
		rack_confirm=false
	elif p.y<56 and p.x>906: help=true
	elif p.y<56 and p.x>807: sound=not sound
	elif p.y<56 and p.x>690: rack_confirm=true
	elif p.y<56 and p.x>540 and shots==0:
		cpu=not cpu
	elif winner>=0:
		if Rect2(400,335,240,65).has_point(p): reset_game()
	elif not running and not (cpu and turn==1):
		if Rect2(770,605,171,60).has_point(p): shoot()
		elif Rect2(166,605,250,55).has_point(p): dragging="power"
		elif Rect2(495,605,188,55).has_point(p): dragging="spin"
		elif Rect2(ORIGIN-Vector2(20,20),Vector2(840,440)).has_point(p):
			var local=p-ORIGIN
			if hand:
				if engine.call(4,local.x,local.y)>0:
					hand=false
					note=player(turn)+", aim and shoot."
				else: note="Choose clear felt away from balls and pockets."
			else:
				if cleared():
					for h in 6:
						if local.distance_to(HOLES[h])<22:
							called=h
							note="Pocket called. Aim at the 8-ball."
							queue_redraw()
							return
				dragging="aim"
		if dragging!="": adjust(p)
	queue_redraw()

func label(at:Vector2,s:String,size:int=16,c:Color=INK):
	draw_string(font,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,c)

func panel(rect:Rect2,color:Color,r:int=12):
	var box=StyleBoxFlat.new()
	box.bg_color=color
	box.set_corner_radius_all(r)
	draw_style_box(box,rect)

func draw_ball(i:int,p:Vector2):
	var white=Color("#f2e8ce")
	var col=Color(COLORS[0 if i==0 else (i if i<=8 else i-8)])
	draw_circle(p+Vector2(2,3),10.3,Color(0,0,0,.3),true,-1,true)
	draw_circle(p,10,white if i>8 else col,true,-1,true)
	if i>8:
		for y in range(-4,5):
			var half=sqrt(95-y*y)
			draw_line(p+Vector2(-half,y),p+Vector2(half,y),col,1.3,true)
	if i:
		draw_circle(p,5.55,white,true,-1,true)
		var s=str(i)
		draw_string(font,p+Vector2(-font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x/2,3),s,HORIZONTAL_ALIGNMENT_LEFT,-1,8,Color("#121e19"))
	draw_circle(p+Vector2(-3.7,-4.4),2.1,Color(1,1,1,.52),true,-1,true)

func _draw():
	draw_rect(Rect2(0,0,1040,690),Color("#101e1e"))
	label(Vector2(58,38),"JUNIPER   /   BILLIARD CLUB",20,GOLD)
	label(Vector2(553,37),("Vs computer" if cpu else "Two players"),15,INK if shots==0 else MUTE)
	label(Vector2(702,37),"New rack",15)
	label(Vector2(815,37),"Sound "+("on" if sound else "off"),15)
	label(Vector2(930,37),"Rules",15)
	draw_line(Vector2(55,56),Vector2(985,56),Color("#42554d"))
	for i in 2:
		var x=100+i*505
		label(Vector2(x,100),player(i),25,GOLD if turn==i else INK)
		var group=["Open table","Solids","Stripes"][groups[i]]
		label(Vector2(x+160,98),group,14,MUTE)
		if groups[i]:
			var start=1 if groups[i]==1 else 9
			for j in 7:
				draw_circle(Vector2(x+234+j*14,91),5,Color(COLORS[j+1]) if read(2,start+j)<0 else Color("#31463f"),true,-1,true)
	panel(Rect2(85,121,870,465),Color("#091412"),27)
	panel(Rect2(88,118,864,464),Color("#825738"),25)
	panel(Rect2(93,123,854,454),Color("#513527"),21)
	panel(Rect2(102,132,836,436),Color("#246351"),15)
	draw_rect(Rect2(ORIGIN,Vector2(800,400)),Color("#237963"))
	draw_line(ORIGIN+Vector2(200,0),ORIGIN+Vector2(200,400),Color(1,1,1,.08),1)
	for h in 6:
		var p=ORIGIN+HOLES[h]
		draw_circle(p,18,Color("#a27b4e"),true,-1,true)
		draw_circle(p,15.7,Color("#101917"),true,-1,true)
		if called==h: draw_arc(p,21,0,TAU,48,GOLD,3,true)
	for j in [1,2,3,5,6,7]:
		for y in [137,562]:
			draw_circle(Vector2(120+j*100,y),2.3,GOLD,true,-1,true)
	for i in 16:
		if read(2,i)<0: draw_ball(i,ORIGIN+pos(i))
	if not running and not hand and winner<0:
		var v=Vector2.from_angle(aim)
		var q=ORIGIN+pos(0)
		var length=170.
		for i in range(1,16):
			if read(2,i)>=0: continue
			var rel=pos(i)-pos(0)
			var lateral=absf(rel.cross(v))
			if rel.dot(v)>0 and lateral<20:
				length=minf(length,rel.dot(v)-sqrt(400-lateral*lateral))
		for axis in 2:
			if absf(v[axis])>.001:
				var edge=(800 if axis==0 else 400) if v[axis]>0 else 0
				length=minf(length,(edge-pos(0)[axis])/v[axis])
		if length>12: draw_dashed_line(q+v*11,q+v*length,Color(1,1,1,.57),1.5,6,true)
		draw_line(q-v*16,q-v*minf(102,20+power*85),Color("#d1ae79"),4,true)
		draw_line(q-v*14,q-v*18,Color("#9bcbd4"),4,true)
	label(Vector2(100,604),note,16,GOLD)
	label(Vector2(100,642),"Power",16)
	draw_line(Vector2(185,635),Vector2(398,635),Color("#40554d"),5)
	draw_line(Vector2(185,635),Vector2(185+213*power,635),GOLD,5)
	draw_circle(Vector2(185+213*power,635),8,INK,true,-1,true)
	label(Vector2(447,642),"Spin",16)
	draw_line(Vector2(518,635),Vector2(662,635),Color("#40554d"),4)
	draw_circle(Vector2(590+spin*72,635),7,INK,true,-1,true)
	panel(Rect2(770,612,171,48),GOLD,7)
	label(Vector2(808,643),"Shoot   →",19,Color("#182820"))
	if help or winner>=0 or rack_confirm:
		panel(Rect2(0,0,1040,690),Color(0,0,0,.56),0)
		panel(Rect2(290,209,460,230),Color("#1d3530"))
		if help:
			label(Vector2(318,253),"House rules",25,GOLD)
			var lines=["Tap or drag on felt to aim. Adjust power, then shoot.","Break: pot a ball or send four object balls to rails.","After break, first legal pot assigns solids or stripes.","Hit your group first, then pot a ball or touch a rail.","Foul gives ball in hand. Call a pocket for the 8.","8 on break is respotted. Tap anywhere to return."]
			for j in lines.size(): label(Vector2(318,284+j*24),lines[j],14)
		elif rack_confirm:
			label(Vector2(322,280),"Start a fresh rack?",26)
			label(Vector2(322,323),"This ends the current match.",17,MUTE)
			label(Vector2(352,386),"Keep playing",18)
			label(Vector2(552,386),"New rack",18,GOLD)
		else:
			label(Vector2(325,265),"RACK COMPLETE",16,GOLD)
			label(Vector2(325,314),player(winner)+" wins",32)
			panel(Rect2(400,335,240,59),GOLD,8)
			label(Vector2(465,373),"Rematch",22,Color("#182820"))
