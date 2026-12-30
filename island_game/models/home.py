"""The apartment, the lobby and what stands in them. Furniture faces the camera, which is -y."""
from kit import *

OAK, PALE, DARK = '#c08a5e', '#dcae7e', '#8d5f43'
CREAM, TEAL, RED, BRASS = '#fbf1de', '#5f9c94', '#d9604e', '#e9bb58'


def legs(m, x, y, h, r, color=OAK, splay=.04, mat='wood'):
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.tube([(sx * (x + splay), sy * (y + splay), 0), (sx * x, sy * y, h)], [r * .72, r], mat, color, seg=10, round_=False)


def walls(m, w, d, h, mat, color, holes_back=(), holes_right=(), z0=0, thick=.16):
    """Back, left and right wall with openings: (from, to, bottom, top) along the wall."""
    def wall(a, b, holes, put):
        cuts = sorted({a, b, *[q for o in holes for q in o[:2]]})
        for u, v in zip(cuts, cuts[1:]):
            o = next((o for o in holes if o[0] <= u and v <= o[1]), None)
            if o is None:
                put(u, v, z0, h)
            else:
                if o[2] > z0:
                    put(u, v, z0, o[2])
                if o[3] < h:
                    put(u, v, o[3], h)
    t = thick / 2
    wall(-w, w, holes_back, lambda u, v, a, b: m.box(((u + v) / 2, d + t, (a + b) / 2), ((v - u) / 2, t, (b - a) / 2), mat, color, .001, 1, grain=2))
    wall(-d, d + thick, (), lambda u, v, a, b: m.box((-w - t, (u + v) / 2, (a + b) / 2), (t, (v - u) / 2, (b - a) / 2), mat, color, .001, 1, grain=2))
    wall(-d, d + thick, holes_right, lambda u, v, a, b: m.box((w + t, (u + v) / 2, (a + b) / 2), (t, (v - u) / 2, (b - a) / 2), mat, color, .001, 1, grain=2))


def shell(m, w, d, h, thick=.16):
    """What you see of a room from outside: nothing. The tops and fronts of its walls are as black as the rest."""
    t, o = thick, .012
    for s in (-1, 1):
        m.box((s * (w + t / 2), t / 2, h + .02), (t / 2 + o, d + t / 2 + o, .02), 'night', r=.002, seg=1, ao=1)
        m.box((s * (w + t / 2), -d - .015, h / 2 - .1), (t / 2 + o, .015, h / 2 + .14), 'night', r=.002, seg=1, ao=1)
    m.box((0, d + t / 2, h + .02), (w + t, t / 2 + o, .02), 'night', r=.002, seg=1, ao=1)
    m.box((0, -d - .015, -.12), (w + t, .015, .118), 'night', r=.002, seg=1, ao=1)


@model(False)
def room(m):
    w, d, h = 3.1, 2.5, 2.85
    m.box((0, 0, -.1), (w, d, .1), 'floor', '#d8a676', .001, 1, grain=1)
    walls(m, w, d, h, 'wallpaper', '#ffffff', [(-1.6, .4, .98, 2.3)])
    for x0, x1 in ((-w, .58), (1.72, w)):
        m.box(((x0 + x1) / 2, d - .02, .1), ((x1 - x0) / 2, .022, .1), 'wood', '#fff3df', .012)
    for s in (-1, 1):
        m.box((s * (w - .02), 0, .1), (.022, d - .002, .1), 'wood', '#fff3df', .012)
        m.box((s * (w - .012), 0, h - .06), (.02, d - .002, .05), 'wood', '#fff3df', .012)
    m.box((0, d - .012, h - .06), (w, .02, .05), 'wood', '#fff3df', .012)
    # The window: a frame with six panes and a deep sill.
    for x in (-1.6, .4):
        m.box((x, d - .02, 1.64), (.06, .06, .72), 'paint', '#fffaf0', .018)
    m.box((-.6, d - .02, 2.34), (1.12, .07, .06), 'paint', '#fffaf0', .018)
    m.box((-.6, d - .08, .95), (1.18, .15, .035), 'paint', '#fffaf0', .018)
    m.box((-.6, d - .01, .88), (1.06, .05, .04), 'paint', '#fffaf0', .015)
    m.box((-.6, d + .05, 1.64), (.03, .03, .68), 'paint', '#fffaf0', .01)
    m.box((-.6, d + .05, 1.72), (1, .03, .022), 'paint', '#fffaf0', .01)
    # Curtains in soft folds.
    for s, x0 in ((1, -1.92), (-1, .72)):
        def S(u, v, s=s, x0=x0):
            fold = math.sin(u * TAU * 4.5) * .035 * (.5 + v * .5)
            pull = .30 - .07 * math.sin(math.pi * v) * (v > 0)
            return (x0 + s * u * pull * 1.25, d - .14 + fold, 2.5 - v * 1.72)
        m.skin(S, (0, 1) if s > 0 else (1, 0), (1, 0), 'cloth', '#e9a47e', nu=40, nv=10, angle=180, thick=0)
    m.tube([(-2.05, d - .14, 2.52), (.85, d - .14, 2.52)], .022, 'wood', DARK)
    for x in (-2.07, .87):
        m.ball((x, d - .14, 2.52), .045, 'wood', DARK, 12)
    shell(m, w, d, h)


