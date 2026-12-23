"""Smoke tests for the code map generator.

    tools/codemap/.venv/Scripts/python -m unittest discover tools/codemap
"""

import sys
import tempfile
import textwrap
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import codemap as cm  # noqa: E402


def write_temp(suffix: str, text: str) -> str:
    """A temporary file; its absolute path works where the readers expect a project path."""
    f = tempfile.NamedTemporaryFile("w", suffix=suffix, delete=False, encoding="utf-8")
    f.write(textwrap.dedent(text).lstrip())
    f.close()
    return f.name


GD = """
class_name Sample
extends Node
## What the class is. Second sentence.
##
## A second paragraph.

## Something happened at [param cell].
signal happened(cell: Vector2i)
signal quiet

@export var speed: float = 2.0 ## How fast.
var _hidden := 3

const LIMIT := 10

## Builds a [Sample] at [param at].
static func make(at: Vector2) -> Sample:
	return null

func _ready() -> void:
	happened.emit(Vector2i.ZERO)
	happened.emit.call_deferred(Vector2i.ONE)
	other.done.connect(_on_done)
	other.relayed.connect(happened.emit)
	happened.emit(&"tag")
	connect("old_style", _on_done)

func _on_done() -> void:
	pass

class Inner extends RefCounted:
	## An inner value.
	var value: int
"""


class GdScriptTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.reader = cm.GdReader(write_temp(".gd", GD))
        cls.script = cls.reader.read()

    def member(self, name):
        return next(m for m in self.script.members if m.name == name)

    def test_class_header_and_doc(self):
        s = self.script
        self.assertEqual(s.class_name, "Sample")
        self.assertEqual(s.extends, "Node")
        self.assertTrue(s.doc.startswith("What the class is."))
        self.assertIn("A second paragraph.", s.doc)
        self.assertEqual(cm.first_sentence(s.doc), "What the class is.")

    def test_member_docs_do_not_take_the_class_doc(self):
        self.assertEqual(self.member("happened").doc, "Something happened at *cell*.")
        self.assertEqual(self.member("quiet").doc, "")
        self.assertEqual(self.member("speed").doc, "How fast.")  # trailing ## on the same line

    def test_signatures(self):
        self.assertEqual(self.member("happened").sig, "happened(cell: Vector2i)")
        self.assertEqual(self.member("speed").sig, "@export speed: float = 2.0")
        make = self.member("make")
        self.assertTrue(make.static)
        self.assertEqual(make.sig, "make(at: Vector2) -> Sample")
        self.assertEqual(make.doc, "Builds a `Sample` at *at*.")
        self.assertTrue(self.member("_on_done").private)
        self.assertFalse(self.member("make").private)

    def test_inner_class(self):
        inner = self.script.inner[0]
        self.assertEqual((inner.class_name, inner.extends), ("Inner", "RefCounted"))
        self.assertEqual(inner.members[0].doc, "An inner value.")

    def test_signal_sites(self):
        sites = {(s.signal, s.call, s.bare, s.handler) for s in self.reader.sites}
        self.assertIn(("happened", "emit", True, ""), sites)  # plain, deferred and a string payload
        self.assertIn(("done", "connect", False, "_on_done"), sites)
        self.assertIn(("relayed", "connect", False, "happened.emit"), sites)
        self.assertIn(("old_style", "connect", True, "_on_done"), sites)
        self.assertNotIn("tag", {s.signal for s in self.reader.sites})  # an emit's string payload
        emits = [s for s in self.reader.sites if s.signal == "happened" and s.call == "emit"]
        self.assertEqual(len(emits), 4)  # emit, call_deferred, emit(&"tag"), the relay's happened.emit
        self.assertTrue(all(s.func == "_ready" for s in emits))


