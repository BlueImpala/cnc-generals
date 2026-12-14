extends SceneTree
## Simulation benchmark (Module 32): a four-player computer game on Four Corners (fog on), stepped headless.
## Every game minute prints the live entities, projectiles and the average and worst time of one 30 Hz step.
##   tools/perf.sh sim [minutes=15] [map=four_corners] [fog=1] [level=hard]

func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var runner: RefCounted = load("res://tools/perf_sim_runner.gd").new()
	await runner.run(self)
	quit(0)
