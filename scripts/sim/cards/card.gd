class_name Card
extends RefCounted
## The cards (docs/core_redesign.md section 7). The three deploy orders
## (`DEPLOY`) are always at hand and never dealt: each fields one of the unit
## types its side brought for it (DeployOrder). A deck holds skill cards only
## (`SUPPORT`; the four `BUFFS` are the ones a general's red tape adds to),
## each at most once, and they go round through the hand (SideState).
## Field objects (FieldObject) are no cards: infantry builds them on order.
## Unit card ids (`UnitType.CARDS`) name unit types and may sit in a hand set
## up by hand (tests, scenarios), but never in a deck. Static data only.

## Where a support card must be dropped.
## ANYWHERE: any cell on the map. SEEN: a cell the side can see now.
## OWN_POINT: next to a point the side holds (運補車隊 starts there).
## ENEMY: on or next to an enemy unit the side can see, or on a bridge.
## OWN_ARMOR: on or next to one of the side's own armoured units.
## OWN_UNITS: with one of the side's own units within Support.BUFF_RADIUS.
## OWN_GROUP: the same, but a unit some general leads.
## TRAINING: any cell, while the side has units in training.
enum Aim { ANYWHERE, SEEN, OWN_POINT, ENEMY, OWN_ARMOR, OWN_UNITS, OWN_GROUP, TRAINING }
## What a card is, for the hand and the deck builder.
enum Kind { UNIT, DEPLOY, BUFF, SUPPORT }

## Deploy orders (section 7 部署令). Columns: id, name, cost. Costs are
## starting values; DeployOrder says which unit types each one may field.
const DEPLOY: Array = [
	[&"deploy_light", "輕型部署令", 2],
	[&"deploy_medium", "中型部署令", 4],
	[&"deploy_heavy", "重型部署令", 7],
]
## Buffs on the troops around the drop (in SUPPORT, faction common).
const BUFFS: Array[StringName] = [&"forced_march", &"fire_suppression", &"field_mend", &"smoke"]

