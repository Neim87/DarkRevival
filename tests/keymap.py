#!/usr/bin/env python3
"""rice-keymap on a copy of config/niri/binds.kdl: every bind has a comment, and set / add / remove change only what they should"""
import json, os, shutil, subprocess, sys, tempfile
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
home = tempfile.mkdtemp()
try:
    os.makedirs(home + "/.config/niri")
    FILE = shutil.copy(ROOT + "/config/niri/binds.kdl", home + "/.config/niri/binds.kdl")
    first = open(FILE).read()

    def km(*a):
        r = subprocess.run([sys.executable, ROOT + "/bin/rice-keymap", *a], env=dict(os.environ, HOME=home), capture_output=True, text=True)
        return r.returncode, r.stdout

    def rows():
        return {k["bind"]: k for g in json.loads(km("list")[1])["groups"] for k in g["keys"]}

    r = rows()
    assert len(r) > 90 and all(k["what"] != k["action"] for k in r.values()), "a bind has no comment"
    assert r["Mod+Q"]["what"] == "Закрыть окно" and r["Mod+Alt+L"]["keys"] == "Super + Alt + L"
    # new keys that another bind has: that one is commented out, the rest of the file stays
    assert km("set", "Mod+E", "super + shift + ctrl + m")[0] == 0 and "Mod+Ctrl+Shift+M" in rows()
    assert km("set", "Mod+Ctrl+Shift+M", "Mod+W")[0] == 0
    assert "rice-files" in rows()["Mod+W"]["action"] and '// Mod+W { spawn "~/.local/bin/rice-browser"' in open(FILE).read()
    # a command with quotes and an accent; a second one goes to the same section; removed again
    assert km("add", "SUPER + F9", 'notify-send "café" \'x\'')[0] == 0 and km("add", "SUPER + F10", "true")[0] == 0
    assert "café" in rows()["Mod+F9"]["action"] and open(FILE).read().count("── Мои команды ──") == 1
    assert km("remove", "Mod+F9")[0] == 0 and "Mod+F9" not in rows()
    # nonsense never reaches the file
    now = open(FILE).read()
    for bad in (("set", "Mod+Q", "Mod+NoSuchKey"), ("set", "Mod+Q", "Q { quit; }"), ("set", "Mod+F23", "Mod+F24"), ("add", "Mod+F9", " ")):
        assert km(*bad)[0] != 0, bad
    assert open(FILE).read() == now and os.listdir(home + "/.config/niri") == ["binds.kdl"]
    print("ok - rice-keymap edits binds.kdl and nothing else")
finally:
    shutil.rmtree(home)
