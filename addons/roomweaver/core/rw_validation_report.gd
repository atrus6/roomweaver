@tool
class_name RWValidationReport
extends RefCounted

## Errors make a level invalid; warnings are informational.

var errors : PackedStringArray = []
var warnings : PackedStringArray = []
## Why each failed attempt was rejected (stage: reason).
var attempt_failures : PackedStringArray = []
var attempts : int = 0
var generation_msec : float = 0.0


func error(msg : String) -> void:
	errors.append(msg)


func warn(msg : String) -> void:
	warnings.append(msg)


func ok() -> bool:
	return errors.is_empty()


func _to_string() -> String:
	var s := "RWValidationReport: %s after %d attempt(s), %.1f ms" % ["OK" if ok() else "FAILED", attempts, generation_msec]
	for e in errors:
		s += "\n  error: " + e
	for w in warnings:
		s += "\n  warning: " + w
	if not ok():
		for f in attempt_failures:
			s += "\n  attempt: " + f
	return s
