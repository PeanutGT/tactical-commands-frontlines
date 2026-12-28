class_name ShotEvent
extends RefCounted
## Something a round did that can be seen (RoundFlight.events). The
## simulation never reads these back.

enum Kind {
	TRACER,  ## a bullet going from `at` to `to` in `seconds`
	MUZZLE,  ## a gun of `size` firing at `at` towards `to`
	DUST,    ## something solid of `size` striking earth, stone or wood
	SPARK,   ## striking armour without going through
	GLANCE,  ## a bullet glancing off armour from `at` to `to`
	PIERCE,  ## going through armour
	BURST,   ## going off; `size` is the radius of its blast
}

var kind: Kind = Kind.TRACER
var tick: int = 0
var side: int = 0
## Squad, vehicle or card unit that fired (RoundFlight.shooter).
var by: int = 0
var at: Vector3 = Vector3.ZERO
var to: Vector3 = Vector3.ZERO
var size: float = 0.0
var seconds: float = 0.0
## A TRACER ends in a man (0), in the ground or cover (1) or on armour (2);
## a GLANCE starts this many seconds later.
var extra: float = 0.0
