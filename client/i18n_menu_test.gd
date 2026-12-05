extends SceneTree
const MENU = preload("res://i18n_menu.gd")
const I18N = preload("res://i18n.gd")
const Table = preload("res://Table.gd")
var failures = 0
func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)
func marks(s:String) -> int: return s.count("%s")+s.count("%d")
func _initialize():
	var font=Table.make_font()
	var en=MENU.S["en"]
	for lang in I18N.LANGS:
		var s=MENU.S[lang]
		check(s.size()==en.size(),"%s has %d menu keys, English %d"%[lang,s.size(),en.size()])
		for k in en:
			check(s.get(k,"")!="","%s missing %s"%[lang,k])
			check(marks(s.get(k,""))==marks(en[k]),"%s/%s placeholder count"%[lang,k])
			for i in s.get(k,"").length():
				var c=s[k].unicode_at(i)
				if c>32 and not font.has_char(c): check(false,"%s/%s has no glyph U+%04X"%[lang,k,c])
	check(I18N.text("hi","play")==MENU.S["hi"]["play"],"I18N.text finds menu keys")
	check(I18N.text("hi","shoot")!=I18N.text("en","shoot"),"I18N.text still finds the table keys")
	check(I18N.text("xx","play")=="Play","unknown language falls back to English")
	check(I18N.text("en","no_such_key")=="no_such_key","unknown key returns the key")
	print("Menu strings fixture failures: ",failures)
	quit(1 if failures else 0)
