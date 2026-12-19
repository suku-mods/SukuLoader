## Compile-checks GDScript files without the game: run by tools/check.sh
## with any headless Godot 4 (the editor binary or GDRE Tools).
## Errors print to stderr, then one line per file: "<path>: OK" or "ERROR <n>".
extends SceneTree


func _init() -> void:
	var failed := 0
	for path in OS.get_cmdline_user_args():
		var script := GDScript.new()
		script.source_code = FileAccess.get_file_as_string(path)
		var err := script.reload()
		if err != OK:
			failed += 1
		printerr("%s: %s" % [path, "OK" if err == OK else "ERROR %d" % err])
	quit(1 if failed > 0 else 0)
