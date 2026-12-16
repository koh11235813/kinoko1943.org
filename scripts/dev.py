#!/usr/bin/env python3
"""Local preview with live reload and the look editor.

    python3 scripts/dev.py [port]     # http://127.0.0.1:8000/  editor: /__edit/

Rebuilds docs/ (ruby scripts/build.rb) whenever content/, site/ or assets/img/ change.
The editor reads and writes site/theme.css through /__theme.
"""
import json
import mimetypes
import os
import re
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import unquote, urlsplit

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, "docs")
THEME = os.path.join(ROOT, "site", "theme.css")
EDITOR = os.path.join(ROOT, "site", "editor")
WATCH = ["content", "site", "assets/img"]

BLOCKS = [("shared", ":root"), ("dark", ':root, [data-theme="dark"]'), ("light", '[data-theme="light"]')]
STYLES = "page|body|title|h2|h3|h4|link|code|pre|quote|table|meta|sidebar|site-title|toc|syn"
NAME = re.compile(rf"--(?:{STYLES})-[a-z][a-z0-9-]*\Z")
FAMILY = r"""(?:'[\w .-]+'|"[\w .-]+"|[\w-]+)"""
FONT = re.compile(rf"{FAMILY}(?:\s*,\s*{FAMILY})*\Z")
GOOGLE_NAME = re.compile(r"[A-Za-z0-9 ]+\Z")
# ; { } and newlines end the declaration; a backslash or comment opener would swallow the next line.
BAD_VALUE = re.compile(r"[;{}\r\n\\]|/\*")
QUOTED = re.compile(r"""'[^'"]*'|"[^'"]*\"""")


def balanced(value):
    # An open quote, ( or [ would carry the parser past this declaration's ; and the block's }.
    rest, depth = QUOTED.sub("", value), []
    if "'" in rest or '"' in rest:
        return False
    for c in rest:
        if c in "([":
            depth.append(")" if c == "(" else "]")
        elif c in ")]" and (not depth or depth.pop() != c):
            return False
    return not depth

TYPES = {".html": "text/html; charset=utf-8", ".css": "text/css; charset=utf-8",
         ".js": "text/javascript; charset=utf-8", ".md": "text/markdown; charset=utf-8",
         ".txt": "text/plain; charset=utf-8", ".xml": "application/xml; charset=utf-8"}

RELOAD = (b"<script>if(top===self){let b;new EventSource('/__events').onmessage=e=>{const d=JSON.parse(e.data);"
          b"if(d.error)console.error(d.error);else if(b!==undefined&&d.build>b){sessionStorage.__y=scrollY;location.reload()}"
          b"b=d.build}}if(sessionStorage.__y){scrollTo(0,+sessionStorage.__y);delete sessionStorage.__y}</script>")

state = {"build": 0, "error": None}
changed = threading.Condition()


# ---- theme.css <-> JSON ----

def parse_theme(text):
    theme = {"google": {}}
    m = re.search(r'@import url\("([^"]*)"\)', text)
    for name, weights in re.findall(r"family=([^&:]+)(?::wght@([\d;]+))?", m.group(1) if m else ""):
        theme["google"][name.replace("+", " ")] = [int(w) for w in (weights or "400").split(";")]
    for key, _ in BLOCKS:
        block = re.search(rf"/\* ==== {key} ==== \*/\n[^{{]*\{{\n(.*?)\n\}}", text, re.S)
        theme[key] = dict(re.findall(r"^\s*(--[\w-]+):\s*(.*?);\s*$", block.group(1) if block else "", re.M))
    return theme


def render_theme(theme):
    out = []
    if theme["google"]:
        families = "&".join("family=" + name.replace(" ", "+") + ":wght@" + ";".join(map(str, sorted(set(ws))))
                            for name, ws in theme["google"].items())
        out += [f'@import url("https://fonts.googleapis.com/css2?{families}&display=swap");', ""]
    for key, selector in BLOCKS:
        out += [f"/* ==== {key} ==== */", selector + " {"]
        out += [f"  {name}: {value};" for name, value in theme[key].items()]
        out += ["}", f"/* ==== end {key} ==== */", ""]
    return "\n".join(out)


def validate_theme(theme):
    """Returns an error message, or None when `theme` is safe to write."""
    if not isinstance(theme, dict) or set(theme) != {"google", "shared", "dark", "light"}:
        return "keys must be google, shared, dark, light"
    for name, weights in theme["google"].items():
        if not GOOGLE_NAME.match(name):
            return f"bad Google font name: {name!r}"
        if not (isinstance(weights, list) and weights
                and all(type(w) is int and 1 <= w <= 1000 for w in weights)):
            return f"bad weights for {name!r}"
    for key, _ in BLOCKS:
        if not isinstance(theme[key], dict):
            return f"{key} must be an object"
        for name, value in theme[key].items():
            if not NAME.match(name):
                return f"bad variable name: {name!r}"
            if not isinstance(value, str) or not value.strip() or len(value) > 200 or BAD_VALUE.search(value) or not balanced(value):
                return f"bad value for {name}: {value!r}"
            if name.endswith("-font") and not FONT.match(value.strip()):
                return f"bad font list for {name}: {value!r}"
    return None


