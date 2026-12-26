class_name Hotkeys
extends RefCounted
## The v1.1 keys (docs/core_redesign.md section 12) that the selection
## controller reads: 1–5 the first five generals' groups and Alt+1–5 the
## next five (any further ones: Tab or their cards; Ctrl puts the selection in,
## Shift adds to the selection, a double tap jumps the camera), 0 the idle
## slot, 6–9 the player's own control groups, Z/X/C/V/B the general's
## orders, H hand back, Tab the next general, F5–F7 pick a skill and Space
## fires it, K stop. F1–F4 (hand) live in HandBar, the screen keys in main.

const GENERAL_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]
const IDLE_KEY: Key = KEY_0
## Free control groups; they keep their own number (6 is group index 5).
const CONTROL_KEYS: Array[Key] = [KEY_6, KEY_7, KEY_8, KEY_9]
const ORDER_KEYS: Dictionary[Key, GroupOrder.Kind] = {
	KEY_Z: GroupOrder.Kind.ATTACK, KEY_X: GroupOrder.Kind.DEFEND, KEY_C: GroupOrder.Kind.SCREEN,
	KEY_V: GroupOrder.Kind.FLANK, KEY_B: GroupOrder.Kind.STANDBY,
}
const SKILL_KEYS: Array[Key] = [KEY_F5, KEY_F6, KEY_F7]
const FIRE_SKILL_KEY: Key = KEY_SPACE
const HAND_BACK_KEY: Key = KEY_H
const NEXT_GENERAL_KEY: Key = KEY_TAB
const STOP_KEY: Key = KEY_K
const RETREAT_KEY: Key = KEY_R
const UNLOAD_KEY: Key = KEY_U
const ATTACK_MOVE_KEY: Key = KEY_Q
const FIRE_STANCE_KEY: Key = KEY_E
## Field works on keys too (the selection panel has buttons for them).
const BUILD_KEYS: Dictionary[Key, int] = {
	KEY_T: Works.Type.TRENCH,
}


## General's group for a number key (with Alt: the next five), or -1.
static func general_group(key: Key, alt: bool = false) -> int:
	var i: int = GENERAL_KEYS.find(key)
	return i + GENERAL_KEYS.size() if alt and i >= 0 else i


## "3", "Alt＋2", or "" for a group no number key selects.
static func general_key_text(g: int) -> String:
	if g < GENERAL_KEYS.size():
		return str(g + 1)
	return "Alt＋%d" % (g + 1 - GENERAL_KEYS.size()) if g < GENERAL_KEYS.size() * 2 else ""


## Free control group index for 6–9, or -1.
static func control_group(key: Key) -> int:
	var i: int = CONTROL_KEYS.find(key)
	return -1 if i < 0 else i + GENERAL_KEYS.size()


## GroupOrder.Kind for an order key, or -1.
static func order_kind(key: Key) -> int:
	return ORDER_KEYS.get(key, -1)


## Skill slot for F5–F7, or -1.
static func skill_slot(key: Key) -> int:
	return SKILL_KEYS.find(key)


## Which group an order key commands: the selection's group when everything
## selected is in the same one, else the current general `active`. -1 with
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


## Tab: the general after `active`, wrapping round; -1 with none.
static func next_general(active: int, count: int) -> int:
	return -1 if count <= 0 else (active + 1) % count


## Every key the selection controller uses, once each.
static func all_keys() -> Array[Key]:
	var out: Array[Key] = []
	out.append_array(GENERAL_KEYS)
	out.append(IDLE_KEY)
	out.append_array(CONTROL_KEYS)
	out.append_array(ORDER_KEYS.keys())
	out.append_array(SKILL_KEYS)
	out.append_array([FIRE_SKILL_KEY, HAND_BACK_KEY, NEXT_GENERAL_KEY, STOP_KEY, RETREAT_KEY, UNLOAD_KEY,
		ATTACK_MOVE_KEY, FIRE_STANCE_KEY])
	out.append_array(BUILD_KEYS.keys())
	return out
