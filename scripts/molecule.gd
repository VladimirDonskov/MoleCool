class_name Molecule
extends Node3D
## Граф молекулы (атомы + связи), его 3D-представление и релаксация геометрии.

signal changed

class Atom:
	var sym: String
	var pos: Vector3
	var vel := Vector3.ZERO
	var node: MeshInstance3D
	var label: Label3D
	var appear := 0.0
	var pinned := false
	var flash := 0.0

class Bond:
	var a: Atom
	var b: Atom
	var order := 1
	var node: Node3D
	var built_order := 0
	var appear := 0.0

var atoms: Array = []
var bonds: Array = []
var selected: Atom = null
var show_labels := true
var camera: Camera3D

var _sphere_meshes := {}
var _materials := {}
var _bond_mesh_single: CylinderMesh
var _bond_mesh_multi: CylinderMesh
var _halo: MeshInstance3D
var _flash_mat: StandardMaterial3D
var _time := 0.0
var _label_font: Font


func _ready() -> void:
	_bond_mesh_single = CylinderMesh.new()
	_bond_mesh_single.top_radius = 0.085
	_bond_mesh_single.bottom_radius = 0.085
	_bond_mesh_single.height = 1.0
	_bond_mesh_single.radial_segments = 20
	_bond_mesh_single.rings = 1
	_bond_mesh_multi = _bond_mesh_single.duplicate()
	_bond_mesh_multi.top_radius = 0.06
	_bond_mesh_multi.bottom_radius = 0.06

	_halo = MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 1.0
	hs.height = 2.0
	_halo.mesh = hs
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.albedo_color = Color(0.35, 0.8, 1.0, 0.28)
	hm.cull_mode = BaseMaterial3D.CULL_FRONT
	_halo.material_override = hm
	_halo.visible = false
	add_child(_halo)

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1, 0.25, 0.2)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1, 0.1, 0.05)
	_flash_mat.emission_energy_multiplier = 2.0

	_label_font = load("res://assets/fonts/SourceSansPro-Bold.ttf")


# ---------------------------------------------------------------- материалы

func _material(sym: String) -> StandardMaterial3D:
	if _materials.has(sym):
		return _materials[sym]
	var m := StandardMaterial3D.new()
	var c := Elements.color(sym)
	m.albedo_color = c
	var metal: bool = Elements.DATA[sym]["metal"]
	m.metallic = 0.75 if metal else 0.0
	m.roughness = 0.32 if metal else 0.22
	m.metallic_specular = 0.6
	m.clearcoat_enabled = not metal
	m.clearcoat = 0.7
	m.clearcoat_roughness = 0.15
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.6
	_materials[sym] = m
	return m


func _bond_material(sym: String) -> StandardMaterial3D:
	var key := "bond_" + sym
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Elements.color(sym).lerp(Color(0.75, 0.78, 0.82), 0.25)
	m.roughness = 0.35
	m.metallic = 0.15
	_materials[key] = m
	return m


func _sphere(sym: String) -> SphereMesh:
	if _sphere_meshes.has(sym):
		return _sphere_meshes[sym]
	var s := SphereMesh.new()
	var r := Elements.ball_radius(sym)
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 48
	s.rings = 24
	_sphere_meshes[sym] = s
	return s


# ---------------------------------------------------------------- граф

func add_atom(sym: String, pos: Vector3) -> Atom:
	var a := Atom.new()
	a.sym = sym
	a.pos = pos
	a.node = MeshInstance3D.new()
	a.node.mesh = _sphere(sym)
	a.node.material_override = _material(sym)
	a.node.position = pos
	a.node.scale = Vector3.ONE * 0.01
	add_child(a.node)
	a.label = Label3D.new()
	a.label.text = sym
	a.label.font = _label_font
	a.label.font_size = 64
	a.label.outline_size = 14
	a.label.pixel_size = 0.0045
	a.label.modulate = Color.WHITE if sym != "H" else Color(0.15, 0.17, 0.2)
	a.label.outline_modulate = Color(0, 0, 0, 0.55) if sym != "H" else Color(1, 1, 1, 0.5)
	a.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	a.label.double_sided = true
	a.label.visible = show_labels
	add_child(a.label)
	atoms.append(a)
	return a


