"""Step 3 of splitting Arc.lua (Squared Away 0.4.4): move the quadrant 1 class blocks
Extra (armor, Arcane Intellect, Battle Shout, Mark of the Wild, Thorns, race abilities)
and Jaeger (ammo, aspect, pet) into ArcKlasse.lua. Pure move, cut by markers.
    python3 tools/split_klasse.py
The paladin stays in Arc.lua: its drawing lives in the main loop and the events.
"""
import re
import subprocess

arc = open("Arc.lua", encoding="utf-8").read().split("\n")
exports = re.findall(r"^Arc\.(\w+) = ", open("ArcBasis.lua", encoding="utf-8").read(), re.M)


def span(name):
    v = next(i for i, l in enumerate(arc) if l.startswith("local %s = {}" % name))
    assert arc[v + 1] == "do", name
    e = v + 2
    while arc[e] != "end":
        e += 1
    top = v
    while arc[top - 1].startswith("--"):
        top -= 1
    return top, e


NAMES = ["Extra", "Jaeger"]
spans = [span(n) for n in NAMES]
assert spans[0][1] < spans[1][0]
moved = []
for a, e in spans:
    moved += arc[a:e + 1] + [""]

open("/tmp/klasse_block.lua", "w", encoding="utf-8").write("\n".join(moved))
out = subprocess.run(["texluac", "-l", "-p", "/tmp/klasse_block.lua"], capture_output=True, text=True).stdout
used = set(re.findall(r'GETTABUP\s.*?_ENV "([^"]+)"', out))
lines_out = out.split("\n")
for i, x in enumerate(lines_out):  # names loaded into a register first
    if re.search(r"GETTABUP\s.*?; _ENV\s*$", x):
        for j in range(i - 1, max(0, i - 4), -1):
            k = re.search(r'LOADK\s.*?; "([^"]+)"', lines_out[j])
            if k:
                used.add(k.group(1))
                break
need = [n for n in exports if n in used]

head = [
    "-- Squared Away: ArcKlasse.lua, quadrant 1 of the arcs (split from Arc.lua, 0.4.4):",
    "-- class and race abilities (Extra: armor, Arcane Intellect, Battle Shout, Mark of the Wild,",
    "-- Thorns, Elune's Light, Read Leyline, ...) and the hunter (Jaeger: ammo, aspect, pet).",
    "-- Moved unchanged from Arc.lua; only this header and the last lines are new.",
    "-- The paladin stays in Arc.lua (its drawing is part of the main loop).",
    "-- License: GPL-3.0-or-later",
    "",
    "local ADDON, ns = ...",
    "local Arc = ns.Arc",
]
for i in range(0, len(need), 6):
    part = need[i:i + 6]
    head.append("local %s = %s" % (", ".join(part), ", ".join("Arc." + n for n in part)))
head += [
    "-- the settings exist only after login: ArcBasis hands them on",
    "local db",
    "Arc.Teilen(function(neuDB) db = neuDB end)",
    "",
]
klasse = head + moved + ["Arc.Extra = Extra", "Arc.Jaeger = Jaeger", ""]

# Arc.lua: each block becomes one line, in its old place
(a1, e1), (a2, e2) = spans
arc = (arc[:a1] + ["-- Quadrant 1, class and race abilities: in ArcKlasse.lua", "local Extra = Arc.Extra"]
       + arc[e1 + 1:a2] + ["-- Quadrant 1, hunter: in ArcKlasse.lua", "local Jaeger = Arc.Jaeger"] + arc[e2 + 1:])
open("Arc.lua", "w", encoding="utf-8").write(re.sub(r"\n{4,}", "\n\n\n", "\n".join(arc)))
open("ArcKlasse.lua", "w", encoding="utf-8").write("\n".join(klasse))
toc = open("SquaredAway.toc", encoding="utf-8").read()
assert toc.count("ArcVorrat.lua\nArc.lua\n") == 1
open("SquaredAway.toc", "w", encoding="utf-8").write(
    toc.replace("ArcVorrat.lua\nArc.lua\n", "ArcVorrat.lua\nArcKlasse.lua\nArc.lua\n"))
print("Extra %d + Jaeger %d lines moved, %d toolbox names" % (e1 - a1 + 1, e2 - a2 + 1, len(need)))
