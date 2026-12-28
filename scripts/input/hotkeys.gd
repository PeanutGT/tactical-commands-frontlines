class_name Hotkeys
extends RefCounted
## The v1.1 keys (docs/core_redesign.md section 12) that the selection
## controller reads: 1–9 the player's groups (Ctrl puts the selection in one,
## Shift adds it to the selection, a double tap jumps the camera), 0 the idle
## slot, Z/X/C/V/Y a group's orders, H hand back, Tab the next group, K stop.
## F attack-move, N posture; B turns to the 建造 page, whose buttons then have
## the number keys (UnitActions); Q and E turn the view (CameraRig3D).
## F1–F4 (hand) and F5–F7 (deploy orders) live in HandBar, the screen keys in
## main.

const GROUP_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]
const IDLE_KEY: Key = KEY_0
const ORDER_KEYS: Dictionary[Key, GroupOrder.Kind] = {
	KEY_Z: GroupOrder.Kind.ATTACK, KEY_X: GroupOrder.Kind.DEFEND, KEY_C: GroupOrder.Kind.SCREEN,
	KEY_V: GroupOrder.Kind.FLANK, KEY_Y: GroupOrder.Kind.STANDBY,
}
const HAND_BACK_KEY: Key = KEY_H
const NEXT_GROUP_KEY: Key = KEY_TAB
const STOP_KEY: Key = KEY_K
const RETREAT_KEY: Key = KEY_R
const UNLOAD_KEY: Key = KEY_U
const ATTACK_MOVE_KEY: Key = KEY_F
const FIRE_STANCE_KEY: Key = KEY_N
## Opens and closes the 建造 page (UnitActions reads it).
const BUILD_PAGE_KEY: Key = KEY_B
## Field works on keys too (the selection panel has buttons for them).
const BUILD_KEYS: Dictionary[Key, int] = {
	KEY_T: Works.Type.TRENCH,
}


## Group for a number key, or -1.
static func group(key: Key) -> int:
	return GROUP_KEYS.find(key)


## GroupOrder.Kind for an order key, or -1.
static func order_kind(key: Key) -> int:
	return ORDER_KEYS.get(key, -1)


## Which group an order key commands: the selection's group when everything
## selected is in the same one, else the current group `active`. -1 with
## no army.
static func order_group(army: Army, ids: PackedInt32Array, active: int) -> int:
	if army == null:
		return -1
	var g: int = Army.IDLE
	for i: int in ids.size():
		var mine: int = army.group(ids[i])
		if mine == Army.IDLE or (i > 0 and mine != g):
			return active
		g = mine
	return active if ids.is_empty() else g


## Tab: the one after `active` of the groups `used` (in order), wrapping
## round; -1 with none.
static func next_group(active: int, used: Array[int]) -> int:
	for g: int in used:
		if g > active:
			return g
	return -1 if used.is_empty() else used[0]


## Every key the selection controller uses, once each.
static func all_keys() -> Array[Key]:
	var out: Array[Key] = []
	out.append_array(GROUP_KEYS)
	out.append(IDLE_KEY)
	out.append_array(ORDER_KEYS.keys())
	out.append_array([HAND_BACK_KEY, NEXT_GROUP_KEY, STOP_KEY, RETREAT_KEY, UNLOAD_KEY,
		ATTACK_MOVE_KEY, FIRE_STANCE_KEY, BUILD_PAGE_KEY])
	out.append_array(BUILD_KEYS.keys())
	return out