@model(False)
def window_view(m):
    """What you see out of the window: the houses across the street, small and close by."""
    m.box((0, .5, .7), (1.25, .02, .85), 'puff', '#a9dcf0', .005, 1, ao=1)
    for x, z, q in ((-.6, 1.12, .13), (-.42, 1.17, .17), (-.22, 1.1, .12), (.62, 1.22, .12), (.78, 1.18, .1)):
        m.ball((x, .47, z), (q, .02, q * .6), 'puff', '#ffffff', 14, ao=1)
    for x, w, h, c, roof in ((-.88, .34, .82, '#d98c72', '#8f5a4c'), (-.2, .3, .62, '#ecd0a0', '#a8624e'), (.42, .28, .9, '#a9c2c0', '#5f7480'), (.98, .26, .7, '#e0a48c', '#8f5a4c')):
        m.box((x, .36, h / 2 - .15), (w, .1, h / 2 + .15), 'plaster', c, .01, 1)
        m.box((x, .34, h + .02), (w + .02, .13, .03), 'paint', roof, .012)
        for i in range(2):
            for j in range(4):
                z = h - .16 - j * .24
                m.box((x + (i - .5) * w, .262, z), (.075, .012, .085), 'paint', '#fff8ec', .006, 1)
                m.box((x + (i - .5) * w, .253, z), (.057, .012, .067), 'glass', '#ffffff', .004, 1)


@model()
def door(m):
    for s in (-1, 1):
        m.box((s * .53, -.02, 1.05), (.065, .06, 1.05), 'paint', '#fffaf0', .018)
    m.box((0, -.02, 2.14), (.62, .07, .07), 'paint', '#fffaf0', .02)
    m.box((0, 0, 1.04), (.46, .035, 1.035), 'wood', TEAL, .012)
    for z, h in ((1.52, .37), (.6, .4)):
        for x in (-.2, .2):
            m.box((x, -.034, z), (.145, .012, h), 'wood', mix(TEAL, '#ffffff', .16), .012)
            m.box((x, -.046, z), (.1, .008, h - .05), 'wood', mix(TEAL, '#ffffff', .05), .008)
    m.drum((.37, -.036, 1.04), .042, .012, 'metal', BRASS, .004, rot=(90, 0, 0))
    m.tube([(.37, -.04, 1.04), (.37, -.085, 1.04)], .014, 'metal', BRASS)
    m.ball((.37, -.11, 1.04), (.042, .035, .042), 'metal', BRASS, 16)
    m.ring((0, -.04, 1.62), .001, .012, 'metal', BRASS)
    m.box((0, -.16, .012), (.42, .13, .012), 'cloth', '#a9785a', .01)


@model()
def bed(m):
    for y, h in ((1.08, .98), (-1.08, .5)):
        for s in (-1, 1):
            m.tube([(s * .64, y, 0), (s * .64, y, h)], [.04, .045], 'wood', OAK, seg=12)
            m.ball((s * .64, y, h + .035), .058, 'wood', OAK, 14)
        n = 5
        for i in range(n):
            m.box(((i - 2) * .235, y, h * .56 + .05), (.105, .02, h * .36), 'wood', PALE, .012)
        top = [(x, h * .92 + .1 * math.cos(x / .62 * math.pi / 2)) for x in [-.6 + i * .12 for i in range(11)]]
        m.tube([(x, y, z) for x, z in top], .042, 'wood', OAK, seg=10)
        m.box((0, y, h * .24), (.6, .025, .05), 'wood', OAK, .015)
    for s in (-1, 1):
        m.box((s * .61, 0, .24), (.03, 1.05, .08), 'wood', OAK, .015)
    m.box((0, 0, .36), (.58, 1.03, .11), 'cloth', '#fffaf0', .07, 4, puff=.015)

    def S(u, v):
        x = (u - .5) * 2
        y = -1.08 + v * 1.62
        over = max(0, abs(x) - .78) / .22
        z = .525 + .03 * math.sin(v * 9 + x * 2) * (1 - over) + .025 * math.sin(x * 5 + v * 3) * (1 - over) - over ** 1.6 * .26
        return ((x / abs(x) if x else 0) * min(.665 + over * .02 + .012 * math.sin(v * 24) * over, abs(x) * .85), y, z)
    m.skin(S, (0, 1), (0, 1), 'blanket', nu=36, nv=36, angle=180)
    m.box((0, .55, .535), (.66, .12, .035), 'cloth', '#fff6ea', .03, 3, puff=.01)
    m.box((0, .82, .56), (.4, .21, .07), 'cloth', '#ffffff', .065, 4, puff=.05, rot=(10, 0, 3))


