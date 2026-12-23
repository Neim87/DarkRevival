#!/usr/bin/env python3
"""rice-walls: which tags are suggested for what is typed, and in which order (no network)"""
import importlib.machinery, importlib.util, os
p = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "bin/rice-walls")
l = importlib.machinery.SourceFileLoader("rw", p)
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rw", l))
l.exec_module(m)
T = {"Asuka Langley Soryu": [2005, "sfw"], "Asuka Kazama": [16, "sfw"], "Rin Asuka": [9000, "sfw"], "Kirara Asuka": [36, "nsfw"],
     "cat": [10, "sfw"], "cats": [50000, "sfw"], "scat": [5, "sfw"], "女性": [7, "sfw"]}
names = lambda q, pur="100": [t["name"] for t in m.wh_tags_match(T, q, pur)]
assert names("asuk") == ["Asuka Langley Soryu", "Asuka Kazama", "Rin Asuka"]
assert names("Asuka lang") == ["Asuka Langley Soryu"] and names("soryu  asuka") == ["Asuka Langley Soryu"]
assert "Kirara Asuka" in names("asuka", "101") and "Kirara Asuka" not in names("asuka")
assert names("cat") == ["cat", "cats"] and names("女") == ["女性"] and names("") == names("(") == []
html = '<span class="taglist-name"><a class="sfw" href="https://wallhaven.cc/tag/1" title="Tom &amp; Jerry" >x</a></span><div class="taglist-wallcount"><i></i>&nbsp;1,234 </div>'
assert m.WH_TAG.findall(html) == [("sfw", "Tom &amp; Jerry", "1,234")]
print("ok - tag suggestions")
