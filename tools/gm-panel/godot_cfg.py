"""Zero-dependency parser and atomic writer for Godot 4 ConfigFile (.cfg) files.

Supports Godot Variant literals (Dictionaries, Arrays, Strings, ints, floats,
bools, null, and common constructors like Vector2/Vector3/Color/PackedStringArray).
"""

from __future__ import annotations

import os
import re
from pathlib import Path
from typing import Any


class GodotCfgError(ValueError):
    """Raised when a Godot ConfigFile cannot be parsed."""


class _VariantParser:
    def __init__(self, text: str) -> None:
        self.text = text
        self.n = len(text)
        self.i = 0

    def _skip_ws(self) -> None:
        while self.i < self.n and self.text[self.i] in " \t\r\n":
            self.i += 1

    def parse(self) -> Any:
        self._skip_ws()
        val = self._parse_value()
        self._skip_ws()
        return val

    def _parse_value(self) -> Any:
        self._skip_ws()
        if self.i >= self.n:
            return None
        ch = self.text[self.i]
        if ch == '"':
            return self._parse_string()
        if ch == "{":
            return self._parse_dict()
        if ch == "[":
            return self._parse_array()
        if ch == "-" or ch.isdigit():
            return self._parse_number()
        if self.text.startswith("true", self.i) and self._is_word_end(self.i + 4):
            self.i += 4
            return True
        if self.text.startswith("false", self.i) and self._is_word_end(self.i + 5):
            self.i += 5
            return False
        if self.text.startswith("null", self.i) and self._is_word_end(self.i + 4):
            self.i += 4
            return None
        if self.text.startswith("&\"", self.i):
            # Godot StringName &"foo"
            self.i += 1
            return self._parse_string()
        if ch.isalpha() or ch == "_":
            return self._parse_constructor_or_ident()
        raise GodotCfgError(f"Unexpected character {ch!r} at pos {self.i}")

    def _is_word_end(self, pos: int) -> bool:
        if pos >= self.n:
            return True
        return not (self.text[pos].isalnum() or self.text[pos] == "_")

    def _parse_string(self) -> str:
        assert self.text[self.i] == '"'
        self.i += 1
        out: list[str] = []
        while self.i < self.n:
            ch = self.text[self.i]
            self.i += 1
            if ch == '"':
                return "".join(out)
            if ch == "\\" and self.i < self.n:
                esc = self.text[self.i]
                self.i += 1
                if esc == "n":
                    out.append("\n")
                elif esc == "r":
                    out.append("\r")
                elif esc == "t":
                    out.append("\t")
                elif esc == '"':
                    out.append('"')
                elif esc == "\\":
                    out.append("\\")
                elif esc == "u" and self.i + 4 <= self.n:
                    hex_part = self.text[self.i : self.i + 4]
                    self.i += 4
                    out.append(chr(int(hex_part, 16)))
                else:
                    out.append(esc)
            else:
                out.append(ch)
        raise GodotCfgError("Unterminated string literal")

    def _parse_number(self) -> int | float:
        start = self.i
        if self.text[self.i] == "-":
            self.i += 1
        while self.i < self.n and self.text[self.i].isdigit():
            self.i += 1
        is_float = False
        if self.i < self.n and self.text[self.i] == ".":
            is_float = True
            self.i += 1
            while self.i < self.n and self.text[self.i].isdigit():
                self.i += 1
        if self.i < self.n and self.text[self.i] in "eE":
            is_float = True
            self.i += 1
            if self.i < self.n and self.text[self.i] in "+-":
                self.i += 1
            while self.i < self.n and self.text[self.i].isdigit():
                self.i += 1
        token = self.text[start : self.i]
        return float(token) if is_float else int(token)

    def _parse_array(self) -> list[Any]:
        assert self.text[self.i] == "["
        self.i += 1
        out: list[Any] = []
        self._skip_ws()
        if self.i < self.n and self.text[self.i] == "]":
            self.i += 1
            return out
        while self.i < self.n:
            self._skip_ws()
            if self.i < self.n and self.text[self.i] == "]":
                self.i += 1
                return out
            out.append(self._parse_value())
            self._skip_ws()
            if self.i < self.n and self.text[self.i] == ",":
                self.i += 1
                continue
            if self.i < self.n and self.text[self.i] == "]":
                self.i += 1
                return out
            raise GodotCfgError(f"Expected ',' or ']' in array at pos {self.i}")
        raise GodotCfgError("Unterminated array")

    def _parse_dict(self) -> dict[str, Any]:
        assert self.text[self.i] == "{"
        self.i += 1
        out: dict[str, Any] = {}
        self._skip_ws()
        if self.i < self.n and self.text[self.i] == "}":
            self.i += 1
            return out
        while self.i < self.n:
            self._skip_ws()
            if self.i < self.n and self.text[self.i] == "}":
                self.i += 1
                return out
            key = self._parse_value()
            self._skip_ws()
            if self.i >= self.n or self.text[self.i] != ":":
                raise GodotCfgError(f"Expected ':' after dict key at pos {self.i}")
            self.i += 1
            val = self._parse_value()
            out[str(key)] = val
            self._skip_ws()
            if self.i < self.n and self.text[self.i] == ",":
                self.i += 1
                continue
            if self.i < self.n and self.text[self.i] == "}":
                self.i += 1
                return out
            raise GodotCfgError(f"Expected ',' or '}}' in dict at pos {self.i}")
        raise GodotCfgError("Unterminated dict")

    def _parse_constructor_or_ident(self) -> Any:
        start = self.i
        while self.i < self.n and (self.text[self.i].isalnum() or self.text[self.i] == "_"):
            self.i += 1
        name = self.text[start : self.i]
        self._skip_ws()
        if self.i < self.n and self.text[self.i] == "(":
            self.i += 1
            args: list[Any] = []
            self._skip_ws()
            if self.i < self.n and self.text[self.i] == ")":
                self.i += 1
            else:
                while self.i < self.n:
                    args.append(self._parse_value())
                    self._skip_ws()
                    if self.i < self.n and self.text[self.i] == ",":
                        self.i += 1
                        continue
                    if self.i < self.n and self.text[self.i] == ")":
                        self.i += 1
                        break
                    raise GodotCfgError(f"Expected ',' or ')' in {name}(...) at pos {self.i}")
            if name in ("PackedStringArray", "PackedInt32Array", "PackedInt64Array", "PackedFloat32Array"):
                return args
            return {"__type__": name, "args": args}
        if name == "inf":
            return float("inf")
        if name == "nan":
            return float("nan")
        return name