## The skill cards. Costs are starting values, well under the maps' supply cap
## of 15 (Peanut, 2026-12-27: stronger and dearer than before).
## Columns: id, name, faction, cost, aim.
const SUPPORT: Array = [
	[&"supply_convoy", "運補車隊", &"common", 1, Aim.OWN_POINT],
	[&"smoke", "煙幕掩護", &"common", 4, Aim.ANYWHERE],
	[&"forced_march", "強行軍", &"common", 5, Aim.OWN_UNITS],
	[&"fire_suppression", "火力壓制", &"common", 6, Aim.OWN_UNITS],
	[&"field_mend", "戰地整補", &"common", 6, Aim.OWN_UNITS],
	[&"artillery", "砲擊", &"common", 7, Aim.SEEN],
	[&"line_barrage", "攔阻砲擊", &"common", 9, Aim.SEEN],
	[&"emergency_withdraw", "緊急撤退", &"common", 6, Aim.OWN_GROUP],
	[&"airborne_reinforce", "空降增援", &"common", 10, Aim.SEEN],
	[&"drone_recon", "無人機偵察", &"alliance", 4, Aim.ANYWHERE],
	[&"precision_missile", "精準飛彈", &"alliance", 6, Aim.ENEMY],
	[&"aps", "主動防護系統", &"alliance", 5, Aim.ANYWHERE],
	[&"call_reserves", "召集預備隊", &"federation", 5, Aim.TRAINING],
	[&"barrage", "彈幕射擊", &"federation", 8, Aim.SEEN],
	[&"armored_assault", "裝甲突擊", &"armor_corps", 6, Aim.ANYWHERE],
	[&"field_repair", "戰車搶修", &"armor_corps", 4, Aim.OWN_ARMOR],
	[&"addon_armor", "加焊鋼板", &"armor_corps", 6, Aim.OWN_ARMOR],
]
## Seconds from playing a skill card to its effect, the same for both sides,
## so that the other side can answer it (Peanut, 2026-12-28; the values are
## starting values). 運補車隊 has none: its truck has to drive.
const WAIT_SEC: Dictionary[StringName, float] = {
	&"smoke": 3.0, &"forced_march": 3.0, &"fire_suppression": 4.0, &"field_mend": 4.0,
	&"artillery": 6.0, &"line_barrage": 8.0, &"emergency_withdraw": 2.0, &"airborne_reinforce": 8.0,
	&"drone_recon": 3.0, &"precision_missile": 5.0, &"aps": 2.0,
	&"call_reserves": 4.0, &"barrage": 7.0,
	&"armored_assault": 4.0, &"field_repair": 3.0, &"addon_armor": 3.0,
}
## One-line effect per card; {wait} is its WAIT_SEC.
const SUPPORT_TEXT: Dictionary[StringName, String] = {
	&"supply_convoy": "派一輛卡車從己方據點開到另一個己方據點或總部，抵達才給補給：每 10 格 +1（1～6）；被打掉就沒有",
	&"smoke": "{wait} 秒後，半徑 80 m 擋視線 35 秒",
	&"forced_march": "{wait} 秒後，半徑 200 m 內己方單位速度 +70%，20 秒；之後 5 秒組織度不回復",
	&"fire_suppression": "{wait} 秒後，半徑 200 m 內己方單位射速 +60%，20 秒",
	&"field_mend": "{wait} 秒後，半徑 200 m 內己方單位回復 35% 兵力，陣亡的人也能補回",
	&"deploy_light": "在選定的己方據點訓練賽前選好的一種輕型單位，{sec} 秒後出現；據點有敵人時暫停，失守就取消並退回補給",
	&"deploy_medium": "在選定的己方據點訓練賽前選好的一種中型單位，{sec} 秒後出現；據點有敵人時暫停，失守就取消並退回補給",
	&"deploy_heavy": "在選定的己方據點訓練賽前選好的一種重型單位，{sec} 秒後出現；據點有敵人時暫停，失守就取消並退回補給",
	&"artillery": "{wait} 秒後落彈，半徑 80 m、200 傷害；要落在己方視野內",
	&"line_barrage": "{wait} 秒後沿一條 300 m 的線落彈（橫過己方到目標的方向），180 傷害；要落在己方視野內",
	&"emergency_withdraw": "點一支部隊，{wait} 秒後它所屬的整個群組改為待命、速度 +70% 20 秒，補給範圍外的成員撤回最近的己方據點或總部",
	&"airborne_reinforce": "{wait} 秒後在己方視野內空降四個步兵班（進閒置欄位，受權重上限限制）",
	&"drone_recon": "{wait} 秒後指定區域開視野 40 秒，半徑 320 m",
	&"precision_missile": "鎖定視野內單一目標，{wait} 秒後命中，500 傷害（也能打橋）；目標先離開視野就打在最後看到的位置",
	&"aps": "{wait} 秒後，半徑 200 m 友軍裝甲受反裝甲傷害 −75%，20 秒",
	&"call_reserves": "{wait} 秒後，所有訓練中的部隊完成訓練（據點有敵人的要等敵人離開）",
	&"barrage": "放下後再點第二點畫線（最長 10 格）；{wait} 秒後沿線落彈，150 傷害",
	&"armored_assault": "{wait} 秒後，半徑 200 m 友軍裝甲移速 +70%，20 秒",
	&"field_repair": "指定友軍裝甲 {wait} 秒後回 700 血",
	&"addon_armor": "指定友軍裝甲 {wait} 秒後獲得 450 護盾，打破或 45 秒後消失",
}

