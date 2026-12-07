#!/usr/bin/env bash
# Files: copying, moving, conflicts and cancelling (bin/rice-apps-helper), on throwaway folders.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
h="$root/bin/rice-apps-helper"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
n=0; fail=0
ok() { n=$((n + 1)); echo "ok $n - $1"; }
bad() { n=$((n + 1)); fail=1; echo "not ok $n - $1"; }
H() { HOME="$tmp/home" XDG_CACHE_HOME="$tmp/cache" python3 "$h" "$@" | grep -v '^P '; }
mkdir -p "$tmp/home" "$tmp/a/dir/sub" "$tmp/b"
echo one >"$tmp/a/f.txt"; echo deep >"$tmp/a/dir/sub/x.txt"; echo old >"$tmp/b/f.txt"

H conflicts "$tmp/b" "$tmp/a/f.txt" "$tmp/a/dir" | grep -q '"names": \["f.txt"\]' && ok "conflicts lists only the names already there" || bad "conflicts"

H copy --on-conflict=skip "$tmp/b" "$tmp/a/f.txt" >/dev/null
[ "$(cat "$tmp/b/f.txt")" = old ] && ok "skip leaves the file that was there" || bad "skip overwrote"

H copy --on-conflict=keep "$tmp/b" "$tmp/a/f.txt" >/dev/null
[ "$(cat "$tmp/b/f (2).txt" 2>/dev/null)" = one ] && [ "$(cat "$tmp/b/f.txt")" = old ] && ok "keep both makes f (2).txt" || bad "keep both"

H copy --on-conflict=replace "$tmp/b" "$tmp/a/f.txt" >/dev/null
[ "$(cat "$tmp/b/f.txt")" = one ] && ! ls -A "$tmp/b" | grep -q rice-part && ok "replace swaps the file in, no part file left" || bad "replace"

H copy "$tmp/b" "$tmp/a/dir" >/dev/null
echo mine >"$tmp/b/dir/keep.txt"
H copy --on-conflict=replace "$tmp/b" "$tmp/a/dir" >/dev/null
[ -f "$tmp/b/dir/keep.txt" ] && [ "$(cat "$tmp/b/dir/sub/x.txt")" = deep ] && ok "replacing a folder merges into it" || bad "folder merge"

mkfifo "$tmp/a/pipe"
r="$(timeout 10 bash -c "HOME='$tmp/home' XDG_CACHE_HOME='$tmp/cache' python3 '$h' copy '$tmp/b' '$tmp/a/pipe'" | grep -v '^P ')"; rc=$?
[ $rc -ne 124 ] && echo "$r" | grep -q '"ok": false' && [ ! -e "$tmp/b/pipe" ] && ok "a pipe is left out instead of hanging" || bad "pipe ($rc): $r"
rm -f "$tmp/a/pipe"

mkdir -p "$tmp/c"
H move "$tmp/c" "$tmp/b/f (2).txt" >/dev/null
[ -f "$tmp/c/f (2).txt" ] && [ ! -e "$tmp/b/f (2).txt" ] && ok "move moves" || bad "move"

H drop-op "$tmp/c" "$tmp/a/f.txt" | grep -q '"op": "move"' && ok "a drop on the same drive moves" || bad "drop-op same drive"
if [ -d /dev/shm ] && [ "$(stat -c %d /dev/shm)" != "$(stat -c %d "$tmp")" ]; then
  H drop-op /dev/shm "$tmp/a/f.txt" | grep -q '"op": "copy"' && ok "a drop on another drive copies" || bad "drop-op other drive"
fi

# cancel: a folder of many files, SIGTERM while it copies; the half copy goes, the source stays
mkdir -p "$tmp/many" "$tmp/d"
python3 -c 'import sys
for i in range(30000): open("%s/f%05d" % (sys.argv[1], i), "w").write("x" * 512)' "$tmp/many"
HOME="$tmp/home" XDG_CACHE_HOME="$tmp/cache" python3 "$h" copy "$tmp/d" "$tmp/many" >"$tmp/cancel.out" 2>&1 & pid=$!
sleep 0.4; kill -TERM $pid 2>/dev/null; wait $pid
if grep -q '"cancelled": true' "$tmp/cancel.out"; then
  [ ! -e "$tmp/d/many" ] && [ "$(ls "$tmp/many" | wc -l)" = 30000 ] && ok "cancel takes the half copy away and keeps the source" || bad "cancel left a half copy"
