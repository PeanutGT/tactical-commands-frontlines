class_name SideNames
extends RefCounted
## What the screens call the two sides: 我方 / 敵方 for a player, 藍軍 / 紅軍
## for somebody watching two AIs fight.

const PLAYING: Array[String] = ["我方", "敵方"]
const COLOURS: Array[String] = ["藍軍", "紅軍"]

## Set by main.gd as a match starts.
static var watching: bool = false


static func of(side: int) -> String:
	return (COLOURS if watching else PLAYING)[side]
