extends RefCounted
# Protobuf codec for the online protocol (server/proto/juniper.proto, version 1), written by hand: there is no protoc in the
# build. tests/proto_vectors.json holds golden bytes that this file and the Go codec must both reproduce (client/pb_test.gd).
# Decoded messages are Dictionaries shaped like the Go Msg JSON: t, room, seat, seq, shot, result, history, state, players ...
const VERSION = 1

# ---- encoding -------------------------------------------------------------------------
static func varint(b:PackedByteArray,v:int):
	while v>127:
		b.append((v&127)|128)
		v>>=7
	b.append(v)

static func tag(b:PackedByteArray,field:int,wire:int):
	varint(b,(field<<3)|wire)

static func put_uint(b:PackedByteArray,field:int,v:int):
	if v!=0:
		tag(b,field,0)
		varint(b,v)

static func put_sint(b:PackedByteArray,field:int,v:int):
	if v!=0:
		tag(b,field,0)
		varint(b,(v<<1)^(v>>63))

static func put_bool(b:PackedByteArray,field:int,v:bool):
	if v: put_uint(b,field,1)

static func put_double(b:PackedByteArray,field:int,v:float):
	var raw=PackedByteArray()
	raw.resize(8)
	raw.encode_double(0,v)
	if raw!=PackedByteArray([0,0,0,0,0,0,0,0]):
		tag(b,field,1)
		b.append_array(raw)

static func put_bytes(b:PackedByteArray,field:int,v:PackedByteArray):
	tag(b,field,2)
	varint(b,v.size())
	b.append_array(v)

static func put_string(b:PackedByteArray,field:int,v:String):
	if v!="": put_bytes(b,field,v.to_utf8_buffer())

static func encode_input(i:Dictionary) -> PackedByteArray:
	var b=PackedByteArray()
	put_double(b,1,float(i.get("angle",0.0)))
	put_double(b,2,float(i.get("power",0.0)))
	put_double(b,3,float(i.get("spin",0.0)))
	put_double(b,4,float(i.get("vert",0.0)))
	put_sint(b,5,int(i.get("called",-1)))
	if i.has("place"):
		put_bool(b,6,true)
		put_double(b,7,float(i["place"][0]))
		put_double(b,8,float(i["place"][1]))
	return b

static func envelope(field:int,body:PackedByteArray) -> PackedByteArray:
	var b=PackedByteArray()
	put_uint(b,1,VERSION)
	put_bytes(b,field,body)
	return b

static func encode(m:Dictionary) -> PackedByteArray:
	var body=PackedByteArray()
	match m["t"]:
		"join":
			put_string(body,1,m.get("room",""))
			put_string(body,2,m.get("name",""))
			put_uint(body,3,int(m.get("game",0)))   # 0/8 = 8-ball, 9 = 9-ball
			return envelope(10,body)
		"rejoin":
			put_string(body,1,m.get("room",""))
			put_string(body,2,m.get("token",""))
			return envelope(11,body)
		"shot":
			put_uint(body,1,int(m.get("seq",0)))
			put_bytes(body,2,encode_input(m["shot"]))
			return envelope(12,body)
		"chat":
			put_uint(body,1,int(m.get("phrase",0)))
			return envelope(15,body)
		"rematch": return envelope(13,body)
		"resign": return envelope(14,body)
	push_error("cannot encode message type %s" % m["t"])
	return PackedByteArray()

# ---- decoding -------------------------------------------------------------------------
# One field: [number, wire type, value]; value is an int (varint), the 8 raw bytes (fixed64) or the payload (length-delimited).
static func fields(b:PackedByteArray) -> Array:
	var out=[]
	var i=0
	while i<b.size():
		var key=0
		var shift=0
		while true:
			if i>=b.size(): return []
			var c=b[i]
			i+=1
			key|=(c&127)<<shift
			shift+=7
			if c<128: break
		var num=key>>3
		var wire=key&7
		match wire:
			0:
				var v=0
				shift=0
				while true:
					if i>=b.size(): return []
					var c=b[i]
					i+=1
					v|=(c&127)<<shift
					shift+=7
					if c<128: break
				out.append([num,0,v])
			1:
				if i+8>b.size(): return []
				out.append([num,1,b.slice(i,i+8)])
				i+=8
			2:
				var n=0
				shift=0
				while true:
					if i>=b.size(): return []
					var c=b[i]
					i+=1
					n|=(c&127)<<shift
					shift+=7
					if c<128: break
				if i+n>b.size(): return []
				out.append([num,2,b.slice(i,i+n)])
				i+=n
			5:
				i+=4
			_:
				return []
	return out

