extends SceneTree
# Runs the debug replay through the GDExtension adapter, the same path the phone uses.
const Table = preload("res://Table.gd")
func _initialize():
	var table=Table.new()
	table.engine=Engine.get_meta("pool_native")
	var lines=table.run_replay()
	var ok=lines[0]=="REPLAY PASS"
	if not ok: push_error("Replay runner reports "+lines[0])
	print("Replay digest ",lines[2].substr(7)," version ",lines[1].substr(12,1))
	table.tone.free()
	table.free()
	quit(0 if ok else 1)
