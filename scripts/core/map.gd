class_name GameMap
extends Node3D
## Root script for every map scene. Holds map metadata; later modules add navigation and spawn logic.

@export var map_name := "Unnamed Map"
@export var map_size := Vector2(128, 128)   # playable area in metres, centred on the origin


func get_start_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var holder := get_node_or_null("StartPositions")
	if holder:
		for child in holder.get_children():
			out.append((child as Node3D).global_position)
	return out


func get_bounds() -> Rect2:
	return Rect2(-map_size / 2.0, map_size)