func remove_atom(a: Atom) -> void:
	for b: Bond in bonds.duplicate():
		if b.a == a or b.b == a:
			_remove_bond(b)
	a.node.queue_free()
	a.label.queue_free()
	atoms.erase(a)
	if selected == a:
		selected = null


func bond_between(a: Atom, b: Atom) -> Bond:
	for bd: Bond in bonds:
		if (bd.a == a and bd.b == b) or (bd.a == b and bd.b == a):
			return bd
	return null


func add_bond(a: Atom, b: Atom, order: int = 1) -> Bond:
	var bd := Bond.new()
	bd.a = a
	bd.b = b
	bd.order = order
	bd.node = Node3D.new()
	add_child(bd.node)
	bonds.append(bd)
	return bd


func _remove_bond(bd: Bond) -> void:
	bd.node.queue_free()
	bonds.erase(bd)


func bond_sum(a: Atom) -> int:
	var s := 0
	for bd: Bond in bonds:
		if bd.a == a or bd.b == a:
			s += bd.order
	return s


func free_valence(a: Atom) -> int:
	return Elements.max_valence(a.sym) - bond_sum(a)


func neighbors(a: Atom) -> Array:
	var out: Array = []
	for bd: Bond in bonds:
		if bd.a == a:
			out.append(bd.b)
		elif bd.b == a:
			out.append(bd.a)
	return out


# ---------------------------------------------------------------- действия игрока

## Присоединить новый атом к существующему. Возвращает null, если валентность не позволяет.
func attach(parent: Atom, sym: String) -> Atom:
	if free_valence(parent) < 1 or Elements.max_valence(sym) < 1:
		return null
	var dir := _free_direction(parent)
	var pos := parent.pos + dir * Elements.bond_length(parent.sym, sym, 1)
	var a := add_atom(sym, pos)
	add_bond(parent, a, 1)
	changed.emit()
	return a


func place_free(sym: String, pos: Vector3) -> Atom:
	var a := add_atom(sym, pos)
	changed.emit()
	return a


## Связь между двумя атомами: создать, повысить порядок, или удалить (цикл 1→2→3→нет).
## Возвращает строку-результат для подсказки.
func cycle_bond(a: Atom, b: Atom) -> String:
	if a == b:
		return ""
	var bd := bond_between(a, b)
	if bd == null:
		if free_valence(a) < 1 or free_valence(b) < 1:
			return "Нет свободной валентности"
		add_bond(a, b, 1)
		changed.emit()
		return "Одинарная связь"
	if bd.order < 3 and free_valence(a) >= 1 and free_valence(b) >= 1:
		bd.order += 1
		changed.emit()
		return "Двойная связь" if bd.order == 2 else "Тройная связь"
	_remove_bond(bd)
	changed.emit()
	return "Связь удалена"


func delete_atom(a: Atom) -> void:
	remove_atom(a)
	changed.emit()


## Заполнить свободные валентности водородом.
func fill_hydrogens() -> int:
	var added := 0
	for a: Atom in atoms.duplicate():
		if a.sym == "H":
			continue
		var s := bond_sum(a)
		var vals: Array = Elements.valences(a.sym)
		var target: int = vals[0]
		if target < s:
			target = s
			var best := 999
			for v in vals:
				if v >= s and v < best:
					best = v
			if best != 999:
				target = best
		for i in range(target - s):
			var dir := _free_direction(a)
			var h := add_atom("H", a.pos + dir * Elements.bond_length(a.sym, "H", 1))
			add_bond(a, h, 1)
			added += 1
	if added > 0:
		changed.emit()
	return added


func clear() -> void:
	for a: Atom in atoms.duplicate():
		remove_atom(a)
	selected = null
	changed.emit()