static func dbl(raw:PackedByteArray) -> float:
	return raw.decode_double(0)

static func zz(v:int) -> int:
	return (v>>1)^-(v&1)

static func text(raw:PackedByteArray) -> String:
	return raw.get_string_from_utf8()

# Repeated uint32: packed (length-delimited) or one varint per element.
static func add_uints(into:Array,f:Array):
	if f[1]==0:
		into.append(f[2])
		return
	var b:PackedByteArray=f[2]
	var i=0
	while i<b.size():
		var v=0
		var shift=0
		while true:
			var c=b[i]
			i+=1
			v|=(c&127)<<shift
			shift+=7
			if c<128: break
		into.append(v)

static func decode_input(b:PackedByteArray) -> Dictionary:
	var d={"angle":0.0,"power":0.0,"spin":0.0,"vert":0.0,"called":0}
	var px=0.0
	var py=0.0
	var has=false
	for f in fields(b):
		match f[0]:
			1: d["angle"]=dbl(f[2])
			2: d["power"]=dbl(f[2])
			3: d["spin"]=dbl(f[2])
			4: d["vert"]=dbl(f[2])
			5: d["called"]=zz(f[2])
			6: has=f[2]!=0
			7: px=dbl(f[2])
			8: py=dbl(f[2])
	if has: d["place"]=[px,py]
	return d

static func decode_result(b:PackedByteArray) -> Dictionary:
	var d={"seq":0,"seat":0,"input":{},"pots":[],"first":0,"foul":false,"why":"","respot8":false,"turn":0,"groups":[],"hand":false,"winner":0,"digest":"","balls":[],"respot9":false}
	for f in fields(b):
		match f[0]:
			1: d["seq"]=f[2]
			2: d["seat"]=f[2]
			3: d["input"]=decode_input(f[2])
			4: add_uints(d["pots"],f)
			5: d["first"]=zz(f[2])
			6: d["foul"]=f[2]!=0
			7: d["why"]=text(f[2])
			8: d["respot8"]=f[2]!=0
			9: d["turn"]=f[2]
			10: add_uints(d["groups"],f)
			11: d["hand"]=f[2]!=0
			12: d["winner"]=zz(f[2])
			13: d["digest"]=text(f[2])
			14:
				var ball=[0.0,0.0,0]
				for g in fields(f[2]):
					match g[0]:
						1: ball[0]=dbl(g[2])
						2: ball[1]=dbl(g[2])
						3: ball[2]=zz(g[2])
				d["balls"].append(ball)
			15: d["respot9"]=f[2]!=0
	return d

static func decode_state(b:PackedByteArray) -> Dictionary:
	var d={"turn":0,"hand":false,"on_black":false,"opening":false,"groups":[],"winner":0,"seq":0,"game":0}
	for f in fields(b):
		match f[0]:
			1: d["turn"]=f[2]
			2: d["hand"]=f[2]!=0
			3: d["on_black"]=f[2]!=0
			4: d["opening"]=f[2]!=0
			5: add_uints(d["groups"],f)
			6: d["winner"]=zz(f[2])
			7: d["seq"]=f[2]
			8: d["game"]=f[2]
	return d

# Returns {} when the bytes are not a valid version-1 Envelope; {"t":"badversion","version":n} for another version.
static func decode(b:PackedByteArray) -> Dictionary:
	var m={}
	var version=0
	for f in fields(b):
		if f[0]==1 and f[1]==0:
			version=f[2]
		elif f[0]>=10 and f[1]==2:
			var body=decode_body(f[0],f[2])
			if not body.is_empty(): m=body   # a later known body replaces an earlier one; an unknown future body is ignored
	if version!=VERSION: return {"t":"badversion","version":version}
	return m