@model()
def nightstand(m):
    legs(m, .2, .18, .2, .024, OAK)
    m.box((0, 0, .32), (.25, .22, .14), 'wood', OAK, .02)
    m.box((0, 0, .48), (.29, .26, .022), 'wood', PALE, .018)
    m.box((0, -.215, .32), (.205, .014, .1), 'wood', PALE, .012)
    m.ball((0, -.245, .32), .024, 'metal', BRASS, 14)


@model()
def lamp(m):
    m.lathe(spline([(.001, 0), (.085, 0), (.09, .015), (.04, .04), (.075, .1), (.082, .14), (.05, .2), (.018, .225), (.015, .28), (.001, .28)], 40), 'paint', TEAL, 24, angle=60)
    m.lathe([(.15, .25), (.153, .255), (.098, .43), (.092, .43), (.145, .255)], 'glow', '#ffe3ae', 28, angle=30, ao=1)
    m.ring((0, 0, .253), .15, .006, 'cloth', '#fff3d9', ao=1)


@model()
def table(m):
    m.lathe(soft([(0, .6), (.52, .6), (.585, .63), (.585, .665), (0, .665)], .02), 'wood', PALE, 40, turns=2)
    m.lathe([(0, .56), (.34, .56), (.34, .605)], 'wood', OAK, 32)
    m.lathe(spline([(.07, .06), (.085, .14), (.045, .24), (.06, .36), (.04, .48), (.09, .57)], 24), 'wood', OAK, 18, angle=90)
    for i in range(4):
        a = TAU * (i + .5) / 4
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * .04, s * .04, .16), (c * .2, s * .2, .13), (c * .36, s * .36, .035)], [.036, .034, .026], 'wood', OAK, seg=10)
    m.lathe(spline([(.001, .668), (.05, .668), (.062, .69), (.075, .72), (.07, .722), (.055, .695), (.001, .68)], 24), 'paint', '#e98f75', 20, at=(.18, -.12, 0), angle=70)
    for i, c in enumerate(('#e3564b', '#f2b84f', '#8fbf5c')):
        a = i * 2.1
        m.ball((-.12 + math.cos(a) * .055, .1 + math.sin(a) * .055, .725), .05, 'gloss', c, 14)
    m.lathe(spline([(.001, .668), (.06, .668), (.13, .7), (.15, .73), (.143, .73), (.12, .706), (.001, .682)], 24), 'paint', '#fffaf0', 24, at=(-.12, .1, 0), angle=70)


@model()
def chair(m):
    legs(m, .17, .16, .4, .024, OAK, .03)
    m.box((0, 0, .41), (.225, .215, .02), 'wood', PALE, .018)
    m.box((0, 0, .45), (.2, .19, .028), 'checks', '#f0836b', .026, 4, puff=.016)
    for s in (-1, 1):
        m.tube([(s * .19, .18, .4), (s * .195, .205, .62), (s * .19, .25, .84)], [.022, .021, .019], 'wood', OAK, seg=10)
        m.tube([(s * .19, -.17, .2), (s * .19, .17, .2)], .013, 'wood', OAK, seg=8)
    for z, y in ((.56, .197), (.68, .216), (.8, .24)):
        m.tube([(-.185, y, z), (0, y + .025, z + .012), (.185, y, z)], .022, 'wood', PALE, seg=10, flat=.5, up=(0, 1, 0))