class ShaderTest(unittest.TestCase):
    def test_std430_size(self):
        self.assertEqual(cm.std430_size([("ivec2", 1), ("uint", 1), ("float", 1)]), 16)
        self.assertEqual(cm.std430_size([("float", 1), ("vec3", 1)]), 32)  # vec3 aligns to 16
        self.assertEqual(cm.std430_size([("float", 5)]), 20)
        self.assertIsNone(cm.std430_size([("Thing", 1)]))

    def test_read_shader(self):
        path = write_temp(".glsl", """
            #[compute]
            #version 450
            // Moves things
            // across the world. Two modes:
            // - A: one way.
            #include "common.glslinc"
            layout(local_size_x = 8, local_size_y = 8) in;
            layout(set = 0, binding = 0, r32ui) uniform restrict readonly uimage2D world;
            layout(set = 0, binding = 3, std430) restrict buffer Agents { uint data[]; };
            layout(push_constant, std430) uniform Params {
                ivec2 size;  // comment
                float dt, speed;
            } p;
        """)
        sh = cm.read_shader(path)
        self.assertEqual(sh.doc, "Moves things across the world. Two modes:\n- A: one way.")
        self.assertEqual(sh.local_size, "8×8")
        self.assertEqual([Path(i).name for i in sh.includes], ["common.glslinc"])
        self.assertEqual([(b.binding, b.name, b.kind) for b in sh.bindings],
                         [(0, "world", "uimage2D"), (3, "Agents", "buffer")])
        self.assertIn("readonly", sh.bindings[0].detail)
        self.assertEqual(sh.push_fields, ["ivec2 size", "float dt", "float speed"])
        self.assertEqual(sh.push_size, 16)


class SceneTest(unittest.TestCase):
    def test_read_scene(self):
        path = write_temp(".tscn", """
            [gd_scene format=3]
            [ext_resource type="Script" path="res://game/main.gd" id="1_a"]
            [ext_resource type="PackedScene" path="res://game/ui/hud.tscn" id="2_b"]
            [node name="Main" type="Node2D"]
            script = ExtResource("1_a")
            [node name="Hud" parent="." instance=ExtResource("2_b")]
            [node name="Label" type="Label" parent="Hud"]
            [connection signal="pressed" from="Hud" to="." method="_on_pressed"]
        """)
        sc = cm.read_scene(path)
        self.assertEqual([(n.path, n.script, n.instance) for n in sc.nodes], [
            (".", "res://game/main.gd", ""), ("Hud", "", "res://game/ui/hud.tscn"), ("Hud/Label", "", "")])
        self.assertEqual(sc.connections, [("pressed", "Hud", ".", "_on_pressed")])


class ProjectTest(unittest.TestCase):
    """The real project: the map builds and knows a few things that are true about it."""

    @classmethod
    def setUpClass(cls):
        cls.map = cm.CodeMap()
        cls.map.build()
        cls.pages = cls.map.pages()

    def page(self, rel):
        return self.pages[cm.OUT / rel]

    def test_builds_every_script(self):
        self.assertGreater(len(self.map.scripts), 100)
        self.assertEqual(len({s.page for s in self.map.scripts}), len(self.map.scripts))  # unique pages

    def test_player_actions_page(self):
        text = self.page("scripts/PlayerActions.md")
        self.assertIn("`build(at: Vector2, kind: int) -> int`", text)
        self.assertIn("[Buildings](Buildings.md)", text.split("## Uses")[1])
        self.assertIn("[BotPlayer](BotPlayer.md)", text.split("## Used by")[1])

    def test_signals_found(self):
        text = self.page("signals.md")
        self.assertNotIn("nowhere found", text)
        self.assertIn("PlayerActions.build", text)

    def test_shaders_page(self):
        text = self.page("shaders.md")
        self.assertIn("### turrets.glsl", text)
        self.assertIn("| [turrets.glsl](#turretsglsl) | ", text)
        self.assertNotIn("not a multiple of 16", text)


if __name__ == "__main__":
    unittest.main()
