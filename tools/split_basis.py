"""Step 1 of splitting Arc.lua (Squared Away 0.4.4): move the shared tools into ArcBasis.lua.

Pure move: every moved line is copied unchanged. Blocks are found by their first and last
lines (markers), never typed by hand. Run once on Arc.lua of 0.4.3:
    python3 tools/split_basis.py
"""
import re
import sys

SRC = "Arc.lua"
lines = open(SRC, encoding="utf-8").read().split("\n")


def find(marker, start=0):
    """index of the first line at or after start that starts with marker"""
    for i in range(start, len(lines)):
        if lines[i].startswith(marker):
            return i
    sys.exit("marker not found: " + marker)


def block(first, last, start=0):
    """inclusive line indexes from the line starting with first to the line starting with last"""
    a = find(first, start)
    b = find(last, a)
    return (a, b)


blocks = [
    block("local istJaeger = ", "local istJaeger = "),
    block("local PUNKTE = 48", "local BOGEN_WINKEL = 300"),
    block("local db", "local db"),
    block("-- Siegel, Aura und Segen nur beim Paladin", "local istPaladin = "),
    block("local function Print(m)", "local function SpellName(id)"),
]
# SpellName ends at the first "end" in column 1 after it
a, _ = blocks[-1]
blocks[-1] = (a, find("end", find("local function SpellName(id)")))
blocks += [
    block("local GetItemInfoInstantFn = ", "local GetItemSpellFn = "),
]
a = find("local function ItemName(id)")
blocks.append((a, find("end", a)))
a = find("-- Buffs lesen, nur wenn das Spiel es erlaubt")
blocks.append((a, find("end", find("local function BuffsLesen()"))))
# display: from the "Anzeige" banner to the end of BogenSetzen
a = find("-- Anzeige") - 1
blocks.append((a, find("end", find("local function BogenSetzen("))))
blocks.append(block("local zahl = f:CreateFontString", "warnung:Hide()"))
# warning check, Layout forward, Symbol ... SymbolPlatz
a = find("-- fehlt etwas, das wir schon einmal gesehen haben?")
blocks.append((a, find("end", find("local function SymbolPlatz("))))

taken = set()
for a, b in blocks:
    assert a <= b, (a, b)
    for i in range(a, b + 1):
        assert i not in taken, "overlap at line %d" % (i + 1)
        taken.add(i)

# names that ArcBasis hands to the other files (all of them stay the same object for good,
# except db, Layout and buffsGeprueft: those go through setters)
EXPORT = """istJaeger istPaladin PUNKTE START_WINKEL BOGEN_WINKEL Print Test Geheim A ImKampf InInstanz
Versteckt SpellName GetItemInfoInstantFn GetItemCountFn GetItemIconFn GetItemSpellFn ItemName BuffsLesen
f alleBoegen T Dauer Bogen BogenSetzen zahl warnung warnText Fehlt Symbol RandFarbe Fluessig ZauberTooltip
RestText RingRadius Platz SYMBOL_KEYS SymboleZurueck SymbolPlatz""".split()

basis = [
    "-- Squared Away: ArcBasis.lua, the shared tools of the arcs (split from Arc.lua, 0.4.4).",
    "-- Drawing arcs, icons (Symbol), borders, the liquid helper, slot places, little helpers.",
    "-- Moved unchanged from Arc.lua; only the export table at the end is new.",
    "-- Settings (db), Layout and buffsGeprueft are set from Arc.lua through the setters below,",
    "-- because they change after loading (db only exists after login).",
    "-- License: GPL-3.0-or-later",
    "",
    "local ADDON, ns = ...",
    "",
]
for a, b in sorted(blocks):
    basis += lines[a:b + 1]
    basis.append("")
basis += [
    "---------------------------------------------------------------------------",
    "-- For the other Arc files: one table with every shared tool",
    "---------------------------------------------------------------------------",
    "local Arc = {}",
    "ns.Arc = Arc",
]
for n in EXPORT:
    basis.append("Arc.%s = %s" % (n, n))
basis += [
    "-- state that changes after loading",
    "function Arc.SetzeDB(neu) db = neu end",
    "function Arc.SetzeLayout(fn) Layout = fn end",
    "function Arc.BuffsGeprueft(ja) buffsGeprueft = ja end",
    "",
]

# Arc.lua: everything else, in the old order; the header keeps its comment, then the aliases
rest = [l for i, l in enumerate(lines) if i not in taken]
k = rest.index("local ADDON, ns = ...")
alias = ["", "-- the shared tools from ArcBasis.lua (split 0.4.4)", "local Arc = ns.Arc"]
for i in range(0, len(EXPORT), 6):
    part = EXPORT[i:i + 6]
    alias.append("local %s = %s" % (", ".join(part), ", ".join("Arc." + n for n in part)))
alias += ["local db -- the settings; handed to ArcBasis with Arc.SetzeDB after login",
          "local Layout -- set further down; handed to ArcBasis with Arc.SetzeLayout"]
rest = rest[:k + 1] + alias + rest[k + 1:]
text = "\n".join(rest)

# the three write points of shared state
def once(old, new):
    global text
    assert text.count(old) == 1, old
    text = text.replace(old, new)

once("\tbuffsGeprueft = true\n", "\tArc.BuffsGeprueft(true)\n")
once("\t\tdb = ns.Geteilt(SquaredAwayDB.arc, C.arc, GEMEINSAM)\n",
     "\t\tdb = ns.Geteilt(SquaredAwayDB.arc, C.arc, GEMEINSAM)\n\t\tArc.SetzeDB(db)\n")
# Layout = function() ... end  at top level: hand it over right after
i = text.index("\nLayout = function()\n")
j = text.index("\nend\n", i) + len("\nend\n")
text = text[:j] + "Arc.SetzeLayout(Layout)\n" + text[j:]

# tidy: no three blank lines in a row where blocks left
text = re.sub(r"\n{4,}", "\n\n\n", text)
open("ArcBasis.lua", "w", encoding="utf-8").write(re.sub(r"\n{4,}", "\n\n\n", "\n".join(basis)))
open(SRC, "w", encoding="utf-8").write(text)
print("moved %d lines into ArcBasis.lua, %d exports" % (len(taken), len(EXPORT)))