func _free_direction(a: Atom) -> Vector3:
	var ns := neighbors(a)
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.25
	if ns.is_empty():
		var d := Vector3.RIGHT
		if camera:
			d = camera.global_transform.basis.x
		return (d + jitter * 0.3).normalized()
	var sum := Vector3.ZERO
	for n: Atom in ns:
		sum += (n.pos - a.pos).normalized()
	var dir := -sum
	if dir.length() < 0.3:
		var first: Vector3 = (ns[0].pos - a.pos).normalized()
		dir = first.cross(Vector3.UP if abs(first.y) < 0.9 else Vector3.RIGHT)
	return (dir.normalized() + jitter).normalized()


# ---------------------------------------------------------------- снимки (отмена)

func snapshot() -> Dictionary:
	var syms: Array = []
	var poss: Array = []
	for a: Atom in atoms:
		syms.append(a.sym)
		poss.append(a.pos)
	var bl: Array = []
	for bd: Bond in bonds:
		bl.append([atoms.find(bd.a), atoms.find(bd.b), bd.order])
	return {"syms": syms, "pos": poss, "bonds": bl}


func restore(s: Dictionary) -> void:
	for a: Atom in atoms.duplicate():
		remove_atom(a)
	for i in s["syms"].size():
		var a := add_atom(s["syms"][i], s["pos"][i])
		a.appear = 1.0
	for b in s["bonds"]:
		var bd := add_bond(atoms[b[0]], atoms[b[1]], b[2])
		bd.appear = 1.0
	changed.emit()


# ---------------------------------------------------------------- анализ

func counts() -> Dictionary:
	var c := {}
	for a: Atom in atoms:
		c[a.sym] = c.get(a.sym, 0) + 1
	return c


func formula_key() -> String:
	return MoleculeDB.hill(counts())


func components() -> int:
	var seen := {}
	var comp := 0
	for a: Atom in atoms:
		if seen.has(a):
			continue
		comp += 1
		var stack := [a]
		seen[a] = true
		while not stack.is_empty():
			var cur = stack.pop_back()
			for n in neighbors(cur):
				if not seen.has(n):
					seen[n] = true
					stack.append(n)
	return comp


func ring_count() -> int:
	return bonds.size() - atoms.size() + components()


func bad_valence_atoms() -> Array:
	var bad: Array = []
	for a: Atom in atoms:
		if not Elements.valences(a.sym).has(bond_sum(a)):
			bad.append(a)
	return bad


## Полная проверка: собрана ли корректная молекула (одна частица, все валентности закрыты).
func is_complete() -> bool:
	return atoms.size() > 0 and components() == 1 and bad_valence_atoms().is_empty()


## Совпадает ли с записью из базы.
func matches(entry: Dictionary) -> bool:
	if not is_complete():
		return false
	if formula_key() != entry["key"]:
		return false
	if entry["rings"] >= 0 and ring_count() != entry["rings"]:
		return false
	return true


## Подробная диагностика относительно цели (для кнопки «Проверить»).
func diagnose(entry: Dictionary) -> Array:
	var msgs: Array = []
	var have := counts()
	var need: Dictionary = entry["counts"]
	for sym in need:
		var d: int = need[sym] - have.get(sym, 0)
		if d > 0:
			msgs.append("Не хватает %s: %d" % [sym, d])
		elif d < 0:
			msgs.append("Лишние %s: %d" % [sym, -d])
	for sym in have:
		if not need.has(sym):
			msgs.append("Лишний элемент: %s ×%d" % [sym, have[sym]])
	if atoms.size() > 0 and components() > 1:
		msgs.append("Молекула разорвана на %d части" % components())
	var bad := bad_valence_atoms()
	if not bad.is_empty():
		var names := {}
		for a in bad:
			names[a.sym] = names.get(a.sym, 0) + 1
			a.flash = 1.2
		var parts: Array = []
		for k in names:
			parts.append("%s×%d" % [k, names[k]])
		msgs.append("Неверная валентность: " + ", ".join(parts))
	if msgs.is_empty() and entry["rings"] >= 0 and ring_count() != entry["rings"]:
		msgs.append("Нужно циклов: %d, сейчас: %d" % [entry["rings"], ring_count()])
	return msgs


