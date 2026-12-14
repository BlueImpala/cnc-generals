class_name FogView
extends Node
## Shows the fog of war (Module 31) for the local player's team: darkens unexplored ground (and, less, ground
## explored but not seen now) through the terrain shader, hides enemy units the team can't see and enemy
## buildings it hasn't found, and gives the minimap the same picture. Display only: the simulation's
## FogOfWar decides. Off when watching a replay.

const UNEXPLORED := 0.12
const EXPLORED := 0.55

var session: GameSession
var team := 0
var image: Image
var texture: ImageTexture
var _version := -1


## Starts showing as soon as the session has fog (at once, or when a saved game or the host's game loads).
func setup(p_session: GameSession, p_team: int) -> void:
	session = p_session
	team = p_team


func _start() -> void:
	var fog := session.fog
	session.fog_team = team
	image = Image.create(fog.w, fog.h, false, Image.FORMAT_L8)
	texture = ImageTexture.create_from_image(image)
	if session.map and session.map.terrain_material:
		var m := session.map.terrain_material
		m.set_shader_parameter("fog", texture)
		m.set_shader_parameter("has_fog", true)
		m.set_shader_parameter("fog_rect", Vector4(fog.origin.x, fog.origin.y, 1.0 / (fog.w * FogOfWar.CELL), 1.0 / (fog.h * FogOfWar.CELL)))
	_refresh()


func _exit_tree() -> void:
	if session and is_instance_valid(session) and session.map and session.map.terrain_material:
		session.map.terrain_material.set_shader_parameter("has_fog", false)


func _process(_delta: float) -> void:
	if session == null or session.fog == null:
		return
	if image == null:
		_start()
	if session.fog.version != _version:
		_refresh()
	for e in session.entities:
		if e.player and e.player.team != team:
			var known := session.fog.knows(team, e)
			if e.visible != known:
				e.visible = known


## Whether the local team may see (select, hover, show on the minimap) this entity.
func shows(e: Entity) -> bool:
	return session == null or session.fog == null or session.fog.knows(team, e)


func _refresh() -> void:
	var fog := session.fog
	_version = fog.version
	var v: PackedByteArray = fog.visible.get(team, PackedByteArray())
	var x: PackedByteArray = fog.explored.get(team, PackedByteArray())
	if v.is_empty():
		return
	var data := PackedByteArray()
	data.resize(v.size())
	var lo := int(UNEXPLORED * 255.0)
	var mid := int(EXPLORED * 255.0)
	for i in v.size():
		data[i] = 255 if v[i] == 1 else (mid if x[i] == 1 else lo)
	image.set_data(fog.w, fog.h, false, Image.FORMAT_L8, data)
	texture.update(image)
