extends SceneTree
## Запуск: godot --headless --path . --script res://tests/test_core.gd

var fails := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	MoleculeDB.ensure()
	print("Записей в базе: ", MoleculeDB.entries.size())
	var tiers := {}
	var names := {}
	for e in MoleculeDB.entries:
		tiers[e["tier"]] = tiers.get(e["tier"], 0) + 1
		if names.has(e["name"]):
			_fail("Дубликат названия: " + e["name"])
		names[e["name"]] = true
		for s in e["counts"]:
			if not Elements.has(s):
				_fail("Неизвестный элемент %s в %s" % [s, e["name"]])
		if not _feasible(e):
			_fail("Невозможно собрать: %s %s" % [e["name"], e["formula"]])
	print("По уровням сложности: ", tiers)

	# Сборка через API
	var mol := Molecule.new()
	root.add_child(mol)
	await process_frame
	var c1 := mol.place_free("C", Vector3.ZERO)
	var c2 := mol.attach(c1, "C")
	mol.attach(c2, "O")
	mol.fill_hydrogens()
	_expect(mol.formula_key() == "C2H6O", "этанол: формула " + mol.formula_key())
	_expect(mol.is_complete(), "этанол завершён")
	var names_found := mol.identify().map(func(e): return e["name"])
	_expect(names_found.has("Этанол (винный спирт)"), "этанол опознан: " + str(names_found))

	mol.clear()
	var ring: Array = [mol.place_free("C", Vector3.ZERO)]
	for i in 5:
		ring.append(mol.attach(ring.back(), "C"))
	mol.cycle_bond(ring[5], ring[0])
	for i in [0, 2, 4]:
		mol.cycle_bond(ring[i], ring[i + 1])
	mol.fill_hydrogens()
	_expect(mol.formula_key() == "C6H6", "бензол: " + mol.formula_key())
	_expect(mol.ring_count() == 1, "бензол: 1 цикл")
	var benz: Dictionary = MoleculeDB.by_key["C6H6"][0]
	_expect(mol.matches(benz), "бензол совпадает с записью")
	var hexene_like: Dictionary = MoleculeDB.by_key["C6H12"][0]
	_expect(not mol.matches(hexene_like), "бензол не равен C6H12")

	# Релаксация: геометрия воды должна стать изогнутой (~104–110°)
	mol.clear()
	var o := mol.place_free("O", Vector3.ZERO)
	mol.attach(o, "H")
	mol.attach(o, "H")
	for i in 240:
		mol._relax_step(0.03)
	var hs: Array = mol.neighbors(o)
	var ang := rad_to_deg((hs[0].pos - o.pos).angle_to(hs[1].pos - o.pos))
	print("Угол H-O-H: %.1f" % ang)
	_expect(ang > 95.0 and ang < 120.0, "вода изогнута")

	mol.clear()
	var c := mol.place_free("C", Vector3.ZERO)
	var oo := mol.attach(c, "O")
	mol.cycle_bond(c, oo)
	var o2 := mol.attach(c, "O")
	mol.cycle_bond(c, o2)
	for i in 240:
		mol._relax_step(0.03)
	ang = rad_to_deg((oo.pos - c.pos).angle_to(o2.pos - c.pos))
	print("Угол O=C=O: %.1f" % ang)
	_expect(ang > 170.0, "CO2 линейна")
	_expect(mol.identify().size() > 0 and mol.identify()[0]["name"] == "Углекислый газ", "CO2 опознан")

	# Снимок/отмена
	var snap := mol.snapshot()
	mol.clear()
	mol.restore(snap)
	_expect(mol.formula_key() == "CO2", "восстановление снимка")

	print("ИТОГ: ", "OK" if fails == 0 else "ОШИБОК: %d" % fails)
	quit(1 if fails > 0 else 0)


func _feasible(e: Dictionary) -> bool:
	var counts: Dictionary = e["counts"]
	var n := 0
	var totals := {0: true}
	var max_single := 0
	for s in counts:
		var k: int = counts[s]
		n += k
		var el_tot := {0: true}
		for i in k:
			var nxt := {}
			for t in el_tot:
				for v in Elements.valences(s):
					nxt[t + v] = true
			el_tot = nxt
		var comb := {}
		for a in totals:
			for b in el_tot:
				comb[a + b] = true
		totals = comb
		max_single = max(max_single, Elements.max_valence(s))
	if n == 1:
		return false
	var rings: int = max(0, e["rings"])
	for t in totals:
		if t % 2 != 0:
			continue
		var bonds_cnt: int = t / 2
		if bonds_cnt < n - 1 + rings:
			continue
		if n == 2 and bonds_cnt > 3:
			continue
		return true
	return false


func _expect(ok: bool, what: String) -> void:
	if ok:
		print("  ✓ ", what)
	else:
		_fail(what)


func _fail(msg: String) -> void:
	fails += 1
	print("  ✗ ", msg)