## A line on where a card comes from in the game's world, under its effect in
## the tooltip only (Peanut, 2026-12-29: cards fit the story). No faction is
## named in full, so renaming one leaves these alone.
const STORY: Dictionary[StringName, String] = {
	&"supply_convoy": "橋斷了以後，卡車都得繞遠路。司機不怕遠，怕半路被人看見。",
	&"smoke": "發煙罐是從舊工廠搬來的，又黑又臭，不過沒有人嫌它太濃。",
	&"forced_march": "大壩炸掉那一夜，有人背著機槍一路走到天亮。眼前這段路，他們沒放在心上。",
	&"fire_suppression": "軍械士說這樣打，槍管會燒壞。班長說，那就燒壞再換。",
	&"field_mend": "餐桌拿來開刀，隔壁的鐵匠修履帶，缺的人從後面的隊伍補上來。",
	&"artillery": "砲兵看不到目標，全靠前面的人用無線電報座標。報錯了，他們也照打。",
	&"line_barrage": "幾個砲兵連對好錶一起開火，在路上打出一道沒人想穿過去的牆。",
	&"emergency_withdraw": "指揮院還在的時候，撤退要等公文。現在喊一聲就能走。",
	&"airborne_reinforce": "還能飛的運輸機沒剩幾架，飛行員說好只飛一趟。四個班擠進去，沒人問怎麼回來。",
	&"drone_recon": "操作的人坐在卡車後面，盯著巴掌大的螢幕。飛機丟了不要緊，人還在。",
	&"precision_missile": "北岸的倉庫裡只剩幾枚，每一枚都有編號，發射前要兩個人簽名。",
	&"aps": "車身四周的小盒子會把飛來的火箭彈打下來，可惜裡面的彈藥撐不了多久。",
	&"call_reserves": "春耕到了，農戶不肯再交人。名冊上剩下的名字，今天全叫來了。",
	&"barrage": "南岸什麼都缺，砲彈倒是還有。在地圖上畫條線，砲兵就沿著線打過去。",
	&"armored_assault": "工程軍團的駕駛自己修過路，知道哪一段可以把油門踩到底。",
	&"field_repair": "以前修大壩閘門的那班人，現在趴在戰車底下，工具還是同一箱。",
	&"addon_armor": "鋼板是從斷橋上拆下來的，焊得很醜。先擋過這一陣再說。",
}

const FACTIONS: Array[StringName] = [&"common", &"alliance", &"federation", &"armor_corps"]
const FACTION_NAMES: Dictionary[StringName, String] = {
	&"common": "通用", &"alliance": "聯盟", &"federation": "聯邦", &"armor_corps": "裝甲軍團",
}


## Every card a deck may hold: the skill cards.
static func pool() -> Array[StringName]:
	var out: Array[StringName] = []
	for row: Array in SUPPORT:
		out.append(row[0])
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


static func is_buff(id: StringName) -> bool:
	return BUFFS.has(id)


static func kind(id: StringName) -> Kind:
	if is_deploy(id):
		return Kind.DEPLOY
	if is_buff(id):
		return Kind.BUFF
	return Kind.UNIT if is_unit(id) else Kind.SUPPORT


static func cost(id: StringName) -> int:
	if is_unit(id):
		return UnitType.of(id).cost
	var d: Variant = _deploy_row(id)
	if d != null:
		return d[2]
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
	var row: Variant = _support_row(id)
	return "" if row == null else row[1]


static func aim(id: StringName) -> Aim:
	var row: Variant = _support_row(id)
	return Aim.ANYWHERE if row == null else row[4]


static func faction(id: StringName) -> StringName:
	if is_unit(id):
		return UnitType.of(id).faction
	if is_deploy(id):
		return &"common"
	var row: Variant = _support_row(id)
	return &"" if row == null else row[2]


## One-line effect for tooltips (support, buff and deploy cards).
static func text(id: StringName) -> String:
	return SUPPORT_TEXT.get(id, "").replace("{sec}", str(roundi(Training.seconds(id)))) \
		.replace("{wait}", str(roundi(wait_sec(id))))


## Where the card comes from in the world, "" for none.
static func story(id: StringName) -> String:
	return STORY.get(id, "")


## Seconds from playing `id` to its effect; 0 for what works at once.
static func wait_sec(id: StringName) -> float:
	return WAIT_SEC.get(id, 0.0)


## A played unit card waits cost × 3 s before going back to the deck.
static func cooldown_sec(id: StringName) -> float:
	return cost(id) * 3.0


## "" when `deck` is a legal deck of `size` skill cards, each once and of any
## mix of factions, else why not.
static func validate_deck(deck: Array[StringName], size: int) -> String:
	if deck.size() != size:
		return "技能牌要 %d 張，目前 %d 張" % [size, deck.size()]
	var p: Array[StringName] = pool()
	var seen: Dictionary[StringName, bool] = {}
	for id: StringName in deck:
		if not p.has(id):
			return "沒有技能牌 %s" % id
		if seen.has(id):
			return "%s 重複" % display_name(id)
		seen[id] = true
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
