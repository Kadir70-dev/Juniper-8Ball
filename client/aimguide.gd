extends RefCounted
# Aim guide (presentation only): where the cue ball first touches, and where each ball goes after the touch.
# Geometry in table pixels: a 800 x 400 cloth, ball diameter 20. Estimates for the line drawn on screen; the engine decides the real shot.
const D = 20.0
const W = 800.0
const H = 400.0

# balls: Array of {"id":int,"p":Vector2} for balls on the table (not the cue ball).
# Returns {kind: "ball"|"rail"|"none", end, ghost, id, obj_dir, obj_end, cue_dir, cue_end, bounce_end}
static func compute(cue:Vector2, dir:Vector2, balls:Array) -> Dictionary:
	dir=dir.normalized()
	var best=INF
	var hit=-1
	for b in balls:
		var rel:Vector2=b["p"]-cue
		var along=rel.dot(dir)
		if along<=0: continue
		var lateral=absf(rel.cross(dir))
		if lateral>=D: continue
		var t=along-sqrt(D*D-lateral*lateral)
		if t<best:
			best=t
			hit=b["id"]
	var rail=rail_distance(cue,dir)
	if hit<0 or best>rail:
		var end=cue+dir*rail
		var out={"kind":"rail","end":end,"id":-1}
		var refl=dir
		if end.x<=0.5 or end.x>=W-0.5: refl.x=-refl.x
		else: refl.y=-refl.y
		out["bounce_end"]=end+refl*minf(60.0,rail_distance(end,refl))
		return out
	var target:Vector2=Vector2.ZERO
	for b in balls: if b["id"]==hit: target=b["p"]
	var ghost=cue+dir*best
	var normal=(target-ghost).normalized()
	var cue_dir=(dir-normal*dir.dot(normal))     # the cue ball leaves along the tangent (stun shot)
	var out={"kind":"ball","end":ghost,"ghost":ghost,"id":hit,"obj_dir":normal,
		"obj_end":target+normal*minf(110.0,rail_distance(target,normal)),"cue_dir":cue_dir.normalized() if cue_dir.length()>0.02 else Vector2.ZERO}
	out["cue_end"]=ghost+out["cue_dir"]*minf(60.0*cue_dir.length()+8.0,rail_distance(ghost,out["cue_dir"])) if cue_dir.length()>0.02 else ghost
	return out

static func rail_distance(p:Vector2, d:Vector2) -> float:
	var t=INF
	if absf(d.x)>0.0001: t=minf(t,((W if d.x>0 else 0.0)-p.x)/d.x)
	if absf(d.y)>0.0001: t=minf(t,((H if d.y>0 else 0.0)-p.y)/d.y)
	return maxf(t,0.0)
