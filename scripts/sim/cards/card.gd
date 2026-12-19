class_name Card
extends RefCounted
## The card pool (docs/core_redesign.md section 7). A deck holds deploy
## orders (`DEPLOY` below: not tied to a unit type, the unit is picked from a
## group's establishment when the order is played, DeployOrder) and support
## cards (`SUPPORT`; the four `BUFFS` are the section 7 增益卡) and object
## cards (FieldObject: blueprints engineers build). Unit card ids
## (`UnitType.CARDS`) still name unit types and may sit in a hand set up by
## hand (tests, scenarios), but no longer go in a deck. Static data only.

## Where a support card must be dropped.
## ANYWHERE: any cell on the map. SEEN: a cell the side can see now.
## OWN_POINT: next to a point the side holds (運補車隊 starts there).
## ENEMY: on or next to an enemy unit the side can see, or on a bridge.
## OWN_ARMOR: on or next to one of the side's own armoured units.
## OWN_UNITS: with one of the side's own units within Support.BUFF_RADIUS.
enum Aim { ANYWHERE, SEEN, OWN_POINT, ENEMY, OWN_ARMOR, OWN_UNITS }
## What a card is, for the hand and the deck builder.
enum Kind { UNIT, DEPLOY, BUFF, SUPPORT, OBJECT }

## Deploy orders (section 7 部署令). Columns: id, name, cost. Costs are
## starting values; DeployOrder says which unit types each one may field.
const DEPLOY: Array = [
	[&"deploy_light", "輕型部署令", 2],
	[&"deploy_medium", "中型部署令", 4],
	[&"deploy_heavy", "重型部署令", 7],
]
## A deck may hold this many copies of each deploy order; any other card once.
const DEPLOY_COPIES: int = 3
## Section 7 增益卡 (in SUPPORT, faction common).
const BUFFS: Array[StringName] = [&"forced_march", &"fire_suppression", &"field_mend", &"smoke"]

## Section 8 support cards. Air strikes, minefields and jamming wait for M7.
## Columns: id, name, faction, cost, aim.
const SUPPORT: Array = [
	[&"supply_convoy", "運補車隊", &"common", 1, Aim.OWN_POINT],
	[&"smoke", "煙幕掩護", &"common", 2, Aim.ANYWHERE],
	[&"forced_march", "強行軍", &"common", 2, Aim.OWN_UNITS],
	[&"fire_suppression", "火力壓制", &"common", 3, Aim.OWN_UNITS],
	[&"field_mend", "戰地修復", &"common", 3, Aim.OWN_UNITS],
	[&"artillery", "砲擊", &"common", 4, Aim.SEEN],
	[&"drone_recon", "無人機偵察", &"alliance", 2, Aim.ANYWHERE],
	[&"precision_missile", "精準飛彈", &"alliance", 3, Aim.ENEMY],
	[&"aps", "主動防護系統", &"alliance", 3, Aim.ANYWHERE],
	[&"call_reserves", "召集預備隊", &"federation", 2, Aim.ANYWHERE],
	[&"barrage", "彈幕射擊", &"federation", 5, Aim.SEEN],
	[&"armored_assault", "裝甲突擊", &"armor_corps", 3, Aim.ANYWHERE],
	[&"field_repair", "戰場維修", &"armor_corps", 2, Aim.OWN_ARMOR],
	[&"addon_armor", "附加裝甲", &"armor_corps", 3, Aim.OWN_ARMOR],
]
## One-line effect per support card, for tooltips.
const SUPPORT_TEXT: Dictionary[StringName, String] = {
	&"supply_convoy": "派一輛卡車從己方據點開到另一個己方據點或總部，抵達才給補給：每 10 格 +1（1～6）；被打掉就沒有",
	&"smoke": "半徑 2 格（40 m）擋視線 20 秒",
	&"forced_march": "半徑 200 m 內己方單位速度 +40%，10 秒；之後 5 秒組織度不回復",
	&"fire_suppression": "半徑 200 m 內己方單位射速 +25%，12 秒",
	&"field_mend": "半徑 200 m 內己方單位回復 15% 兵力",
	&"deploy_light": "從編組編制選一種輕型單位（費用 3 以下）部署",
	&"deploy_medium": "從編組編制選一種中型單位（費用 4～5）部署",
	&"deploy_heavy": "從編組編制選一種重型單位（費用 6 以上）部署",
	&"artillery": "3 秒後落彈，半徑 3 格、120 傷害；要落在己方視野內",
	&"drone_recon": "指定區域開視野 15 秒，半徑 10 格",
	&"precision_missile": "視野內單一目標 250 傷害（也能打橋）",
	&"aps": "半徑 6 格友軍裝甲受反裝甲傷害 −50%，10 秒",
	&"call_reserves": "所有冷卻中的卡剩餘冷卻減半",
	&"barrage": "放下後再點第二點畫線（最長 10 格）；4 秒後沿線落彈，90 傷害",
	&"armored_assault": "半徑 10 格友軍裝甲移速 +40%，10 秒",
	&"field_repair": "指定友軍裝甲立即回 300 血",
	&"addon_armor": "指定友軍裝甲獲得 200 護盾，打破或 30 秒後消失",
}