@model()
def stove(m):
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.tube([(sx * .3, sy * .27, 0), (sx * .3, sy * .27, .1)], .025, 'metal', '#6b6f80', seg=10, round_=False)
    m.box((0, 0, .46), (.36, .33, .36), 'gloss', '#fbf3e4', .035, 3)
    m.box((0, 0, .835), (.375, .345, .018), 'gloss', '#4b4e5e', .014)
    m.box((0, .3, .97), (.36, .035, .13), 'gloss', '#fbf3e4', .03, 3)
    m.box((0, -.335, .4), (.3, .014, .22), 'gloss', '#fffaf0', .014)
    m.box((0, -.35, .39), (.2, .008, .115), 'gloss', '#54424a', .008)
    m.box((0, -.352, .37), (.17, .009, .07), 'glow', '#ff9c4a', .008, ao=1)
    m.tube([(-.24, -.335, .585), (-.24, -.385, .585), (.24, -.385, .585), (.24, -.335, .585)], .014, 'chrome', '#f3f0ea', steps=16)
    for i in range(4):
        x = -.24 + i * .16
        m.drum((x, -.33, .72), .03, .03, 'gloss', RED, .008, .026, 16, rot=(90, 0, 0))
        m.box((x, -.362, .735), (.004, .003, .012), 'paint', '#ffffff', .002, 1)
    for x in (-.16, .16):
        for y, q in ((-.14, .1), (.12, .08)):
            m.ring((x, y, .857), q, .008, 'metal', '#7c8092', seg=24)
            m.ring((x, y, .857), q * .55, .008, 'metal', '#7c8092', seg=20)
            for a in (0, 90):
                m.box((x, y, .861), (q, .006, .006), 'metal', '#8c90a3', .003, 1, rot=(0, 0, a))


@model()
def kettle(m):
    m.lathe(spline([(.001, 0), (.1, 0), (.125, .04), (.12, .1), (.08, .16), (.05, .175), (.001, .178)], 36), 'gloss', '#d9503f', 28, angle=70)
    m.lathe([(.055, .172), (.05, .19), (.02, .2), (.001, .201)], 'gloss', '#d9503f', 20, angle=60)
    m.ball((0, 0, .215), .018, 'paint', '#3d3a45', 12)
    m.tube([(.1, 0, .07), (.15, 0, .1), (.185, 0, .165)], [.03, .021, .014], 'gloss', '#d9503f', round_=False)
    m.tube([(-.1, 0, .14), (-.1, 0, .25), (0, 0, .3), (.1, 0, .25), (.1, 0, .14)], [.007, .008, .013, .008, .007], 'paint', '#3d3a45', seg=10)


@model()
def fridge(m):
    m.box((0, .01, .84), (.35, .31, .78), 'gloss', '#93cdc4', .09, 5)
    m.box((0, -.32, 1.3), (.34, .035, .26), 'gloss', '#a3d8cf', .05, 4)
    m.box((0, -.32, .56), (.34, .035, .44), 'gloss', '#a3d8cf', .05, 4)
    m.box((0, 0, .05), (.3, .27, .05), 'matte', '#4b4e5e', .01)
    for a, b in ((1.16, 1.36), (.72, .94)):
        m.tube([(-.25, -.345, a), (-.25, -.395, a + .02), (-.25, -.395, b - .02), (-.25, -.345, b)], .015, 'chrome', '#f6f3ee', steps=16, up=(1, 0, 0))
    m.box((.12, -.357, 1.44), (.09, .004, .014), 'chrome', '#f6f3ee', .004)
    m.box((.1, -.359, 1.28), (.06, .003, .06), 'matte', '#ffe08a', .002, 1, rot=(0, 5, 0))
    m.box((.12, -.359, .78), (.055, .003, .075), 'matte', '#fdf6ea', .002, 1, rot=(0, -7, 0))
    for x, z, c in ((.1, 1.33, RED), (.115, .845, '#4f8fc0')):
        m.ball((x, -.362, z), (.014, .008, .014), 'gloss', c, 10)


@model()
def box(m):
    m.box((0, 0, .2), (.27, .22, .2), 'matte', '#d3a26c', .012)
    m.box((0, 0, .2), (.045, .2215, .2015), 'gloss', '#e9cd9c', .012, 1)
    m.box((-.16, -.0, .405), (.115, .218, .006), 'matte', '#dcae7a', .004, 1, rot=(0, -5, 0))
    m.box((.16, 0, .405), (.115, .218, .006), 'matte', '#dcae7a', .004, 1, rot=(0, 5, 0))
    for i in range(3):
        m.box((.13 + i * .035, -.2212, .1), (.01, .001, .022), 'matte', '#8a6440', .0005, 1)


