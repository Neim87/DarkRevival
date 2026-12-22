#!/usr/bin/env bash
# Checks the pinned hashes in checksums.txt and that the scripts keep unsafe input out. No network needed.
set -Euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

CHECKSUMS="$root/checksums.txt"

n=0
ok() { n=$((n + 1)); printf 'ok %d - %s\n' "$n" "$1"; }
bad() { printf 'not ok %d - %s\n' "$n" "$1"; exit 1; }

# ---- the checksum list: "<64 hex>  <name>", unique names
awk 'NF && $1 !~ /^#/ { print NF, $1, $2 }' "$CHECKSUMS" >"$tmp/list"
[ -s "$tmp/list" ] && ok "checksums.txt has entries" || bad "checksums.txt is empty"
while read -r fields hash name; do
  [ "$fields" = 2 ] || bad "not two fields: $hash $name"
  case "$hash" in *[!0-9a-f]*|"") bad "not a lowercase SHA-256: $hash" ;; esac
  [ "${#hash}" = 64 ] || bad "not 64 characters: $hash"
done <"$tmp/list"
ok "every line is a SHA-256 and a file name"
[ -z "$(cut -d' ' -f3 "$tmp/list" | sort | uniq -d)" ] && ok "no duplicate names" || bad "duplicate names"

printf payload >"$tmp/f"
mkdir -p "$tmp/src/pkg" && echo hi >"$tmp/src/pkg/file"
tar -cf "$tmp/good.tar" -C "$tmp/src" pkg
python3 - "$tmp/evil.tar" <<'PY'
import io, sys, tarfile
with tarfile.open(sys.argv[1], "w") as t:
    i = tarfile.TarInfo("../escaped")
    i.size = 1
    t.addfile(i, io.BytesIO(b"x"))
PY

# ---- rice-cursor reads the same list (installed copy) and refuses unpinned files
mkdir -p "$tmp/home/.local/bin" "$tmp/home/.local/share/rice"
cp "$root/bin/rice-cursor" "$tmp/home/.local/bin/"
cp "$root/checksums.txt" "$tmp/home/.local/share/rice/checksums.txt"
printf '%s  local.bin\nnot-a-hash  broken.bin\n' "$(sha256sum "$tmp/f" | cut -c1-64)" >>"$tmp/home/.local/share/rice/checksums.txt"
HOME="$tmp/home" python3 - "$tmp/home" <<'PY' && ok "rice-cursor uses the list, ignores a bad line, refuses unpinned" || bad "rice-cursor checksums"
import importlib.machinery, importlib.util, os, sys
home = sys.argv[1]
loader = importlib.machinery.SourceFileLoader("rc_test", home + "/.local/bin/rice-cursor")
spec = importlib.util.spec_from_loader("rc_test", loader)
m = importlib.util.module_from_spec(spec)
loader.exec_module(m)
assert m.checksum_file() == home + "/.local/share/rice/checksums.txt"
assert m.expected_sha("local.bin")
assert m.expected_sha("Bibata-Modern-Ice.tar.xz")
assert m.expected_sha("nothing-here.bin") == ""
assert m.expected_sha("broken.bin") == ""
assert m.get_bibata("Bibata-Modern-Amber") is False
PY

# ---- border colors: the color file goes into niri's config (rice-niri), so only a plain hex color may come out of it
python3 - "$root/bin/rice-niri" <<'PYB' && ok "rice-niri keeps only plain hex colors" || bad "rice-niri passed a non-color through"
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("rn", sys.argv[1])
spec = importlib.util.spec_from_loader("rn", loader)
m = importlib.util.module_from_spec(spec)
loader.exec_module(m)
assert m.hex6('0)ff)") } }) os.execute("id") --', "#a8c7fa") == "#a8c7fa"
assert m.hex6('"; spawn "id"', "#111111") == "#111111"
assert m.hex6("#AABBCC", "#000000") == "#aabbcc"
PYB

# ---- rice-apps-helper: opening an archive does not write outside the folder it is opened in
python3 - "$root/bin/rice-apps-helper" "$tmp/evil.tar" "$tmp/good.tar" "$tmp/evil.zip" <<'PYA' && ok "an archive member with .. is refused" || bad "rice-apps-helper would unpack .."
import importlib.machinery, importlib.util, sys, zipfile
loader = importlib.machinery.SourceFileLoader("ah", sys.argv[1])
spec = importlib.util.spec_from_loader("ah", loader)
m = importlib.util.module_from_spec(spec)
loader.exec_module(m)
assert m.safe_names(sys.argv[2]) is False, "accepted ../ in tar"
assert m.safe_names(sys.argv[3]) is True, "refused a plain archive"
with zipfile.ZipFile(sys.argv[4], "w") as z:
    z.writestr("../escaped", "x")
assert m.safe_names(sys.argv[4]) is False, "accepted ../ in zip"
PYA

# ---- hypr-set: a command with an accent is kept as it is (rice-niri writes it into niri's config from here)
mkdir -p "$tmp/hs/home/.config/rice"
HOME="$tmp/hs/home" python3 "$root/bin/hypr-set" bind-add "SUPER + X" "notify-send café" >/dev/null 2>&1
python3 -c 'import json,sys; b=json.load(open(sys.argv[1]))["binds"]; sys.exit(0 if any(x.get("cmd")=="notify-send café" for x in b) else 1)' \
  "$tmp/hs/home/.config/rice/hypr.json" && ok "a bind command keeps its accent" || bad "the accent was escaped or lost"

echo "# $n checks passed"
