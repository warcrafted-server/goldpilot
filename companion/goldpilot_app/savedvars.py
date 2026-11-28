"""Lector de literales Lua de las SavedVariables, sin ejecutar código."""

import re


class SavedVarsError(ValueError):
    """Texto Lua que no se puede analizar."""

    def __init__(self, message, line=None, column=None):
        self.line = line
        self.column = column
        self.reason = message
        if line is not None:
            message = f"línea {line}, columna {column}: {message}"
        super().__init__(message)


_TOKEN = re.compile(
    r'(?P<skip>[ \t\r\n\f\v]+|--\[=*\[[\s\S]*?\]=*\]|--[^\n]*)'
    r'|(?P<string>"(?:[^"\\\n]|\\.)*"|\'(?:[^\'\\\n]|\\.)*\')'
    r'|(?P<long>\[=*\[[\s\S]*?\]=*\])'
    r'|(?P<number>0[xX][0-9A-Fa-f]+|(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)'
    r'|(?P<name>[A-Za-z_][A-Za-z0-9_]*)'
    r'|(?P<punct>[{}\[\]=,;\-])'
)

_ESCAPES = {
    "a": "\a", "b": "\b", "f": "\f", "n": "\n", "r": "\r", "t": "\t", "v": "\v",
    "\\": "\\", '"': '"', "'": "'", "\n": "\n",
}


def _unescape(body):
    if "\\" not in body:
        return body
    parts = []
    index = 0
    length = len(body)
    while index < length:
        backslash = body.find("\\", index)
        if backslash < 0:
            parts.append(body[index:])
            break
        parts.append(body[index:backslash])
        index = backslash + 1
        if index >= length:
            break
        escape = body[index]
        if escape.isdigit():
            raw = bytearray()
            while True:
                end = index
                while end < length and end < index + 3 and body[end].isdigit():
                    end += 1
                raw.append(int(body[index:end]))
                index = end
                # Los escapes decimales consecutivos son los bytes de un carácter UTF-8.
                if index + 1 < length and body[index] == "\\" and body[index + 1].isdigit():
                    index += 1
                    continue
                break
            parts.append(raw.decode("utf-8", "replace"))
            continue
        if escape == "x" and index + 2 < length:
            digits = body[index + 1:index + 3]
            if all(char in "0123456789abcdefABCDEF" for char in digits):
                parts.append(chr(int(digits, 16)))
                index += 3
                continue
        parts.append(_ESCAPES.get(escape, escape))
        index += 1
    return "".join(parts)


def _number(token):
    if token[:2].lower() == "0x":
        return int(token, 16)
    if any(mark in token for mark in ".eE"):
        return float(token)
    return int(token)


class _Parser:
    def __init__(self, text):
        self.text = text
        self.length = len(text)
        self.pos = 0
        self.pending = None

    def _error(self, message, pos):
        line = self.text.count("\n", 0, pos) + 1
        start = self.text.rfind("\n", 0, pos) + 1
        raise SavedVarsError(message, line, pos - start + 1)

    def _advance(self):
        text = self.text
        while self.pos < self.length:
            match = _TOKEN.match(text, self.pos)
            if match is None:
                self._error("carácter inesperado", self.pos)
            kind = match.lastgroup
            start = self.pos
            self.pos = match.end()
            if kind == "skip":
                continue
            return kind, match.group(), start
        return "eof", "", self.pos

    def _take(self):
        if self.pending is not None:
            token, self.pending = self.pending, None
            return token
        return self._advance()

    def _peek(self):
        if self.pending is None:
            self.pending = self._advance()
        return self.pending

    def _expect_equal(self, what):
        kind, token, pos = self._take()
        if not (kind == "punct" and token == "="):
            self._error(f"se esperaba '=' {what}", pos)

    def _key(self):
        kind, token, pos = self._take()
        if kind == "string":
            return _unescape(token[1:-1])
        if kind == "number":
            return _number(token)
        if kind == "punct" and token == "-":
            kind, token, pos = self._take()
            if kind == "number":
                return -_number(token)
            self._error("se esperaba un número tras '-'", pos)
        self._error("se esperaba una clave de cadena o número", pos)

    def _value(self):
        kind, token, pos = self._take()
        if kind == "string":
            return _unescape(token[1:-1])
        if kind == "long":
            start = token.index("[", 1) + 1
            equals = start - 2
            return token[start:len(token) - equals - 2]
        if kind == "number":
            return _number(token)
        if kind == "name":
            if token == "true":
                return True
            if token == "false":
                return False
            if token == "nil":
                return None
            self._error(f"valor no permitido: {token}", pos)
        if kind == "punct":
            if token == "{":
                return self._table(pos)
            if token == "-":
                kind, token, pos = self._take()
                if kind == "number":
                    return -_number(token)
                self._error("se esperaba un número tras '-'", pos)
        self._error("se esperaba un valor", pos)

    def _table(self, start):
        entries = []
        explicit = False
        while True:
            kind, token, pos = self._peek()
            if kind == "eof":
                self._error("tabla sin cerrar", start)
            if kind == "punct" and token == "}":
                self._take()
                break
            if kind == "punct" and token == "[":
                self._take()
                key = self._key()
                kind, token, pos = self._take()
                if not (kind == "punct" and token == "]"):
                    self._error("se esperaba ']' tras la clave", pos)
                self._expect_equal("tras la clave")
                entries.append((key, self._value()))
                explicit = True
            elif kind == "name" and token not in ("true", "false", "nil"):
                self._take()
                self._expect_equal("tras la clave")
                entries.append((token, self._value()))
                explicit = True
            else:
                entries.append((None, self._value()))
            kind, token, pos = self._peek()
            if kind == "punct" and token in (",", ";"):
                self._take()
            elif kind == "eof":
                self._error("tabla sin cerrar", start)
            elif not (kind == "punct" and token == "}"):
                self._error("se esperaba ',' entre los elementos", pos)

        if not explicit:
            return [value for _, value in entries]
        result = {}
        position = 0
        for key, value in entries:
            if key is None:
                position += 1
                result[position] = value
            else:
                result[key] = value
        return result

    def parse(self):
        result = {}
        while True:
            kind, token, pos = self._take()
            if kind == "eof":
                return result
            if kind == "punct" and token == ";":
                continue
            if kind != "name":
                self._error("se esperaba el nombre de una variable", pos)
            name = token
            self._expect_equal(f"tras {name}")
            result[name] = self._value()


def parse(text):
    """Devuelve {variable global: valor} del texto de una SavedVariables."""
    return _Parser(text).parse()
