extends SceneTree
## Writes tools/campaign/walkable.json: each map's walkable ground on a 2 m grid (rows of 0/1 from -x,-z),
## which make_missions.py uses to keep mission areas on open ground.
## Run: .tools/godot/Godot_v4.5-stable_linux.x86_64 --headless --path . --script res://tools/campaign/dump_walkable.gd

const STEP := 2.0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := {}
	for path in ["desert_crossing", "canyon_pass", "four_corners", "frozen_valley"]:
		var gm := (load("res://scenes/maps/%s.tscn" % path) as PackedScene).instantiate() as GameMap
		root.add_child(gm)
		while not gm.is_navigation_ready:
			await process_frame
		var r := gm.get_bounds()
		var rows := []
		var z := r.position.y
		while z <= r.end.y:
			var row := ""
			var x := r.position.x
			while x <= r.end.x:
				row += "1" if gm.is_walkable(x, z) else "0"
				x += STEP
			rows.append(row)
			z += STEP
		out[path] = {"origin": [r.position.x, r.position.y], "step": STEP, "rows": rows}
		gm.queue_free()
		await process_frame
	var f := FileAccess.open("res://tools/campaign/walkable.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("wrote walkable.json")
	quit()
