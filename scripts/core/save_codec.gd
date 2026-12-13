class_name SaveCodec
extends RefCounted
## Turns simulation objects into plain values (and back) for saves, and later for the network.
## Plain values (numbers, strings, vectors, transforms, packed arrays) are kept as they are. References become
## small tags and are resolved against the session when loading:
##   Entity   -> {"$e": entity_id}
##   Player   -> {"$p": player_id}
##   OilField -> {"$o": index in session.oil_fields}
## A reference to something freed is saved as null.


static func encode(v: Variant, session: GameSession) -> Variant:
	match typeof(v):
		TYPE_OBJECT:
			if not is_instance_valid(v):
				return null
			if v is Entity:
				return {"$e": v.entity_id} if v.entity_id > 0 else null
			if v is Player:
				return {"$p": v.id}
			if v is OilField:
				var i := session.oil_fields.find(v)
				return {"$o": i} if i >= 0 else null
			push_error("SaveCodec: can't save %s" % v)
			return null
		TYPE_ARRAY:
			var out := []
			for x in v:
				out.append(encode(x, session))
			return out
		TYPE_DICTIONARY:
			var out := {}
			for k in v:
				out[k] = encode(v[k], session)
			return out
	return v


static func decode(v: Variant, session: GameSession) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			if v.size() == 1:
				if v.has("$e"):
					return session.entity(v["$e"])
				if v.has("$p"):
					return session.player_by_id(v["$p"])
				if v.has("$o"):
					var i: int = v["$o"]
					return session.oil_fields[i] if i >= 0 and i < session.oil_fields.size() else null
			var out := {}
			for k in v:
				out[k] = decode(v[k], session)
			return out
		TYPE_ARRAY:
			var out := []
			for x in v:
				out.append(decode(x, session))
			return out
	return v


## The listed properties of `obj` as plain values.
static func pack(obj: Object, fields: Array, session: GameSession) -> Dictionary:
	var out := {}
	for f in fields:
		out[f] = encode(obj.get(f), session)
	return out


## Set the listed properties of `obj` from pack()'s output. Typed arrays are filled in place (freed references
## are dropped from them); missing keys leave the property as it is.
static func unpack(obj: Object, data: Dictionary, fields: Array, session: GameSession) -> void:
	for f in fields:
		if not data.has(f):
			continue
		var value: Variant = decode(data[f], session)
		var current: Variant = obj.get(f)
		if current is Array and value is Array:
			var arr: Array = current
			arr.assign(value.filter(func(x): return x != null) if arr.is_typed() and arr.get_typed_builtin() == TYPE_OBJECT else value)
		elif current is Dictionary and value is Dictionary:
			var dict: Dictionary = current
			dict.clear()
			dict.merge(value)
		else:
			obj.set(f, value)


## The first place where two saved values differ, as "path: a != b", or "" when they are equal. For tests.
static func diff(a: Variant, b: Variant, path := "") -> String:
	if typeof(a) != typeof(b):
		return "%s: %s != %s" % [path, str(a), str(b)]
	match typeof(a):
		TYPE_DICTIONARY:
			for k in a:
				if not b.has(k):
					return "%s/%s: missing on the right" % [path, k]
				var d := diff(a[k], b[k], "%s/%s" % [path, k])
				if d != "":
					return d
			for k in b:
				if not a.has(k):
					return "%s/%s: missing on the left" % [path, k]
			return ""
		TYPE_ARRAY:
			if a.size() != b.size():
				return "%s: %d items != %d items" % [path, a.size(), b.size()]
			for i in a.size():
				var d := diff(a[i], b[i], "%s[%d]" % [path, i])
				if d != "":
					return d
			return ""
	return "" if a == b else "%s: %s != %s" % [path, var_to_str(a), var_to_str(b)]
