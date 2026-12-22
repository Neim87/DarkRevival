#!/usr/bin/env python3
"""A check for rice-hotcorner that needs no desktop: a file name taken twice in one second."""
import importlib.machinery
import importlib.util
import os
import tempfile

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
loader = importlib.machinery.SourceFileLoader("hotcorner", os.path.join(root, "bin", "rice-hotcorner"))
spec = importlib.util.spec_from_loader("hotcorner", loader)
hc = importlib.util.module_from_spec(spec)
loader.exec_module(hc)

tmp = tempfile.mkdtemp()

# two shots in one second: the second name is kept, not written over the first
first = os.path.join(tmp, "Screenshot.png")
open(first, "w").close()
assert hc.unique(first) == os.path.join(tmp, "Screenshot-2.png")
open(os.path.join(tmp, "Screenshot-2.png"), "w").close()
assert hc.unique(first) == os.path.join(tmp, "Screenshot-3.png")
free = os.path.join(tmp, "other.png")
assert hc.unique(free) == free
print("ok 1 - a taken name gets -2, a free one is kept")
