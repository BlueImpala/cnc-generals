class_name Harvester
extends RefCounted
## The Oil Truck's work loop, driven by its HARVEST order:
##   go to the oil field -> pump (harvest_time) -> drive to the nearest own Refinery -> unload
##   (unload_time, money is paid) -> back to the field. An empty field sends it to the nearest field with oil.
## Numbers come from rules.economy (truck_capacity, harvest_time, unload_time).

enum Step { TO_FIELD, PUMPING, TO_REFINERY, UNLOADING, WAITING }
const STEP_NAMES := {Step.TO_FIELD: "to field", Step.PUMPING: "pumping", Step.TO_REFINERY: "to refinery",
	Step.UNLOADING: "unloading", Step.WAITING: "waiting"}
const FIELD_REACH := 5.0       # pump when this close to the field centre
const DOCK_REACH := 2.5        # unload when this close to the refinery's dock point
const CROWD_SLACK := 5.0       # ...or this much further when other trucks block the way
const STALL_TIME := 1.0
const RETRY := 2.0             # seconds between looks for a refinery / field when there is none

var unit: Unit
var field: OilField
var refinery: Building
var step := Step.TO_FIELD
var cargo := 0
var trips := 0                 # loads delivered
var _timer := 0.0
var _dock_point := Vector3.ZERO
var _stall := 0.0


func _init(p_unit: Unit) -> void:
	unit = p_unit


const SAVE_FIELDS := ["field", "refinery", "step", "cargo", "trips", "_timer", "_dock_point", "_stall"]


func save_state(s: GameSession) -> Dictionary:
	return SaveCodec.pack(self, SAVE_FIELDS, s)


func load_state(d: Dictionary, s: GameSession) -> void:
	SaveCodec.unpack(self, d, SAVE_FIELDS, s)


func capacity() -> int:
	return int(GameData.rule("economy.truck_capacity", 100))


func step_name() -> String:
	return STEP_NAMES[step]


## Called when the truck is ordered to harvest at `pos` (an oil field, or anywhere near one).
func start(pos: Vector3) -> void:
	field = unit.session.oil_field_near(pos) if unit.session else null
	if field == null or field.is_empty():
		field = unit.session.best_oil_field_for(unit, pos) if unit.session else null
	if cargo >= capacity():
		_go_unload()
	else:
		_go_to_field()


func tick(delta: float) -> void:
	match step:
		Step.TO_FIELD:
			if field == null or field.is_empty():
				field = unit.session.best_oil_field_for(unit, unit.global_position)
				if field == null:
					_wait()
					return
				_go_to_field()
			var fd := _flat(unit.global_position, field.position)
			if fd <= FIELD_REACH or (fd <= FIELD_REACH + CROWD_SLACK and _stalled(delta)):
				unit._clear_path()
				step = Step.PUMPING
				_timer = float(GameData.rule("economy.harvest_time", 3.0))
			elif not unit.is_moving():
				_go_to_field()
		Step.PUMPING:
			_timer -= delta
			if _timer <= 0.0:
				cargo += field.take(capacity() - cargo) if field else 0
				if cargo > 0:
					_go_unload()
				else:
					step = Step.TO_FIELD      # field ran dry while we pumped
		Step.TO_REFINERY:
			if not _refinery_ok():
				_go_unload()
				return
			var dd := _flat(unit.global_position, _dock_point)
			if dd <= DOCK_REACH or refinery.surface_distance(unit.global_position) <= 1.5 \
					or (dd <= DOCK_REACH + CROWD_SLACK and _stalled(delta)):
				unit._clear_path()
				step = Step.UNLOADING
				_timer = float(GameData.rule("economy.unload_time", 1.5))
			elif not unit.is_moving():
				unit._move_to(_dock_point)
		Step.UNLOADING:
			if not _refinery_ok():
				_go_unload()
				return
			_timer -= delta
			if _timer <= 0.0:
				unit.player.earn(cargo)
				cargo = 0
				trips += 1
				_go_to_field()
		Step.WAITING:
			_timer -= delta
			if _timer <= 0.0:
				if cargo >= capacity() or (cargo > 0 and (field == null or field.is_empty())):
					_go_unload()
				else:
					field = field if field and not field.is_empty() else unit.session.best_oil_field_for(unit, unit.global_position)
					if field:
						_go_to_field()
					else:
						_wait()


func _go_to_field() -> void:
	if field == null:
		_wait()
		return
	step = Step.TO_FIELD
	_stall = 0.0
	unit._move_to(unit.session.reachable_point(unit.global_position, field.position))


func _go_unload() -> void:
	refinery = unit.session.nearest_building(unit.player, unit.global_position, "refinery")
	if refinery == null:
		_wait()
		return
	step = Step.TO_REFINERY
	_stall = 0.0
	_dock_point = refinery.approach_point("Dock", unit.global_position)
	unit._move_to(_dock_point)


## True after the truck has barely moved for STALL_TIME (blocked by other trucks).
func _stalled(delta: float) -> bool:
	if unit.current_speed < 0.6:
		_stall += delta
	else:
		_stall = 0.0
	return _stall >= STALL_TIME


func _wait() -> void:
	step = Step.WAITING
	_timer = RETRY
	unit._clear_path()


func _refinery_ok() -> bool:
	return is_instance_valid(refinery) and refinery.is_alive() and refinery.is_complete


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
