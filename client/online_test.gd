extends SceneTree
# Server address entry (what a person types on a phone) and the diagnostics text used in bug reports.
const UI = preload("res://online_ui.gd")
var failures=0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func _initialize():
	call_deferred("run")
func run():
	var cases={"":"ws://127.0.0.1:7778/ws","192.168.1.23":"ws://192.168.1.23:7778/ws","192.168.1.23:9000":"ws://192.168.1.23:9000/ws",
		"ws://10.0.0.5:7778/ws":"ws://10.0.0.5:7778/ws","ws://laptop.local":"ws://laptop.local:7778/ws","  10.0.0.5  ":"ws://10.0.0.5:7778/ws",
		"wss://x.example:443/ws":"wss://x.example:443/ws","ws://host/":"ws://host:7778/ws","ws://host:1/custom":"ws://host:1/custom"}
	for k in cases: check(UI.normalize_url(k)==cases[k],"normalize_url('%s') = '%s', wanted '%s'" % [k,UI.normalize_url(k),cases[k]])
	# On-screen keyboard: none, a low one that does not reach the lobby, and the Galaxy S22 Ultra landscape keyboard (594 of 1080 px).
	check(UI.lift_for(0,1080)==0.0 and UI.lift_for(200,1080)==0.0,"lobby moves although no keyboard covers it")
	var raised=UI.lift_for(594,1080)
	check(raised>0 and 492.0-raised<=690.0-594*690.0/1080 and 276.0-raised>=0,"lobby not clear of the phone keyboard (lift %s)" % raised)
	var table=load("res://Table.tscn").instantiate()
	root.add_child(table)
	table.sound=false
	table.help=false
	var text="\n".join(table.online.diag_lines())
	for key in ["Room code","Seat","Last accepted shot","Server digest","Local table digest","Shot waiting for a reply","Last problem","Build"]:
		check(text.contains(key),"diagnostics lack '%s'" % key)
	table.online.active=true
	table.online.net.room="K7Q2"
	table.online.net.seat=1
	table.online.last_seq=6
	table.online.last_digest=table.online.digest()
	table.online.screen="play"
	text="\n".join(table.online.diag_lines())
	check(text.contains("K7Q2") and text.contains("1 (Player 2)") and text.contains("#6") and text.contains("(matches)"),"diagnostics do not show room, seat, shot and digest: "+text)
	# Tapping the banner opens the panel, any tap closes it, and the panel is written to the diagnostics file.
	check(table.online.click(Vector2(520,80)) and table.online.show_diag,"banner tap did not open diagnostics")
	check(FileAccess.file_exists(UI.DIAG_FILE) and FileAccess.get_file_as_string(UI.DIAG_FILE).contains("K7Q2"),"diagnostics file not written")
	check(table.online.click(Vector2(10,10)) and not table.online.show_diag,"a tap did not close diagnostics")
	table.tone.free()
	table.free()
	print("Online UI fixture failures: ",failures)
	quit(1 if failures else 0)
