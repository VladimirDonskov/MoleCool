extends Node3D
## Главный контроллер: сцена, ввод, режимы «Соревнование» и «Песочница», интерфейс.

enum Mode { MENU, GAME, SANDBOX }
enum Tool { ADD, BOND, DELETE }

const AUTHOR := "Cipochka"
const AUTHOR_URL := "https://t.me/CipochkaDev"
const VERSION := "1.1.0"

const DIFFS := {
	"novice":    {"title": "Новичок",   "desc": "Небольшие молекулы, формула указана. 150 секунд на задание.", "time": 150.0, "max_tier": 3, "show_formula": true},
	"chemist":   {"title": "Химик",     "desc": "Органика и неорганика средней сложности. 120 секунд.", "time": 120.0, "max_tier": 5, "show_formula": true},
	"professor": {"title": "Профессор", "desc": "Дано только название вещества, формулу нужно знать. 120 секунд.", "time": 120.0, "max_tier": 6, "show_formula": false},
}

var mode := Mode.MENU
var tool := Tool.ADD
var element := "C"

var mol: Molecule
var rig: OrbitCamera
var floor_mesh: MeshInstance3D
var floor_mat: ShaderMaterial
var burst: GPUParticles3D
var env: Environment
var key_light: DirectionalLight3D

var ui_root: Control
var screen: Control
var toast_panel: PanelContainer
var toast_label: Label
var _toast_tween: Tween
var overlay: Control

# HUD
var hud_formula: Label
var hud_mass: Label
var hud_status: Label
var hud_names: Label
var hud_target_name: Label
var hud_target_formula: Label
var hud_target_meta: Label
var hud_timer: ProgressBar
var hud_timer_label: Label
var hud_score: Label
var hud_mult: Label
var hud_lives: Label
var hud_collection: Label
var hud_elem_info: Label
var element_buttons := {}
var tool_buttons := {}

var undo_stack: Array = []

# Соревнование
var diff_key := "novice"
var target: Dictionary = {}
var score := 0
var lives := 3
var round_index := 0
var streak := 0
var solved := 0
var time_left := 0.0
var round_done := false
var paused := false
var hint_used := false
var used_ids: Array = []

# Песочница
var sandbox_target: Dictionary = {}
var _last_identified := ""

# Ввод
var _press_pos := Vector2.ZERO
var _pressing := false
var _moved := false
var _press_atom: Molecule.Atom = null
var _dragging_atom: Molecule.Atom = null
var _drag_plane_point := Vector3.ZERO
var _touches := {}
var _pinch_dist := 0.0
var _multi := false
var _orbit_button := false


func _ready() -> void:
	MoleculeDB.ensure()
	_setup_world()
	_setup_ui()
	show_menu()
	var shot := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot = arg.substr(7)
	if shot != "":
		_debug_shot(shot)
	else:
		_show_intro()


# ================================================================= МИР

func _setup_world() -> void:
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.028, 0.032, 0.04)
	sm.sky_horizon_color = Color(0.075, 0.085, 0.1)
	sm.ground_horizon_color = Color(0.06, 0.065, 0.075)
	sm.ground_bottom_color = Color(0.015, 0.017, 0.02)
	sm.sun_angle_max = 30.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 2.2
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = _forward_plus()
	env.ssao_radius = 0.8
	env.ssao_intensity = 1.4
	env.fog_enabled = true
	env.fog_light_color = Color(0.045, 0.05, 0.06)
	env.fog_density = 0.008
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	key_light = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-52, -38, 0)
	key_light.light_energy = 1.45
	key_light.light_color = Color(1.0, 0.98, 0.95)
	key_light.shadow_enabled = true
	key_light.shadow_blur = 1.5
	key_light.directional_shadow_max_distance = 60.0
	add_child(key_light)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 150, 0)
	rim.light_energy = 0.7
	rim.light_color = Color(0.75, 0.85, 1.0)
	add_child(rim)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(30, 60, 0)
	fill.light_energy = 0.3
	add_child(fill)

	rig = OrbitCamera.new()
	add_child(rig)

	mol = Molecule.new()
	add_child(mol)
	mol.camera = rig.camera
	mol.changed.connect(_on_molecule_changed)

	floor_mesh = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(70, 70)
	floor_mesh.mesh = pm
	floor_mat = ShaderMaterial.new()
	floor_mat.shader = load("res://scripts/floor.gdshader")
	floor_mat.set_shader_parameter("pulse", 0.0)
	floor_mesh.material_override = floor_mat
	floor_mesh.position = Vector3(0, -4, 0)
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mesh)

	add_child(_make_dust())
	burst = _make_burst()
	add_child(burst)


func _forward_plus() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


func _make_dust() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 12.0
	p.preprocess = 12.0
	p.visibility_aabb = AABB(Vector3(-30, -15, -30), Vector3(60, 30, 60))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22, 10, 22)
	pm.gravity = Vector3(0, 0.03, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.03
	pm.initial_velocity_max = 0.15
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0))
	grad.set_color(1, Color(1, 1, 1, 0))
	grad.add_point(0.5, Color(0.8, 0.85, 0.9, 0.18))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.04, 0.04)
	q.material = _particle_material()
	p.draw_pass_1 = q
	return p