const FACTIONS: Array[StringName] = [&"common", &"alliance", &"federation", &"armor_corps"]
const FACTION_NAMES: Dictionary[StringName, String] = {
	&"common": "通用", &"alliance": "聯盟", &"federation": "聯邦", &"armor_corps": "裝甲軍團",
}


## Every card a deck may hold: the deploy orders, the support cards, then
## the object cards.
static func pool() -> Array[StringName]:
	var out: Array[StringName] = deploy_ids()
	for row: Array in SUPPORT:
		out.append(row[0])
	out.append_array(FieldObject.ids())
	return out


static func deploy_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for row: Array in DEPLOY:
		out.append(row[0])
	return out


static func is_unit(id: StringName) -> bool:
	return UnitType.ids().has(id)


static func is_deploy(id: StringName) -> bool:
	return _deploy_row(id) != null


static func is_support(id: StringName) -> bool:
	return _support_row(id) != null


static func is_object(id: StringName) -> bool:
	return FieldObject.is_object(id)


static func is_buff(id: StringName) -> bool:
	return BUFFS.has(id)


static func kind(id: StringName) -> Kind:
	if is_deploy(id):
		return Kind.DEPLOY
	if is_buff(id):
		return Kind.BUFF
	if is_object(id):
		return Kind.OBJECT
	return Kind.UNIT if is_unit(id) else Kind.SUPPORT


## Copies of `id` a deck may hold.
static func max_copies(id: StringName) -> int:
	return DEPLOY_COPIES if is_deploy(id) else 1


static func cost(id: StringName) -> int:
	if is_unit(id):
		return UnitType.of(id).cost
	var d: Variant = _deploy_row(id)
	if d != null:
		return d[2]
	if is_object(id):
		return FieldObject.cost(id)
	var row: Variant = _support_row(id)
	return 0 if row == null else row[3]


## Support cards weigh nothing.
static func weight(id: StringName) -> int:
	return UnitType.of(id).weight if is_unit(id) else 0


static func display_name(id: StringName) -> String:
	if is_unit(id):
		return UnitType.of(id).display_name
	var d: Variant = _deploy_row(id)
	if d != null:
		return d[1]
	if is_object(id):
		return FieldObject.display_name(id)
	var row: Variant = _support_row(id)
	return "" if row == null else row[1]


static func aim(id: StringName) -> Aim:
	var row: Variant = _support_row(id)
	return Aim.ANYWHERE if row == null else row[4]


static func faction(id: StringName) -> StringName:
	if is_unit(id):
		return UnitType.of(id).faction
	if is_deploy(id) or is_object(id):
		return &"common"
	var row: Variant = _support_row(id)
	return &"" if row == null else row[2]


## One-line effect for tooltips (support, buff, deploy and object cards).
static func text(id: StringName) -> String:
	return FieldObject.text(id) if is_object(id) else SUPPORT_TEXT.get(id, "")


## A played unit card or deploy order waits cost × 3 s before going back to
## the deck.
static func cooldown_sec(id: StringName) -> float:
	return cost(id) * 3.0


## "" when `deck` is a legal deck of `size` cards from the pool, else why
## not. Any mix of factions; each deploy order at most DEPLOY_COPIES times,
## every other card once.
static func validate_deck(deck: Array[StringName], size: int) -> String:
	if deck.size() != size:
		return "牌組要 %d 張，目前 %d 張" % [size, deck.size()]
	var p: Array[StringName] = pool()
	var seen: Dictionary[StringName, int] = {}
	for id: StringName in deck:
		if not p.has(id):
			return "卡池沒有 %s" % id
		seen[id] = seen.get(id, 0) + 1
		if seen[id] > max_copies(id):
			return "%s 重複" % display_name(id) if max_copies(id) == 1 \
					else "%s 最多 %d 張" % [display_name(id), max_copies(id)]
	return ""


static func _deploy_row(id: StringName) -> Variant:
	for row: Array in DEPLOY:
		if row[0] == id:
			return row
	return null


static func _support_row(id: StringName) -> Variant:
	for row: Array in SUPPORT:
		if row[0] == id:
			return row
	return null
