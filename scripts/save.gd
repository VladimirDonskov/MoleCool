extends Node
## Сохранение рекордов, коллекции открытий и настроек.

const PATH := "user://molecool_save.cfg"

var cfg := ConfigFile.new()


func _ready() -> void:
	cfg.load(PATH)


func best_score(diff: String) -> int:
	return cfg.get_value("records", diff, 0)


func submit_score(diff: String, score: int) -> bool:
	if score > best_score(diff):
		cfg.set_value("records", diff, score)
		_flush()
		return true
	return false


func discovered() -> Array:
	return cfg.get_value("collection", "ids", [])


## Добавляет открытие; возвращает true, если это новое.
func discover(name: String) -> bool:
	var ids: Array = discovered()
	if ids.has(name):
		return false
	ids.append(name)
	cfg.set_value("collection", "ids", ids)
	_flush()
	return true


func setting(key: String, def: Variant) -> Variant:
	return cfg.get_value("settings", key, def)


func set_setting(key: String, v: Variant) -> void:
	cfg.set_value("settings", key, v)
	_flush()


func _flush() -> void:
	cfg.save(PATH)
