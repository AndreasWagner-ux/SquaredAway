"""How many local variables are active at once in a file's main chunk (Lua allows 200)?
Exact: reads the compiler's own list of locals with their live ranges.
    python3 tools/locals_room.py FILE.lua ...
"""
import re, subprocess, sys
for path in sys.argv[1:]:
    out = subprocess.run(["texluac", "-l", "-l", "-p", path], capture_output=True, text=True).stdout
    # the main chunk comes first; its "locals (N)" table lists: index name startpc endpc
    m = re.search(r"^locals \((\d+)\) for 0x[0-9a-f]+:\n((?:\t.*\n)*)", out, re.M)
    rng = [(int(a), int(b)) for a, b in re.findall(r"^\t\d+\t\S+\t(\d+)\t(\d+)", m.group(2), re.M)]
    events = sorted([(a, 1) for a, b in rng] + [(b, -1) for a, b in rng], key=lambda e: (e[0], e[1]))
    cur = peak = 0
    for _, d in events:
        cur += d
        peak = max(peak, cur)
    print("%-26s main chunk: %3d locals at most at once -> room for %d" % (path, peak, 200 - peak))
