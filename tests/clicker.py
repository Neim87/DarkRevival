#!/usr/bin/env python3
"""rice-clicker against a fake ydotoold: the rate, a change while it runs, and the button is up at the end"""
import os, socket, struct, subprocess, tempfile, time
B = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "bin/rice-clicker")
with tempfile.TemporaryDirectory() as d:
    s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM); s.bind(d + "/y"); s.setblocking(False)
    os.mkdir(d + "/bin"); os.symlink("/bin/true", d + "/bin/notify-send")
    env = dict(os.environ, HOME=d, XDG_RUNTIME_DIR=d, YDOTOOL_SOCKET=d + "/y", PATH=d + "/bin:" + os.environ["PATH"])
    run = lambda *a: subprocess.run([B, *a], env=env, capture_output=True, text=True, timeout=5)
    def buttons(sec):
        out, end = [], time.time() + sec
        while time.time() < end:
            try: _, _, t, c, v = struct.unpack("llHHi", s.recv(64))
            except BlockingIOError: time.sleep(0.001); continue
            if t == 1: assert c == 0x110; out.append(v)
        return out
    assert run("rate").stdout.strip() == "10"
    run("rate", "20")
    p = subprocess.Popen([B, "toggle"], env=env)
    time.sleep(0.4); buttons(0.05)
    n = sum(buttons(2)); assert 36 <= n <= 44, n
    run("rate", "999"); assert run("rate").stdout.strip() == "50"
    buttons(0.8); n = sum(buttons(2)); assert 90 <= n <= 110, n
    run("toggle"); p.wait(3)
    assert buttons(0.2)[-1] == 0 and buttons(0.3) == []
print("ok - auto-clicker")
