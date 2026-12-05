extends RefCounted
# Monetization preparation, TEST MODE ONLY. No ad or store SDK is linked, nothing touches the network and nothing can be
# charged. The only provider is "test": it exists in debug builds when the player switches it on, and it can grant only
# virtual coins (rewarded sample ad) or a cosmetic (sample purchase with a receipt marked TEST). A real provider needs the
# owner's approval, store accounts and a privacy review (docs/research/monetization.md).
const PLACEMENTS = {"shop_bonus": 25}              # rewarded sample ad -> virtual coins
const CATALOGUE = [                                # sample cosmetic bundles; prices are display strings only
	{"id":"bundle_aurora","cue":"aurora","cloth":"","price":"TEST 0.00"},
	{"id":"bundle_teal","cue":"","cloth":"teal","price":"TEST 0.00"},
]
const DAILY_AD_CAP = 5

var enabled = false        # Settings → Test ads (debug builds only)
var personalised = false   # consent for personalised ads: off unless the player turns it on
var ads_today = 0
var day = ""
var log: Array = []        # what the test provider did, for tests and the diagnostics panel

static func available() -> bool: return OS.is_debug_build()

func reset_day(today:String):
	if day!=today:
		day=today
		ads_today=0

# A rewarded sample ad: no ad is fetched or shown; the call completes at once. Returns coins granted (0 when not allowed).
func rewarded(placement:String, profile, today:String) -> int:
	reset_day(today)
	if not (enabled and available()) or not PLACEMENTS.has(placement) or ads_today>=DAILY_AD_CAP: return 0
	ads_today+=1
	var coins=PLACEMENTS[placement]
	profile.d["coins"]+=coins
	profile.save()
	log.append({"kind":"ad","placement":placement,"coins":coins,"personalised":personalised})
	return coins

# A sample purchase: grants the bundle's cosmetics, returns a receipt clearly marked as a test. Never grants coins.
func purchase(id:String, profile) -> Dictionary:
	if not (enabled and available()): return {}
	for item in CATALOGUE:
		if item["id"]==id:
			if item["cue"]!="" and not profile.d["owned_cues"].has(item["cue"]): profile.d["owned_cues"].append(item["cue"])
			if item["cloth"]!="" and not profile.d["owned_cloths"].has(item["cloth"]): profile.d["owned_cloths"].append(item["cloth"])
			profile.save()
			var receipt={"id":id,"test":true,"provider":"test","price":item["price"],"time":Time.get_unix_time_from_system()}
			log.append({"kind":"purchase","receipt":receipt})
			return receipt
	return {}
