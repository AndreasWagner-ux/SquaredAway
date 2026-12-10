"""Step 2 of splitting Arc.lua (Squared Away 0.4.4): move the Vorrat block (quadrants 2 and 4)
into ArcVorrat.lua. Pure move: blocks are cut by markers, never typed by hand.
    python3 tools/split_vorrat.py
Also moves the stateless helper Art() into ArcBasis.lua (Vorrat needs it) and lets every
Arc file register for db and Layout (Arc.Teilen), since both change after loading.
"""
import re
import subprocess

arc = open("Arc.lua", encoding="utf-8").read().split("\n")
basis = open("ArcBasis.lua", encoding="utf-8").read()


def find(lines, marker, start=0):
    for i in range(start, len(lines)):
        if lines[i].startswith(marker):
            return i
    raise SystemExit("marker not found: " + marker)


# 1. Art() into the toolbox
a = find(arc, '-- "siegel", "aura", "urteil" oder nil')
b = find(arc, "end", find(arc, "local function Art(name)"))
art = arc[a:b + 1]
del arc[a:b + 1]
if arc[a] == "" and arc[a - 1] == "":
    del arc[a]
marker = "---------------------------------------------------------------------------\n-- For the other Arc files"
assert basis.count(marker) == 1
basis = basis.replace(marker, "\n".join(art) + "\n\n" + marker)
basis = basis.replace("Arc.SymbolPlatz = SymbolPlatz\n", "Arc.SymbolPlatz = SymbolPlatz\nArc.Art = Art\n")

# 2. setters tell every registered file (Arc.Teilen)
old = """function Arc.SetzeDB(neu) db = neu end
function Arc.SetzeLayout(fn) Layout = fn end"""
new = """-- every Arc file registers once and gets db and Layout whenever they change
local hoerer = {}
local function Weitergeben() for _, fn in ipairs(hoerer) do fn(db, Layout) end end
function Arc.Teilen(fn) hoerer[#hoerer + 1] = fn; fn(db, Layout) end
function Arc.SetzeDB(neu) db = neu; Weitergeben() end
function Arc.SetzeLayout(fn) Layout = fn; Weitergeben() end"""
assert basis.count(old) == 1
basis = basis.replace(old, new)

# 3. the Vorrat block, with its banner (the dashed lines above it)
v = find(arc, "local Vorrat = {}")
assert arc[v + 1] == "do"
e = find(arc, "end", v + 2)
while arc[e] != "end":
    e = find(arc, "end", e + 1)
top = v
while arc[top - 1].startswith("--"):
    top -= 1
block = arc[top:e + 1]

# toolbox names the block uses (asked from the compiler, not guessed)
open("/tmp/vorrat_block.lua", "w", encoding="utf-8").write("\n".join(block))
out = subprocess.run(["texluac", "-l", "-p", "/tmp/vorrat_block.lua"], capture_output=True, text=True).stdout
used = set(re.findall(r'GETTABUP\s.*?_ENV "([^"]+)"', out))
exports = re.findall(r"^Arc\.(\w+) = ", basis, re.M)
need = [n for n in exports if n in used]

head = [
    "-- Squared Away: ArcVorrat.lua, quadrants 2 and 4 of the arcs (split from Arc.lua, 0.4.4):",
    "-- food, armor kits, stat buffs, hearthstone, conjured water; bandage, potions, heals, windstone.",
    "-- Moved unchanged from Arc.lua; only this header and the last line are new.",
    "-- License: GPL-3.0-or-later",
    "",
    "local ADDON, ns = ...",
    "local Arc = ns.Arc",
]
for i in range(0, len(need), 6):
    part = need[i:i + 6]
    head.append("local %s = %s" % (", ".join(part), ", ".join("Arc." + n for n in part)))
head += [
    "-- the settings and the layout change after loading: ArcBasis hands them on",
    "local db, Layout",
    "Arc.Teilen(function(neuDB, neuLayout) db, Layout = neuDB, neuLayout end)",
    "",
]
vorrat = head + block + ["", "Arc.Vorrat = Vorrat", ""]

arc = arc[:top] + ["-- Quadrants 2 and 4 (food, kits, stat buffs, potions, bandage, ...) live in ArcVorrat.lua",
                   "local Vorrat = Arc.Vorrat"] + arc[e + 1:]
text = "\n".join(arc)
# Art now comes from the toolbox
old = "local SYMBOL_KEYS, SymboleZurueck, SymbolPlatz = Arc.SYMBOL_KEYS, Arc.SymboleZurueck, Arc.SymbolPlatz"
assert text.count(old) == 1
text = text.replace(old, old.replace("SymbolPlatz = ", "SymbolPlatz, Art = ") + ", Arc.Art")

open("Arc.lua", "w", encoding="utf-8").write(re.sub(r"\n{4,}", "\n\n\n", text))
open("ArcBasis.lua", "w", encoding="utf-8").write(basis)
open("ArcVorrat.lua", "w", encoding="utf-8").write("\n".join(vorrat))
toc = open("SquaredAway.toc", encoding="utf-8").read()
assert toc.count("ArcBasis.lua\nArc.lua\n") == 1
open("SquaredAway.toc", "w", encoding="utf-8").write(toc.replace("ArcBasis.lua\nArc.lua\n", "ArcBasis.lua\nArcVorrat.lua\nArc.lua\n"))
print("Vorrat: %d lines moved, %d toolbox names; Art moved to ArcBasis" % (len(block), len(need)))
