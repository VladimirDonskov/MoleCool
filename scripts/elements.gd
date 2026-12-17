class_name Elements
## Справочник химических элементов, используемых в игре.
## valences — допустимые суммы порядков связей атома (упрощённая модель валентности).
## electrons — число валентных электронов (для оценки неподелённых пар и геометрии).

const DATA := {
	"H":  {"name": "Водород",  "color": Color("f4f6f8"), "cov": 0.31, "val": [1],          "e": 1, "metal": false, "num": 1},
	"C":  {"name": "Углерод",  "color": Color("3b3f45"), "cov": 0.76, "val": [4, 2],       "e": 4, "metal": false, "num": 6},
	"N":  {"name": "Азот",     "color": Color("3060f0"), "cov": 0.71, "val": [3, 5],       "e": 5, "metal": false, "num": 7},
	"O":  {"name": "Кислород", "color": Color("e8202a"), "cov": 0.66, "val": [2],          "e": 6, "metal": false, "num": 8},
	"F":  {"name": "Фтор",     "color": Color("8fdc5a"), "cov": 0.57, "val": [1],          "e": 7, "metal": false, "num": 9},
	"Cl": {"name": "Хлор",     "color": Color("26d63a"), "cov": 1.02, "val": [1, 3, 5, 7], "e": 7, "metal": false, "num": 17},
	"Br": {"name": "Бром",     "color": Color("9a2b22"), "cov": 1.20, "val": [1, 5],       "e": 7, "metal": false, "num": 35},
	"I":  {"name": "Йод",      "color": Color("7d1d9a"), "cov": 1.39, "val": [1, 5, 7],    "e": 7, "metal": false, "num": 53},
	"S":  {"name": "Сера",     "color": Color("f2d630"), "cov": 1.05, "val": [2, 4, 6],    "e": 6, "metal": false, "num": 16},
	"P":  {"name": "Фосфор",   "color": Color("ff8a10"), "cov": 1.07, "val": [3, 5],       "e": 5, "metal": false, "num": 15},
	"Si": {"name": "Кремний",  "color": Color("e0c09a"), "cov": 1.11, "val": [4],          "e": 4, "metal": false, "num": 14},
	"B":  {"name": "Бор",      "color": Color("ffb0a8"), "cov": 0.84, "val": [3],          "e": 3, "metal": false, "num": 5},
	"Li": {"name": "Литий",    "color": Color("c47cff"), "cov": 1.28, "val": [1],          "e": 1, "metal": true,  "num": 3},
	"Na": {"name": "Натрий",   "color": Color("a65cf0"), "cov": 1.66, "val": [1],          "e": 1, "metal": true,  "num": 11},
	"K":  {"name": "Калий",    "color": Color("8a3fd0"), "cov": 2.03, "val": [1],          "e": 1, "metal": true,  "num": 19},
	"Mg": {"name": "Магний",   "color": Color("8ae000"), "cov": 1.41, "val": [2],          "e": 2, "metal": true,  "num": 12},
	"Ca": {"name": "Кальций",  "color": Color("3dd63d"), "cov": 1.76, "val": [2],          "e": 2, "metal": true,  "num": 20},
	"Ba": {"name": "Барий",    "color": Color("00b860"), "cov": 2.15, "val": [2],          "e": 2, "metal": true,  "num": 56},
	"Al": {"name": "Алюминий", "color": Color("bfa6a6"), "cov": 1.21, "val": [3],          "e": 3, "metal": true,  "num": 13},
	"Fe": {"name": "Железо",   "color": Color("d8642e"), "cov": 1.32, "val": [2, 3],       "e": 3, "metal": true,  "num": 26},
	"Cu": {"name": "Медь",     "color": Color("c88033"), "cov": 1.32, "val": [1, 2],       "e": 2, "metal": true,  "num": 29},
	"Zn": {"name": "Цинк",     "color": Color("7d80b0"), "cov": 1.22, "val": [2],          "e": 2, "metal": true,  "num": 30},
	"Ag": {"name": "Серебро",  "color": Color("c8ccd4"), "cov": 1.45, "val": [1],          "e": 1, "metal": true,  "num": 47},
	"Mn": {"name": "Марганец", "color": Color("9c7ac7"), "cov": 1.39, "val": [2, 4, 7],    "e": 7, "metal": true,  "num": 25},
	"Cr": {"name": "Хром",     "color": Color("8a99c7"), "cov": 1.39, "val": [3, 6],       "e": 6, "metal": true,  "num": 24},
}

## Стандартные атомные массы (IUPAC, округлённые).
const MASS := {"H": 1.008, "C": 12.011, "N": 14.007, "O": 15.999, "F": 18.998, "Cl": 35.45,
	"Br": 79.904, "I": 126.904, "S": 32.06, "P": 30.974, "Si": 28.085, "B": 10.81, "Li": 6.94,
	"Na": 22.990, "K": 39.098, "Mg": 24.305, "Ca": 40.078, "Ba": 137.327, "Al": 26.982,
	"Fe": 55.845, "Cu": 63.546, "Zn": 65.38, "Ag": 107.868, "Mn": 54.938, "Cr": 51.996}


static func molar_mass(counts: Dictionary) -> float:
	var m := 0.0
	for s in counts:
		m += MASS.get(s, 0.0) * counts[s]
	return m


## Порядок кнопок на панели элементов.
const PALETTE := ["H", "C", "N", "O", "S", "P", "F", "Cl", "Br", "I", "B", "Si",
	"Li", "Na", "K", "Mg", "Ca", "Ba", "Al", "Fe", "Cu", "Zn", "Ag", "Mn", "Cr"]


static func has(sym: String) -> bool:
	return DATA.has(sym)


static func color(sym: String) -> Color:
	return DATA[sym]["color"]


static func cov(sym: String) -> float:
	return DATA[sym]["cov"]


static func max_valence(sym: String) -> int:
	var m := 0
	for v in DATA[sym]["val"]:
		m = max(m, v)
	return m


static func valences(sym: String) -> Array:
	return DATA[sym]["val"]


## Радиус шара в сцене (модель «шаростержневая»).
static func ball_radius(sym: String) -> float:
	return 0.2 + 0.24 * cov(sym)


## Длина связи в сцене (≈ ангстремы).
static func bond_length(a: String, b: String, order: int) -> float:
	var l := cov(a) + cov(b)
	if order == 2:
		l *= 0.87
	elif order >= 3:
		l *= 0.78
	return max(l, 0.74) * 1.08


## Число неподелённых электронных пар при данной сумме связей.
static func lone_pairs(sym: String, bond_sum: int) -> int:
	if DATA[sym]["metal"] or sym == "H" or sym == "B":
		return 0
	return max(0, int((int(DATA[sym]["e"]) - bond_sum) / 2))
