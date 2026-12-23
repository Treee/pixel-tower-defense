"""Generates docs/codemap: a map of the codebase for people and for Claude.

    python tools/codemap/codemap.py           write docs/codemap
    python tools/codemap/codemap.py --check   exit 1 if docs/codemap is out of date

Reads every project .gd with tree-sitter (no Godot needed, so a git hook can run it), plus the
.tscn/.tres files and the compute shaders, and writes:
  index.md      every script by folder: what it is, what it extends, how many scripts use it
  scripts/*.md  one page per script: its doc, signals, properties, constants, methods (with
                their ## doc comments), the scenes and resources it sits in, what it uses and
                what uses it
  signals.md    every project signal: where it is emitted and who connects to it
  scenes.md     every scene: its scripted nodes, sub-scenes and connections
  shaders.md    every compute shader: includes, bindings, push constants (std430 size),
                workgroup size, who loads it; and a binding table per shader folder
  browse.html   the same map as one browsable page (search, dependency graph, signals, scenes,
                shaders), from browse_template.html with the data embedded; not committed

No line numbers on purpose: the pages change only when an API, a doc comment or a dependency
changes, so their git diffs read as API changes. For lines and exact references use the Godot
language server (lsp_symbols, lsp_references).
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path

try:
    import tree_sitter as ts
    import tree_sitter_gdscript as tsg
except ImportError:
    sys.exit("codemap: needs tree-sitter: pip install -r tools/codemap/requirements.txt")

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs" / "codemap"
BROWSE = OUT / "browse.html"  # gitignored: rebuilt on every run, open it in a browser
SKIP = ("addons/", ".godot/")
SIGNAL_CALLS = ("emit", "connect", "disconnect")


# ---------------------------------------------------------------- model

@dataclass
class Member:
    kind: str  # signal, var, const, enum, method
    name: str
    sig: str
    doc: str = ""
    static: bool = False

    @property
    def private(self) -> bool:
        return self.name.startswith("_") and self.name != "_init"


@dataclass
class SignalSite:
    signal: str
    call: str  # emit, connect, disconnect
    script: str  # page name of the script the call is in
    func: str  # enclosing function, "" at class level
    handler: str = ""  # first argument of a connect
    bare: bool = True  # called on the signal itself (own signal), not on obj.signal
    receiver: str = ""  # obj in obj.signal.connect(...)
    receiver_type: str = ""  # obj's declared type, when found


@dataclass
class Script:
    path: str
    class_name: str = ""
    extends: str = ""
    doc: str = ""
    tool: bool = False
    members: list[Member] = field(default_factory=list)
    inner: list[Script] = field(default_factory=list)
    idents: set[str] = field(default_factory=set)
    res_paths: set[str] = field(default_factory=set)
    var_types: dict[str, str] = field(default_factory=dict)
    page: str = ""

    def of(self, kind: str, private: bool = False) -> list[Member]:
        return [m for m in self.members if m.kind == kind and m.private == private]


@dataclass
class SceneNode:
    path: str
    type: str = ""
    script: str = ""  # res path
    instance: str = ""  # res path


@dataclass
class Scene:
    path: str
    nodes: list[SceneNode] = field(default_factory=list)
    connections: list[tuple[str, str, str, str]] = field(default_factory=list)  # signal, from, to, method
    script: str = ""  # a .tres resource's script


# ---------------------------------------------------------------- helpers

def git_files(*patterns: str) -> list[str]:
    out = subprocess.check_output(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard", *patterns], cwd=ROOT
    ).decode("utf-8")
    return sorted({f for f in out.splitlines() if f and not f.startswith(SKIP) and (ROOT / f).exists()})


def res(path: str) -> str:
    return "res://" + path


def unres(path: str) -> str:
    return path[len("res://"):] if path.startswith("res://") else path


def squash(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def short(text: str, limit: int = 50) -> str:
    s = squash(text)
    return s if len(s) <= limit else ""


BB = [
    (re.compile(r"\[(?:member|signal|constant|enum|annotation|theme_item) ([^\]]+)\]"), r"`\1`"),
    (re.compile(r"\[method ([^\]]+)\]"), r"`\1()`"),
    (re.compile(r"\[param ([^\]]+)\]"), r"*\1*"),
    (re.compile(r"\[code\](.*?)\[/code\]"), r"`\1`"),
    (re.compile(r"\[b\](.*?)\[/b\]"), r"**\1**"),
    (re.compile(r"\[i\](.*?)\[/i\]"), r"*\1*"),
    (re.compile(r"\[kbd\](.*?)\[/kbd\]"), r"`\1`"),
    (re.compile(r"\[br\]"), "  \n"),
    (re.compile(r"\[([A-Z][A-Za-z0-9_]*)\]"), r"`\1`"),
]


def bbcode_to_md(text: str) -> str:
    for pattern, repl in BB:
        text = pattern.sub(repl, text)
    return text


def doc_from_lines(lines: list[str]) -> str:
    """## comment lines → markdown: lines join into paragraphs; blank ## lines and list items break."""
    paras: list[str] = []
    cur: list[str] = []
    for raw in lines:
        line = raw.strip()[2:]
        line = line[1:] if line.startswith(" ") else line
        stripped = line.strip()
        if not stripped:
            if cur:
                paras.append(" ".join(cur))
                cur = []
            paras.append("")
            continue
        if stripped.startswith(("- ", "* ")) or re.match(r"\d+\. ", stripped):
            if cur:
                paras.append(" ".join(cur))
            cur = [stripped]
        else:
            cur.append(stripped)
    if cur:
        paras.append(" ".join(cur))
    text = "\n".join(paras).strip()
    text = re.sub(r"\n(?!\n|- |\* |\d+\. )", "\n\n", text)  # paragraphs, list items stay tight
    text = re.sub(r"\n{3,}", "\n\n", text)
    return bbcode_to_md(text)