@model()
def radiator(m):
    n = 11
    for i in range(n):
        x = -.44 + i * .088
        m.box((x, 0, .39), (.034, .055, .27), 'gloss', '#f8f1e4', .03, 4)
    for z in (.2, .58):
        m.tube([(-.47, 0, z), (.47, 0, z)], .022, 'gloss', '#efe6d6', seg=10)
    for x in (-.4, .4):
        m.tube([(x, 0, 0), (x, 0, .16)], .02, 'gloss', '#efe6d6', seg=10, round_=False)
    m.tube([(.47, 0, .2), (.54, 0, .2), (.54, 0, 0)], .016, 'metal', '#d8b27a', steps=10)
    m.drum((.5, 0, .2), .03, .05, 'paint', '#ffffff', .01, rot=(0, 90, 0), seg=14)


@model()
def pot_plant(m):
    m.lathe(soft([(0, 0), (.095, 0), (.128, .2), (.145, .2), (.148, .255), (.128, .255), (.12, .225), (0, .225)], .01), 'matte', '#d07a56', 26)
    m.lathe([(0, .228), (.122, .222)][::-1], 'matte', '#6b4a3a', 20)
    for i in range(16):
        a = i * 2.4
        q = m.r.uniform(.07, .22)
        h = m.r.uniform(.36, .66) - q * .5
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * .03, s * .03, .22), (c * q * .5, s * q * .5, h * .8), (c * q, s * q, h)], [.008, .007, .005], 'plant', '#6cab5c', seg=6)
        m.leaf((c * q, s * q, h), (c, s, .15), (0, 0, 1), .2, .16, 'leaves', mix('#4f9f5f', '#9ad97c', m.r.random()), bend=.45, cup=.16, n=6, normals=(c * .4, s * .4, .85), ao=.95)


@model()
def tv(m):
    legs(m, .22, .13, .12, .018, DARK, .04)
    m.box((0, 0, .34), (.35, .22, .23), 'wood', '#b07c55', .05, 4)
    m.box((-.07, -.215, .345), (.235, .018, .185), 'gloss', '#f2e6d0', .04, 4)
    m.box((-.07, -.232, .345), (.195, .02, .145), 'glass', '#6f9aa0', .035, 4, puff=.012)
    m.box((.245, -.218, .345), (.06, .012, .17), 'paint', '#8d5f43', .012)
    for z in (.44, .35):
        m.drum((.245, -.226, z), .032, .026, 'metal', '#f3dcae', .006, seg=16, rot=(90, 0, 0))
    for i in range(4):
        m.box((.245, -.232, .28 - i * .022), (.04, .003, .004), 'paint', '#5b3b2c', .002, 1)
    m.ball((0, .02, .575), (.05, .05, .02), 'paint', '#4b4e5e', 14)
    for s in (-1, 1):
        m.tube([(0, .02, .58), (s * .19, .04, .9)], .005, 'chrome', '#efe9de', seg=6)
        m.ball((s * .19, .04, .9), .012, 'chrome', '#efe9de', 8)


@model()
def shelf(m):
    m.box((0, 0, .015), (.58, .13, .02), 'wood', OAK, .012)
    for x in (-.42, .42):
        m.plate([(-.0, -.02), (0, -.17), (.02, -.17), (.05, -.08), (.12, -.03), (.12, -.02)][::1], .02, 'wood', DARK, .004, at=(x, .12, .0), rot=(0, 0, -90))
    tones = ['#d9654f', '#5f9c94', '#efb95a', '#4f74a0', '#d98ca0', '#f6efd9', '#7a9c5a']
    x = -.5
    for i in range(12):
        w, h = m.r.uniform(.016, .032), m.r.uniform(.1, .15)
        lean = 9 if i == 11 else 0
        m.box((x + w + (.02 if lean else 0), .01, .036 + h), (w, .085, h), 'cloth', tones[i * 3 % 7], .006, rot=(0, -lean, 0))
        m.box((x + w + (.02 if lean else 0), -.075, .036 + h * 1.55), (w * .7, .0015, .008), 'metal', '#ffe9b0', .001, 1)
        x += w * 2 + .002
    m.lathe(spline([(.001, .036), (.05, .036), (.072, .1), (.05, .17), (.026, .2), (.034, .235), (.028, .235), (.02, .2), (.001, .19)], 30), 'gloss', TEAL, 22, at=(.4, 0, 0), angle=70)
    for i in range(5):
        a = i * 1.3
        p = (.4 + math.cos(a) * .06, math.sin(a) * .05, .36 + (i % 2) * .05)
        m.tube([(.4, 0, .2), p], .004, 'plant', '#6cab5c', seg=5)
        for k in range(6):
            b = TAU * k / 6
            m.leaf(p, (math.cos(b), math.sin(b) - .3, .3), (0, -.4, 1), .04, .03, 'petal', '#ffd2c4' if i % 2 else '#fff3e0', n=3)


