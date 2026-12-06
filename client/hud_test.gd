extends SceneTree
# HUD geometry fixtures: power rail, spin ball and hit areas used by the match screen.
const HUD = preload("res://hud.gd")
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func _initialize():
	call_deferred("run")
func run():
	check(is_equal_approx(HUD.power_from_y(HUD.RAIL_TOP),1.0),"top of the rail is full power")
	check(is_equal_approx(HUD.power_from_y(HUD.RAIL_BOTTOM),0.03),"bottom of the rail is the minimum power")
	check(is_equal_approx(HUD.power_from_y((HUD.RAIL_TOP+HUD.RAIL_BOTTOM)/2.0),0.515) or absf(HUD.power_from_y((HUD.RAIL_TOP+HUD.RAIL_BOTTOM)/2.0)-0.5)<0.02,"the middle of the rail is about half power")
	check(HUD.power_from_y(-500)==1.0 and HUD.power_from_y(5000)==0.03,"dragging past either end clamps")
	var last=2.0
	var mono=true
	for y in range(int(HUD.RAIL_TOP),int(HUD.RAIL_BOTTOM)+1,8):
		var p=HUD.power_from_y(y)
		if p>last: mono=false
		last=p
	check(mono,"power falls steadily as the handle goes down")
	check(HUD.spin_from_point(HUD.SPIN_C)==Vector2.ZERO,"centre of the spin ball is no spin")
	var top=HUD.spin_from_point(HUD.SPIN_C+Vector2(0,-HUD.SPIN_R))
	check(absf(top.y-1.0)<1e-5 and absf(top.x)<1e-5,"top edge of the ball is full top spin")
	var left=HUD.spin_from_point(HUD.SPIN_C+Vector2(-HUD.SPIN_R,0))
	check(absf(left.x+1.0)<1e-5 and absf(left.y)<1e-5,"left edge is full left side spin")
	var far=HUD.spin_from_point(HUD.SPIN_C+Vector2(300,-300))
	check(far.length()<=1.00001,"a drag far outside stays on the ball")
	check(HUD.over_spin(HUD.SPIN_C) and not HUD.over_spin(Vector2(400,636)),"spin hit area is the ball")
	check(HUD.over_rail(Vector2(HUD.RAIL_X,300)) and not HUD.over_rail(Vector2(500,300)),"rail hit area is the rail")
	check(not HUD.over_rail(Vector2(940,300)),"the table cushion is not part of the rail")
	check(HUD.avatar_color("Player 1")==HUD.avatar_color("Player 1"),"an avatar colour is stable for a name")
	var star=HUD.star_points(Vector2(10,10),10,5)
	check(star.size()==10,"a level star has ten points")
	var tex=HUD.felt_shade()
	check(tex!=null and tex.get_width()>0,"felt shading texture builds")
	print("HUD fixture failures: ",failures)
	quit(1 if failures>0 else 0)
