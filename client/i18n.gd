extends RefCounted
# UI strings for Juniper. Translations other than English are drafts and need review by native speakers.
const LANGS = ["en","hi","ur","bn","ar"]
const RTL = ["ur","ar"]
const S = {
"en": {
"practice":"Practice","practice_clear":"Table cleared. New rack.","practice_ready":"Practice: take your next shot.","lang":"English","two":"Two players","vs":"Vs computer","lv1":"Easy","lv2":"Medium","lv3":"Hard","lv4":"Expert",
"new_rack":"New rack","sound_on":"Sound on","sound_off":"Sound off","rules":"Rules","player":"Player %d","computer":"Computer",
"open":"Open table","solids":"Solids","stripes":"Stripes","power":"Power","spin":"Spin","shoot":"Shoot   »",
"intro":"%s breaks. Aim at the rack and shoot.","moving":"Balls in motion","call_pocket":"Tap the pocket you are calling for the 8-ball.",
"bad_place":"Choose clear felt away from balls and pockets.","aim_shoot":"%s, aim and shoot.","pocket_called":"Pocket called. Aim at the 8-ball.",
"wins_rack":"%s wins the rack.","foul_scratch":"Scratch","foul_break":"Illegal break","foul_first":"Wrong first contact","foul_rail":"No rail after contact",
"foul_tail":"%s, tap clear felt to place the cue ball.","continues":"%s continues.","to_shoot":"%s to shoot.","call8":" Tap a pocket to call the 8.",
"help_title":"House rules","h1":"Tap or drag on felt to aim. Adjust power, then shoot.","h2":"Break: pot a ball or send four object balls to rails.",
"h3":"After break, first legal pot assigns solids or stripes.","h4":"Hit your group first, then pot a ball or touch a rail.",
"h5":"Foul gives ball in hand. Call a pocket for the 8.","h6":"8 on break is respotted. Tap anywhere to return.",
"confirm_title":"Start a fresh rack?","confirm_body":"This ends the current match.","keep":"Keep playing","done":"RACK COMPLETE","wins":"%s wins","rematch":"Rematch"},
"hi": {
"practice":"अभ्यास","practice_clear":"मेज़ साफ़ हो गई। नई बाज़ी।","practice_ready":"अभ्यास: अगला शॉट मारें।","lang":"हिन्दी","two":"दो खिलाड़ी","vs":"कंप्यूटर के साथ","lv1":"आसान","lv2":"मध्यम","lv3":"कठिन","lv4":"विशेषज्ञ",
"new_rack":"नई बाज़ी","sound_on":"आवाज़ चालू","sound_off":"आवाज़ बंद","rules":"नियम","player":"खिलाड़ी %d","computer":"कंप्यूटर",
"open":"खुली मेज़","solids":"ठोस","stripes":"धारीदार","power":"ताकत","spin":"स्पिन","shoot":"शॉट मारें   »",
"intro":"%s की ब्रेक है। रैक पर निशाना लगाकर शॉट मारें।","moving":"गेंदें चल रही हैं","call_pocket":"8-बॉल के लिए पॉकेट चुनने हेतु उस पर टैप करें।",
"bad_place":"गेंदों और पॉकेट से दूर साफ़ कपड़े पर चुनें।","aim_shoot":"%s, निशाना लगाएँ और शॉट मारें।","pocket_called":"पॉकेट चुन ली गई। 8-बॉल पर निशाना लगाएँ।",
"wins_rack":"%s ने बाज़ी जीती।","foul_scratch":"स्क्रैच","foul_break":"अवैध ब्रेक","foul_first":"ग़लत पहला संपर्क","foul_rail":"संपर्क के बाद कोई रेल नहीं",
"foul_tail":"%s, क्यू बॉल रखने के लिए साफ़ कपड़े पर टैप करें।","continues":"%s की बारी जारी है।","to_shoot":"%s की बारी।","call8":" 8 के लिए पॉकेट पर टैप करें।",
"help_title":"घरेलू नियम","h1":"निशाना लगाने के लिए कपड़े पर टैप या ड्रैग करें। ताकत चुनें, फिर शॉट मारें।","h2":"ब्रेक: एक गेंद पॉट करें या चार गेंदें रेल तक पहुँचाएँ।",
"h3":"ब्रेक के बाद पहली वैध पॉट से ठोस या धारीदार तय होती है।","h4":"पहले अपने समूह की गेंद छुएँ, फिर पॉट करें या रेल छुएँ।",
"h5":"फ़ाउल पर विरोधी को बॉल इन हैंड मिलता है। 8 के लिए पॉकेट बताएँ।","h6":"ब्रेक पर 8 पॉट हो तो वह वापस रखी जाती है। लौटने के लिए कहीं भी टैप करें।",
"confirm_title":"नई बाज़ी शुरू करें?","confirm_body":"इससे मौजूदा मैच समाप्त हो जाएगा।","keep":"खेलते रहें","done":"बाज़ी पूरी","wins":"%s की जीत","rematch":"दोबारा खेलें"},
"ur": {
"practice":"مشق","practice_clear":"میز صاف ہو گئی۔ نئی بازی۔","practice_ready":"مشق: اگلا شاٹ لگائیں۔","lang":"اردو","two":"دو کھلاڑی","vs":"کمپیوٹر کے خلاف","lv1":"آسان","lv2":"درمیانہ","lv3":"مشکل","lv4":"ماہر",
"new_rack":"نئی بازی","sound_on":"آواز چالو","sound_off":"آواز بند","rules":"اصول","player":"کھلاڑی %d","computer":"کمپیوٹر",
"open":"کھلی میز","solids":"ٹھوس","stripes":"دھاری دار","power":"طاقت","spin":"اسپن","shoot":"شاٹ لگائیں   «",
"intro":"%s کا بریک ہے۔ ریک پر نشانہ لگائیں اور شاٹ لگائیں۔","moving":"گیندیں حرکت میں ہیں","call_pocket":"8 بال کے لیے پاکٹ منتخب کرنے کو اس پر ٹیپ کریں۔",
"bad_place":"گیندوں اور پاکٹ سے دور صاف کپڑے پر منتخب کریں۔","aim_shoot":"%s، نشانہ لگائیں اور شاٹ لگائیں۔","pocket_called":"پاکٹ منتخب ہو گئی۔ 8 بال پر نشانہ لگائیں۔",
"wins_rack":"%s نے بازی جیت لی۔","foul_scratch":"اسکریچ","foul_break":"غلط بریک","foul_first":"غلط پہلا ٹکراؤ","foul_rail":"ٹکراؤ کے بعد کوئی ریل نہیں",
"foul_tail":"%s، کیو بال رکھنے کے لیے صاف کپڑے پر ٹیپ کریں۔","continues":"%s کی باری جاری ہے۔","to_shoot":"%s کی باری۔","call8":" 8 کے لیے پاکٹ پر ٹیپ کریں۔",
"help_title":"گھریلو اصول","h1":"نشانہ لگانے کے لیے کپڑے پر ٹیپ یا ڈریگ کریں۔ طاقت چنیں، پھر شاٹ لگائیں۔","h2":"بریک: ایک گیند پاٹ کریں یا چار گیندیں ریل تک پہنچائیں۔",
"h3":"بریک کے بعد پہلی جائز پاٹ سے ٹھوس یا دھاری دار طے ہوتی ہے۔","h4":"پہلے اپنے گروپ کی گیند کو چھوئیں، پھر پاٹ کریں یا ریل کو چھوئیں۔",
"h5":"فاؤل پر مخالف کو بال ان ہینڈ ملتا ہے۔ 8 کے لیے پاکٹ بتائیں۔","h6":"بریک پر 8 پاٹ ہو تو واپس رکھی جاتی ہے۔ واپس جانے کے لیے کہیں بھی ٹیپ کریں۔",
"confirm_title":"نئی بازی شروع کریں؟","confirm_body":"اس سے موجودہ میچ ختم ہو جائے گا۔","keep":"کھیلتے رہیں","done":"بازی مکمل","wins":"%s کی جیت","rematch":"دوبارہ کھیلیں"},
"bn": {
"practice":"অনুশীলন","practice_clear":"টেবিল পরিষ্কার। নতুন র‍্যাক।","practice_ready":"অনুশীলন: পরের শট নিন।","lang":"বাংলা","two":"দুইজন খেলোয়াড়","vs":"কম্পিউটারের বিপক্ষে","lv1":"সহজ","lv2":"মাঝারি","lv3":"কঠিন","lv4":"বিশেষজ্ঞ",
"new_rack":"নতুন র‍্যাক","sound_on":"শব্দ চালু","sound_off":"শব্দ বন্ধ","rules":"নিয়ম","player":"খেলোয়াড় %d","computer":"কম্পিউটার",
"open":"খোলা টেবিল","solids":"সলিড","stripes":"স্ট্রাইপ","power":"শক্তি","spin":"স্পিন","shoot":"শট নিন   »",
"intro":"%s ব্রেক করবেন। র‍্যাকে লক্ষ্য করে শট নিন।","moving":"বল চলছে","call_pocket":"৮-বলের জন্য পকেটটি বেছে নিতে সেখানে ট্যাপ করুন।",
"bad_place":"বল ও পকেট থেকে দূরে ফাঁকা কাপড়ে বেছে নিন।","aim_shoot":"%s, লক্ষ্য করে শট নিন।","pocket_called":"পকেট ঠিক হয়েছে। ৮-বলে লক্ষ্য করুন।",
"wins_rack":"%s র‍্যাকটি জিতেছেন।","foul_scratch":"স্ক্র্যাচ","foul_break":"অবৈধ ব্রেক","foul_first":"ভুল প্রথম স্পর্শ","foul_rail":"স্পর্শের পরে কোনো রেল নয়",
"foul_tail":"%s, কিউ বল রাখতে ফাঁকা কাপড়ে ট্যাপ করুন।","continues":"%s খেলা চালিয়ে যাবেন।","to_shoot":"%s-এর শট।","call8":" ৮-এর জন্য পকেটে ট্যাপ করুন।",
"help_title":"ঘরোয়া নিয়ম","h1":"লক্ষ্য ঠিক করতে কাপড়ে ট্যাপ বা টানুন। শক্তি ঠিক করে শট নিন।","h2":"ব্রেক: একটি বল পট করুন বা চারটি বল রেলে পাঠান।",
"h3":"ব্রেকের পরে প্রথম বৈধ পটে সলিড বা স্ট্রাইপ ঠিক হয়।","h4":"আগে নিজের গ্রুপের বলে লাগান, তারপর পট করুন বা রেল ছোঁয়ান।",
"h5":"ফাউলে প্রতিপক্ষ বল-ইন-হ্যান্ড পায়। ৮-এর জন্য পকেট বলুন।","h6":"ব্রেকে ৮ পট হলে তা আবার রাখা হয়। ফিরতে যেকোনো জায়গায় ট্যাপ করুন।",
"confirm_title":"নতুন র‍্যাক শুরু করবেন?","confirm_body":"এতে চলমান ম্যাচ শেষ হবে।","keep":"খেলা চালিয়ে যান","done":"র‍্যাক সম্পূর্ণ","wins":"%s জয়ী","rematch":"আবার খেলুন"},
"ar": {
"practice":"تدريب","practice_clear":"تم تفريغ الطاولة. جولة جديدة.","practice_ready":"تدريب: نفّذ ضربتك التالية.","lang":"العربية","two":"لاعبان","vs":"ضد الحاسوب","lv1":"سهل","lv2":"متوسط","lv3":"صعب","lv4":"خبير",
"new_rack":"جولة جديدة","sound_on":"الصوت يعمل","sound_off":"الصوت متوقف","rules":"القواعد","player":"اللاعب %d","computer":"الحاسوب",
"open":"الطاولة مفتوحة","solids":"الملونة","stripes":"المخططة","power":"القوة","spin":"الدوران","shoot":"اضرب   «",
"intro":"%s يبدأ الكسر. صوّب نحو التشكيلة ثم اضرب.","moving":"الكرات تتحرك","call_pocket":"اضغط على الجيب الذي تحدده للكرة 8.",
"bad_place":"اختر مكانًا خاليًا بعيدًا عن الكرات والجيوب.","aim_shoot":"%s، صوّب ثم اضرب.","pocket_called":"تم تحديد الجيب. صوّب نحو الكرة 8.",
"wins_rack":"فاز %s بالجولة.","foul_scratch":"سقوط الكرة البيضاء","foul_break":"كسر غير قانوني","foul_first":"ملامسة أولى خاطئة","foul_rail":"لا حافة بعد الملامسة",
"foul_tail":"%s، اضغط على مكان خالٍ لوضع الكرة البيضاء.","continues":"%s يواصل اللعب.","to_shoot":"دور %s.","call8":" اضغط على جيب لتحديد الكرة 8.",
"help_title":"قواعد الطاولة","h1":"اضغط أو اسحب على القماش للتصويب. اضبط القوة ثم اضرب.","h2":"الكسر: أدخل كرة أو أوصل أربع كرات إلى الحواف.",
"h3":"بعد الكسر، أول إدخال قانوني يحدد الملونة أو المخططة.","h4":"المس كرة من مجموعتك أولًا ثم أدخل كرة أو المس حافة.",
"h5":"الخطأ يمنح الخصم وضع الكرة بيده. حدّد جيب الكرة 8.","h6":"تُعاد الكرة 8 إن دخلت عند الكسر. اضغط في أي مكان للعودة.",
"confirm_title":"بدء جولة جديدة؟","confirm_body":"سينهي هذا المباراة الحالية.","keep":"واصل اللعب","done":"اكتملت الجولة","wins":"فاز %s","rematch":"إعادة المباراة"}
}
static func text(lang:String,key:String) -> String:
	var table=S.get(lang,S["en"])
	return table.get(key,S["en"].get(key,key))
static func is_rtl(lang:String) -> bool:
	return lang in RTL
static func from_locale(locale:String) -> String:
	var code=locale.substr(0,2)
	return code if code in LANGS else "en"
