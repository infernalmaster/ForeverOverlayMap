"""Which ground belongs to a city: no trees are drawn there."""
import json
from pathlib import Path
import numpy as np
CITIES = {"Stormwind City", "Orgrimmar", "Thunder Bluff", "Darnassus", "Undercity", "Ironforge"}; CELL = 100 / 3
def city_ground(out, world):                                          # a way to ask of a point; from facts.mjs, which goes before the sheets
    f = Path(out) / f"areas/{world}.i32"
    if str(world) not in ("0", "1"): return lambda u, v: False
    A = {i: (n, p) for i, n, p in json.loads((Path(out) / "facts.json").read_text())["area"]}
    def top(a):
        while a in A and A[a][1]: a = A[a][1]
        return a
    g = np.fromfile(f, "i4").reshape(1024, 1024); m = np.isin(g, [i for i in A if A.get(top(i), ("",))[0] in CITIES])
    return lambda u, v: bool(m[int(v / CELL), int(u / CELL)])