@model()
def rug(m):
    m.box((1, 1, .008), (.96, .96, .008), 'rug', '#ffffff', .006, 1, uv=None)
    P = m.parts[-1]
    P[3][:] = np.stack([(P[1][:, 0] - .04) / 1.92, (P[1][:, 1] - .04) / 1.92], 1)
    for i in range(46):
        for y, s in ((.04, -1), (1.96, 1)):
            x = .06 + i * 1.88 / 45
            m.tube([(x, y, .008), (x + m.r.uniform(-.012, .012), y + s * .055, .005)], .006, 'cloth', '#fbeccb', seg=5)


@model()
def bucket(m):
    m.lathe([(.001, .01), (.1, .01), (.105, 0), (.112, .01), (.142, .225), (.15, .232), (.15, .243), (.136, .243), (.13, .2), (.001, .2)], 'chrome', '#b9c4d2', 28, angle=35)
    m.ring((0, 0, .08), .122, .005, 'chrome', '#a5b1c2')
    m.lathe([(.133, .205), (.001, .206)], 'water', '#8fd3ea', 24, ao=1)
    m.tube([(-.142, 0, .22), (-.13, -.1, .13), (0, -.155, .1), (.13, -.1, .13), (.142, 0, .22)], .006, 'metal', '#8c97a8', seg=8)


@model(False)
def clock(m):
    with m.at((0, 0, 0), (90, 0, 0)):
        m.lathe(soft([(0, -.01), (.2, -.01), (.205, .035), (.175, .05), (.165, .03), (0, .03)], .012), 'wood', OAK, 36, turns=1)
        m.lathe([(.166, .031), (0, .032)], 'paint', '#fffaf0', 32)
        for i in range(12):
            a = TAU * i / 12
            m.box((math.sin(a) * .138, math.cos(a) * .138, .034), (.004, .014 if i % 3 == 0 else .007, .002), 'matte', '#5b4a50', .001, 1, rot=(0, 0, -math.degrees(a)))
        m.box((.026, .034, .037), (.007, .045, .002), 'matte', '#4a3b45', .002, 1, rot=(0, 0, -38))
        m.box((-.01, .055, .041), (.005, .062, .002), 'matte', '#4a3b45', .002, 1, rot=(0, 0, 10))
        m.ball((0, 0, .042), .012, 'metal', BRASS, 10)


@model(False)
def picture(m):
    w, h = .27, .19
    for s in (-1, 1):
        m.box((0, 0, s * h), (w + .03, .022, .028), 'wood', '#e2b257', .012)
        m.box((s * w, 0, 0), (.028, .022, h + .026), 'wood', '#e2b257', .012)
    m.box((0, .006, 0), (w, .008, h), 'matte', '#fffaf0', .002, 1)
    m.box((0, -.003, 0), (w - .045, .004, h - .045), 'matte', '#a5daec', .001, 1)
    m.plate([(-.225, -.145), (.225, -.145), (.225, -.05), (.12, -.02), (.0, -.045), (-.12, -.01), (-.225, -.04)], .004, 'matte', '#86c46a', .0005, at=(0, -.009, 0))
    m.plate([(-.225, -.145), (.225, -.145), (.225, -.1), (.05, -.075), (-.225, -.1)], .004, 'matte', '#5da55c', .0005, at=(0, -.012, 0))
    m.ball((-.13, -.008, .08), (.03, .003, .03), 'matte', '#fff0a6', 16, ao=1)
    for x, z, q in ((.07, 0, .045), (.115, -.02, .035)):
        m.plate([(x - q * .6, z - .03), (x + q * .6, z - .03), (x, z + q * 2)], .003, 'matte', '#2f7d62', .0004, at=(0, -.014, 0))


@model()
def envelope(m):
    m.box((0, 0, .01), (.18, .12, .009), 'matte', '#fff4db', .005)
    m.plate([(-.178, .118), (0, -.012), (.178, .118)], .004, 'matte', '#f0dcb2', .001, at=(0, 0, .0205), rot=(-90, 0, 0))
    m.drum((0, -.012, .022), .034, .009, 'gloss', '#c8372f', .004, .031, 22)
    m.ring((0, -.012, .031), .018, .003, 'gloss', '#e0574c', seg=18)


