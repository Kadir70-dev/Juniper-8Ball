extends SceneTree
# Sound and feedback: every sound file loads, and a whole rack played by the computer triggers the expected sounds and effects.
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func _initialize():
	call_deferred("run")
func run():
	var game=load("res://Table.tscn").instantiate()
	root.add_child(game)
	game.help=false
	game.set_physics_process(false)
	var sfx=game.sfx
	check(sfx!=null and sfx.enabled,"table has no sound player")
	for n in ["hit_a","hit_b","hit_c","cushion_a","cushion_b","pocket","cue_soft","cue_mid","cue_hard","break","ui_tap","ui_on","ui_off","tick","turn","foul","place","joined","win","lose",
			"pot_0","pot_1","pot_2","pot_3","pot_4","pot_5"]:
		var w=sfx.stream(n)
		check(w!=null and w.data.size()>200 and w.mix_rate>=8000 and w.format==AudioStreamWAV.FORMAT_16_BITS,"sound %s did not load" % n)
	check(sfx.stream("nope")==null,"a missing sound should load as null, not crash")
	game.sound=false
	check(not sfx.enabled and not sfx.play("ui_tap"),"muting the table does not mute the sound player")
	game.sound=true
	check(sfx.enabled,"unmuting failed")
	sfx.counts.clear()
	sfx.last_at.clear()
	game.cpu=true
	game.level=3
	game.rng.seed=20261206   # the computer's aim noise is random: pin it so the rack is the same on every run
	var shots=0
	var most_in_a_step=0
	var finished=false
	for j in 350:
		game.auto_shot()
		if not game.running:
			check(false,"shot %d was not accepted" % j)
			break
		shots+=1
		var ticks=0
		while game.running and ticks<3600:
			var before=sfx.counts.get("hit_a",0)+sfx.counts.get("hit_b",0)+sfx.counts.get("hit_c",0)
			game._physics_process(1.0/120)
			game.fx.update(1.0/120)
			var step=sfx.counts.get("hit_a",0)+sfx.counts.get("hit_b",0)+sfx.counts.get("hit_c",0)-before
			most_in_a_step=maxi(most_in_a_step,step)
			ticks+=1
			sfx.last_at.clear()   # sounds are rate limited in real time; the test runs faster than real time
		if game.winner>=0:
			finished=true
			break
	check(finished,"rack did not finish")
	var c=sfx.counts
	var cues=c.get("cue_soft",0)+c.get("cue_mid",0)+c.get("cue_hard",0)+c.get("break",0)
	var hits=c.get("hit_a",0)+c.get("hit_b",0)+c.get("hit_c",0)
	var cushions=c.get("cushion_a",0)+c.get("cushion_b",0)
	var pots=0
	for k in 6: pots+=c.get("pot_%d"%k,0)
	print("rack in %d shots: cue %d (break %d), ball hits %d, cushions %d, pockets %d, chimes %d, foul %d, turn %d, win %d" % [shots,cues,c.get("break",0),hits,cushions,c.get("pocket",0),pots,c.get("foul",0),c.get("turn",0),c.get("win",0)+c.get("lose",0)])
	check(cues==shots,"every shot should have one cue sound: %d sounds for %d shots" % [cues,shots])
	check(c.get("break",0)==1,"exactly one break sound, got %d" % c.get("break",0))
	check(hits>=shots,"too few ball hits heard: %d" % hits)
	check(cushions>=1,"no cushion sounds in a whole rack")
	# A rack ends when the 8 goes in, so not every ball is potted; each pot is one drop, and every ball but the cue ball also gets a chime.
	check(pots>=1 and pots<=c.get("pocket",0) and c.get("pocket",0)-pots<=c.get("foul",0)+1,"pots not heard (pocket %d, chimes %d)" % [c.get("pocket",0),pots])
	check(c.get("win",0)+c.get("lose",0)==1,"exactly one win/lose sound")
	check(c.get("turn",0)+c.get("foul",0)>=1,"no turn or foul sound")
	check(most_in_a_step<=1,"more than one hit sound in one physics step: %d" % most_in_a_step)
	check(game.fx.confetti.size()>0,"no confetti after the win")
	# Effects stay bounded and die out.
	for i in 600: game.fx.update(1.0/60)
	check(not game.fx.active(),"effects never finish")
	print("Sound and feedback fixture failures: %d" % failures)
	quit(1 if failures else 0)