## Названия всех подходящих молекул из базы (для песочницы).
func identify() -> Array:
	if not is_complete():
		return []
	MoleculeDB.ensure()
	var key := formula_key()
	var out: Array = []
	if MoleculeDB.by_key.has(key):
		var rc := ring_count()
		for e in MoleculeDB.by_key[key]:
			if e["rings"] < 0 or e["rings"] == rc:
				out.append(e)
	return out


func centroid() -> Vector3:
	if atoms.is_empty():
		return Vector3.ZERO
	var c := Vector3.ZERO
	for a: Atom in atoms:
		c += a.pos
	return c / atoms.size()


func radius() -> float:
	var c := centroid()
	var r := 1.5
	for a: Atom in atoms:
		r = max(r, a.pos.distance_to(c) + Elements.ball_radius(a.sym))
	return r


## Пересечение луча с атомами; ближайший атом или null.
func pick(origin: Vector3, dir: Vector3) -> Atom:
	var best: Atom = null
	var best_t := INF
	for a: Atom in atoms:
		var r := Elements.ball_radius(a.sym) * 1.15 + 0.05
		var oc := origin - a.pos
		var bq := oc.dot(dir)
		var cq := oc.dot(oc) - r * r
		var disc := bq * bq - cq
		if disc < 0:
			continue
		var t := -bq - sqrt(disc)
		if t > 0 and t < best_t:
			best_t = t
			best = a
	return best


func set_labels(v: bool) -> void:
	show_labels = v
	for a: Atom in atoms:
		a.label.visible = v


# ---------------------------------------------------------------- физика геометрии

func _physics_process(delta: float) -> void:
	if atoms.is_empty():
		return
	# Чем больше молекула, тем меньше итераций на кадр (производительность на телефонах).
	var steps: int = clamp(int(1800.0 / max(1.0, float(atoms.size() * atoms.size()))), 2, 6)
	var dt: float = 0.03
	for i in steps:
		_relax_step(dt)


func _relax_step(dt: float) -> void:
	var n := atoms.size()
	var idx := {}
	for i in n:
		idx[atoms[i]] = i
	var force: Array = []
	force.resize(n)
	for i in n:
		force[i] = Vector3.ZERO
	var nbr: Array = []
	nbr.resize(n)
	for i in n:
		nbr[i] = []
	var bonded := {}
	for bd: Bond in bonds:
		var ia: int = idx[bd.a]
		var ib: int = idx[bd.b]
		nbr[ia].append(ib)
		nbr[ib].append(ia)
		bonded[_pair(ia, ib)] = true
		var d: Vector3 = atoms[ib].pos - atoms[ia].pos
		var l := d.length()
		if l < 0.001:
			d = Vector3(0.01, 0.02, 0.0)
			l = d.length()
		var l0 := Elements.bond_length(bd.a.sym, bd.b.sym, bd.order)
		var f := d / l * (l - l0) * 40.0
		force[ia] += f
		force[ib] -= f

	var near13 := {}
	for i in n:
		var ns: Array = nbr[i]
		var k := ns.size()
		if k < 2:
			continue
		var steric := k + Elements.lone_pairs(atoms[i].sym, bond_sum(atoms[i]))
		for p in k:
			for q in range(p + 1, k):
				var j: int = ns[p]
				var m: int = ns[q]
				near13[_pair(j, m)] = true
				var dv: Vector3 = atoms[m].pos - atoms[j].pos
				var dl := dv.length()
				if dl < 0.001:
					dv = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.02
					dl = dv.length()
				if steric <= 4 and k <= 4:
					var theta := PI
					if steric == 3:
						theta = deg_to_rad(120.0)
					elif steric == 4:
						theta = deg_to_rad(109.47)
					var la: float = atoms[j].pos.distance_to(atoms[i].pos)
					var lb: float = atoms[m].pos.distance_to(atoms[i].pos)
					var target := sqrt(max(0.0, la * la + lb * lb - 2.0 * la * lb * cos(theta)))
					var f := dv / dl * (dl - target) * 14.0
					force[j] += f
					force[m] -= f
				else:
					var f := dv / dl * (6.0 / (dl * dl + 0.05))
					force[j] -= f
					force[m] += f

	for i in n:
		for j in range(i + 1, n):
			var key := _pair(i, j)
			if bonded.has(key) or near13.has(key):
				continue
			var dv: Vector3 = atoms[j].pos - atoms[i].pos
			var dl := dv.length()
			if dl > 5.0:
				continue
			if dl < 0.001:
				dv = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.02
				dl = dv.length()
			var f := dv / dl * (2.2 / (dl * dl + 0.2))
			force[i] -= f
			force[j] += f

	for i in n:
		var a: Atom = atoms[i]
		if a.pinned:
			a.vel = Vector3.ZERO
			continue
		a.vel = (a.vel + force[i] * dt) * 0.82
		if a.vel.length() > 12.0:
			a.vel = a.vel.normalized() * 12.0
		a.pos += a.vel * dt


