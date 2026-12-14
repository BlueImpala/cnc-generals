extends SceneTree
## Plays every campaign mission with MissionAutopilot in the player's seat and reports win or loss and the
## game time: proof that the campaign can be played from the first mission to the last (Module 30).
## Run: tools/campaign_check.sh [mission ids...]

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids: Array = []
	for a in OS.get_cmdline_user_args():
		ids.append(a)
	var script: GDScript = load("res://tools/campaign/runner.gd")
	if script == null or not script.can_instantiate():
		printerr("campaign check: runner.gd doesn't compile")
		quit(2)
		return
	quit(await script.new().run(self, ids))