def first_sentence(doc: str) -> str:
    para = doc.split("\n\n")[0].split("\n")[0]
    m = re.search(r"(?<!e\.g)(?<!i\.e)(?<!\d)[.!?](\s|$)", para)
    sentence = (para[: m.start() + 1] if m else para).strip()
    if len(sentence) > 160 and ": " in sentence[:160]:
        sentence = sentence[: sentence.index(": ")] + "…"
    elif len(sentence) > 160:
        sentence = sentence[:157].rsplit(" ", 1)[0] + "…"
    return sentence


def indent(text: str, spaces: int = 2) -> str:
    pad = " " * spaces
    return "\n".join(pad + line if line else "" for line in text.splitlines())


# ---------------------------------------------------------------- GDScript

LANGUAGE = ts.Language(tsg.language())  # kept alive: the parser and nodes point into it
PARSER = ts.Parser(LANGUAGE)


class GdReader:
    def __init__(self, path: str):
        self.path = path
        self.src = (ROOT / path).read_bytes()
        self.tree = PARSER.parse(self.src)
        self.sites: list[SignalSite] = []

    def text(self, node) -> str:
        return self.src[node.start_byte:node.end_byte].decode("utf-8")

    def doc_above(self, siblings: list, index: int) -> str:
        """The ## block directly above siblings[index] (no blank line), or a trailing ## on its row."""
        node = siblings[index]
        lines: list[str] = []
        row = node.start_point.row
        j = index - 1
        while j >= 0:
            c = siblings[j]
            if c.type != "comment" or c.end_point.row != row - 1 or not self.text(c).startswith("##"):
                break
            if j > 0 and siblings[j - 1].type != "comment" and siblings[j - 1].end_point.row == c.start_point.row:
                break  # a trailing comment of the member before
            lines.insert(0, self.text(c))
            row = c.start_point.row
            j -= 1
        if not lines and index + 1 < len(siblings):
            nxt = siblings[index + 1]
            if nxt.type == "comment" and nxt.start_point.row == node.end_point.row and self.text(nxt).startswith("##"):
                lines = [self.text(nxt)]
        return doc_from_lines(lines)

    def read(self) -> Script:
        script = Script(path=self.path)
        root = self.tree.root_node
        children = list(root.children)
        # The class doc: the first ## block at the top, before any member.
        class_doc: list[str] = []
        prev_row = -1
        for c in children:
            if c.type in ("class_name_statement", "extends_statement") or (c.type == "annotation"):
                if class_doc:
                    break
                continue
            if c.type == "comment" and self.text(c).startswith("##"):
                if class_doc and c.start_point.row != prev_row + 1:
                    break
                class_doc.append(self.text(c))
                prev_row = c.end_point.row
                continue
            break
        script.doc = doc_from_lines(class_doc)
        doc_rows = len(class_doc)
        self.read_body(script, children, skip_doc_rows=doc_rows)
        self.collect_refs(root, script)
        self.collect_types(script)
        for site in self.sites:
            site.receiver_type = script.var_types.get(site.receiver, "")
        return script

    def read_body(self, script: Script, children: list, skip_doc_rows: int = 0) -> None:
        class_doc_end = -1
        if skip_doc_rows:
            seen = 0
            for i, c in enumerate(children):
                if c.type == "comment" and self.text(c).startswith("##"):
                    seen += 1
                    if seen == skip_doc_rows:
                        class_doc_end = i
                        break
        for i, c in enumerate(children):
            t = c.type
            if t == "class_name_statement":
                script.class_name = self.text(c.child_by_field_name("name") or c.named_children[0])
                ext = next((x for x in c.named_children if x.type == "extends_statement"), None)
                if ext:
                    script.extends = squash(self.text(ext)).removeprefix("extends ").strip()
                continue
            if t == "extends_statement":
                script.extends = squash(self.text(c)).removeprefix("extends ").strip()
                continue
            if t == "annotation" and self.text(c).strip() == "@tool":
                script.tool = True
                continue
            if t not in ("signal_statement", "variable_statement", "const_statement", "enum_definition",
                         "function_definition", "constructor_definition", "class_definition"):
                continue
            doc = self.doc_above(children, i)
            if class_doc_end >= 0 and i - 1 == class_doc_end:
                doc = ""  # the block above is the class doc
            if t == "class_definition":
                inner = Script(path=self.path, doc=doc)
                inner.class_name = self.text(c.child_by_field_name("name"))
                ext = c.child_by_field_name("extends")
                if ext:
                    inner.extends = squash(self.text(ext)).removeprefix("extends ").strip()
                body = c.child_by_field_name("body")
                if body:
                    self.read_body(inner, list(body.children))
                script.inner.append(inner)
                continue
            member = self.member(c, t, doc)
            if member:
                script.members.append(member)

    def member(self, c, t: str, doc: str) -> Member | None:
        name_node = c.child_by_field_name("name")
        name = self.text(name_node) if name_node else ""
        if t == "signal_statement":
            params = next((x for x in c.named_children if x.type == "parameters"), None)
            return Member("signal", name, name + (squash(self.text(params)) if params else ""), doc)
        if t in ("variable_statement", "const_statement"):
            typ = c.child_by_field_name("type")
            val = c.child_by_field_name("value")
            sig = name
            if typ is not None and typ.type == "inferred_type":
                v = short(self.text(val)) if val else ""
                sig += f" := {v}" if v else ""
            elif typ is not None:
                sig += f": {squash(self.text(typ))}"
                v = short(self.text(val)) if val else ""
                sig += f" = {v}" if v else ""
            elif val is not None:
                v = short(self.text(val))
                sig += f" = {v}" if v else ""
            ann = next((x for x in c.named_children if x.type == "annotations"), None)
            if ann:
                sig = " ".join(squash(self.text(a)) for a in ann.named_children) + " " + sig
            static = any(x.type == "static_keyword" for x in c.children)
            return Member("var" if t == "variable_statement" else "const", name, sig, doc, static)
        if t == "enum_definition":
            body = c.child_by_field_name("body")
            names = [self.text(e.child_by_field_name("left") or e) for e in body.named_children] if body else []
            label = name or "(unnamed)"
            return Member("enum", label, f"{label} {{ {', '.join(names)} }}", doc)
        if t in ("function_definition", "constructor_definition"):
            name = name or "_init"
            params = c.child_by_field_name("parameters")
            ret = c.child_by_field_name("return_type")
            sig = name + (squash(self.text(params)) if params else "()")
            if ret is not None:
                sig += f" -> {squash(self.text(ret))}"
            static = any(x.type == "static_keyword" for x in c.children)
            return Member("method", name, sig, doc, static)
        return None

    def collect_refs(self, root, script: Script) -> None:
        stack = [root]
        while stack:
            n = stack.pop()
            t = n.type
            if t == "identifier":
                script.idents.add(self.text(n))
            elif t == "string":
                for m in re.finditer(r"res://[^\"']+", self.text(n)):
                    script.res_paths.add(m.group(0))
            elif t == "attribute":
                self.signal_attr(n)
            elif t == "attribute_call":
                self.signal_site(n)
            elif t == "call":
                self.signal_site_call(n)
            if t != "comment":
                stack.extend(n.children)

    def enclosing_func(self, n) -> str:
        p = n.parent
        while p is not None:
            if p.type == "function_definition":
                nm = p.child_by_field_name("name")
                return self.text(nm) if nm else ""
            if p.type == "constructor_definition":
                return "_init"
            p = p.parent
        return ""

    def first_arg(self, n) -> str:
        args = n.child_by_field_name("arguments") or next(
            (x for x in n.named_children if x.type == "arguments"), None)
        if args is None or not args.named_children:
            return ""
        return squash(self.text(args.named_children[0]))

    def signal_site(self, n) -> None:
        method = n.named_children[0] if n.named_children else None
        if method is None or method.type != "identifier":
            return
        call = self.text(method)
        if call == "emit_signal" or (call in ("connect", "disconnect")
                                     and self.first_arg(n).startswith(('"', "&\""))):
            sig = self.first_arg(n).strip('&"')  # old style: obj.connect("name", callable)
            handler = ""
            args = next((x for x in n.named_children if x.type == "arguments"), None)
            if call == "connect" and args is not None and len(args.named_children) > 1:
                handler = squash(self.text(args.named_children[1]))
            self.sites.append(SignalSite(sig, "emit" if call == "emit_signal" else call, "", self.enclosing_func(n),
                                         handler, bare=True))

    def signal_attr(self, n) -> None:
        """sig.emit(...), obj.sig.connect(h), and emit used as a value: sig.emit.call_deferred(x),
        other.sig.connect(sig.emit) (a relay)."""
        parts = n.named_children
        for k in range(1, len(parts)):
            part = parts[k]
            if part.type == "attribute_call":
                head = part.named_children[0] if part.named_children else None
                call = self.text(head) if head is not None and head.type == "identifier" else ""
            elif part.type == "identifier":
                call = self.text(part)
            else:
                continue
            if call not in SIGNAL_CALLS or parts[k - 1].type != "identifier":
                continue
            if (part.type == "attribute_call" and call != "emit"
                    and self.first_arg(part).startswith(('"', '&"'))):
                continue  # old style obj.connect("name", ...): signal_site handles it
            handler = self.first_arg(part) if part.type == "attribute_call" and call != "emit" else ""
            if handler.startswith("func"):
                handler = "(lambda)"
            bare = k == 1 or (k == 2 and self.text(parts[0]) == "self")
            receiver = self.text(parts[k - 2]) if k >= 2 and parts[k - 2].type == "identifier" else ""
            self.sites.append(SignalSite(self.text(parts[k - 1]), call, "", self.enclosing_func(n), handler, bare,
                                         receiver=receiver))

    def collect_types(self, script: Script) -> None:
        """name → declared type for every typed variable, parameter and `:= Type.new()` in the file."""
        stack = [self.tree.root_node]
        while stack:
            n = stack.pop()
            stack.extend(n.children)
            if n.type == "variable_statement":
                name, typ, val = (n.child_by_field_name(f) for f in ("name", "type", "value"))
            elif n.type in ("typed_parameter", "typed_default_parameter"):
                name = n.named_children[0] if n.named_children else None
                typ, val = n.child_by_field_name("type"), n.child_by_field_name("value")
            else:
                continue
            if name is None or typ is None:
                continue
            if typ.type == "type":
                script.var_types[self.text(name)] = squash(self.text(typ))
            elif val is not None and (m := re.match(r"([A-Z]\w*)\.new\(", self.text(val))):
                script.var_types[self.text(name)] = m.group(1)

    def signal_site_call(self, n) -> None:
        fn = n.named_children[0] if n.named_children else None
        if fn is None or fn.type != "identifier" or self.text(fn) not in ("emit_signal", "connect"):
            return
        arg = self.first_arg(n)
        if not arg.startswith(('"', '&"')):
            return
        call = "emit" if self.text(fn) == "emit_signal" else "connect"
        args = next((x for x in n.named_children if x.type == "arguments"), None)
        handler = ""
        if call == "connect" and args is not None and len(args.named_children) > 1:
            handler = squash(self.text(args.named_children[1]))
        self.sites.append(SignalSite(arg.strip('&"'), call, "", self.enclosing_func(n), handler, True))