# ---- build + watch ----

def snapshot():
    files = {}
    for top in WATCH:
        for dirpath, dirs, names in os.walk(os.path.join(ROOT, top)):
            if dirpath == EDITOR or dirpath.startswith(EDITOR + os.sep):
                dirs[:] = []
                continue
            for n in names:
                if n.endswith(".tmp"):  # PUT /__theme's half-written file; its replace triggers the build
                    continue
                p = os.path.join(dirpath, n)
                try:
                    files[p] = os.stat(p).st_mtime_ns
                except FileNotFoundError:
                    pass
    return files


def build():
    print("building ...", flush=True)
    r = subprocess.run(["ruby", "scripts/build.rb"], cwd=ROOT, capture_output=True, text=True)
    with changed:
        if r.returncode == 0:
            state["build"] += 1
            state["error"] = None
            print(r.stdout.strip().splitlines()[-1], flush=True)
        else:
            state["error"] = (r.stdout + r.stderr).strip()
            print("BUILD FAILED, still serving the last good build:\n" + state["error"], flush=True)
        changed.notify_all()


def watch():
    # One thread does every build, so two builds never overlap.
    seen = snapshot()
    build()
    while True:
        time.sleep(0.5)
        now = snapshot()
        if now != seen:
            seen = now
            build()


# ---- HTTP ----

class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def send(self, status, body, ctype):
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def send_file(self, path, status=200, inject=False):
        with open(path, "rb") as f:
            body = f.read()
        ext = os.path.splitext(path)[1]
        ctype = TYPES.get(ext) or mimetypes.guess_type(path)[0] or "application/octet-stream"
        if inject and ext == ".html":
            i = body.rfind(b"</body>")
            body = body[:i] + RELOAD + body[i:] if i >= 0 else body + RELOAD
        self.send(status, body, ctype)

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        path = unquote(urlsplit(self.path).path)
        if path == "/__events":
            return self.events()
        if path == "/__theme":
            with open(THEME, encoding="utf-8") as f:
                return self.send(200, json.dumps(parse_theme(f.read()), ensure_ascii=False).encode(),
                                 "application/json; charset=utf-8")
        if path in ("/__edit", "/__edit/"):
            return self.send_file(os.path.join(EDITOR, "editor.html"))
        if path.startswith("/__edit/"):
            name = path[len("/__edit/"):]
            if name in ("editor.js", "editor.css"):
                return self.send_file(os.path.join(EDITOR, name))
            return self.send(404, b"not found", "text/plain")
        target = os.path.normpath(os.path.join(DOCS, path.lstrip("/")))
        if target != DOCS and not target.startswith(DOCS + os.sep):
            return self.send(404, b"not found", "text/plain")
        if os.path.isdir(target):
            if not path.endswith("/"):
                self.send_response(301)
                self.send_header("Location", path + "/")
                self.end_headers()
                return
            target = os.path.join(target, "index.html")
        if os.path.isfile(target):
            return self.send_file(target, inject=True)
        notfound = os.path.join(DOCS, "404.html")
        if os.path.isfile(notfound):
            return self.send_file(notfound, 404, inject=True)
        return self.send(404, b"not found (no build yet)", "text/plain")

    def do_PUT(self):
        if urlsplit(self.path).path != "/__theme":
            return self.send(405, b"method not allowed", "text/plain")
        try:
            length = int(self.headers.get("Content-Length", 0))
            theme = json.loads(self.rfile.read(length)) if 0 < length <= 1_000_000 else None
        except (ValueError, UnicodeDecodeError):
            theme = None
        error = validate_theme(theme) if theme is not None else "body must be JSON up to 1 MB"
        if error:
            return self.send(400, error.encode(), "text/plain; charset=utf-8")
        tmp = THEME + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            f.write(render_theme(theme))
        os.replace(tmp, THEME)  # the watcher must never rebuild from a half-written file
        self.send(200, b"saved", "text/plain")

    def events(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        sent = None
        try:
            while True:
                with changed:
                    if (state["build"], state["error"]) == sent:
                        changed.wait(15)
                    now = (state["build"], state["error"])
                if now != sent:
                    self.wfile.write(b"data: " + json.dumps({"build": now[0], "error": now[1]}).encode() + b"\n\n")
                    sent = now
                else:
                    self.wfile.write(b": ping\n\n")
                self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            pass


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8000
    threading.Thread(target=watch, daemon=True).start()
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    server.daemon_threads = True
    print(f"site:   http://127.0.0.1:{port}/\neditor: http://127.0.0.1:{port}/__edit/", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
