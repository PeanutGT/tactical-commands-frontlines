class_name DoubleTap
extends RefCounted
## Tells a second press of the same number key from a first one.

## Two presses within this many ms count as a double tap.
const WITHIN_MS: int = 350

var _last: int = -1000000
var _last_ms: int = -1000000


## Key `n` is pressed at `now_ms`; true when it is the second tap.
func tap(n: int, now_ms: int) -> bool:
	var double: bool = n == _last and now_ms - _last_ms <= WITHIN_MS
	_last = -1000000 if double else n
	_last_ms = now_ms
	return double