_SECTION_RE = re.compile(r'^\[(?:"((?:\\.|[^"\\])*)"|([^\]]+))\]\s*$')
_KEY_EQ_RE = re.compile(r'^(?:"((?:\\.|[^"\\])*)"|([A-Za-z0-9_./:-]+))\s*=(.*)$')


def _unquote_key(raw: str) -> str:
    return _VariantParser('"' + raw + '"').parse()


def _is_balanced_value(buf: str) -> bool:
    depth = 0
    in_str = False
    esc = False
    for ch in buf:
        if in_str:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
        else:
            if ch == '"':
                in_str = True
            elif ch in "{[(":
                depth += 1
            elif ch in "}])":
                depth = max(0, depth - 1)
    return (not in_str) and depth == 0


def parse_cfg(text: str) -> dict[str, dict[str, Any]]:
    """Parse a Godot ConfigFile string into {section: {key: value}}."""
    result: dict[str, dict[str, Any]] = {}
    current_section: str | None = None
    lines = text.splitlines()
    idx = 0
    total = len(lines)
    while idx < total:
        raw_line = lines[idx]
        stripped = raw_line.strip()
        idx += 1
        if not stripped or stripped.startswith(";") or stripped.startswith("#"):
            continue
        sec_m = _SECTION_RE.match(stripped)
        if sec_m:
            sec_name = _unquote_key(sec_m.group(1)) if sec_m.group(1) is not None else sec_m.group(2).strip()
            current_section = sec_name
            result.setdefault(current_section, {})
            continue
        key_m = _KEY_EQ_RE.match(raw_line.lstrip())
        if key_m and current_section is not None:
            key = _unquote_key(key_m.group(1)) if key_m.group(1) is not None else key_m.group(2).strip()
            val_buf = key_m.group(3).strip()
            while not _is_balanced_value(val_buf) and idx < total:
                val_buf += "\n" + lines[idx]
                idx += 1
            result[current_section][key] = _VariantParser(val_buf).parse()
    return result


def load_cfg(path: Path) -> dict[str, dict[str, Any]]:
    """Load a Godot ConfigFile from disk, returning {} if missing or empty."""
    if not path.exists():
        return {}
    raw = path.read_text(encoding="utf-8", errors="replace")
    if not raw.strip():
        return {}
    return parse_cfg(raw)


def load_cfg_with_backup(path: Path) -> dict[str, dict[str, Any]]:
    """Match ServerStore._load_cfg_with_backup fallback behavior."""
    primary = load_cfg(path)
    if primary:
        return primary
    bak = path.with_name(path.name[:-4] + ".bak.cfg") if path.name.endswith(".cfg") else path.with_name(path.name + ".bak")
    return load_cfg(bak)


def _escape_str(s: str) -> str:
    escaped = (
        s.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "\\r")
        .replace("\t", "\\t")
    )
    return f'"{escaped}"'


def format_variant(val: Any) -> str:
    """Serialize a Python value to Godot 4 ConfigFile Variant syntax."""
    if val is None:
        return "null"
    if isinstance(val, bool):
        return "true" if val else "false"
    if isinstance(val, int):
        return str(val)
    if isinstance(val, float):
        return repr(val)
    if isinstance(val, str):
        return _escape_str(val)
    if isinstance(val, list):
        return "[" + ", ".join(format_variant(item) for item in val) + "]"
    if isinstance(val, dict):
        if "__type__" in val and "args" in val and isinstance(val["args"], list):
            args = ", ".join(format_variant(a) for a in val["args"])
            return f"{val['__type__']}({args})"
        parts = [f"{_escape_str(str(k))}: {format_variant(v)}" for k, v in val.items()]
        return "{\n" + ",\n".join(parts) + "\n}" if parts else "{}"
    return _escape_str(str(val))


def _format_ident(name: str) -> str:
    if re.fullmatch(r"[A-Za-z0-9_.-]+", name):
        return name
    return _escape_str(name)


def dump_cfg(data: dict[str, dict[str, Any]]) -> str:
    """Serialize {section: {key: value}} to Godot 4 ConfigFile text."""
    blocks: list[str] = []
    for section, kv in data.items():
        header = f"[{section}]" if re.fullmatch(r"[A-Za-z0-9_.-]+", section) else f"[{_escape_str(section)}]"
        lines = [header]
        for k, v in kv.items():
            lines.append(f"{_format_ident(str(k))}={format_variant(v)}")
        blocks.append("\n".join(lines))
    return "\n\n".join(blocks) + ("\n" if blocks else "")


def write_cfg_atomic(path: Path, data: dict[str, dict[str, Any]]) -> None:
    """Write a Godot ConfigFile atomically via temp file + fsync + os.replace."""
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp.{os.getpid()}")
    content = dump_cfg(data)
    with tmp.open("w", encoding="utf-8") as fh:
        fh.write(content)
        fh.flush()
        os.fsync(fh.fileno())
    os.replace(tmp, path)
