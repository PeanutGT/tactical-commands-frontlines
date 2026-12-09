class_name MapConfig
extends RefCounted
## Contents of a map's map.json (design doc section 4.3).
## Version 1 has no "version" key; version 2 adds an optional works.png
## (files.works, default "works.png"; a missing file means no works) and makes
## "size" optional: the terrain PNG decides the size.

const LATEST_VERSION: int = 2

var version: int = 1
var id: String = ""
var name: String = ""
var terrain_file: String = "terrain.png"
## Empty when the map has no height PNG (everything is height 0).
var height_file: String = ""
## Works PNG (version 2); empty for version 1 maps.
var works_file: String = ""
## Size from map.json; ZERO when it does not say (the terrain PNG decides).
var size: Vector2i = Vector2i.ZERO
var meters_per_cell: float = 20.0
var weight_cap: int = 0
var deck_size: int = 0
var hand_size: int = 0
var start_supply: int = 0
var supply_cap: int = 0
var victory_points: int = 0
var time_limit_sec: int = 0
## Points each side holds from the start: the ones nearest its spawn zone.
var start_points: int = 0
## "ramps": any height step is a cliff unless one of the two cells is a ramp
## (marked by the half-way greys of the height PNG). Missing: only a step of
## two levels or more is a cliff (河城).
var explicit_ramps: bool = false


static func from_dict(d: Dictionary) -> MapConfig:
	var c: MapConfig = MapConfig.new()
	var files: Dictionary = d.get("files", {})
	var sz: Dictionary = d.get("size", {})
	c.version = int(d.get("version", 1))
	c.id = str(d.get("id", ""))
	c.name = str(d.get("name", c.id))
	c.terrain_file = str(files.get("terrain", "terrain.png"))
	var h: Variant = files.get("height")
	c.height_file = "" if h == null else str(h)
	if c.version >= 2:
		c.works_file = str(files.get("works", "works.png"))
	c.size = Vector2i(int(sz.get("w", 0)), int(sz.get("h", 0)))
	c.meters_per_cell = float(d.get("metersPerCell", 20.0))
	c.weight_cap = int(d.get("weightCap", 0))
	c.deck_size = int(d.get("deckSize", 0))
	c.hand_size = int(d.get("handSize", 0))
	c.start_supply = int(d.get("startSupply", 0))
	c.supply_cap = int(d.get("supplyCap", 0))
	c.victory_points = int(d.get("victoryPoints", 0))
	c.time_limit_sec = int(d.get("timeLimitSec", 0))
	c.start_points = int(d.get("startPoints", 0))
	c.explicit_ramps = str(d.get("cliffs", "")) == "ramps"
	return c
