extends SceneTree
## Writes the game's input map into project.godot (run: godot --headless --script res://tools/setup_input.gd).
## Re-run after changing ACTIONS. Actions are then editable in Project Settings > Input Map too.

const K := "key"
const M := "mouse"

# action name -> list of [type, code]
var ACTIONS := {
	# camera
	"cam_pan_up": [[K, KEY_W], [K, KEY_UP]],
	"cam_pan_down": [[K, KEY_S], [K, KEY_DOWN]],
	"cam_pan_left": [[K, KEY_A], [K, KEY_LEFT]],
	"cam_pan_right": [[K, KEY_D], [K, KEY_RIGHT]],
	"cam_rotate_left": [[K, KEY_Q]],
	"cam_rotate_right": [[K, KEY_E]],
	"cam_zoom_in": [[M, MOUSE_BUTTON_WHEEL_UP], [K, KEY_PAGEUP]],
	"cam_zoom_out": [[M, MOUSE_BUTTON_WHEEL_DOWN], [K, KEY_PAGEDOWN]],
	"cam_rotate_drag": [[M, MOUSE_BUTTON_MIDDLE]],
	"cam_jump_base": [[K, KEY_H]],
	# selection and orders
	"select": [[M, MOUSE_BUTTON_LEFT]],
	"command": [[M, MOUSE_BUTTON_RIGHT]],
	"mod_add": [[K, KEY_SHIFT]],
	"mod_ctrl": [[K, KEY_CTRL]],
	"order_attack_move": [[K, KEY_F]],
	"order_stop": [[K, KEY_X]],
	"order_guard": [[K, KEY_G]],
	"cancel": [[K, KEY_ESCAPE]],
	# control groups 1-9 (Ctrl+number assigns, number recalls; handled in code)
	"group_1": [[K, KEY_1]], "group_2": [[K, KEY_2]], "group_3": [[K, KEY_3]],
	"group_4": [[K, KEY_4]], "group_5": [[K, KEY_5]], "group_6": [[K, KEY_6]],
	"group_7": [[K, KEY_7]], "group_8": [[K, KEY_8]], "group_9": [[K, KEY_9]],
	# game
	"pause": [[K, KEY_P]],
	"debug_toggle": [[K, KEY_F3]],
	"debug_reload_data": [[K, KEY_F5]],
}


func _init() -> void:
	for action in ACTIONS:
		var events: Array = []
		for spec in ACTIONS[action]:
			if spec[0] == K:
				var ev := InputEventKey.new()
				ev.physical_keycode = spec[1]
				events.append(ev)
			else:
				var mb := InputEventMouseButton.new()
				mb.button_index = spec[1]
				events.append(mb)
		ProjectSettings.set_setting("input/" + action, {"deadzone": 0.2, "events": events})
	var err := ProjectSettings.save()
	print("input map saved: %d actions (err=%d)" % [ACTIONS.size(), err])
	quit(err)
