extends SceneTree
# Golden protobuf bytes shared with the Go codec (tests/proto_vectors.json): every case must decode to the recorded message,
# and the client's own messages (join, rejoin, shot) must encode to exactly the recorded bytes. Path: PROTO_VECTORS.
const PB = preload("res://pb.gd")
var failures=0
# Godot's JSON parser reads long decimal doubles with a last-digit error, so JSON-side doubles are compared to 1e-12 relative.
# The wire bytes themselves are checked exactly: client messages must re-encode to the golden hex byte for byte.
func close(a,b) -> bool:
	return absf(float(a)-float(b))<=1e-12*maxf(1.0,absf(float(b)))
func where(a,b,path:String="") -> String:
	if typeof(a)==TYPE_DICTIONARY and typeof(b)==TYPE_DICTIONARY:
		for k in b:
			if not a.has(k): return path+"/"+str(k)+" missing"
			var w=where(a[k],b[k],path+"/"+str(k))
			if w!="": return w
		return ""
	if typeof(a)==TYPE_ARRAY and typeof(b)==TYPE_ARRAY:
		if a.size()!=b.size(): return path+" size %d vs %d"%[a.size(),b.size()]
		for i in a.size():
			var w=where(a[i],b[i],path+"[%d]"%i)
			if w!="": return w
		return ""
	if (typeof(a)==TYPE_INT or typeof(a)==TYPE_FLOAT) and (typeof(b)==TYPE_INT or typeof(b)==TYPE_FLOAT):
		return "" if close(a,b) else path+" %.17f vs %.17f"%[a,b]
	return "" if a==b else path+" "+str(a)+" vs "+str(b)
func same(a,b) -> bool:
	if typeof(a)==TYPE_DICTIONARY and typeof(b)==TYPE_DICTIONARY:
		for k in b:   # b is the golden side: every golden key must match; defaults on the decoded side are not compared
			if not a.has(k) or not same(a[k],b[k]): return false
		return true
	if typeof(a)==TYPE_ARRAY and typeof(b)==TYPE_ARRAY:
		if a.size()!=b.size(): return false
		for i in a.size():
			if not same(a[i],b[i]): return false
		return true
	if (typeof(a)==TYPE_INT or typeof(a)==TYPE_FLOAT) and (typeof(b)==TYPE_INT or typeof(b)==TYPE_FLOAT):
		return close(a,b)
	return a==b
func _initialize():
	var data=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("PROTO_VECTORS")))
	var n=0
	var encoded=0
	for c in data["cases"]:
		var bytes=PackedByteArray()
		var hex:String=c["hex"]
		for i in range(0,hex.length(),2): bytes.append(hex.substr(i,2).hex_to_int())
		var m=PB.decode(bytes)
		var want=c["msg"]
		if not same(m,want):
			failures+=1
			print("DECODE MISMATCH ",c["name"]," at ",where(m,want))
		if want["t"] in ["join","rejoin","shot","rematch","resign"]:
			var back=PB.encode(want).hex_encode()
			encoded+=1
			if back!=hex:
				failures+=1
				print("ENCODE MISMATCH ",c["name"],"\n got  ",back,"\n want ",hex)
		n+=1
	# A future protocol version and garbage are refused, not misread.
	if PB.decode(PackedByteArray([8,2,82,0]))["t"]!="badversion":
		failures+=1
		print("version 2 was not refused")
	if PB.decode(PackedByteArray([255,255]))!={} and PB.decode(PackedByteArray([255,255])).get("t","")!="badversion":
		failures+=1
		print("garbage was decoded")
	print("Protobuf golden vectors: %d decoded, %d encoded, failures: %d" % [n,encoded,failures])
	quit(1 if failures else 0)