# The lobby.


@model(False)
def lobby_room(m):
    w, d, h = 5.2, 3.6, 3.25
    m.box((0, 0, -.1), (w, d, .1), 'marble', '#ffffff', .001, 1)
    walls(m, w, d, h, 'plaster', '#f1d6b2', [(-.72, .72, 0, 2.5)], [(-2.42, .02, 0, 2.62)])
    def dado(x0, x1, at, turn):
        half = (x1 - x0) / 2
        with m.at(at, (0, 0, turn)):
            m.box((0, -.018, .55), (half, .02, .55), 'wood', '#a8734f', .004, 1)
            m.box((0, -.05, .09), (half, .035, .09), 'wood', '#8d5a3d', .015)
            m.box((0, -.055, 1.12), (half, .055, .035), 'wood', '#c08a5e', .018)
            n = max(1, round(half * 2 / .62))
            for i in range(n):
                x = -half + (i + .5) * half * 2 / n
                m.box((x, -.045, .61), (half / n - .07, .014, .36), 'wood', '#b98059', .012)
                m.box((x, -.058, .61), (half / n - .13, .01, .3), 'wood', '#a8734f', .008)
    dado(-w, -.86, (-(w + .86) / 2, d, 0), 0)
    dado(.86, w, ((w + .86) / 2, d, 0), 0)
    dado(-d, d, (-w, 0, 0), 90)
    dado(.12, d, (w, (d + .12) / 2, 0), -90)
    dado(-d, -2.52, (w, (-d - 2.52) / 2, 0), -90)
    for at, half, turn in (((0, d, 0), w, 0), ((-w, 0, 0), d, 90), ((w, 0, 0), d, -90)):
        with m.at(at, (0, 0, turn)):
            m.box((0, -.05, h - .07), (half, .06, .06), 'paint', '#fff6e6', .03)
            m.box((0, -.03, h - .2), (half, .03, .025), 'paint', '#e6b656', .012)
    shell(m, w, d, h)


@model()
def elevator(m):
    for s in (-1, 1):
        m.box((s * .75, -.03, 1.25), (.095, .1, 1.25), 'metal', '#d9a950', .03)
        m.box((s * .312, .05, 1.17), (.305, .03, 1.17), 'metal', '#c8924a', .01)
        for k in range(3):
            m.box((s * .312, .015, .42 + k * .76), (.225, .012, .31), 'metal', '#e6bf74', .014)
            m.plate([(0, -.2), (.13, 0), (0, .2), (-.13, 0)], .012, 'metal', '#f6dc9c', .004, at=(s * .312, 0, .42 + k * .76))
    m.box((0, -.03, 2.52), (.88, .11, .11), 'metal', '#d9a950', .03)
    m.lathe([(0, 0), (.2, 0), (.2, .03), (0, .03)], 'metal', '#f6dc9c', 32, at=(0, -.13, 2.52), rot=(90, 0, 0), scale=(1, .5, 1))
    m.plate([(-.05, 0), (.05, 0), (0, .07)], .012, 'glow', '#ff9a45', .003, at=(0, -.172, 2.485), ao=1)
    m.box((1.0, -.06, 1.15), (.055, .015, .1), 'metal', '#e6bf74', .012)
    m.ball((1.0, -.077, 1.18), (.018, .01, .018), 'glow', '#fff0b0', 12)
    m.ball((1.0, -.077, 1.12), (.018, .01, .018), 'paint', '#fff8ea', 12)


@model()
def desk(m):
    m.box((0, .02, .5), (1.08, .28, .5), 'wood', '#a8734f', .02)
    m.box((0, -.02, .07), (1.12, .3, .07), 'wood', '#8d5a3d', .02)
    m.box((0, 0, 1.03), (1.2, .4, .035), 'wood', '#dba877', .03)
    for i in range(4):
        x = -.795 + i * .53
        m.box((x, -.27, .56), (.215, .016, .33), 'wood', '#c08a5e', .012)
        m.box((x, -.285, .56), (.165, .012, .28), 'wood', '#a8734f', .01)
    m.lathe(spline([(.09, 1.065), (.092, 1.08), (.07, 1.12), (.02, 1.145), (.001, 1.146)], 16), 'metal', BRASS, 22, at=(.75, -.12, 0), angle=90)
    m.ball((.75, -.12, 1.16), .015, 'metal', BRASS, 10)
    m.box((-.45, -.08, 1.08), (.21, .15, .014), 'cloth', TEAL, .008, rot=(0, 0, 8))
    for s in (-1, 1):
        m.box((-.45 + s * .1, -.08 + s * .014, 1.1), (.095, .135, .01), 'matte', '#fffaf0', .006, rot=(0, -s * 4, 8))
    with m.at((.2, .1, 1.065)):
        m.drum((0, 0, 0), .09, .02, 'metal', BRASS, .006)
        m.tube([(0, 0, .02), (0, 0, .3)], .012, 'metal', BRASS)
        m.tube([(-.16, 0, .3), (.16, 0, .3)], .055, 'gloss', '#3f8f74', seg=14)


