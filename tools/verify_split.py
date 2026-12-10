"""Checks a split of Arc.lua against the original 0.4.3 file (pure move expected).
    python3 tools/verify_split.py ORIGINAL.lua FILE1.lua FILE2.lua ...
1) no file reads or writes a name that was a local of the original but is not defined in that file
2) the same WoW globals are used (read and write) as before
3) every original line is still there (lines that differ are listed)
"""
import collections, re, subprocess, sys

def env(path):
    out = subprocess.run(["texluac", "-l", "-p", path], capture_output=True, text=True)
    if out.returncode: sys.exit(out.stderr)
    g, s = collections.Counter(), collections.Counter()
    lines = out.stdout.split("\n")
    for i, line in enumerate(lines):
        m = re.search(r'(GETTABUP|SETTABUP)\s.*?_ENV "([^"]+)"', line)
        if m:
            (g if m.group(1) == "GETTABUP" else s)[m.group(2)] += 1
        elif re.search(r'(GETTABUP|SETTABUP)\s.*?; _ENV\s*($|-|\S)', line):
            # big files: the name is loaded into a register first (LOADK ... ; "Name")
            for j in range(i - 1, max(0, i - 4), -1):
                k = re.search(r'LOADK\s.*?; "([^"]+)"', lines[j])
                if k:
                    (g if "GETTABUP" in line else s)[k.group(1)] += 1
                    break
    return g, s

orig, files = sys.argv[1], sys.argv[2:]
olines = open(orig, encoding="utf-8").read().split("\n")
L0 = set()
for l in olines:
    m = re.match(r"^local (?:function )?([A-Za-z_][\w, ]*?)\s*(=|\(|$|--)", l)
    if m:
        L0 |= {n.strip() for n in m.group(1).split(",")}
go, so = env(orig)
after_g, after_s, new = collections.Counter(), collections.Counter(), []
bad = False
for f in files:
    g, s = env(f)
    lost = sorted((set(g) | set(s)) & L0)
    print("1) %-14s names it does not have: %s" % (f, lost or "none"))
    bad |= bool(lost)
    after_g += g; after_s += s
    new += open(f, encoding="utf-8").read().split("\n")
b, a = set(go) | set(so), set(after_g) | set(after_s)
print("2) WoW globals only before:", sorted(b - a) or "none", "| only after:", sorted(a - b) or "none")
print("   global writes before:", sorted(so), "after:", sorted(after_s))
co = collections.Counter(l for l in olines if l.strip())
cn = collections.Counter(l for l in new if l.strip())
miss = co - cn
print("3) original lines missing:", sum(miss.values()))
for l in miss: print("   -", l.strip()[:100])
print("   new lines:", sum((cn - co).values()))
sys.exit(1 if bad or (b != a) else 0)