# ---------------------------------------------------------------- scenes and resources

ATTR = re.compile(r'(\w+)=("(?:[^"\\]|\\.)*"|ExtResource\("[^"]*"\)|\S+)')


def attrs(line: str) -> dict[str, str]:
    out = {}
    for k, v in ATTR.findall(line):
        out[k] = v[1:-1] if v.startswith('"') else v
    return out


def ext_id(value: str) -> str:
    m = re.search(r'ExtResource\("([^"]*)"\)', value)
    return m.group(1) if m else ""


def read_scene(path: str) -> Scene:
    scene = Scene(path=path)
    ext: dict[str, str] = {}
    current: SceneNode | None = None
    in_resource = False
    for line in (ROOT / path).read_text(encoding="utf-8").splitlines():
        if line.startswith("[ext_resource"):
            a = attrs(line)
            ext[a.get("id", "")] = a.get("path", "")
            continue
        if line.startswith("[node"):
            a = attrs(line)
            name, parent = a.get("name", ""), a.get("parent")
            node_path = "." if parent is None else name if parent == "." else f"{parent}/{name}"
            current = SceneNode(node_path, a.get("type", ""))
            if "instance" in a:
                current.instance = ext.get(ext_id(a["instance"]), "")
            scene.nodes.append(current)
            in_resource = False
            continue
        if line.startswith("[connection"):
            a = attrs(line)
            scene.connections.append((a.get("signal", ""), a.get("from", ""), a.get("to", ""), a.get("method", "")))
            current = None
            continue
        if line.startswith("["):
            current = None
            in_resource = line.startswith("[resource")
            continue
        if line.startswith("script = "):
            target = ext.get(ext_id(line), "")
            if current is not None:
                current.script = target
            elif in_resource:
                scene.script = target
    return scene