func _make_burst() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 120
	p.lifetime = 1.4
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.0
	pm.spread = 180.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 7.0
	pm.damping_min = 3.0
	pm.damping_max = 6.0
	pm.gravity = Vector3(0, -1.0, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	var grad := Gradient.new()
	grad.set_color(0, Color(0.85, 1.0, 0.96, 0.9))
	grad.set_color(1, Color(0.31, 0.75, 0.68, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.1, 0.1)
	q.material = _particle_material()
	p.draw_pass_1 = q
	return p


func _particle_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	m.albedo_texture = t
	return m


func _process(delta: float) -> void:
	if not mol.atoms.is_empty():
		var c := mol.centroid()
		rig.target = rig.target.lerp(c, 1.0 - exp(-delta * 2.0))
		var low := INF
		for a in mol.atoms:
			low = min(low, a.pos.y - 0.6)
		var fy: float = min(low - 1.2, c.y - 3.0)
		floor_mesh.position = floor_mesh.position.lerp(Vector3(c.x, fy, c.z), 1.0 - exp(-delta * 2.0))
	var pulse: float = floor_mat.get_shader_parameter("pulse")
	if pulse > 0.0:
		floor_mat.set_shader_parameter("pulse", max(0.0, pulse - delta * 1.2))

	if mode == Mode.GAME and not paused and overlay == null and not round_done and not target.is_empty():
		time_left -= delta
		_update_timer()
		if time_left <= 0.0:
			_on_timeout()


# ================================================================= ЗАСТАВКА

func _show_intro() -> void:
	var tex: Texture2D = load("res://assets/splash.png")
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color("0b0710")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var img := TextureRect.new()
	img.texture = tex
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(img)
	var done := func():
		if is_instance_valid(layer):
			var tw := create_tween()
			tw.tween_property(bg, "modulate:a", 0.0, 0.45)
			tw.tween_callback(layer.queue_free)
	bg.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			done.call())
	get_tree().create_timer(1.1).timeout.connect(done)


# ================================================================= UI БАЗА

func _setup_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.theme = UIKit.make_theme()
	layer.add_child(ui_root)

	var top := CanvasLayer.new()
	top.layer = 5
	add_child(top)
	toast_panel = PanelContainer.new()
	toast_panel.theme = ui_root.theme
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label = UIKit.label("", 18, UIKit.TEXT, UIKit.sans_semi)
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.custom_minimum_size.x = 420
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	toast_panel.add_child(toast_label)
	top.add_child(toast_panel)
	toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_panel.offset_left = -240
	toast_panel.offset_right = 240
	toast_panel.offset_top = 16
	toast_panel.offset_bottom = 16
	toast_panel.modulate.a = 0.0

	_apply_quality()
	mol.set_labels(Save.setting("labels", true))


func _clear_screen() -> void:
	if screen:
		screen.queue_free()
	if overlay:
		overlay.queue_free()
		overlay = null
	screen = Control.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(screen)
	element_buttons.clear()
	tool_buttons.clear()
	hud_formula = null
	hud_names = null
	hud_collection = null


func toast(text: String, color: Color = UIKit.ACCENT, dur: float = 1.6) -> void:
	toast_label.text = text
	var sb := UIKit.box(Color(UIKit.SURFACE, 0.97), UIKit.LINE, 4)
	sb.border_color = color
	sb.border_width_left = 4
	sb.content_margin_left = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	toast_panel.add_theme_stylebox_override("panel", sb)
	if _toast_tween:
		_toast_tween.kill()
	toast_panel.modulate.a = 0.0
	toast_panel.position.y = 6
	_toast_tween = create_tween().set_parallel(true)
	_toast_tween.tween_property(toast_panel, "modulate:a", 1.0, 0.15)
	_toast_tween.tween_property(toast_panel, "position:y", 16.0, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_toast_tween.chain().tween_interval(dur)
	_toast_tween.chain().tween_property(toast_panel, "modulate:a", 0.0, 0.3)


func _anchor(c: Control, preset: int, margin: Vector2 = Vector2(16, 16)) -> void:
	c.set_anchors_preset(preset)
	var right := preset == Control.PRESET_TOP_RIGHT or preset == Control.PRESET_BOTTOM_RIGHT or preset == Control.PRESET_CENTER_RIGHT
	var bottom := preset == Control.PRESET_BOTTOM_LEFT or preset == Control.PRESET_BOTTOM_RIGHT
	var vcenter := preset == Control.PRESET_CENTER_RIGHT or preset == Control.PRESET_CENTER_LEFT
	var x := -margin.x if right else margin.x
	var y := -margin.y if bottom else (0.0 if vcenter else margin.y)
	c.offset_left = x
	c.offset_right = x
	c.offset_top = y
	c.offset_bottom = y
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_END
	if vcenter:
		c.grow_vertical = Control.GROW_DIRECTION_BOTH
	else:
		c.grow_vertical = Control.GROW_DIRECTION_BEGIN if bottom else Control.GROW_DIRECTION_END


func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _fade_in(c: Control) -> void:
	c.modulate.a = 0.0
	create_tween().tween_property(c, "modulate:a", 1.0, 0.25)


func _author_link(size: int = 16) -> HBoxContainer:
	var row := UIKit.hbox(8)
	row.add_child(UIKit.label("© 2026 " + AUTHOR, size, UIKit.FAINT))
	row.add_child(UIKit.label("·", size, UIKit.FAINT))
	var link := LinkButton.new()
	link.text = "t.me/CipochkaDev"
	link.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	link.add_theme_font_size_override("font_size", size)
	link.add_theme_font_override("font", UIKit.mono)
	link.add_theme_color_override("font_color", UIKit.MUTED)
	link.add_theme_color_override("font_hover_color", UIKit.BRAND)
	link.pressed.connect(func(): OS.shell_open(AUTHOR_URL))
	row.add_child(link)
	return row


# ================================================================= МЕНЮ

func show_menu() -> void:
	mode = Mode.MENU
	paused = false
	_clear_screen()
	mol.clear()
	undo_stack.clear()
	rig.auto_rotate = 0.2
	rig.distance = 10.0
	rig.pitch = -0.3
	rig.lateral = 0.26
	var demo := _build_demo()

	var col := UIKit.vbox(10)
	col.custom_minimum_size = Vector2(400, 0)
	screen.add_child(col)
	_anchor(col, Control.PRESET_CENTER_LEFT, Vector2(72, 0))

	col.add_child(UIKit.caps("Конструктор молекул", UIKit.ACCENT, 14))
	col.add_child(UIKit.title("MoleCool", 68))
	var sub := UIKit.label("%d веществ · %d элементов · геометрия по VSEPR" % [MoleculeDB.entries.size(), Elements.PALETTE.size()], 17, UIKit.MUTED, UIKit.mono)
	col.add_child(sub)
	col.add_child(_spacer(26))
	var b1 := UIKit.primary_button("Соревнование", show_diff_select)
	col.add_child(b1)
	col.add_child(UIKit.button("Песочница", start_sandbox, 21, 58))
	col.add_child(_spacer(10))
	col.add_child(UIKit.ghost_button("Как играть", show_help))
	col.add_child(UIKit.ghost_button("Настройки", show_settings))
	col.add_child(UIKit.ghost_button("Об игре", show_about))
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		col.add_child(UIKit.ghost_button("Выход", func(): get_tree().quit()))
	_fade_in(col)

	var stats := UIKit.hbox(28)
	stats.add_child(_stat("Коллекция", "%d / %d" % [_discovered_count(), MoleculeDB.entries.size()]))
	stats.add_child(_stat("Рекорд", str(_best_any())))
	screen.add_child(stats)
	_anchor(stats, Control.PRESET_TOP_RIGHT, Vector2(40, 32))

	var foot := _author_link()
	screen.add_child(foot)
	_anchor(foot, Control.PRESET_BOTTOM_LEFT, Vector2(72, 28))

	# Подпись к молекуле на экране
	var cap := UIKit.vbox(2)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.add_child(UIKit.caps("На экране", UIKit.FAINT, 12))
	cap.add_child(UIKit.title(demo["name"], 22))
	var fl := UIKit.formula(MoleculeDB.pretty(demo["formula"]), 20, UIKit.ACCENT)
	cap.add_child(fl)
	cap.add_child(UIKit.label("M = %.2f г/моль" % Elements.molar_mass(MoleculeDB.parse(demo["formula"])), 15, UIKit.MUTED, UIKit.mono))
	screen.add_child(cap)
	_anchor(cap, Control.PRESET_BOTTOM_RIGHT, Vector2(40, 28))


func _stat(name: String, value: String) -> VBoxContainer:
	var v := UIKit.vbox(0)
	v.add_child(UIKit.caps(name, UIKit.FAINT, 12))
	var l := UIKit.label(value, 24, UIKit.TEXT, UIKit.mono_medium)
	v.add_child(l)
	return v


func _best_any() -> int:
	var b := 0
	for k in DIFFS:
		b = max(b, Save.best_score(k))
	return b


func _discovered_count() -> int:
	var dset: Array = Save.discovered()
	var n := 0
	var seen := {}
	for e in MoleculeDB.entries:
		if dset.has(e["name"]) and not seen.has(e["name"]):
			seen[e["name"]] = true
			n += 1
	return n


## Строит демонстрационную молекулу; возвращает её название и формулу.
func _build_demo() -> Dictionary:
	var kinds := ["benzene", "ethanol", "acetic", "glycine", "phenol"]
	var kind: String = kinds.pick_random()
	var prev_sfx := Sfx.enabled
	Sfx.enabled = false
	var info := {}
	match kind:
		"benzene", "phenol":
			var ring: Array = [mol.place_free("C", Vector3.ZERO)]
			for i in 5:
				ring.append(mol.attach(ring.back(), "C"))
			mol.cycle_bond(ring[5], ring[0])
			for i in [0, 2, 4]:
				mol.cycle_bond(ring[i], ring[i + 1])
			if kind == "phenol":
				mol.attach(ring[1], "O")
				info = {"name": "Фенол", "formula": "C6H5OH"}
			else:
				info = {"name": "Бензол", "formula": "C6H6"}
			mol.fill_hydrogens()
		"ethanol":
			var c1 := mol.place_free("C", Vector3.ZERO)
			var c2 := mol.attach(c1, "C")
			mol.attach(c2, "O")
			mol.fill_hydrogens()
			info = {"name": "Этанол", "formula": "C2H5OH"}
		"acetic":
			var c1 := mol.place_free("C", Vector3.ZERO)
			var c2 := mol.attach(c1, "C")
			var o1 := mol.attach(c2, "O")
			mol.cycle_bond(c2, o1)
			mol.attach(c2, "O")
			mol.fill_hydrogens()
			info = {"name": "Уксусная кислота", "formula": "CH3COOH"}
		"glycine":
			var n := mol.place_free("N", Vector3.ZERO)
			var c1 := mol.attach(n, "C")
			var c2 := mol.attach(c1, "C")
			var o1 := mol.attach(c2, "O")
			mol.cycle_bond(c2, o1)
			mol.attach(c2, "O")
			mol.fill_hydrogens()
			info = {"name": "Глицин", "formula": "NH2CH2COOH"}
	Sfx.enabled = prev_sfx
	undo_stack.clear()
	return info


# ================================================================= ОВЕРЛЕИ

func _overlay_base(title: String, width: float = 720.0) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.03, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(center)
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(min(width, ui_root.size.x - 40.0), 0)
	center.add_child(p)
	var v := UIKit.vbox(12)
	p.add_child(v)
	var head := UIKit.hbox()
	var t := UIKit.title(title, 28)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close := UIKit.button("Закрыть", _close_overlay, 17, 42)
	head.add_child(close)
	v.add_child(head)
	v.add_child(UIKit.hline())
	var body := UIKit.vbox(10)
	v.add_child(body)
	dim.set_meta("body", body)
	dim.set_meta("panel", p)
	_fade_in(dim)
	return dim


func _close_overlay() -> void:
	if overlay:
		overlay.queue_free()
		overlay = null
		if mode == Mode.GAME:
			if lives <= 0:
				show_menu()
			else:
				paused = false


func _text_overlay(title: String, lines: Array) -> void:
	_close_overlay()
	overlay = _overlay_base(title)
	var body: VBoxContainer = overlay.get_meta("body")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, min(470.0, ui_root.size.y - 190.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var v := UIKit.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	for line in lines:
		var l: Label
		if line.begins_with("# "):
			v.add_child(_spacer(4))
			l = UIKit.caps(line.substr(2), UIKit.ACCENT, 13)
		else:
			l = UIKit.label(line, 18, UIKit.TEXT)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(l)


func show_help() -> void:
	_text_overlay("Как играть", [
		"# Сборка",
		"Выберите элемент на нижней панели и коснитесь пустого места, чтобы поставить первый атом.",
		"Инструмент «Атом»: касание существующего атома присоединяет к нему выбранный элемент одинарной связью.",
		"Инструмент «Связь»: коснитесь двух атомов. Повторное касание повышает порядок связи (одинарная → двойная → тройная), следующее удаляет её.",
		"Инструмент «Удалить»: касание убирает атом вместе с его связями.",
		"Кнопка «+H» насыщает все свободные валентности атомами водорода.",
		"# Камера",
		"Перетаскивание по пустому месту вращает сцену, колесо мыши или щипок меняют масштаб. Атомы можно перетаскивать.",
		"# Проверка",
		"Структура засчитывается, если совпадает брутто-формула, все атомы связаны в одну частицу, валентности допустимы и число циклов совпадает с целью. Изомеры засчитываются.",
		"Геометрия строится автоматически по модели отталкивания электронных пар (VSEPR), с учётом неподелённых пар.",
		"# Режимы",
		"Соревнование: соберите выпавшее вещество до конца отсчёта. Пропуск или истёкшее время стоят одной попытки, серия правильных ответов увеличивает множитель очков.",
		"Песочница: свободная сборка. Распознанные вещества пополняют коллекцию, цель можно выбрать в справочнике.",
		"# Клавиатура",
		"H C N O S P F B I — элементы · 1 / 2 / 3 — инструменты · Пробел — +H · Enter — проверить · Ctrl+Z — отмена · Esc — пауза",
	])


func show_about() -> void:
	_close_overlay()
	overlay = _overlay_base("Об игре", 640.0)
	var body: VBoxContainer = overlay.get_meta("body")
	var head := UIKit.hbox(16)
	var icon := TextureRect.new()
	icon.texture = load("res://assets/icon.png")
	icon.custom_minimum_size = Vector2(84, 84)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(icon)
	var hv := UIKit.vbox(2)
	hv.add_child(UIKit.title("MoleCool", 30))
	hv.add_child(UIKit.label("Версия " + VERSION, 15, UIKit.MUTED, UIKit.mono))
	head.add_child(hv)
	body.add_child(head)
	body.add_child(_spacer(4))
	body.add_child(UIKit.caps("Разработка", UIKit.FAINT, 12))
	body.add_child(UIKit.title(AUTHOR, 24))
	var tg := UIKit.button("Telegram: t.me/CipochkaDev", func(): OS.shell_open(AUTHOR_URL), 18, 48)
	tg.add_theme_stylebox_override("normal", UIKit.box(UIKit.SURFACE_2, UIKit.BRAND))
	tg.add_theme_stylebox_override("hover", UIKit.box(UIKit.SURFACE_3, UIKit.BRAND))
	body.add_child(tg)
	body.add_child(_spacer(4))
	var info := UIKit.label("Атомные массы — по данным ИЮПАК. Цвета атомов — схема CPK. Шрифты Source Sans Pro, Noto Serif и JetBrains Mono распространяются по лицензии SIL Open Font License.", 15, UIKit.MUTED)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(info)


func show_settings() -> void:
	_close_overlay()
	overlay = _overlay_base("Настройки", 560.0)
	var body: VBoxContainer = overlay.get_meta("body")
	body.add_child(_toggle("Звук", Sfx.enabled, func(v): Sfx.set_enabled(v)))
	body.add_child(_toggle("Подписи атомов", Save.setting("labels", true), func(v):
		Save.set_setting("labels", v)
		mol.set_labels(v)))
	body.add_child(_toggle("Расширенная графика (тени, SSAO)", Save.setting("hq", not OS.has_feature("mobile")), func(v):
		Save.set_setting("hq", v)
		_apply_quality()))


func _toggle(text: String, on: bool, cb: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.add_theme_font_size_override("font_size", 19)
	c.toggled.connect(func(v): cb.call(v))
	return c


func _apply_quality() -> void:
	var hq: bool = Save.setting("hq", not OS.has_feature("mobile"))
	env.ssao_enabled = hq and _forward_plus()
	key_light.shadow_enabled = hq


func show_diff_select() -> void:
	_close_overlay()
	overlay = _overlay_base("Соревнование", 680.0)
	var body: VBoxContainer = overlay.get_meta("body")
	body.add_child(UIKit.caps("Выберите уровень", UIKit.FAINT, 12))
	var i := 0
	for k in DIFFS:
		var d: Dictionary = DIFFS[k]
		var row := Button.new()
		row.focus_mode = Control.FOCUS_NONE
		row.custom_minimum_size = Vector2(0, 86)
		row.pressed.connect(func():
			Sfx.play("click")
			start_game(k))
		var hb := UIKit.hbox(18)
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 18
		hb.offset_right = -18
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(hb)
		var idx := UIKit.label("0%d" % (i + 1), 26, UIKit.ACCENT, UIKit.mono_medium)
		idx.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(idx)
		var tv := UIKit.vbox(2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(UIKit.label(d["title"], 22, UIKit.TEXT, UIKit.sans_bold))
		var dl := UIKit.label(d["desc"], 16, UIKit.MUTED)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tv.add_child(dl)
		hb.add_child(tv)
		var rec := UIKit.vbox(0)
		rec.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rc := UIKit.caps("Рекорд", UIKit.FAINT, 11)
		rc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rec.add_child(rc)
		var rv := UIKit.label(str(Save.best_score(k)), 22, UIKit.TEXT, UIKit.mono_medium)
		rv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rec.add_child(rv)
		hb.add_child(rec)
		body.add_child(row)
		i += 1


# ================================================================= ОБЩИЙ HUD СБОРКИ

func _build_build_hud(is_game: bool) -> void:
	var bottom := UIKit.panel()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 12
	bottom.offset_right = -12
	bottom.offset_bottom = -10
	bottom.offset_top = -90
	var bsb := UIKit.panel_box()
	bsb.content_margin_top = 10
	bsb.content_margin_bottom = 10
	bsb.content_margin_left = 12
	bsb.content_margin_right = 12
	bottom.add_theme_stylebox_override("panel", bsb)
	screen.add_child(bottom)
	var row := UIKit.hbox(12)
	bottom.add_child(row)
	var tools := UIKit.hbox(0)
	row.add_child(tools)
	var defs := [[Tool.ADD, "Атом"], [Tool.BOND, "Связь"], [Tool.DELETE, "Удалить"]]
	for i in defs.size():
		var t: Array = defs[i]
		var tb := UIKit.tool_button(t[1], func(): set_tool(t[0]))
		_segment_style(tb, i, defs.size())
		tools.add_child(tb)
		tool_buttons[t[0]] = tb
	row.add_child(VSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.custom_minimum_size = Vector2(0, 60)
	row.add_child(scroll)
	var pal := UIKit.hbox(6)
	scroll.add_child(pal)
	var list: Array = Elements.PALETTE
	if is_game and not target.is_empty():
		list = _palette_for_target()
	for sym in list:
		var eb := UIKit.element_tile(sym, select_element)
		pal.add_child(eb)
		element_buttons[sym] = eb

	# Показания над палитрой
	var info := UIKit.vbox(2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(info)
	_anchor(info, Control.PRESET_BOTTOM_LEFT, Vector2(26, 104))
	hud_elem_info = UIKit.label("", 15, UIKit.MUTED, UIKit.mono)
	info.add_child(hud_elem_info)
	info.add_child(_spacer(2))
	info.add_child(UIKit.caps("Состав", UIKit.FAINT, 12))
	hud_formula = UIKit.formula("—", 32)
	hud_formula.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	hud_formula.add_theme_constant_override("outline_size", 6)
	info.add_child(hud_formula)
	hud_mass = UIKit.label("", 15, UIKit.MUTED, UIKit.mono)
	info.add_child(hud_mass)
	hud_status = UIKit.label("", 16, UIKit.MUTED, UIKit.sans_semi)
	info.add_child(hud_status)

	set_tool(Tool.ADD)
	if not element_buttons.has(element):
		element = element_buttons.keys()[0] if not element_buttons.is_empty() else "C"
	select_element(element)


func _segment_style(b: Button, i: int, n: int) -> void:
	var styles := {
		"normal": UIKit.box(UIKit.SURFACE_2, UIKit.LINE),
		"hover": UIKit.box(UIKit.SURFACE_3, UIKit.LINE_STRONG),
		"pressed": UIKit.box(Color("17332f"), UIKit.ACCENT),
		"hover_pressed": UIKit.box(Color("1b3b36"), UIKit.ACCENT),
	}
	b.add_theme_color_override("font_pressed_color", UIKit.ACCENT.lightened(0.35))
	b.add_theme_color_override("font_hover_pressed_color", UIKit.ACCENT.lightened(0.35))
	for st in styles:
		var base: StyleBoxFlat = styles[st]
		base.corner_radius_top_left = 4 if i == 0 else 0
		base.corner_radius_bottom_left = 4 if i == 0 else 0
		base.corner_radius_top_right = 4 if i == n - 1 else 0
		base.corner_radius_bottom_right = 4 if i == n - 1 else 0
		if i > 0:
			base.border_width_left = 0
		b.add_theme_stylebox_override(st, base)


func _palette_for_target() -> Array:
	var need: Array = target["counts"].keys()
	var out: Array = []
	for s in Elements.PALETTE:
		if need.has(s):
			out.append(s)
	for s in ["H", "C", "N", "O", "Cl", "S"]:
		if not out.has(s) and out.size() < 7:
			out.append(s)
	return out


func _side_buttons(defs: Array) -> VBoxContainer:
	var side := UIKit.vbox(6)
	screen.add_child(side)
	_anchor(side, Control.PRESET_CENTER_RIGHT, Vector2(14, 0))
	for d in defs:
		var b := UIKit.button(d[0], d[1], 17, 48, d[2] if d.size() > 2 else "")
		b.custom_minimum_size.x = 176
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if d.size() > 3 and d[3]:
			b.add_theme_stylebox_override("normal", UIKit.box(Color("16302d"), UIKit.ACCENT))
			b.add_theme_stylebox_override("hover", UIKit.box(Color("1c3c38"), UIKit.ACCENT))
		side.add_child(b)
	return side


func set_tool(t: int) -> void:
	tool = t
	for k in tool_buttons:
		tool_buttons[k].button_pressed = (k == t)
	if t != Tool.BOND:
		mol.selected = null


func select_element(sym: String) -> void:
	element = sym
	for k in element_buttons:
		UIKit.set_tile_selected(element_buttons[k], k, k == sym)
	if hud_elem_info:
		hud_elem_info.text = "%s · %s · Ar %.3f · вал. %s" % [sym, Elements.DATA[sym]["name"], Elements.MASS[sym],
			"/".join(Elements.valences(sym).map(func(v): return str(v)))]
	if tool == Tool.DELETE:
		set_tool(Tool.ADD)


func _push_undo() -> void:
	undo_stack.append(mol.snapshot())
	if undo_stack.size() > 80:
		undo_stack.pop_front()


func do_undo() -> void:
	if undo_stack.is_empty():
		toast("Нечего отменять", UIKit.FAINT, 0.8)
		return
	mol.restore(undo_stack.pop_back())
	Sfx.play("remove", 1.3)


func do_clear() -> void:
	if mol.atoms.is_empty():
		return
	_push_undo()
	mol.clear()
	Sfx.play("remove", 0.8)


func do_fill_h() -> void:
	if mol.atoms.is_empty():
		toast("Сначала поставьте атом", UIKit.FAINT, 0.9)
		return
	_push_undo()
	var n := mol.fill_hydrogens()
	if n == 0:
		undo_stack.pop_back()
		toast("Свободных валентностей нет", UIKit.FAINT, 0.9)
	else:
		Sfx.play("pop", 1.2)


func _update_formula_hud() -> void:
	if not hud_formula:
		return
	if mol.atoms.is_empty():
		hud_formula.text = "—"
		hud_mass.text = ""
		hud_status.text = "Коснитесь пустого места, чтобы поставить атом"
		hud_status.add_theme_color_override("font_color", UIKit.MUTED)
		return
	hud_formula.text = MoleculeDB.pretty(mol.formula_key())
	hud_mass.text = "M = %.2f г/моль · атомов %d" % [Elements.molar_mass(mol.counts()), mol.atoms.size()]
	var bad := mol.bad_valence_atoms().size()
	var comp := mol.components()
	if comp > 1:
		hud_status.text = "Фрагментов: %d — соедините их связью" % comp
		hud_status.add_theme_color_override("font_color", UIKit.WARN)
	elif bad > 0:
		hud_status.text = "Незакрытых валентностей: %d" % bad
		hud_status.add_theme_color_override("font_color", UIKit.WARN)
	else:
		var r := mol.ring_count()
		hud_status.text = "Структура завершена" + (" · циклов %d" % r if r > 0 else "")
		hud_status.add_theme_color_override("font_color", UIKit.GOOD)


func _on_molecule_changed() -> void:
	_update_formula_hud()
	if not mol.atoms.is_empty():
		rig.frame(rig.target, mol.radius())
	if mode == Mode.GAME:
		_check_game()
	elif mode == Mode.SANDBOX:
		_check_sandbox()


# ================================================================= СОРЕВНОВАНИЕ

func start_game(dk: String) -> void:
	diff_key = dk
	mode = Mode.GAME
	score = 0
	lives = 3
	round_index = 0
	streak = 0
	solved = 0
	used_ids.clear()
	paused = false
	rig.auto_rotate = 0.0
	rig.lateral = 0.0
	_next_round()


func _next_round() -> void:
	var d: Dictionary = DIFFS[diff_key]
	var tier: int = min(int(d["max_tier"]), 1 + round_index / 3)
	var min_tier: int = max(1, tier - 1)
	if diff_key == "professor":
		min_tier = max(min_tier, 2)
		tier = max(tier, 2)
	target = MoleculeDB.pick_random(tier, min_tier, used_ids)
	used_ids.append(target["id"])
	round_index += 1
	time_left = float(d["time"])
	round_done = false
	hint_used = false
	mol.clear()
	undo_stack.clear()
	rig.distance = 9.0
	_build_game_hud()
	_update_formula_hud()


func _build_game_hud() -> void:
	_clear_screen()
	var d: Dictionary = DIFFS[diff_key]
	var card := UIKit.panel()
	card.custom_minimum_size = Vector2(380, 0)
	screen.add_child(card)
	_anchor(card, Control.PRESET_TOP_LEFT, Vector2(14, 12))
	var v := UIKit.vbox(3)
	card.add_child(v)
	var head := UIKit.hbox(8)
	var hl := UIKit.caps("Задание %02d · %s" % [round_index, d["title"]], UIKit.ACCENT, 12)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hl)
	head.add_child(UIKit.label(UIKit.dots(target["tier"]), 12, UIKit.FAINT, UIKit.mono))
	v.add_child(head)
	hud_target_name = UIKit.title(target["name"], 24)
	hud_target_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud_target_name.custom_minimum_size.x = 344
	v.add_child(hud_target_name)
	hud_target_formula = UIKit.formula(MoleculeDB.pretty(target["formula"]) if d["show_formula"] else "? ? ?", 34, UIKit.ACCENT)
	v.add_child(hud_target_formula)
	hud_target_meta = UIKit.label(_target_meta(d["show_formula"]), 14, UIKit.MUTED, UIKit.mono)
	v.add_child(hud_target_meta)
	v.add_child(_spacer(4))
	var trow := UIKit.hbox(12)
	hud_timer = ProgressBar.new()
	hud_timer.show_percentage = false
	hud_timer.max_value = d["time"]
	hud_timer.custom_minimum_size = Vector2(270, 4)
	hud_timer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_timer.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hud_timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trow.add_child(hud_timer)
	hud_timer_label = UIKit.label("", 18, UIKit.TEXT, UIKit.mono_medium)
	trow.add_child(hud_timer_label)
	v.add_child(trow)

	var top := UIKit.hbox(8)
	screen.add_child(top)
	var sp := UIKit.panel()
	var sh := UIKit.hbox(22)
	sp.add_child(sh)
	var sv := UIKit.vbox(0)
	sv.add_child(UIKit.caps("Счёт", UIKit.FAINT, 11))
	hud_score = UIKit.label("", 26, UIKit.TEXT, UIKit.mono_medium)
	sv.add_child(hud_score)
	sh.add_child(sv)
	var mv := UIKit.vbox(0)
	mv.add_child(UIKit.caps("Серия", UIKit.FAINT, 11))
	hud_mult = UIKit.label("", 26, UIKit.ACCENT, UIKit.mono_medium)
	mv.add_child(hud_mult)
	sh.add_child(mv)
	var lv := UIKit.vbox(0)
	lv.add_child(UIKit.caps("Попытки", UIKit.FAINT, 11))
	hud_lives = UIKit.label("", 22, UIKit.TEXT, UIKit.mono)
	lv.add_child(hud_lives)
	sh.add_child(lv)
	top.add_child(sp)
	var pause_b := UIKit.button("Пауза", show_pause, 17, 70)
	pause_b.custom_minimum_size.x = 86
	top.add_child(pause_b)
	_anchor(top, Control.PRESET_TOP_RIGHT, Vector2(14, 12))
	_update_score_hud()

	_side_buttons([
		["Проверить", check_answer, "Enter", true],
		["Подсказка", use_hint, ""],
		["+H  водород", do_fill_h, "Space"],
		["Отменить", do_undo, "Ctrl Z"],
		["Очистить", do_clear, ""],
		["Пропустить", skip_round, ""],
	])
	_build_build_hud(true)
	_update_timer()


func _target_meta(show: bool) -> String:
	var parts: Array = [target["cat"]]
	if show:
		parts.append("M %.2f" % Elements.molar_mass(target["counts"]))
	if target["rings"] > 0:
		parts.append("циклов %d" % target["rings"])
	return " · ".join(parts)


func _update_score_hud() -> void:
	if hud_score:
		hud_score.text = "%d" % score
		hud_mult.text = "×%.1f" % (1.0 + streak * 0.1)
		var s := ""
		for i in 3:
			s += "■ " if i < lives else "□ "
		hud_lives.text = s.strip_edges()
		hud_lives.add_theme_color_override("font_color", UIKit.TEXT if lives > 1 else UIKit.BAD)


func _update_timer() -> void:
	if not hud_timer:
		return
	hud_timer.value = time_left
	var t: int = int(ceil(max(0.0, time_left)))
	hud_timer_label.text = "%d:%02d" % [t / 60, t % 60]
	var low := time_left < 15.0
	if not hud_timer.has_meta("low") or hud_timer.get_meta("low") != low:
		hud_timer.set_meta("low", low)
		hud_timer.add_theme_stylebox_override("fill", UIKit.flat(UIKit.BAD if low else UIKit.ACCENT, 0))
		hud_timer_label.add_theme_color_override("font_color", UIKit.BAD if low else UIKit.TEXT)


func _check_game() -> void:
	if round_done or target.is_empty():
		return
	if mol.matches(target):
		_round_success()


func check_answer() -> void:
	if round_done:
		return
	if mol.matches(target):
		_round_success()
		return
	var msgs := mol.diagnose(target)
	if msgs.is_empty():
		msgs = ["Структура не совпадает с целью"]
	Sfx.play("error")
	toast("\n".join(msgs.slice(0, 3)), UIKit.WARN, 2.4)


func use_hint() -> void:
	if round_done:
		return
	var d: Dictionary = DIFFS[diff_key]
	hint_used = true
	if not d["show_formula"] and hud_target_formula.text == "? ? ?":
		hud_target_formula.text = MoleculeDB.pretty(target["formula"])
		hud_target_meta.text = _target_meta(true)
		toast("Формула открыта. Очки за задание уменьшены вдвое.", UIKit.WARN)
		return
	toast(_hint_text(), UIKit.ACCENT, 3.0)


func _hint_text() -> String:
	var c: Dictionary = target["counts"]
	var organic := c.has("C") and c.has("H")
	var simple := true
	for s in c:
		if not ["C", "H", "N", "O", "F", "Cl", "Br", "I"].has(s):
			simple = false
	if organic and simple:
		var dbe := 1.0
		for s in c:
			dbe += c[s] * (Elements.valences(s)[0] - 2) / 2.0
		var r: int = target["rings"]
		var t := "Степень ненасыщенности: %d." % int(dbe)
		if r >= 0:
			t += " Циклов: %d, π-связей: %d." % [r, max(0, int(dbe) - r)]
		return t
	var best := ""
	var bv := 0
	for s in c:
		if s != "O" and s != "H" and Elements.max_valence(s) > bv:
			bv = Elements.max_valence(s)
			best = s
	if best == "":
		return "Все атомы соединены в одну цепь."
	return "Центральный атом — %s (%s), валентность %s." % [best, Elements.DATA[best]["name"].to_lower(),
		" или ".join(Elements.valences(best).map(func(v): return str(v)))]


func _round_success() -> void:
	round_done = true
	var base := 100 * int(target["tier"]) + int(time_left) * 4
	if hint_used:
		base = int(base * 0.5)
	var gained := int(base * (1.0 + streak * 0.1))
	streak += 1
	solved += 1
	score += gained
	_update_score_hud()
	Sfx.play("success")
	Save.discover(target["name"])
	_celebrate()
	toast("Верно: %s   +%d" % [target["name"], gained], UIKit.GOOD, 1.6)
	var tw := create_tween()
	tw.tween_interval(2.2)
	tw.tween_callback(func():
		if mode == Mode.GAME and round_done:
			rig.auto_rotate = 0.0
			_next_round())


func _celebrate() -> void:
	burst.global_position = mol.centroid()
	burst.restart()
	burst.emitting = true
	floor_mat.set_shader_parameter("pulse", 1.0)
	rig.auto_rotate = 1.2
	for a in mol.atoms:
		a.appear = 0.45


func skip_round() -> void:
	if round_done:
		return
	_lose_life("Пропущено: %s, %s" % [target["name"], MoleculeDB.pretty(target["formula"])])


func _on_timeout() -> void:
	_lose_life("Время вышло. Ответ: %s" % MoleculeDB.pretty(target["formula"]))


func _lose_life(msg: String) -> void:
	round_done = true
	lives -= 1
	streak = 0
	_update_score_hud()
	Sfx.play("error")
	toast(msg, UIKit.BAD, 2.0)
	var tw := create_tween()
	tw.tween_interval(2.2)
	tw.tween_callback(func():
		if mode != Mode.GAME:
			return
		if lives <= 0:
			_game_over()
		else:
			_next_round())


func _game_over() -> void:
	paused = true
	var record := Save.submit_score(diff_key, score)
	Sfx.play("gameover")
	_close_overlay()
	overlay = _overlay_base("Итоги", 560.0)
	var body: VBoxContainer = overlay.get_meta("body")
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 40)
	g.add_child(_stat("Счёт", str(score)))
	g.add_child(_stat("Собрано", str(solved)))
	g.add_child(_stat("Рекорд", str(Save.best_score(diff_key))))
	body.add_child(g)
	if record:
		body.add_child(UIKit.label("Новый рекорд на уровне «%s»." % DIFFS[diff_key]["title"], 18, UIKit.GOOD, UIKit.sans_semi))
	body.add_child(_spacer(6))
	var row := UIKit.hbox(10)
	var again := UIKit.primary_button("Ещё раз", func(): start_game(diff_key), 19, 52)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(again)
	var menu := UIKit.button("В меню", show_menu, 19, 52)
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(menu)
	body.add_child(row)


func show_pause() -> void:
	_close_overlay()
	if mode == Mode.GAME:
		paused = true
	overlay = _overlay_base("Пауза", 460.0)
	var body: VBoxContainer = overlay.get_meta("body")
	body.add_child(UIKit.primary_button("Продолжить", _resume, 19, 52))
	body.add_child(UIKit.button("Как играть", show_help, 18, 48))
	body.add_child(UIKit.button("Настройки", show_settings, 18, 48))
	body.add_child(UIKit.button("Выйти в меню", func():
		if mode == Mode.GAME and score > 0:
			Save.submit_score(diff_key, score)
		show_menu(), 18, 48))
	body.add_child(_spacer(4))
	body.add_child(_author_link(14))


func _resume() -> void:
	paused = false
	_close_overlay()


# ================================================================= ПЕСОЧНИЦА

func start_sandbox() -> void:
	_close_overlay()
	mode = Mode.SANDBOX
	target = {}
	sandbox_target = {}
	_last_identified = ""
	paused = false
	mol.clear()
	undo_stack.clear()
	rig.auto_rotate = 0.0
	rig.lateral = 0.0
	rig.distance = 9.0
	_build_sandbox_hud()
	_update_formula_hud()
	_check_sandbox()


func _build_sandbox_hud() -> void:
	_clear_screen()
	var card := UIKit.panel()
	card.custom_minimum_size = Vector2(380, 0)
	screen.add_child(card)
	_anchor(card, Control.PRESET_TOP_LEFT, Vector2(14, 12))
	var v := UIKit.vbox(3)
	card.add_child(v)
	v.add_child(UIKit.caps("Песочница · распознавание", UIKit.ACCENT, 12))
	hud_names = UIKit.title("", 22)
	hud_names.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud_names.custom_minimum_size.x = 344
	v.add_child(hud_names)
	hud_target_name = UIKit.label("", 15, UIKit.MUTED)
	hud_target_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud_target_name.custom_minimum_size.x = 344
	v.add_child(hud_target_name)
	v.add_child(UIKit.hline())
	hud_collection = UIKit.label("", 14, UIKit.MUTED, UIKit.mono)
	v.add_child(hud_collection)

	var top := UIKit.hbox(8)
	screen.add_child(top)
	top.add_child(UIKit.button("Справочник", show_encyclopedia, 18, 52))
	var menu_b := UIKit.button("Меню", show_pause, 18, 52)
	top.add_child(menu_b)
	_anchor(top, Control.PRESET_TOP_RIGHT, Vector2(14, 12))

	_side_buttons([
		["+H  водород", do_fill_h, "Space"],
		["Отменить", do_undo, "Ctrl Z"],
		["Очистить", do_clear, ""],
		["Подписи", func():
			mol.set_labels(not mol.show_labels)
			Save.set_setting("labels", mol.show_labels), ""],
		["Вращение", func(): rig.auto_rotate = 0.0 if rig.auto_rotate != 0.0 else 0.4, ""],
	])
	_build_build_hud(false)


func _check_sandbox() -> void:
	if not hud_names:
		return
	var names_found: Array = []
	for e in mol.identify():
		if not names_found.has(e["name"]):
			names_found.append(e["name"])
	if mol.atoms.is_empty():
		hud_names.text = "Соберите молекулу"
		hud_names.add_theme_color_override("font_color", UIKit.MUTED)
	elif not names_found.is_empty():
		hud_names.text = " / ".join(names_found.slice(0, 3))
		hud_names.add_theme_color_override("font_color", UIKit.TEXT)
		var key: String = ",".join(names_found)
		if key != _last_identified:
			_last_identified = key
			var any_new := false
			for nm in names_found:
				if Save.discover(nm):
					any_new = true
			if any_new:
				Sfx.play("discover")
				toast("Добавлено в коллекцию: " + names_found[0], UIKit.GOOD, 2.0)
				burst.global_position = mol.centroid()
				burst.restart()
				burst.emitting = true
				floor_mat.set_shader_parameter("pulse", 0.8)
	elif mol.is_complete():
		hud_names.text = "Нет в справочнике"
		hud_names.add_theme_color_override("font_color", UIKit.MUTED)
		_last_identified = ""
	else:
		hud_names.text = "Структура не завершена"
		hud_names.add_theme_color_override("font_color", UIKit.MUTED)
		_last_identified = ""

	if not sandbox_target.is_empty():
		var ok := mol.matches(sandbox_target)
		hud_target_name.text = ("Цель достигнута: " if ok else "Цель: ") + sandbox_target["name"] + ", " + MoleculeDB.pretty(sandbox_target["formula"])
		hud_target_name.add_theme_color_override("font_color", UIKit.GOOD if ok else UIKit.ACCENT)
		if ok and not sandbox_target.get("_done", false):
			sandbox_target["_done"] = true
			Sfx.play("success")
			_celebrate()
			var tw := create_tween()
			tw.tween_interval(2.0)
			tw.tween_callback(func(): rig.auto_rotate = 0.0)
	else:
		hud_target_name.text = "Цель можно выбрать в справочнике"
		hud_target_name.add_theme_color_override("font_color", UIKit.MUTED)
	hud_collection.text = "Коллекция  %d / %d" % [_discovered_count(), MoleculeDB.entries.size()]


func show_encyclopedia() -> void:
	_close_overlay()
	overlay = _overlay_base("Справочник веществ", 980.0)
	var body: VBoxContainer = overlay.get_meta("body")
	var filt := UIKit.hbox(10)
	var search := LineEdit.new()
	search.placeholder_text = "Название или формула, например C2H6O"
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.custom_minimum_size.y = 48
	search.add_theme_font_size_override("font_size", 18)
	filt.add_child(search)
	var cat := OptionButton.new()
	cat.custom_minimum_size = Vector2(260, 48)
	cat.focus_mode = Control.FOCUS_NONE
	cat.add_theme_font_size_override("font_size", 18)
	cat.add_item("Все категории")
	for c in MoleculeDB.categories():
		cat.add_item(c)
	filt.add_child(cat)
	body.add_child(filt)

	var header := _ency_row_box(["", "Вещество", "Формула", "M, г/моль", "Категория"], true)
	body.add_child(header)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, max(220.0, ui_root.size.y - 330.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var list := UIKit.vbox(0)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var count_l := UIKit.label("", 14, UIKit.FAINT, UIKit.mono)
	body.add_child(count_l)
	var refill := func():
		for ch in list.get_children():
			ch.queue_free()
		var q := search.text.strip_edges().to_lower()
		var cname := "" if cat.selected <= 0 else cat.get_item_text(cat.selected)
		var dset: Array = Save.discovered()
		var shown := 0
		for e in MoleculeDB.entries:
			if cname != "" and e["cat"] != cname:
				continue
			if q != "" and not (e["name"].to_lower().contains(q) or e["formula"].to_lower().contains(q) or e["key"].to_lower().contains(q)):
				continue
			shown += 1
			if shown > 200:
				continue
			var row := Button.new()
			row.focus_mode = Control.FOCUS_NONE
			row.custom_minimum_size = Vector2(0, 42)
			var n := UIKit.flat(Color(0, 0, 0, 0), 0)
			var h := UIKit.flat(UIKit.SURFACE_3, 2)
			row.add_theme_stylebox_override("normal", n)
			row.add_theme_stylebox_override("hover", h)
			row.add_theme_stylebox_override("pressed", h)
			var got: bool = dset.has(e["name"])
			var content := _ency_row_box(["✓" if got else "", e["name"], MoleculeDB.pretty(e["formula"]),
				"%.2f" % Elements.molar_mass(e["counts"]), e["cat"]], false)
			content.set_anchors_preset(Control.PRESET_FULL_RECT)
			row.add_child(content)
			row.pressed.connect(func():
				Sfx.play("click")
				sandbox_target = e.duplicate()
				_close_overlay()
				_check_sandbox()
				toast("Цель: " + e["name"], UIKit.ACCENT))
			list.add_child(row)
			var sep := ColorRect.new()
			sep.color = UIKit.LINE
			sep.custom_minimum_size.y = 1
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			list.add_child(sep)
		count_l.text = "Найдено: %d%s" % [shown, "  ·  показаны первые 200, уточните поиск" if shown > 200 else ""]
		scroll.set_deferred("scroll_vertical", 0)
	search.text_changed.connect(func(_t): refill.call())
	cat.item_selected.connect(func(_i): refill.call())
	refill.call()


func _ency_row_box(cols: Array, header: bool) -> HBoxContainer:
	var hb := UIKit.hbox(14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var widths := [22, 0, 220, 110, 220]
	for i in cols.size():
		var l: Label
		if header:
			l = UIKit.caps(cols[i], UIKit.FAINT, 11)
		elif i == 0:
			l = UIKit.label(cols[i], 16, UIKit.GOOD, UIKit.mono_bold)
		elif i == 1:
			l = UIKit.label(cols[i], 17, UIKit.TEXT)
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		elif i == 2:
			l = UIKit.label(cols[i], 18, UIKit.ACCENT, UIKit.sans_semi)
		elif i == 3:
			l = UIKit.label(cols[i], 15, UIKit.MUTED, UIKit.mono)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		else:
			l = UIKit.label(cols[i], 15, UIKit.MUTED)
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if header and i == 3:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size_flags_vertical = Control.SIZE_FILL
		if widths[i] == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.custom_minimum_size.x = 120
		else:
			l.custom_minimum_size.x = widths[i]
			l.clip_text = true
		hb.add_child(l)
	var pad := Control.new()
	pad.custom_minimum_size.x = 4
	hb.add_child(pad)
	if header:
		hb.add_theme_constant_override("separation", 14)
	return hb


# ================================================================= ВВОД

func _unhandled_input(event: InputEvent) -> void:
	if mode == Mode.MENU:
		if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			rig.orbit(event.relative.x, event.relative.y)
		return
	if overlay or paused:
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		if _touches.size() >= 2:
			_multi = true
			_cancel_press()
			_pinch_dist = _touch_spread()
		elif _touches.is_empty():
			_multi = false
		return
	if event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var d := _touch_spread()
			if _pinch_dist > 0.0 and d > 0.0:
				rig.zoom(_pinch_dist / d)
			_pinch_dist = d
		return
	if event is InputEventMagnifyGesture:
		rig.zoom(1.0 / event.factor)
		return
	if event is InputEventPanGesture:
		rig.orbit(event.delta.x * 8.0, event.delta.y * 8.0)
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			rig.zoom(0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			rig.zoom(1.1)
		elif event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
			_orbit_button = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if _multi:
					return
				_pressing = true
				_moved = false
				_press_pos = event.position
				_press_atom = _pick(event.position)
			else:
				if _pressing and not _moved and not _multi:
					_tap(event.position)
				_cancel_press()
		return

	if event is InputEventMouseMotion:
		if _orbit_button:
			rig.orbit(event.relative.x, event.relative.y)
			return
		if not _pressing or _multi:
			return
		if not _moved and event.position.distance_to(_press_pos) > 10.0:
			_moved = true
			if _press_atom:
				_dragging_atom = _press_atom
				_dragging_atom.pinned = true
				_drag_plane_point = _press_atom.pos
		if _moved:
			if _dragging_atom:
				var p = _ray_plane(event.position, _drag_plane_point)
				if p != null:
					_dragging_atom.pos = p
					_drag_plane_point = p
			else:
				rig.orbit(event.relative.x, event.relative.y)
		return

	if event is InputEventKey and event.pressed and not event.echo:
		_hotkey(event)


func _touch_spread() -> float:
	var pts := _touches.values()
	if pts.size() < 2:
		return 0.0
	return (pts[0] as Vector2).distance_to(pts[1])


func _cancel_press() -> void:
	_pressing = false
	_moved = false
	_press_atom = null
	if _dragging_atom:
		_dragging_atom.pinned = false
		_dragging_atom = null


func _pick(screen_pos: Vector2) -> Molecule.Atom:
	var cam := rig.camera
	return mol.pick(cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos))


func _ray_plane(screen_pos: Vector2, through: Vector3):
	var cam := rig.camera
	var plane := Plane(-cam.global_transform.basis.z, through)
	return plane.intersects_ray(cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos))


func _tap(screen_pos: Vector2) -> void:
	if mode == Mode.GAME and round_done:
		return
	var hit := _pick(screen_pos)
	match tool:
		Tool.ADD:
			if hit:
				if mol.free_valence(hit) < 1:
					Sfx.play("error")
					toast("У атома %s нет свободной валентности" % hit.sym, UIKit.WARN, 1.0)
					hit.flash = 0.6
					return
				_push_undo()
				mol.attach(hit, element)
				Sfx.play("pop", randf_range(0.95, 1.1))
			else:
				var pos := rig.target
				if not mol.atoms.is_empty():
					var p = _ray_plane(screen_pos, rig.target)
					if p == null:
						return
					pos = p
				_push_undo()
				mol.place_free(element, pos)
				Sfx.play("pop", 0.9)
		Tool.BOND:
			if not hit:
				mol.selected = null
				return
			if mol.selected == null:
				mol.selected = hit
				Sfx.play("click", 1.5)
			elif mol.selected == hit:
				mol.selected = null
			else:
				var a := mol.selected
				var snap := mol.snapshot()
				var res := mol.cycle_bond(a, hit)
				if res == "Нет свободной валентности":
					Sfx.play("error")
					toast(res, UIKit.WARN, 1.0)
				else:
					undo_stack.append(snap)
					Sfx.play("bond" if res != "Связь удалена" else "remove")
					toast(res, UIKit.ACCENT, 0.7)
				mol.selected = null
		Tool.DELETE:
			if hit:
				_push_undo()
				mol.delete_atom(hit)
				Sfx.play("remove")


func _hotkey(e: InputEventKey) -> void:
	if e.keycode == KEY_Z and (e.ctrl_pressed or e.meta_pressed):
		do_undo()
		return
	match e.keycode:
		KEY_ESCAPE:
			show_pause()
		KEY_1:
			set_tool(Tool.ADD)
		KEY_2:
			set_tool(Tool.BOND)
		KEY_3, KEY_DELETE:
			set_tool(Tool.DELETE)
		KEY_SPACE:
			do_fill_h()
		KEY_ENTER, KEY_KP_ENTER:
			if mode == Mode.GAME:
				check_answer()
		_:
			var ch := OS.get_keycode_string(e.keycode).to_upper()
			if ch in ["H", "C", "N", "O", "S", "P", "F", "B", "I"] and element_buttons.has(ch):
				select_element(ch)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if overlay:
			_close_overlay()
		elif mode == Mode.MENU:
			get_tree().quit()
		else:
			show_pause()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if mode == Mode.GAME and not paused and overlay == null and OS.has_feature("mobile"):
			show_pause()


# ================================================================= ОТЛАДКА

## Снимок экрана сценария: <exe> -- --shot=menu|game|sandbox|ency|about|diff|icon
func _debug_shot(kind: String) -> void:
	await get_tree().create_timer(0.5).timeout
	match kind:
		"game":
			start_game("chemist")
			_build_demo()
		"sandbox", "ency":
			start_sandbox()
			_build_demo()
			if kind == "ency":
				show_encyclopedia()
		"about":
			show_about()
		"diff":
			show_diff_select()
		"icon":
			_icon_scene()
		"intro":
			_show_intro()
			await get_tree().create_timer(0.3).timeout
			var im := get_viewport().get_texture().get_image()
			im.save_png(ProjectSettings.globalize_path("res://").path_join("shots/intro.png"))
			get_tree().quit()
			return
	await get_tree().create_timer(3.0).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://").path_join("shots/%s.png" % kind))
	get_tree().quit()


## Сцена для рендера иконки: молекула формальдегида без интерфейса на прозрачном фоне.
func _icon_scene() -> void:
	screen.visible = false
	floor_mesh.visible = false
	for c in get_children():
		if c is GPUParticles3D:
			c.visible = false
	mol.clear()
	mol.set_labels(false)
	get_viewport().transparent_bg = true
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.fog_enabled = false
	RenderingServer.set_default_clear_color(Color(0, 0, 0, 0))
	var c := mol.place_free("C", Vector3.ZERO)
	var o := mol.attach(c, "O")
	mol.cycle_bond(c, o)
	mol.fill_hydrogens()
	rig.auto_rotate = 0.0
	rig.lateral = 0.0
	rig.yaw = 0.25
	rig.pitch = -0.38
	rig.distance = 4.6
	rig.min_distance = 1.0
