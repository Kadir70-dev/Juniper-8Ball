extends SceneTree
const AG = preload("res://aimguide.gd")
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func _initialize():
	call_deferred("run")
func run():
	# head-on: ghost 20 px before the ball, object ball continues straight, cue ball stops (no tangent)
	var r=AG.compute(Vector2(100,200),Vector2(1,0),[{"id":3,"p":Vector2(400,200)}])
	check(r["kind"]=="ball" and r["id"]==3,"head-on should hit ball 3")
	check(absf(r["ghost"].x-380)<0.01,"ghost should sit one diameter before the ball: %s"%r["ghost"])
	check(r["obj_dir"].distance_to(Vector2(1,0))<0.001,"object ball should go straight")
	check(r["cue_dir"]==Vector2.ZERO,"head-on cue ball should stop")
	# half-ball cut: object ball leaves 30 degrees off the cue line, cue ball 90 degrees to the object ball
	var q=AG.compute(Vector2(100,200),Vector2(1,0),[{"id":5,"p":Vector2(400,210)}])
	var a=rad_to_deg(acos(q["obj_dir"].dot(Vector2(1,0))))
	check(a>25 and a<35,"half-ball cut should send the object ball about 30 degrees, got %.1f"%a)
	check(absf(q["cue_dir"].dot(q["obj_dir"]))<0.001,"cue ball must leave at 90 degrees to the object ball")
	# a miss goes to the rail and bounces
	var m=AG.compute(Vector2(100,200),Vector2(1,0),[{"id":2,"p":Vector2(400,260)}])
	check(m["kind"]=="rail" and absf(m["end"].x-800)<0.01,"miss should reach the far rail")
	check(m["bounce_end"].x<800,"bounce should come back off the rail")
	# first of two balls wins; a ball behind is ignored
	var f=AG.compute(Vector2(100,200),Vector2(1,0),[{"id":9,"p":Vector2(600,200)},{"id":4,"p":Vector2(300,205)},{"id":6,"p":Vector2(20,200)}])
	check(f["id"]==4,"nearest ball ahead should be hit, got %d"%f["id"])
	# diagonal to a rail corner stays finite
	var c=AG.compute(Vector2(50,50),Vector2(-1,-1),[])
	check(c["end"].is_finite(),"corner shot must give a finite end")
	print("Aim guide fixture failures: ",failures)
	quit()
