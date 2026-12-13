#!/usr/bin/env python3
"""Builds the app icon glyph from geometry and writes the layer SVGs.

The blade is a straight wedge whose centerline lies exactly on the 45°
diagonal through the icon center, with square (perpendicular) ends. The
two shards are the same trapezoid mirrored across that centerline, each
with its inner edge parallel to the blade edge it faces and the same gap.
So the whole mark is mirror-symmetric about the diagonal, except the small
notch near the blade's tip (kept from the logo's character).

Usage: python3 scripts/app-icon-geometry.py   (rewrites both .icon folders)
"""
import math, os

C = 512.0            # icon center (1024pt canvas)
L = 800.0            # blade length along the axis
W0, W1 = 84.0, 236.0 # blade width at tip and at the wide end
GAP = 128.0          # blade edge to shard inner edge
B1, B2, H = 236.0, 92.0, 150.0  # shard inner base, outer base, height
NOTCH_AT, NOTCH = 150.0, 13.0   # notch distance from tip, step size
TIP_R = 26.0         # rounding of the tip's upper corner
SHIFT = -37.6        # slide along the axis toward the tip so the four margins match
SCALE = 1.068        # overall size: about 150pt of empty space on each side

s2 = math.sqrt(2)
def P(U, N):  # axis coords -> canvas; U along the diagonal (down-right), N toward top-right
    U += SHIFT
    return (C + SCALE * (U + N) / s2, C + SCALE * (U - N) / s2)

U0, U1 = -L / 2, L / 2
h = lambda U: W0 / 2 + (W1 - W0) / 2 * (U - U0) / L
k = (W1 - W0) / 2 / L                    # dh/dU
e = (1 / math.hypot(1, k), k / math.hypot(1, k))        # upper-edge direction in (U,N)
m = (-e[1], e[0])                                       # outward normal of upper edge

def fmt(pts): return " ".join(f"{x:.2f} {y:.2f}" for x, y in pts)

def blade_path():
    un = U0 + NOTCH_AT
    tipU = (U0, h(U0) + NOTCH)              # upper tip corner (rounded)
    a = P(U0, -h(U0)); b = P(U1, -h(U1)); c = P(U1, h(U1)); d = P(un, h(un))
    n1 = P(un - 10, h(un - 10) + NOTCH)
    # rounded corner at the tip's upper end
    t_in = P(tipU[0] + TIP_R, h(U0 + TIP_R) + NOTCH)   # along the upper edge
    t_corner = P(*tipU)
    t_out = P(U0, tipU[1] - TIP_R)                      # along the square tip
    return (f"M{a[0]:.2f} {a[1]:.2f} L{b[0]:.2f} {b[1]:.2f} L{c[0]:.2f} {c[1]:.2f} "
            f"L{d[0]:.2f} {d[1]:.2f} L{n1[0]:.2f} {n1[1]:.2f} L{t_in[0]:.2f} {t_in[1]:.2f} "
            f"Q{t_corner[0]:.2f} {t_corner[1]:.2f} {t_out[0]:.2f} {t_out[1]:.2f} Z")

def shard(sign):
    # base centered across from the blade's middle (U=0), offset GAP from the edge
    base = (0 + m[0] * GAP, h(0) + m[1] * GAP)
    pts = []
    for along, out in ((-B1 / 2, 0), (B1 / 2, 0), (B2 / 2, H), (-B2 / 2, H)):
        U = base[0] + e[0] * along + m[0] * out
        N = base[1] + e[1] * along + m[1] * out
        pts.append(P(U, sign * N))
    return "M" + " L".join(f"{x:.2f} {y:.2f}" for x, y in pts) + " Z", pts

def svg(d):
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" '
            f'viewBox="0 0 1024 1024"><path d="{d}" fill="#FFFFFF"/></svg>\n')

if __name__ == "__main__":
    root = os.path.join(os.path.dirname(__file__), "..", "Highground")
    top, tp = shard(+1); bot, bp = shard(-1)
    for icon in ("AppIcon.icon", "AppIcon-Dev.icon"):
        for name, d in (("blade", blade_path()), ("shard-top", top), ("shard-bottom", bot)):
            open(os.path.join(root, icon, "Assets", name + ".svg"), "w").write(svg(d))
    print("axis angle 45.000°, upper edge %.2f°, lower edge %.2f°" % (45 - math.degrees(math.atan(k)), 45 + math.degrees(math.atan(k))))
    xs = [p[0] for p in tp + bp]; print("shards x %.0f..%.0f" % (min(xs), max(xs)))