# ---------------------------------------------------------------- shaders

STD430 = {"float": (4, 4), "int": (4, 4), "uint": (4, 4), "bool": (4, 4),
          "vec2": (8, 8), "ivec2": (8, 8), "uvec2": (8, 8), "bvec2": (8, 8),
          "vec3": (12, 16), "ivec3": (12, 16), "uvec3": (12, 16), "bvec3": (12, 16),
          "vec4": (16, 16), "ivec4": (16, 16), "uvec4": (16, 16), "bvec4": (16, 16),
          "mat2": (16, 8), "mat3": (48, 16), "mat4": (64, 16)}


@dataclass
class Binding:
    set: int
    binding: int
    kind: str
    name: str
    detail: str


@dataclass
class Shader:
    path: str
    includes: list[str] = field(default_factory=list)
    bindings: list[Binding] = field(default_factory=list)
    push_fields: list[str] = field(default_factory=list)
    push_size: int | None = None
    local_size: str = ""
    doc: str = ""


def strip_c_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return re.sub(r"//[^\n]*", "", text)


def std430_size(fields: list[tuple[str, int]]) -> int | None:
    offset, max_align = 0, 4
    for typ, count in fields:
        if typ not in STD430:
            return None
        size, align = STD430[typ]
        if count > 1:
            size = ((size + align - 1) // align * align) * count
        offset = (offset + align - 1) // align * align + size
        max_align = max(max_align, align)
    return (offset + max_align - 1) // max_align * max_align


def read_shader(path: str) -> Shader:
    raw = (ROOT / path).read_text(encoding="utf-8")
    shader = Shader(path=path)
    # The header comment: the // lines at the top, after `#[compute]` and `#version`.
    lead = []
    for line in raw.splitlines():
        s = line.strip()
        if s.startswith(("#[", "#version")) or not s:
            if lead:
                break
            continue
        if s.startswith("//"):
            lead.append("//" + s.lstrip("/"))
            continue
        break
    shader.doc = doc_from_lines(lead)
    folder = str(Path(path).parent).replace("\\", "/")
    for m in re.finditer(r'#include\s+"([^"]+)"', raw):
        shader.includes.append((Path(folder) / m.group(1)).as_posix())
    code = strip_c_comments(raw)
    m = re.search(r"layout\s*\(\s*local_size_x\s*=\s*(\w+)(?:\s*,\s*local_size_y\s*=\s*(\w+))?"
                  r"(?:\s*,\s*local_size_z\s*=\s*(\w+))?", code)
    if m:
        shader.local_size = "×".join(g for g in m.groups() if g)
    for m in re.finditer(r"layout\s*\(([^)]*)\)\s*([^;{]*)([;{])", code):
        quals, decl = m.group(1), squash(m.group(2))
        if "push_constant" in quals:
            body = code[m.end():code.find("}", m.end())]
            fields: list[tuple[str, int]] = []
            for fm in re.finditer(r"(\w+)\s+([^;]+);", body):
                typ = fm.group(1)
                for part in fm.group(2).split(","):
                    am = re.match(r"\s*(\w+)\s*(?:\[\s*(\d+)\s*\])?", part)
                    if am:
                        count = int(am.group(2)) if am.group(2) else 1
                        fields.append((typ, count))
                        shader.push_fields.append(f"{typ} {am.group(1)}" + (f"[{count}]" if count > 1 else ""))
            shader.push_size = std430_size(fields)
            continue
        bm = re.search(r"binding\s*=\s*(\d+)", quals)
        if not bm:
            continue
        sm = re.search(r"set\s*=\s*(\d+)", quals)
        words = decl.split()
        access = " ".join(w for w in words if w in ("readonly", "writeonly"))
        fmt = next((q.strip() for q in quals.split(",") if re.fullmatch(r"\s*r\w*\d+\w*\s*", q)), "")
        if "buffer" in words:
            kind = "buffer"
            name = words[words.index("buffer") + 1] if words.index("buffer") + 1 < len(words) else "?"
        else:
            typ = next((w for w in words if "image" in w or "sampler" in w or "texture" in w), "")
            kind = typ or "uniform"
            name = words[-1] if words else "?"
        detail = " ".join(x for x in (fmt, access) if x)
        shader.bindings.append(Binding(int(sm.group(1)) if sm else 0, int(bm.group(1)), kind, name, detail))
    return shader


# ---------------------------------------------------------------- the map

class CodeMap:
    def __init__(self) -> None:
        self.scripts: list[Script] = []
        self.sites: list[SignalSite] = []
        self.by_path: dict[str, Script] = {}
        self.by_class: dict[str, Script] = {}
        self.autoloads: dict[str, str] = {}
        self.scenes: list[Scene] = []
        self.shaders: list[Shader] = []
        self.uses: dict[str, set[str]] = defaultdict(set)
        self.used_by: dict[str, set[str]] = defaultdict(set)

    def build(self) -> None:
        for path in git_files("*.gd"):
            reader = GdReader(path)
            script = reader.read()
            self.scripts.append(script)
            for s in reader.sites:
                s.script = path
            self.sites.extend(reader.sites)
        self.name_pages()
        for s in self.scripts:
            self.by_path[res(s.path)] = s
            if s.class_name:
                self.by_class[s.class_name] = s
        for s in self.sites:
            s.script = self.by_path[res(s.script)].page
        # obj.signal where obj's type isn't declared in the calling file (floating.quickbar.x): use the
        # type any script declares for that name, when all agree.
        seen: dict[str, set[str]] = defaultdict(set)
        for s in self.scripts:
            for name, typ in s.var_types.items():
                seen[name].add(typ)
        for site in self.sites:
            if site.receiver and not site.receiver_type and len(seen.get(site.receiver, ())) == 1:
                site.receiver_type = next(iter(seen[site.receiver]))
        self.read_autoloads()
        for path in git_files("*.tscn", "*.tres"):
            self.scenes.append(read_scene(path))
        for path in git_files("*.glsl", "*.glslinc"):
            self.shaders.append(read_shader(path))
        self.link()

    def name_pages(self) -> None:
        stems = defaultdict(int)
        for s in self.scripts:
            stems[Path(s.path).stem] += 1
        taken = {s.class_name for s in self.scripts if s.class_name}
        for s in self.scripts:
            stem = Path(s.path).stem
            if s.class_name:
                s.page = s.class_name
            elif stems[stem] == 1 and stem not in taken:
                s.page = stem
            else:
                s.page = s.path[:-3].replace("/", ".")

    def read_autoloads(self) -> None:
        text = (ROOT / "project.godot").read_text(encoding="utf-8")
        block = re.search(r"\[autoload\]\n(.*?)(?:\n\[|\Z)", text, re.S)
        if block:
            for name, path in re.findall(r'^(\w+)="\*?([^"]+)"', block.group(1), re.M):
                self.autoloads[name] = path

    def script_for(self, res_path: str) -> Script | None:
        if res_path.endswith(".tscn"):
            scene = next((sc for sc in self.scenes if res(sc.path) == res_path), None)
            root = scene.nodes[0] if scene and scene.nodes else None
            return self.by_path.get(root.script) if root and root.script else None
        return self.by_path.get(res_path)

    def link(self) -> None:
        names = dict(self.by_class)
        for name, path in self.autoloads.items():
            target = self.script_for(path)
            if target:
                names[name] = target
        for s in self.scripts:
            targets = {names[i].page for i in s.idents if i in names}
            targets |= {t.page for p in s.res_paths if (t := self.script_for(p))}
            ext = self.by_class.get(s.extends) or self.by_path.get(s.extends.strip('"'))
            if ext:
                targets.add(ext.page)
            for t in targets - {s.page}:
                self.uses[s.page].add(t)
                self.used_by[t].add(s.page)

    # ------------------------------------------------------------ pages

    def link_to(self, page: str, prefix: str = "") -> str:
        return f"[{page}]({prefix}{page}.md)"

    def is_test(self, page: str) -> bool:
        s = next((x for x in self.scripts if x.page == page), None)
        return bool(s and s.path.startswith("test/"))

    def page_list(self, pages: set[str], prefix: str = "") -> str:
        return ", ".join(self.link_to(p, prefix) for p in sorted(pages, key=str.lower))

    def script_page(self, s: Script) -> str:
        out = [f"# {s.page}", ""]
        head = [f"`{s.path}`"]
        if s.extends:
            ext = self.by_class.get(s.extends)
            head.append("extends " + (self.link_to(ext.page) if ext else f"`{s.extends}`"))
        if s.tool:
            head.append("`@tool`")
        autoload = next((n for n, p in self.autoloads.items() if self.script_for(p) is s), "")
        if autoload:
            head.append(f"autoload `{autoload}`")
        out += [" · ".join(head), ""]
        if s.doc:
            out += [s.doc, ""]
        out += self.members_md(s, 2)
        places = self.places_of(s)
        if places:
            out += ["## In scenes and resources", ""] + [f"- {p}" for p in places] + [""]
        shaders = sorted(unres(p) for p in s.res_paths if p.endswith((".glsl", ".gdshader")))
        if shaders:
            out += ["## Shaders", "", ", ".join(f"`{p}`" for p in shaders), ""]
        uses = self.uses.get(s.page, set())
        users = self.used_by.get(s.page, set())
        if uses:
            out += ["## Uses", "", self.page_list(uses), ""]
        game_users = {u for u in users if not self.is_test(u)}
        test_users = users - game_users
        if game_users:
            out += ["## Used by", "", self.page_list(game_users), ""]
        if test_users:
            out += ["## Tested by", "", self.page_list(test_users), ""]
        return "\n".join(out).rstrip() + "\n"

    def members_md(self, s: Script, level: int) -> list[str]:
        h = "#" * level
        out: list[str] = []

        def section(title: str, items: list[Member]) -> None:
            if not items:
                return
            out.extend([f"{h} {title}", ""])
            for m in items:
                prefix = "static " if m.static else ""
                line = f"- `{prefix}{m.sig}`"
                if m.doc:
                    doc = m.doc.split("\n\n")
                    line += f": {doc[0]}"
                    out.append(line)
                    out.extend(indent("\n" + p) for p in doc[1:])
                else:
                    out.append(line)
            out.append("")

        section("Signals", s.of("signal"))
        section("Properties", s.of("var"))
        consts = s.of("const")
        documented = [m for m in consts if m.doc]
        section("Constants", documented)
        plain = [m for m in consts if not m.doc]
        if plain:
            if not documented:
                out.extend([f"{h} Constants", ""])
            out.extend([("Also: " if documented else "") + ", ".join(f"`{m.sig}`" for m in plain), ""])
        section("Enums", s.of("enum"))
        section("Methods", s.of("method"))
        private = s.of("method", private=True)
        if private:
            out.extend([f"{h} Private methods", "", ", ".join(f"`{m.name}`" for m in private), ""])
        for inner in s.inner:
            ext = f" extends `{inner.extends}`" if inner.extends else ""
            out.extend([f"{h} class {inner.class_name}{ext}", ""])
            if inner.doc:
                out.extend([inner.doc, ""])
            out.extend(self.members_md(inner, level + 1))
        return out

    def places_of(self, s: Script) -> list[str]:
        places = []
        for sc in self.scenes:
            if sc.script == res(s.path):
                places.append(f"`{sc.path}` (resource)")
            for n in sc.nodes:
                if n.script == res(s.path):
                    places.append(f"`{sc.path}` node `{n.path}`" + (f" ({n.type})" if n.type else ""))
        return places

    def index_page(self) -> str:
        out = ["# Code map", "",
               "Generated by `tools/codemap/codemap.py` (a git pre-commit hook keeps it current; run it by hand "
               "after big changes). Don't edit these files. For line numbers and exact references use the Godot "
               "language server (`lsp_symbols`, `lsp_references`).", "",
               "Also: [signals](signals.md) (who emits and connects each signal) · [scenes](scenes.md) · "
               "[shaders](shaders.md) (bindings, push constants, includes).", ""]
        by_folder: dict[str, list[Script]] = defaultdict(list)
        for s in self.scripts:
            by_folder[str(Path(s.path).parent).replace("\\", "/")].append(s)
        for folder in sorted(by_folder):
            out += [f"## {folder}/", "", "| Script | Extends | Used by | What it is |", "|---|---|---|---|"]
            for s in sorted(by_folder[folder], key=lambda x: x.page.lower()):
                users = len({u for u in self.used_by.get(s.page, set()) if not self.is_test(u)})
                what = first_sentence(s.doc).replace("|", "\\|") if s.doc else ""
                out.append(f"| [{s.page}](scripts/{s.page}.md) | {s.extends.replace('|', '')} | "
                           f"{users or ''} | {what} |")
            out.append("")
        return "\n".join(out).rstrip() + "\n"

    def signal_entries(self) -> list[dict]:
        """Every declared signal with where it is emitted and connected (code and scenes), per script.
        Shared by signals.md and the browsable page."""
        declared: dict[str, list[Script]] = defaultdict(list)
        for s in self.scripts:
            for m in s.of("signal"):
                declared[m.name].append(s)
            for inner in s.inner:
                for m in inner.of("signal"):
                    declared[m.name].append(s)
        scene_conns: dict[tuple[str, str], list[str]] = defaultdict(list)
        for sc in self.scenes:
            nodes = {n.path: n for n in sc.nodes}
            for sig, frm, to, method in sc.connections:
                src = nodes.get(frm)
                if src and src.script and (owner := self.by_path.get(src.script)):
                    scene_conns[(owner.page, sig)].append(f"`{sc.path}`: `{frm}` → `{to}`.`{method}`")
        entries = []
        for s in sorted(self.scripts, key=lambda x: x.page.lower()):
            for m in s.of("signal") + [m for inner in s.inner for m in inner.of("signal")]:
                shared = len(declared[m.name]) > 1

                def belongs(x: SignalSite) -> bool:
                    if not shared:
                        return True
                    if x.bare:
                        return x.script == s.page
                    return not x.receiver_type or x.receiver_type == s.class_name

                def guess(x: SignalSite) -> str:
                    return " (?)" if shared and not x.bare and not x.receiver_type else ""

                mine = [x for x in self.sites if x.signal == m.name and belongs(x)]
                emits = sorted({self.where(x) + guess(x) for x in mine if x.call == "emit"})
                conns = sorted({self.where(x) + (f" → `{x.handler}`" if x.handler else "") + guess(x)
                                for x in mine if x.call == "connect"})
                entries.append({"script": s.page, "name": m.name, "sig": m.sig, "doc": m.doc, "shared": shared,
                                "emits": emits, "code_conns": conns,
                                "scene_conns": scene_conns.get((s.page, m.name), [])})
        return entries

    def signals_page(self) -> str:
        out = ["# Signals", "",
               "Every signal a project script declares, with where it is emitted and who connects to it "
               "(code and scenes). Matched by name, and for a name several scripts declare (*shared*) by the "
               "declared type of the object it is called on; *(?)* marks a call whose object type wasn't found. "
               "Exact answers: `lsp_references`. Generated by `tools/codemap/codemap.py`.", ""]
        current = None
        for e in self.signal_entries():
            if e["script"] != current:
                if current is not None:
                    out.append("")
                current = e["script"]
                out += [f"## {self.link_to(current, 'scripts/')}", ""]
            out.append(f"- **{e['name']}**" + (" *(shared)*" if e["shared"] else ""))
            out.append(f"  - emitted in: {', '.join(e['emits']) if e['emits'] else '(nowhere found)'}")
            conns = e["code_conns"] + e["scene_conns"]
            if conns:
                out.append(f"  - connected in: {', '.join(conns)}")
        out.append("")
        return "\n".join(out).rstrip() + "\n"

    def where(self, site: SignalSite) -> str:
        return f"{site.script}.{site.func}" if site.func else site.script

    def scenes_page(self) -> str:
        out = ["# Scenes", "",
               "Every scene: its nodes with a script or a sub-scene, and its signal connections. Resources "
               "(`.tres`) with a script are listed at the end. Generated by `tools/codemap/codemap.py`.", ""]
        instanced_by: dict[str, set[str]] = defaultdict(set)
        for sc in self.scenes:
            for n in sc.nodes:
                if n.instance:
                    instanced_by[unres(n.instance)].add(sc.path)
        loaded_by: dict[str, set[str]] = defaultdict(set)
        for s in self.scripts:
            for p in s.res_paths:
                loaded_by[unres(p)].add(s.page)
        for sc in self.scenes:
            if not sc.path.endswith(".tscn"):
                continue
            out += [f"## {sc.path}", ""]
            for n in sc.nodes:
                parts = []
                if n.script:
                    s = self.by_path.get(n.script)
                    parts.append(self.link_to(s.page, "scripts/") if s else f"`{unres(n.script)}`")
                if n.instance:
                    parts.append(f"instance of `{unres(n.instance)}`")
                if parts or n.path == ".":
                    kind = f" ({n.type})" if n.type else ""
                    out.append(f"- `{n.path}`{kind}" + (": " + ", ".join(parts) if parts else ""))
            if sc.connections:
                out += ["", "Connections:"]
                out += [f"- `{frm}`.{sig} → `{to}`.`{method}`" for sig, frm, to, method in sc.connections]
            users = sorted(instanced_by.get(sc.path, set()))
            loaders = sorted(loaded_by.get(sc.path, set()), key=str.lower)
            if users:
                out += ["", "Instanced in: " + ", ".join(f"`{u}`" for u in users)]
            if loaders:
                out += ["", "Loaded by: " + self.page_list(set(loaders), "scripts/")]
            out.append("")
        res_rows = []
        for sc in self.scenes:
            if sc.path.endswith(".tres") and sc.script:
                s = self.by_path.get(sc.script)
                res_rows.append(f"- `{sc.path}`: " + (self.link_to(s.page, "scripts/") if s else f"`{sc.script}`"))
        if res_rows:
            out += ["## Resources with a script", ""] + res_rows + [""]
        return "\n".join(out).rstrip() + "\n"

    def shaders_page(self) -> str:
        out = ["# Compute shaders", "",
               "Includes, bindings, push constants and who loads each `.glsl`/`.glslinc`. The push-constant size "
               "is computed with std430 rules; Vulkan wants a multiple of 16 bytes. Generated by "
               "`tools/codemap/codemap.py`.", ""]
        loaded_by: dict[str, set[str]] = defaultdict(set)
        for s in self.scripts:
            for p in s.res_paths:
                loaded_by[unres(p)].add(s.page)
        included_by: dict[str, set[str]] = defaultdict(set)
        for sh in self.shaders:
            for inc in sh.includes:
                included_by[inc].add(Path(sh.path).name)
        by_folder: dict[str, list[Shader]] = defaultdict(list)
        for sh in self.shaders:
            by_folder[str(Path(sh.path).parent).replace("\\", "/")].append(sh)
        # Heading anchors in page order; a name seen before gets -1, -2.. (GitHub's rule for repeated headings).
        anchors: dict[str, str] = {}
        seen: dict[str, int] = defaultdict(int)
        for folder in sorted(by_folder):
            for sh in sorted(by_folder[folder], key=lambda x: x.path):
                base = re.sub(r"[^a-z0-9_-]", "", Path(sh.path).name.lower())
                anchors[sh.path] = base + (f"-{seen[base]}" if seen[base] else "")
                seen[base] += 1
        for folder in sorted(by_folder):
            shaders = by_folder[folder]
            out += [f"## {folder}/", ""]
            # Each shader numbers its own bindings, so list them per buffer/image name: who binds it, where.
            table: dict[str, list[str]] = defaultdict(list)
            kinds: dict[str, set[str]] = defaultdict(set)
            for sh in shaders:
                for b in sh.bindings:
                    slot = f"{b.binding}" if b.set == 0 else f"{b.set}.{b.binding}"
                    access = f" {b.detail.split()[-1]}" if b.detail.endswith(("readonly", "writeonly")) else ""
                    table[b.name].append(f"{Path(sh.path).stem} {slot}{access}")
                    kinds[b.name].add(b.kind)
            out += ["| Shader | What it is |", "|---|---|"]
            for sh in sorted(shaders, key=lambda x: x.path):
                out.append(f"| [{Path(sh.path).name}](#{anchors[sh.path]}) | {first_sentence(sh.doc).replace('|', '/')} |")
            out.append("")
            if table:
                out += ["### Buffers and images", "",
                        "Every binding name and the shaders that bind it (shader, binding number, access).", "",
                        "| Name | Kind | Bound in |", "|---|---|---|"]
                for name in sorted(table, key=str.lower):
                    out.append(f"| `{name}` | {', '.join(sorted(kinds[name]))} | {', '.join(sorted(table[name]))} |")
                out.append("")
            for sh in sorted(shaders, key=lambda x: x.path):
                out += [f"### {Path(sh.path).name}", ""]
                if sh.doc:
                    out += [sh.doc, ""]
                facts = []
                if sh.local_size:
                    facts.append(f"workgroup {sh.local_size}")
                if sh.includes:
                    facts.append("includes " + ", ".join(f"`{Path(i).name}`" for i in sh.includes))
                inc_by = included_by.get(sh.path)
                if inc_by:
                    facts.append("included by " + ", ".join(f"`{x}`" for x in sorted(inc_by)))
                loaders = loaded_by.get(sh.path)
                if loaders:
                    facts.append("loaded by " + self.page_list(loaders, "scripts/"))
                out += [f"- {f}" for f in facts]
                if sh.bindings:
                    out.append("- bindings: " + "; ".join(
                        f"{b.binding} `{b.name}` {b.kind}" + (f" ({b.detail})" if b.detail else "")
                        for b in sorted(sh.bindings, key=lambda b: (b.set, b.binding))))
                if sh.push_fields:
                    size = f"{sh.push_size} bytes" if sh.push_size is not None else "size unknown"
                    warn = " **not a multiple of 16**" if sh.push_size and sh.push_size % 16 else ""
                    out.append(f"- push constants ({size}{warn}): " + ", ".join(f"`{f}`" for f in sh.push_fields))
                out.append("")
        gd_shaders = git_files("*.gdshader")
        if gd_shaders:
            out += ["## Canvas and spatial shaders (.gdshader)", ""]
            for p in gd_shaders:
                users = {s.page for s in self.scripts if res(p) in s.res_paths}
                scenes = sorted(sc.path for sc in self.scenes
                                if res(p) in (ROOT / sc.path).read_text(encoding="utf-8"))
                where = []
                if users:
                    where.append(self.page_list(users, "scripts/"))
                where += [f"`{x}`" for x in scenes]
                out.append(f"- `{p}`" + (": " + ", ".join(where) if where else ""))
            out.append("")
        return "\n".join(out).rstrip() + "\n"

    # ------------------------------------------------------------ browsable page

    def loaded_by(self) -> dict[str, set[str]]:
        """Project path → pages of the scripts naming it in a res:// string."""
        out: dict[str, set[str]] = defaultdict(set)
        for s in self.scripts:
            for p in s.res_paths:
                out[unres(p)].add(s.page)
        return out

    def browse_data(self) -> dict:
        """The whole map as plain data for docs/codemap/browse.html (same facts as the markdown pages)."""
        def members(s: Script) -> list[dict]:
            return [{"kind": m.kind, "name": m.name, "sig": m.sig, "doc": m.doc, "static": m.static,
                     "private": m.private} for m in s.members]

        def inner(s: Script) -> list[dict]:
            return [{"name": i.class_name, "extends": i.extends, "doc": i.doc, "members": members(i)}
                    for i in s.inner]

        loaded = self.loaded_by()
        scripts = []
        for s in sorted(self.scripts, key=lambda x: x.path):
            ext = self.by_class.get(s.extends)
            users = self.used_by.get(s.page, set())
            scripts.append({
                "page": s.page, "path": s.path, "folder": str(Path(s.path).parent).replace("\\", "/"),
                "class_name": s.class_name, "extends": s.extends, "extends_page": ext.page if ext else "",
                "tool": s.tool, "test": s.path.startswith("test/"),
                "autoload": next((n for n, p in self.autoloads.items() if self.script_for(p) is s), ""),
                "doc": s.doc, "summary": first_sentence(s.doc) if s.doc else "",
                "members": members(s), "inner": inner(s), "places": self.places_of(s),
                "shaders": sorted(unres(p) for p in s.res_paths if p.endswith((".glsl", ".gdshader"))),
                "uses": sorted(self.uses.get(s.page, set()), key=str.lower),
                "used_by": sorted((u for u in users if not self.is_test(u)), key=str.lower),
                "tested_by": sorted((u for u in users if self.is_test(u)), key=str.lower),
            })
        instanced: dict[str, set[str]] = defaultdict(set)
        for sc in self.scenes:
            for n in sc.nodes:
                if n.instance:
                    instanced[unres(n.instance)].add(sc.path)
        scenes, resources = [], []
        for sc in self.scenes:
            if sc.path.endswith(".tres"):
                if sc.script:
                    owner = self.by_path.get(sc.script)
                    resources.append({"path": sc.path, "script": owner.page if owner else unres(sc.script)})
                continue
            nodes = []
            for n in sc.nodes:
                owner = self.by_path.get(n.script) if n.script else None
                nodes.append({"path": n.path, "type": n.type,
                              "script": owner.page if owner else unres(n.script),
                              "instance": unres(n.instance)})
            scenes.append({"path": sc.path, "nodes": nodes,
                           "connections": [list(c) for c in sc.connections],
                           "instanced_in": sorted(instanced.get(sc.path, set())),
                           "loaded_by": sorted(loaded.get(sc.path, set()), key=str.lower)})
        included: dict[str, set[str]] = defaultdict(set)
        for sh in self.shaders:
            for inc in sh.includes:
                included[inc].add(sh.path)
        shaders = [{"path": sh.path, "folder": str(Path(sh.path).parent).replace("\\", "/"), "doc": sh.doc,
                    "local_size": sh.local_size, "includes": sh.includes,
                    "included_by": sorted(included.get(sh.path, set())),
                    "loaded_by": sorted(loaded.get(sh.path, set()), key=str.lower),
                    "bindings": [{"set": b.set, "binding": b.binding, "kind": b.kind, "name": b.name,
                                  "detail": b.detail}
                                 for b in sorted(sh.bindings, key=lambda b: (b.set, b.binding))],
                    "push_fields": sh.push_fields, "push_size": sh.push_size}
                   for sh in sorted(self.shaders, key=lambda x: x.path)]
        gdshaders = []
        for p in git_files("*.gdshader"):
            gdshaders.append({"path": p, "loaded_by": sorted(loaded.get(p, set()), key=str.lower),
                              "scenes": sorted(sc.path for sc in self.scenes
                                               if res(p) in (ROOT / sc.path).read_text(encoding="utf-8"))})
        return {"scripts": scripts, "signals": self.signal_entries(), "scenes": scenes,
                "resources": resources, "shaders": shaders, "gdshaders": gdshaders,
                "autoloads": self.autoloads}

    def browse_page(self) -> str:
        """browse.html: the viewer template with the map's data embedded, so it opens from disk."""
        template = (Path(__file__).parent / "browse_template.html").read_text(encoding="utf-8")
        data = json.dumps(self.browse_data(), ensure_ascii=False, separators=(",", ":"))
        data = data.replace("</", "<\\/")  # never close the <script> early
        return template.replace("/*CODEMAP_DATA*/null", data, 1)

    def pages(self) -> dict[Path, str]:
        pages = {OUT / "index.md": self.index_page(),
                 OUT / "signals.md": self.signals_page(),
                 OUT / "scenes.md": self.scenes_page(),
                 OUT / "shaders.md": self.shaders_page()}
        for s in self.scripts:
            pages[OUT / "scripts" / f"{s.page}.md"] = self.script_page(s)
        return pages


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--check", action="store_true", help="exit 1 if docs/codemap is out of date")
    args = ap.parse_args()
    cmap = CodeMap()
    cmap.build()
    pages = cmap.pages()
    existing = set((OUT / "scripts").glob("*.md")) if (OUT / "scripts").exists() else set()
    stale = existing - set(pages)
    changed = [p for p, text in pages.items()
               if not p.exists() or p.read_text(encoding="utf-8") != text]
    if args.check:
        for p in changed + sorted(stale):
            print("out of date:", p.relative_to(ROOT).as_posix())
        return 1 if changed or stale else 0
    for p in stale:
        p.unlink()
    for p in changed:
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(pages[p], encoding="utf-8", newline="\n")
    BROWSE.write_text(cmap.browse_page(), encoding="utf-8", newline="\n")
    print(f"codemap: {len(cmap.scripts)} scripts, {len(cmap.scenes)} scenes/resources, "
          f"{len(cmap.shaders)} shaders; {len(changed)} pages written, {len(stale)} removed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