else
  bad "cancel: no cancelled answer ($(tail -c 200 "$tmp/cancel.out"))"
fi

# empty trash: a read-only folder in it goes too
mkdir -p "$tmp/home/.local/share/Trash/files/ro/in" "$tmp/home/.local/share/Trash/info"
echo x >"$tmp/home/.local/share/Trash/files/ro/in/f"; chmod -R a-w "$tmp/home/.local/share/Trash/files/ro"
HOME="$tmp/home" XDG_DATA_HOME="$tmp/home/.local/share" python3 "$h" empty-trash | grep -q '"ok": true' \
  && [ -z "$(ls -A "$tmp/home/.local/share/Trash/files")" ] && ok "empty trash removes read-only folders" || bad "empty trash"
chmod -R u+w "$tmp" 2>/dev/null

# the trash of another drive (/dev/shm stands in for a USB stick): trashed there, listed, put back where it was
if [ -d /dev/shm ] && [ -w /dev/shm ] && [ "$(stat -c %d /dev/shm)" != "$(stat -c %d "$tmp")" ]; then
  usb="$(mktemp -d /dev/shm/rice-test-XXXX)"; echo stick >"$usb/photo.jpg"
  python3 - "$h" "$usb" "$tmp/home" <<'PYT' && ok "a file on another drive goes to that drive's trash and comes back" || bad "other drive trash"
import importlib.machinery, importlib.util, io, json, os, sys, contextlib
os.environ["HOME"] = sys.argv[3]
loader = importlib.machinery.SourceFileLoader("h", sys.argv[1])
spec = importlib.util.spec_from_loader("h", loader); m = importlib.util.module_from_spec(spec); loader.exec_module(m)
m.TRASH = sys.argv[3] + "/.local/share/Trash"
m.mount_points = lambda: ["/dev/shm"]
usb = sys.argv[2]
def call(f, *a):
    b = io.StringIO()
    with contextlib.redirect_stdout(b): f(*a)
    return json.loads(b.getvalue().strip().splitlines()[-1])
r = call(m.trash, [usb + "/photo.jpg"])
assert r["ok"] and r["names"][0].startswith("/dev/shm/.Trash-%d/files/" % os.getuid()), r
assert not os.path.exists(usb + "/photo.jpg")
lst = call(m.trash_list)
it = [x for x in lst if x["trashName"] == r["names"][0]]
assert it and it[0]["orig"] == usb + "/photo.jpg", lst
r2 = call(m.restore, r["names"])
assert r2["ok"] and open(usb + "/photo.jpg").read() == "stick\n", r2
PYT
  rm -rf "$usb" "/dev/shm/.Trash-$(id -u)"
fi

# batch rename: numbered with the extensions kept, find -> replace, a swap, and no overwriting
mkdir -p "$tmp/br"; for x in b.jpg a.png c.txt; do echo "$x" >"$tmp/br/$x"; done
H rename-many "Trip #" "$tmp/br/a.png" "$tmp/br/b.jpg" "$tmp/br/c.txt" >/dev/null
[ "$(cat "$tmp/br/Trip 1.png")$(cat "$tmp/br/Trip 2.jpg")$(cat "$tmp/br/Trip 3.txt")" = "a.pngb.jpgc.txt" ] && ok "rename many: numbered, extensions kept" || bad "rename many numbered"
H rename-many "Trip -> Day" "$tmp/br/Trip 1.png" "$tmp/br/Trip 2.jpg" >/dev/null
[ -f "$tmp/br/Day 1.png" ] && [ -f "$tmp/br/Day 2.jpg" ] && ok "rename many: find -> replace" || bad "rename many replace"
r="$(H rename-many "X -> Y" "$tmp/br/Trip 3.txt")"; echo z >"$tmp/br/Yz"
r="$(H rename-many "Day 1.png -> Day 2.jpg" "$tmp/br/Day 1.png")"
echo "$r" | grep -q '"ok": false' && [ "$(cat "$tmp/br/Day 2.jpg")" = b.jpg ] && ok "rename many never overwrites" || bad "rename many overwrote: $r"

echo "# $n checks"
exit $fail