@model(False)
def letterboxes(m):
    m.box((0, 0, .6), (.76, .07, .5), 'wood', '#a8734f', .02)
    for y in range(3):
        for x in range(4):
            p = (-.54 + x * .36, -.075, .91 - y * .31)
            m.box(p, (.16, .014, .135), 'metal', '#e6bf74', .012)
            m.box((p[0], p[1] - .014, p[2] + .055), (.09, .004, .014), 'matte', '#5b3b2c', .003, 1)
            m.box((p[0], p[1] - .014, p[2] - .02), (.05, .003, .018), 'matte', '#fff8ea', .002, 1)
            m.ball((p[0] + .115, p[1] - .016, p[2] - .075), .011, 'metal', '#fff0c4', 8)


@model()
def sofa(m):
    c, l = '#3f8a86', '#58a39d'
    legs(m, .8, .28, .1, .03, DARK, .02)
    m.box((0, 0, .2), (.94, .4, .11), 'cloth', c, .05, 3)
    m.box((0, .3, .55), (.92, .14, .33), 'cloth', c, .12, 5, puff=.02, rot=(-8, 0, 0))
    for s in (-1, 1):
        m.box((s * .88, -.02, .38), (.13, .4, .22), 'cloth', c, .12, 5)
        m.box((s * .375, -.06, .38), (.365, .33, .09), 'cloth', l, .07, 4, puff=.03)
        m.box((s * .375, .19, .62), (.355, .08, .22), 'cloth', l, .07, 4, puff=.035, rot=(-10, 0, 0))
    m.box((.56, .06, .62), (.19, .07, .19), 'dots', '#f2b04f', .06, 4, puff=.04, rot=(-18, 14, -10))
    m.box((-.6, .05, .6), (.17, .06, .17), 'cloth', '#fff0dc', .055, 4, puff=.04, rot=(-20, -10, 12))


@model()
def glass_door(m):
    b = '#d9a950'
    for s in (-1, 1):
        m.box((s * 1.17, 0, 1.28), (.05, .1, 1.28), 'metal', b, .02)
        m.box((s * .57, 0, 1.24), (.525, .012, 1.17), 'glass', '#ffffff', .004, 1)
        for x in (s * .05, s * 1.08):
            m.box((x, 0, 1.23), (.035, .032, 1.22), 'metal', b, .012)
        for z, h in ((.1, .1), (2.42, .05), (1.02, .03)):
            m.box((s * .565, 0, z), (.5, .03, h), 'metal', b, .012)
        for y in (-1, 1):
            m.tube([(s * .14, y * .03, .92), (s * .14, y * .09, .94), (s * .14, y * .09, 1.46), (s * .14, y * .03, 1.48)], .018, 'metal', '#fbe6b4', steps=16, up=(1, 0, 0))
    m.box((0, 0, 2.54), (1.22, .1, .06), 'metal', b, .02)


@model()
def carpet(m):
    m.box((0, 0, .008), (.8, 3.1, .008), 'cloth', '#b8423b', .006, 1)
    for s in (-1, 1):
        m.box((s * .7, 0, .0125), (.03, 3.05, .005), 'cloth', '#efc46c', .003, 1)
        m.box((s * .62, 0, .0125), (.008, 3.05, .005), 'cloth', '#efc46c', .003, 1)


@model(False)
def wall_lamp(m):
    m.lathe([(0, 0), (.06, 0), (.05, .02), (0, .025)], 'metal', BRASS, 20, rot=(90, 0, 0), scale=(1, 1.5, 1))
    m.tube([(0, -.02, -.02), (0, -.1, -.05), (0, -.14, .01)], .012, 'metal', BRASS)
    m.lathe([(.001, .0), (.035, .01), (.04, .03)], 'metal', BRASS, 18, at=(0, -.14, 0), angle=90)
    m.lathe([(.055, .02), (.09, .18), (.084, .18), (.05, .02)], 'glow', '#ffe6b4', 24, at=(0, -.14, 0), ao=1)
