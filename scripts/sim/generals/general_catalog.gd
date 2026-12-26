class_name GeneralCatalog
extends RefCounted
## The land generals from data/generals.json (docs/generals_roster.md).
## Parsing is strict: anything unknown goes to `errors` and that entry is
## left out, so a typo in the data shows up in the tests.

const PATH: String = "res://data/generals.json"
const SPECIALTIES: Dictionary[String, General.Specialty] = {
	"armor": General.Specialty.ARMOR,
	"guerrilla": General.Specialty.GUERRILLA,
	"logistics": General.Specialty.LOGISTICS,
	"recon": General.Specialty.RECON,
}
const TRAIT_KINDS: Dictionary[String, GeneralTrait.Kind] = {
	"upside": GeneralTrait.Kind.UPSIDE,
	"trade_off": GeneralTrait.Kind.TRADE_OFF,
}

## In file order.
var generals: Array[General] = []
var errors: Array[String] = []

static var _shared: GeneralCatalog


## The catalog from PATH, loaded once.
static func shared() -> GeneralCatalog:
	if _shared == null:
		_shared = load_file(PATH)
	return _shared


static func load_file(path: String) -> GeneralCatalog:
	var c: GeneralCatalog = GeneralCatalog.new()
	var text: String = FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		c.errors.append("%s: not a JSON object" % path)
		return c
	c.parse(data)
	return c


static func from_dict(data: Dictionary) -> GeneralCatalog:
	var c: GeneralCatalog = GeneralCatalog.new()
	c.parse(data)
	return c


## Null for an unknown id.
func find(id: StringName) -> General:
	for g: General in generals:
		if g.id == id:
			return g
	return null


## "裝甲" for General.Specialty `spec`; "" when nobody has it.
func specialty_name(spec: int) -> String:
	for g: General in generals:
		if g.specialty == spec:
			return g.specialty_name
	return ""


func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for g: General in generals:
		out.append(g.id)
	return out


func parse(data: Dictionary) -> void:
	var specs: Dictionary = data.get("specialties", {})
	for row: Variant in data.get("generals", []):
		if not row is Dictionary:
			errors.append("general entry is not an object")
			continue
		var g: General = _general(row, specs)
		if g != null:
			generals.append(g)


func _general(d: Dictionary, specs: Dictionary) -> General:
	var g: General = General.new()
	g.id = StringName(str(d.get("id", "")))
	g.display_name = str(d.get("name", ""))
	var where: String = "general %s" % g.id
	if g.id == &"" or g.display_name == "":
		errors.append("%s: id and name are required" % where)
		return null
	if find(g.id) != null:
		errors.append("%s: duplicate id" % where)
		return null
	var spec_key: String = str(d.get("specialty", ""))
	if not SPECIALTIES.has(spec_key) or not specs.has(spec_key):
		errors.append("%s: unknown specialty '%s'" % [where, spec_key])
		return null
	var spec: Dictionary = specs[spec_key]
	g.specialty = SPECIALTIES[spec_key]
	g.specialty_name = str(spec.get("name", spec_key))
	var passive: Dictionary = spec.get("passive", {})
	g.passive_text = str(passive.get("text", ""))
	g.passive = _effects(passive.get("effects", []), where + " passive")
	g.skill = _skill(spec.get("skill", {}), where)
	for t: Variant in d.get("traits", []):
		var tr: GeneralTrait = _trait(t, where)
		if tr != null:
			g.traits.append(tr)
	if g.traits.size() != 2 or g.traits[0].kind != GeneralTrait.Kind.UPSIDE or g.traits[1].kind != GeneralTrait.Kind.TRADE_OFF:
		errors.append("%s: needs exactly one upside then one trade-off trait" % where)
		return null
	for u: Variant in d.get("units", spec.get("units", [])):
		var uid: StringName = StringName(str(u))
		if UnitType.of(uid) == null:
			errors.append("%s: unknown unit '%s'" % [where, uid])
		else:
			g.units.append(uid)
	return g


func _skill(d: Dictionary, where: String) -> CommandSkill:
	var s: CommandSkill = CommandSkill.new()
	s.id = StringName(str(d.get("id", "")))
	s.display_name = str(d.get("name", ""))
	s.text = str(d.get("text", ""))
	s.cooldown_sec = float(d.get("cooldownSec", 0.0))
	s.duration_sec = float(d.get("durationSec", 0.0))
	s.effects = _effects(d.get("effects", []), where + " skill")
	if s.id == &"" or s.cooldown_sec <= 0.0:
		errors.append("%s: command skill needs an id and a cooldown" % where)
	return s


func _trait(v: Variant, where: String) -> GeneralTrait:
	if not v is Dictionary:
		errors.append("%s: trait is not an object" % where)
		return null
	var d: Dictionary = v
	var t: GeneralTrait = GeneralTrait.new()
	t.id = StringName(str(d.get("id", "")))
	t.display_name = str(d.get("name", ""))
	t.text = str(d.get("text", ""))
	var kind: String = str(d.get("kind", ""))
	if not TRAIT_KINDS.has(kind):
		errors.append("%s: trait %s has unknown kind '%s'" % [where, t.id, kind])
		return null
	t.kind = TRAIT_KINDS[kind]
	t.effects = _effects(d.get("effects", []), "%s trait %s" % [where, t.id])
	return t


func _effects(list: Variant, where: String) -> Array[GeneralEffect]:
	var out: Array[GeneralEffect] = []
	if not list is Array:
		errors.append("%s: effects is not a list" % where)
		return out
	for v: Variant in list:
		if not v is Dictionary:
			errors.append("%s: effect is not an object" % where)
			continue
		var d: Dictionary = v
		var stat: int = UnitMods.stat_named(str(d.get("stat", "")))
		if stat < 0:
			errors.append("%s: unknown stat '%s'" % [where, d.get("stat", "")])
			continue
		var flat: bool = UnitMods.FLAT.has(stat as UnitMods.Stat)
		if flat != d.has("add") or flat == d.has("pct"):
			errors.append("%s: %s takes %s" % [where, d["stat"], "add" if flat else "pct"])
			continue
		var amount: float = float(d["add"]) if flat else float(d["pct"]) / 100.0
		var scope_key: String = str(d.get("scope", "all"))
		if scope_key != "all" and scope_key != "armor":
			errors.append("%s: unknown scope '%s'" % [where, scope_key])
			continue
		var scope: GeneralEffect.Scope = GeneralEffect.Scope.ARMOR if scope_key == "armor" else GeneralEffect.Scope.ALL
		out.append(GeneralEffect.make(stat as UnitMods.Stat, amount, scope))
	return out
