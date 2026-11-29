extends SceneTree
const I18N = preload("res://i18n.gd")
const Table = preload("res://Table.gd")
var failures = 0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		push_error(msg)
func count_marks(s:String) -> int:
	return s.count("%s")+s.count("%d")
func _initialize():
	var table=Table.new()
	table.font=Table.make_font()
	var en=I18N.S["en"]
	check(I18N.LANGS==["en","hi","ur","bn","ar"],"Language list")
	for lang in I18N.LANGS:
		check(I18N.is_rtl(lang)==(lang in ["ur","ar"]),"RTL flag for "+lang)
		var strings=I18N.S[lang]
		check(strings.size()==en.size(),"%s has %d keys, English has %d"%[lang,strings.size(),en.size()])
		table.lang=lang
		for key in en:
			var s=strings.get(key,"")
			check(s!="","%s missing %s"%[lang,key])
			check(count_marks(s)==count_marks(en[key]),"%s/%s placeholder count"%[lang,key])
			for i in s.length():
				var code=s.unicode_at(i)
				if code>32 and not table.font.has_char(code): check(false,"%s/%s has no glyph for U+%04X"%[lang,key,code])
		# Every UI string must fit its box at 11 px or larger (labels shrink from their design size).
		var boxes=[["lang",15,80],["new_rack",15,105],["sound_on",15,92],["sound_off",15,92],["rules",15,75],["computer",25,150],["open",14,68],["solids",14,68],["stripes",14,68],
			["power",16,80],["practice_ready",16,650],["practice_clear",16,650],["spin",16,65],["shoot",19,171],["help_title",25,404],["confirm_title",26,396],["confirm_body",17,396],["keep",18,190],["new_rack",18,165],["done",16,460],["rematch",22,240]]
		for b in [["your_turn",16,150],["their_turn",16,150],["create_room",18,230],["join_room",18,230],["back",18,230],["room_code",14,230],["server",14,480],
				["connecting",16,480],["net_error",16,480],["room_full",16,480],["no_room",16,480],["reconnecting",16,650],["opp_offline",16,650],
				["out_of_sync",16,650],["net_rejected",16,650],["online",28,480]]: boxes.append(b)
		check_fit(table,lang,table.T("waiting_for")%"K7Q2","waiting_for",17,480)
		check_fit(table,lang,table.T("player")%2+" · "+table.T("you"),"player+you",25,150)
		if table.online==null: table.online=load("res://online_ui.gd").new(table)
		table.online.active=true
		check_fit(table,lang,table.mode_text(),"mode online",15,196)
		table.online.active=false
		for j in range(1,7): boxes.append(["h%d"%j,14,404])
		for b in boxes: check_fit(table,lang,table.T(b[0]),b[0],b[1],b[2])
		check_fit(table,lang,table.T("player")%2,"player",25,150)
		check_fit(table,lang,table.T("wins")%table.T("computer"),"wins",32,460)
		table.cpu=true
		for lv in range(1,5):
			table.level=lv
			check_fit(table,lang,table.mode_text(),"mode level %d"%lv,15,196)
		table.cpu=false
		check_fit(table,lang,table.mode_text(),"mode two",15,196)
		table.practice=true
		check_fit(table,lang,table.mode_text(),"mode practice",15,196)
		table.practice=false
		var who=table.T("computer")
		var notes=[table.T("intro")%who,table.T("call_pocket"),table.T("bad_place"),table.T("aim_shoot")%who,table.T("pocket_called"),table.T("wins_rack")%who,
			table.T("continues")%who+table.T("call8"),table.T("to_shoot")%who+table.T("call8")]
		for why in ["foul_scratch","foul_break","foul_first","foul_rail"]: notes.append(table.T(why)+" · "+table.T("foul_tail")%who)
		for n in notes: check_fit(table,lang,n,"note",16,650)
	for ch in ["‹","›","»","«","·"]: check(table.font.has_char(ch.unicode_at(0)),"No glyph for "+ch)
	# A note keeps its meaning when the language changes.
	table.cpu=true
	table.say([["wins_rack",1]])
	table.lang="en"
	var english=table.note
	table.lang="ar"
	check(english=="Computer wins the rack." and table.note!=english and table.note.contains(table.T("computer")),"Note does not follow the language")
	table.tone.free()
	table.free()
	print("I18N fixture failures: ",failures)
	quit(1 if failures else 0)
func check_fit(table,lang:String,s:String,what:String,size:int,w:float):
	var fitted=table.fit_size(s,size,w)
	check(fitted>=11,"%s/%s needs %d px in a %d px box at %d px: %s"%[lang,what,fitted,int(w),size,s])
