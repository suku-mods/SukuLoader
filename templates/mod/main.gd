extends Node
## __NAME__: what this mod does.
##
## SukuLoader creates this node when the game starts (before the first scene)
## and adds it to the scene tree. API: SukuLoader/docs/api.md.

const ID := "__ID__"

var mod_dir: String  # set by the loader: this mod's folder
var loader: Node     # set by the loader: the SukuLoader API


func _ready() -> void:
	loader.log_info("%s: ready" % ID)
