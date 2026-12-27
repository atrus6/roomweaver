@tool
class_name RWStage
extends RefCounted

## One step of the generation pipeline. Override [method run]; return false
## (via ctx.fail(...)) to reject this attempt and retry with a new sub-seed.
## Replace or reorder stages on [member RWGenerator.stages] to customize.


func stage_name() -> String:
	return "stage"


func run(_ctx : RWContext) -> bool:
	return true