func _pair(i: int, j: int) -> int:
	return i * 100000 + j if i < j else j * 100000 + i


# ---------------------------------------------------------------- отрисовка

func _process(delta: float) -> void:
	_time += delta
	var cam_pos := camera.global_position if camera else Vector3(0, 0, 10)
	for a: Atom in atoms:
		a.appear = min(1.0, a.appear + delta * 3.5)
		var s := _elastic(a.appear)
		a.node.position = a.pos
		a.node.scale = Vector3.ONE * max(s, 0.01)
		if a.flash > 0.0:
			a.flash -= delta
			var on := fmod(a.flash, 0.3) > 0.15
			a.node.material_override = _flash_mat if on else _material(a.sym)
			if a.flash <= 0.0:
				a.node.material_override = _material(a.sym)
		var r := Elements.ball_radius(a.sym) * s
		var to_cam := (cam_pos - a.pos).normalized()
		a.label.position = a.pos + to_cam * (r + 0.35)
		a.label.scale = Vector3.ONE * max(s, 0.01)
	for bd: Bond in bonds:
		bd.appear = min(1.0, bd.appear + delta * 4.0)
		_update_bond(bd)
	if selected and is_instance_valid(selected.node):
		_halo.visible = true
		var r := Elements.ball_radius(selected.sym) * (1.35 + 0.06 * sin(_time * 6.0))
		_halo.position = selected.pos
		_halo.scale = Vector3.ONE * r
	else:
		_halo.visible = false


func _elastic(t: float) -> float:
	if t >= 1.0:
		return 1.0
	return 1.0 + pow(2.0, -10.0 * t) * sin((t * 10.0 - 0.75) * (2.0 * PI / 3.0))


func _update_bond(bd: Bond) -> void:
	if bd.built_order != bd.order:
		for c in bd.node.get_children():
			c.queue_free()
		for k in bd.order:
			for half in 2:
				var mi := MeshInstance3D.new()
				mi.mesh = _bond_mesh_single if bd.order == 1 else _bond_mesh_multi
				mi.material_override = _bond_material(bd.a.sym if half == 0 else bd.b.sym)
				bd.node.add_child(mi)
		bd.built_order = bd.order
	var pa := bd.a.pos
	var pb := bd.b.pos
	var d := pb - pa
	var l := d.length()
	if l < 0.001:
		return
	var y := d / l
	var ref := Vector3.UP
	for nb: Atom in neighbors(bd.a):
		if nb != bd.b:
			ref = (nb.pos - pa).normalized()
			break
	var perp := y.cross(ref).cross(y)
	if perp.length() < 0.01:
		perp = y.cross(Vector3.RIGHT if abs(y.x) < 0.9 else Vector3.FORWARD)
	perp = perp.normalized()
	var x := perp
	var z := x.cross(y).normalized()
	var spacing := 0.17
	var children := bd.node.get_children()
	var ci := 0
	var grow := bd.appear
	for k in bd.order:
		var off := perp * (k - (bd.order - 1) * 0.5) * spacing
		for half in 2:
			if ci >= children.size():
				return
			var mi: MeshInstance3D = children[ci]
			ci += 1
			var seg_len := l * 0.5 * grow
			var start := pa if half == 0 else pb
			var dir_sign := 1.0 if half == 0 else -1.0
			var center := start + y * dir_sign * seg_len * 0.5 + off
			mi.transform = Transform3D(Basis(x, y * max(seg_len, 0.001), z), center)
