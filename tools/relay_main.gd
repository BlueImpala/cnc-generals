extends SceneTree
## Runs the relay/lobby server on its own: tools/relay_server.sh [port=9080] [delay=0] [cert=x.crt key=x.key] [quiet]


func _init() -> void:
	var port := 9080
	var cert := ""
	var key := ""
	var server := RelayServer.new()
	server.verbose = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			port = int(a.get_slice("=", 1))
		elif a.begins_with("delay="):
			server.delay_ms = int(a.get_slice("=", 1))
		elif a.begins_with("cert="):
			cert = a.get_slice("=", 1)
		elif a.begins_with("key="):
			key = a.get_slice("=", 1)
		elif a == "quiet":
			server.verbose = false
	var tls: TLSOptions = null
	if cert != "" and key != "":
		tls = TLSOptions.server(_load_key(key), _load_cert(cert))
	root.add_child(server)
	if server.start(port, tls) != OK:
		push_error("relay: can't listen on port %d" % port)
		quit(1)


func _load_key(path: String) -> CryptoKey:
	var k := CryptoKey.new()
	k.load(path)
	return k


func _load_cert(path: String) -> X509Certificate:
	var c := X509Certificate.new()
	c.load(path)
	return c
