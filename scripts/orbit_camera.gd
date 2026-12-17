class_name OrbitCamera
extends Node3D
## Орбитальная камера: вращение, зум, плавное следование за центром молекулы.

var yaw := 0.6
var pitch := -0.35
var distance := 9.0
var target := Vector3.ZERO
var auto_rotate := 0.0
var min_distance := 2.5
var max_distance := 60.0
## Сдвиг камеры вбок (доля дистанции): молекула смещается вправо на экране.
var lateral := 0.0
var _lateral := 0.0

var _yaw := 0.6
var _pitch := -0.35
var _distance := 9.0
var _target := Vector3.ZERO
var camera: Camera3D


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 50.0
	camera.near = 0.05
	camera.far = 400.0
	add_child(camera)
	camera.make_current()


func orbit(dx: float, dy: float) -> void:
	yaw -= dx * 0.008
	pitch = clamp(pitch - dy * 0.008, -1.45, 1.45)


func zoom(factor: float) -> void:
	distance = clamp(distance * factor, min_distance, max_distance)


func frame(center: Vector3, radius: float) -> void:
	target = center
	var want: float = clamp(radius * 2.6 + 2.0, 6.0, max_distance)
	if want > distance:
		distance = want


func _process(delta: float) -> void:
	yaw += auto_rotate * delta
	var k: float = 1.0 - exp(-delta * 10.0)
	_yaw = lerp(_yaw, yaw, k)
	_pitch = lerp(_pitch, pitch, k)
	_distance = lerp(_distance, distance, 1.0 - exp(-delta * 6.0))
	_target = _target.lerp(target, 1.0 - exp(-delta * 4.0))
	_lateral = lerp(_lateral, lateral, k * 0.5)
	var b := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	camera.global_transform = Transform3D(b, _target + b.z * _distance - b.x * _lateral * _distance)
