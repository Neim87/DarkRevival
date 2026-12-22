#!/usr/bin/env python3
"""rice-profile in an empty HOME (no tools there, so nothing touches the desktop): save, change (Custom), save
again, go back."""
import json
import os
import subprocess
import tempfile

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
home = tempfile.mkdtemp()
rice = home + "/.config/rice"
os.makedirs(rice)
os.makedirs(home + "/.cache")


def put(name, text):
    open(os.path.join(rice, name), "w").write(text)


def get(name):
    p = os.path.join(rice, name)
    return open(p).read() if os.path.exists(p) else None


def run(*a):
    r = subprocess.run([os.path.join(root, "bin", "rice-profile")] + list(a), env=dict(os.environ, HOME=home),
                       capture_output=True, text=True, timeout=60)
    assert r.returncode == 0, r.stderr
    return json.loads(r.stdout) if r.stdout.startswith("{") else r.stdout


def now():
    d = run("list")
    return d["active"], d["from"]


put("bar.json", '{"position": "top"}')
put("desktop.json", '{"editing": false}')
put("todo.json", '["old"]')
run("save", "A")
assert now() == ("A", "A")
put("desktop.json", '{"editing": true}')
assert now() == ("A", "A")
put("bar.json", '{"position": "bottom"}')
assert now() == ("", "A")
print("ok 1 - a save is in use, a change makes it Custom, the open widget editor does not")

put("border-custom", "#ff0000")
run("save", "B")
assert now() == ("B", "B")
put("bar.json", '{"position": "left"}')
put("todo.json", '["new"]')
run("use", "A")
assert now() == ("A", "A")
assert json.loads(get("bar.json")) == {"position": "top"}
assert get("border-custom") is None
assert get("todo.json") == '["new"]'
assert os.path.isfile(home + "/DarkShadow-backups/before-profile.dsbackup")
print("ok 2 - A comes back whole, what it did not have goes away, to-dos stay, unsaved changes are kept once")

run("use", "B")
assert json.loads(get("bar.json")) == {"position": "bottom"} and get("border-custom") == "#ff0000"
print("ok 3 - leaving B with changes did not change B")

run("rename", "B", "C")
assert now() == ("C", "C")
run("delete", "C")
assert now() == ("", "")
print("ok 4 - rename keeps it in use, delete leaves Custom")
