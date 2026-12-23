# test_shaders_compile

`test/unit/test_shaders_compile.gd` · extends `GutTest`

Every compute shader (.glsl) in the project compiles. The editor compiles a shader to SPIR-V when it imports it; this reads the stored result, so a broken shader fails here without starting the game. Edited shaders must be reimported in the editor first (gpu-world skill).

## Constants

`ROOTS: Array[String] = ["res://game", "res://prototype"]`

## Methods

- `test_every_compute_shader_compiles() -> void`

## Private methods

`_collect`