static func decode_body(field:int,b:PackedByteArray) -> Dictionary:
	var m={"t":"","room":"","name":"","token":"","seat":0,"seq":0,"players":["",""],"digest":"","sim":0,"code":"","text":"","online":false,"secs":0,"ready":[false,false],"phrase":0}
	var np=0
	if field==13: m["t"]="rematch"
	if field==14: m["t"]="resign"
	if field==15: m["t"]="chat"
	if field==30: m["t"]="chat_seen"
	for f in fields(b):
		match field:
			10:
				m["t"]="join"
				if f[0]==1: m["room"]=text(f[2])
				elif f[0]==2: m["name"]=text(f[2])
				elif f[0]==3: m["game"]=f[2]
			11:
				m["t"]="rejoin"
				if f[0]==1: m["room"]=text(f[2])
				elif f[0]==2: m["token"]=text(f[2])
			12:
				m["t"]="shot"
				if f[0]==1: m["seq"]=f[2]
				elif f[0]==2: m["shot"]=decode_input(f[2])
			20:
				m["t"]="joined"
				match f[0]:
					1: m["room"]=text(f[2])
					2: m["seat"]=f[2]
					3: m["token"]=text(f[2])
					4:
						if np<2: m["players"][np]=text(f[2])
						np+=1
					5: m["digest"]=text(f[2])
					6: m["sim"]=f[2]
			21:
				m["t"]="start"
				match f[0]:
					1: m["room"]=text(f[2])
					2:
						if np<2: m["players"][np]=text(f[2])
						np+=1
					3: m["digest"]=text(f[2])
					4: m["sim"]=f[2]
					5: m["state"]=decode_state(f[2])
			22:
				m["t"]="result"
				if f[0]==1:
					m["result"]=decode_result(f[2])
					m["seq"]=m["result"]["seq"]
					m["seat"]=m["result"]["seat"]
					m["digest"]=m["result"]["digest"]
				elif f[0]==2: m["state"]=decode_state(f[2])
			23:
				m["t"]="error"
				match f[0]:
					1: m["code"]=text(f[2])
					2: m["text"]=text(f[2])
					3: m["seq"]=f[2]
			24:
				m["t"]="peer"
				if f[0]==1: m["seat"]=f[2]
				elif f[0]==2: m["online"]=f[2]!=0
			13: m["t"]="rematch"
			14: m["t"]="resign"
			26:
				m["t"]="clock"
				if f[0]==1: m["seat"]=f[2]
				elif f[0]==2: m["secs"]=f[2]
			27:
				m["t"]="timeout"
				if f[0]==1: m["seat"]=f[2]
				elif f[0]==2: m["state"]=decode_state(f[2])
			28:
				m["t"]="gameover"
				if f[0]==1: m["state"]=decode_state(f[2])
				elif f[0]==2: m["text"]=text(f[2])
			15:
				m["t"]="chat"
				if f[0]==1: m["phrase"]=f[2]
			30:
				m["t"]="chat_seen"
				if f[0]==1: m["seat"]=f[2]
				elif f[0]==2: m["phrase"]=f[2]
			29:
				m["t"]="rematch_state"
				if f[0]==1: m["ready"][0]=f[2]!=0
				elif f[0]==2: m["ready"][1]=f[2]!=0
			25:
				m["t"]="sync"
				match f[0]:
					1: m["room"]=text(f[2])
					2: m["seat"]=f[2]
					3:
						if np<2: m["players"][np]=text(f[2])
						np+=1
					4: m["digest"]=text(f[2])
					5: m["sim"]=f[2]
					6: m["state"]=decode_state(f[2])
					7:
						if not m.has("history"): m["history"]=[]
						m["history"].append(decode_result(f[2]))
	if field==25 and not m.has("history"): m["history"]=[]
	if (field>=10 and field<=15) or (field>=20 and field<=30): return m
	return {}
