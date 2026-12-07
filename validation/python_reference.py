"""
Independent Python check of the SAS replication.
Same method as the SAS program: 10 plausible values combined with Rubin's
rules, Fay BRR with 80 replicate weights (k = 0.5).

Usage:  python python_reference.py path/to/PISA2022_USA_ALL_VARIABLES.xlsx
Writes: python_reference_results.csv next to this script.
"""
import sys
from pathlib import Path
import numpy as np
import pandas as pd

d = pd.read_excel(sys.argv[1])
W = "W_FSTUWT"
R = [f"W_FSTURWT{i}" for i in range(1, 81)]
P = lambda dom: [f"PV{i}{dom}" for i in range(1, 11)]


def wq(x, w, q):
    """Weighted quantile."""
    o = np.argsort(x)
    x, w = x[o], w[o]
    c = np.cumsum(w) / w.sum()
    return x[np.searchsorted(c, q)]


def est(stat, sub=None, pvs=None):
    """Rubin's rules over PVs; Fay BRR sampling variance = sum((rep - full)^2) / 20."""
    dd = d if sub is None else d[sub(d)]
    th, sv = [], []
    for pv in pvs:
        t = stat(dd, pv, W)
        reps = np.array([stat(dd, pv, r) for r in R])
        th.append(t)
        sv.append(np.sum((reps - t) ** 2) / 20)
    th = np.array(th)
    m = len(th)
    return th.mean(), np.sqrt(np.mean(sv) + (1 + 1 / m) * th.var(ddof=1))


wmean = lambda dd, pv, w: np.average(dd[pv], weights=dd[w])
pct = lambda cond: (lambda dd, pv, w: 100 * np.average(cond(dd[pv]), weights=dd[w]))
valid = lambda dd: dd[dd.ESCS.notna()]


def gap(dd, pv, w):
    b, g = dd[dd.ST004D01T == 2], dd[dd.ST004D01T == 1]
    return np.average(b[pv], weights=b[w]) - np.average(g[pv], weights=g[w])


def escs_gap(dd, pv, w):
    dd = valid(dd)
    q1 = wq(dd.ESCS.values, dd[w].values, 0.25)
    q3 = wq(dd.ESCS.values, dd[w].values, 0.75)
    t, b = dd[dd.ESCS >= q3], dd[dd.ESCS <= q1]
    return np.average(t[pv], weights=t[w]) - np.average(b[pv], weights=b[w])


def r2(dd, pv, w):
    dd = valid(dd)
    x, y, ww = dd.ESCS.values, dd[pv].values, dd[w].values
    mx, my = np.average(x, weights=ww), np.average(y, weights=ww)
    c = np.average((x - mx) * (y - my), weights=ww)
    return 100 * c**2 / (np.average((x - mx) ** 2, weights=ww) * np.average((y - my) ** 2, weights=ww))


def resilient(dd, pv, w):
    # top quarter of math set on all students; disadvantaged = bottom ESCS quarter
    p75 = wq(dd[pv].values, dd[w].values, 0.75)
    ee = valid(dd)
    q1 = wq(ee.ESCS.values, ee[w].values, 0.25)
    b = ee[ee.ESCS <= q1]
    return 100 * np.average(b[pv] >= p75, weights=b[w])


cuts = {"MATH": (420.07, 606.99), "READ": (407.47, 625.61), "SCIE": (409.54, 633.33)}
rows = []
add = lambda name, v: rows.append((name, round(v[0], 2), round(v[1], 2)))

for dom in ["MATH", "READ", "SCIE"]:
    add(f"Mean {dom}", est(wmean, pvs=P(dom)))
for dom, (c2, c5) in cuts.items():
    add(f"% at Level 2+ {dom}", est(pct(lambda x, c=c2: x >= c), pvs=P(dom)))
    add(f"% at Level 5+ {dom}", est(pct(lambda x, c=c5: x >= c), pvs=P(dom)))
add("Gender gap MATH (boys-girls)", est(gap, pvs=P("MATH")))
add("Gender gap READ (boys-girls)", est(gap, pvs=P("READ")))
for sx, lab in [(2, "boys"), (1, "girls")]:
    s = lambda dd, sx=sx: dd.ST004D01T == sx
    add(f"% below Level 2 MATH {lab}", est(pct(lambda x: x < 420.07), sub=s, pvs=P("MATH")))
    add(f"% Level 5+ MATH {lab}", est(pct(lambda x: x >= 606.99), sub=s, pvs=P("MATH")))
add("ESCS top-bottom quarter gap MATH", est(escs_gap, pvs=P("MATH")))
add("% variance in MATH explained by ESCS", est(r2, pvs=P("MATH")))
add("% disadvantaged who are resilient (MATH)", est(resilient, pvs=P("MATH")))

out = pd.DataFrame(rows, columns=["statistic", "estimate", "se"])
out.to_csv(Path(__file__).with_name("python_reference_results.csv"), index=False)
print(out.to_string(index=False))
