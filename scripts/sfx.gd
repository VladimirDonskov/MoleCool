extends Node
## Синтезированные звуки (без внешних файлов).

const RATE := 44100

var _streams := {}
var _players: Array = []
var enabled := true


func _ready() -> void:
	enabled = Save.setting("sound", true)
	_streams["pop"] = _make(func(t): return _tone(t, 620.0 + 900.0 * exp(-t * 30.0), 0.0) * exp(-t * 28.0), 0.12)
	_streams["bond"] = _make(func(t): return (_tone(t, 880.0, 0.0) * 0.6 + _tone(t, 1320.0, 0.0) * 0.4) * exp(-t * 22.0), 0.14)
	_streams["remove"] = _make(func(t): return _tone(t, 420.0 - 260.0 * t * 5.0, 0.0) * exp(-t * 16.0), 0.18)
	_streams["error"] = _make(func(t): return (_tone(t, 150.0, 0.0) + _tone(t, 158.0, 0.0)) * 0.5 * exp(-t * 6.0), 0.3)
	_streams["click"] = _make(func(t): return _tone(t, 1800.0, 0.0) * exp(-t * 90.0), 0.04)
	_streams["success"] = _make(func(t): return _arp(t, [523.25, 659.25, 783.99, 1046.5], 0.09), 0.75)
	_streams["discover"] = _make(func(t): return _arp(t, [659.25, 880.0, 1174.66], 0.08), 0.6)
	_streams["gameover"] = _make(func(t): return _arp(t, [392.0, 329.63, 261.63], 0.18), 0.9)
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.volume_db = -8.0
		add_child(p)
		_players.append(p)


func play(name: String, pitch: float = 1.0) -> void:
	if not enabled or not _streams.has(name):
		return
	for p in _players:
		if not p.playing:
			p.stream = _streams[name]
			p.pitch_scale = pitch
			p.play()
			return


func set_enabled(v: bool) -> void:
	enabled = v
	Save.set_setting("sound", v)


static func _tone(t: float, f: float, _ph: float) -> float:
	return sin(TAU * f * t)


static func _arp(t: float, notes: Array, step: float) -> float:
	var v := 0.0
	for i in notes.size():
		var st: float = t - i * step
		if st >= 0.0:
			var f: float = notes[i]
			v += (sin(TAU * f * st) + 0.3 * sin(TAU * f * 2.0 * st)) * exp(-st * 5.0) * 0.4
	return v


func _make(fn: Callable, length: float) -> AudioStreamWAV:
	var n := int(RATE * length)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var fade: float = min(1.0, (length - t) * 40.0)
		var v: float = clamp(float(fn.call(t)) * fade, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s
