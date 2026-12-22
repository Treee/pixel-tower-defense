extends GutTest
## Every compute shader (.glsl) in the project compiles. The editor compiles a shader to SPIR-V
## when it imports it; this reads the stored result, so a broken shader fails here without
## starting the game. Edited shaders must be reimported in the editor first (gpu-world skill).

const ROOTS: Array[String] = ["res://game", "res://prototype"]


func test_every_compute_shader_compiles() -> void:
	var paths: Array[String] = []
	for root: String in ROOTS:
		_collect(root, paths)
	assert_gt(paths.size(), 0, "found compute shaders")
	for path: String in paths:
		# Loading a .glsl that was never imported hangs headless: report it instead.
		if not FileAccess.file_exists(path + ".import"):
			fail_test("%s is not imported yet: open the editor or reimport it" % path)
			continue
		var file: RDShaderFile = load(path) as RDShaderFile
		if file == null:
			fail_test("%s did not load as an RDShaderFile" % path)
			continue
		var error: String = file.get_spirv().compile_error_compute
		assert_eq(error, "", "%s compiles" % path)


func _collect(dir_path: String, paths: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_collect(dir_path.path_join(sub), paths)
	for file_name: String in dir.get_files():
		if file_name.get_extension() == "glsl":
			paths.append(dir_path.path_join(file_name))
