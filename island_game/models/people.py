"""
The parts of a character. A head starts at the neck, a torso at the hips and a limb at its joint, so the game only has to
turn them. People face +y here, so their left is at -x.
"""
import functools
import kit
from kit import *


def model(*args, **k):
    """People are seen from close by, so all their parts get twice as many corners in every direction."""
    def wrap(f):
        @functools.wraps(f)
        def finer(m):
            m.fine = 2
            f(m)
        return kit.model(*args, **k)(finer)
    return wrap

SKIN = '#ffffff'


def skull(a, h, grow=0.0):
    """A point on the head: a round the axis from +x to the front, h from -1 at the chin to 1 at the crown."""
    h = max(-1, min(1, h))
    r = math.sqrt(max(0, 1 - abs(h) ** 2.25))
    # Wide cheeks low on the face, a flat soft chin and a broad crown.
    cheek = 1 + .075 * math.exp(-((h + .32) / .38) ** 2) - .02 * max(0, h)
    c, s = math.cos(a), math.sin(a)
    x = c * r * (.352 * cheek + grow)
    y = s * r * ((.305 if s > 0 else .315) * (1 + .02 * cheek) + grow) + .005
    z = .3 + h * ((.292 if h > 0 else .272) + grow)
    return (x, y, z)


def on_head(p, grow=0.0):
    """The point of the head in the direction of p, seen from its middle."""
    d = Vector(p) - Vector((0, 0, .3))
    a = math.atan2(d.y / .31, d.x / .352)
    q = math.hypot(d.x / .352, d.y / .31)
    h = math.sin(math.atan2(d.z / .285, max(q, 1e-6)))
    return Vector(skull(a, h, grow))


@model(False)
def head(m):
    def S(u, v):
        return skull(u * TAU, math.sin((v - .5) * math.pi))
    m.skin(S, (0, 1), (0, 1), 'skin', SKIN, nu=72, nv=56, angle=180, ao=1)
    for s in (-1, 1):
        m.ball((s * .358, -.005, .245), (.034, .036, .056), 'skin', SKIN, 18, rot=(0, s * 10, s * 18))
        m.ball((s * .376, .012, .243), (.016, .018, .032), 'skin', '#eeb9a4', 14, rot=(0, s * 10, s * 24))
    m.tube([(0, 0, -.05), (0, 0, .06)], [.062, .066], 'skin', SKIN, seg=18)
    # A small button of a nose.
    m.ball((0, .31, .213), (.03, .026, .022), 'nose', '#ffe2d6', 24, ao=1)


def lock(m, points, wide, thick=.35, tip=.004, root=.6, grow=.035, seg=12, tone=1.0, lift=None):
    """A lock of hair that lies on the head: broad, flat, and pointed at the end."""
    P = []
    seg *= m.fine
    pts = spline(points, 14 * m.fine)
    n = len(pts) - 1
    for i, p in enumerate(pts):
        t = i / n
        if lift is None:
            q = on_head(p, grow)
        else:
            q = Vector(p)
        P.append(q)
    V, F, uv = [], [], []
    mid = Vector((0, 0, .3))
    for i, p in enumerate(P):
        t = i / n
        along = (P[min(i + 1, n)] - P[max(i - 1, 0)]).normalized()
        out = (p - mid)
        out = (out - along * out.dot(along)).normalized()
        side = along.cross(out)
        w = wide * (root + (1 - root) * math.sin(min(1, t * 2.2) * math.pi / 2)) * (1 - max(0, (t - .45) / .55) ** 1.7) + tip
        for j in range(seg):
            a = TAU * j / seg
            c, s = math.cos(a), math.sin(a)
            ridge = (abs(s) ** .8) * (1 if s > 0 else .7)
            V.append(p + side * c * w + out * (ridge if s > 0 else -ridge) * w * thick)
    for i in range(n):
        for j in range(seg):
            a, b = i * seg + j, i * seg + (j + 1) % seg
            F.append((b, a, a + seg, b + seg))
            uv.append([((j + 1) / seg * wide * 4, i * .03), (j / seg * wide * 4, i * .03), (j / seg * wide * 4, (i + 1) * .03), ((j + 1) / seg * wide * 4, (i + 1) * .03)])
    F.append(tuple(range(seg))); uv.append([(0, 0)] * seg)
    m.add(V, F, 'strands', mix('#d9d4dc', '#ffffff', tone), uv=uv, angle=180)


def cap(m, front=.5, side=.12, back=-.62, grow=.03, bulge=0):
    """The hair on the scalp. Its edge runs over the forehead at front, above the ears at side, and round the neck at back."""
    def edge(a):
        f = math.sin(a)
        t = (f + 1) / 2
        if f > 0:
            return side + (front - side) * min(1, (f / .62)) ** 1.6
        return side + (back - side) * min(1, (-f / .45)) ** 1.3
    def S(u, v):
        a = u * TAU
        e = edge(a)
        h = math.sin(math.asin(max(-.98, e)) + (math.pi / 2 - math.asin(max(-.98, e))) * v)
        g = grow * (.25 + .75 * min(1, v * 5)) + bulge * math.sin(math.pi * min(1, v * 1.2)) + .006 * math.sin(a * 13 + v * 3) * min(1, v * 4) * (1 - v)
        return skull(a, h, g)
    m.skin(S, (0, 1), (0, 1), 'strands', '#ffffff', nu=80, nv=26, angle=180)


def fringe(m, tips, root=(0, .1, .6), wide=.085, grow=.04, spread=.5):
    """Locks over the forehead, from a crown point to each tip (x, z). They lie over each other like tiles."""
    order = sorted(range(len(tips)), key=lambda i: -abs(tips[i][0] - root[0]))
    for k, i in enumerate(order):
        x, z = tips[i]
        r = Vector(root) + Vector((x * spread, 0, 0))
        q = Vector((x * .92, .3, .5))
        lock(m, [tuple(r), tuple((r + q) / 2 + Vector((0, 0, .06))), tuple(q), (x, .3, z)], wide, .42, grow=grow + k * .0025, tone=.75 + .25 * (k % 2))


def around(m, n, z, root_z=.58, wide=.1, a0=math.pi, a1=TAU, grow=.036, wave=.02):
    """Locks down the back and sides, between two angles."""
    for i in range(n):
        a = a0 + (a1 - a0) * (i + .5) / n
        c, s = math.cos(a), math.sin(a)
        e = z + wave * (1 if i % 2 else -1)
        lock(m, [(c * .12, s * .12, root_z), (c * .3, s * .28, .47), (c * .34, s * .31, .3), (c * .33, s * .3, e)], wide, .36, grow=grow + (i % 2) * .005, tone=.72 + .28 * (i % 2))


def hair(style):
    def wrap(f):
        for hat in (False, True):
            def build(m, hat=hat):
                f(m, hat)
                if hat:
                    # Under a hat only what hangs below its brim is left.
                    keep = []
                    for mat, P, N, U, C, A in m.parts:
                        t = P.reshape(-1, 3, 3)
                        ok = np.repeat(t[:, :, 2].min(1) < .47, 3)
                        P = P.copy()
                        over = P[:, 2] > .47
                        P[over, 2] = .47 + (P[over, 2] - .47) * .25
                        P[over, :2] *= .93
                        keep.append((mat, P[ok], N[ok], U[ok], C[ok], None if A is None else A[ok]))
                    m.parts = [k for k in keep if len(k[1])]
            model(False, name=f'hair_{style}' + ('_hat' if hat else ''))(build)
        return f
    return wrap


@hair(0)
def _(m, hat):
    cap(m, .42, .05, -.5)
    around(m, 9, .1, wide=.095, a0=math.pi * .98, a1=TAU + math.pi * .02)
    fringe(m, [(-.27, .33), (-.18, .355), (-.07, .375), (.05, .39), (.16, .4), (.26, .36)], root=(.14, .08, .6), spread=.15)
    if not hat:
        lock(m, [(.1, .05, .6), (.04, .0, .66), (-.07, -.04, .655)], .035, .5, lift=True)


@hair(1)
def _(m, hat):
    cap(m, .4, -.2, -.72, .04, .012)
    around(m, 13, .03, wide=.1, a0=math.pi * .9, a1=TAU + math.pi * .1, grow=.055, wave=.004)
    fringe(m, [(-.25, .37), (-.15, .372), (-.05, .374), (.05, .374), (.15, .372), (.25, .37)], root=(0, .05, .61), wide=.075, spread=.75)


@hair(2)
def _(m, hat):
    cap(m, .44, -.1, -.6, .036)
    for i in range(11):
        a = math.pi * .97 + (math.pi * 1.06) * (i + .5) / 11
        c, s = math.cos(a), math.sin(a)
        o = .02 if i % 2 else 0
        lock(m, [(c * .14, s * .14, .585), (c * .345, s * .33, .45), (c * .385, s * .35, .22), (c * .36, s * .33 - .02, -.02), (c * .33, s * .3 - .03, -.2 - o)], .1, .36, lift=True, tone=.72 + .28 * (i % 2))
    fringe(m, [(-.29, .24), (-.21, .33), (-.11, .385), (.0, .41), (.13, .4), (.24, .34), (.3, .25)], root=(-.1, .08, .6), spread=.2)


@hair(3)
def _(m, hat):
    cap(m, .44, .06, -.55, .03)
    around(m, 9, .2, wide=.09, a0=math.pi * .98, a1=TAU + math.pi * .02, wave=0)
    fringe(m, [(-.28, .28), (-.19, .36), (-.08, .4), (.06, .41), (.18, .38), (.28, .3)], root=(.1, .08, .6), spread=.2)
    if not hat:
        m.ring((0, -.315, .47), .045, .022, 'cloth', '#ff9db0', rot=(62, 0, 0), seg=20)
    for i in range(7):
        a = TAU * i / 7
        c, s = math.cos(a) * .05, math.sin(a) * .05
        lock(m, [(c * .4, -.33, .46 + s * .3), (c * 1.3, -.45, .46 + s), (c * 1.5, -.53, .3 + s), (c, -.5, .1), (c * .3, -.44, -.04)], .062, .6, lift=True, tone=.72 + .28 * (i % 2))


@hair(4)
def _(m, hat):
    cap(m, .4, .02, -.5, .032)
    around(m, 9, .1, wide=.092, a0=math.pi * .98, a1=TAU + math.pi * .02, wave=.006)
    fringe(m, [(-.24, .35), (-.14, .36), (-.045, .365), (.05, .365), (.145, .36), (.245, .35)], root=(0, .06, .61), wide=.075, spread=.7)
    if hat:
        return
    for s in (-1, 1):
        c = Vector((s * .22, -.04, .64))
        for i in range(9):
            a = TAU * i / 9
            d = Vector((math.cos(a), math.sin(a) * .9, 0))
            lock(m, [tuple(c + Vector((0, 0, .1))), tuple(c + d * .085 + Vector((0, 0, .075))), tuple(c + d * .115), tuple(c + d * .07 - Vector((0, 0, .075)))], .05, .5, lift=True, tone=.72 + .28 * (i % 2))
        m.ball(tuple(c), (.1, .1, .1), 'strands', '#ffffff', 16)
        m.ring(tuple(c - Vector((s * .02, 0, .075))), .07, .018, 'cloth', '#ff8f7a', rot=(0, s * 18, 0), seg=20)


@hair(5)
def _(m, hat):
    cap(m, .44, .1, -.45, .03)
    r = random.Random(4)
    mid = Vector((0, 0, .3))
    crown = Vector((.12, -.2, 1)).normalized()
    for i in range(46):
        h = .97 - (i + .5) / 46 * 1.2
        a = i * 2.39996 + .4
        w = math.sqrt(max(0, 1 - h * h))
        d = Vector((math.cos(a) * w, math.sin(a) * w, h))
        if d.y > .35 and h < .55:
            continue
        away = d - crown
        away = (away - d * away.dot(d)).normalized()
        swirl = d.cross(away) * r.uniform(-.45, .45)
        go = (away + swirl).normalized()
        P = [on_head(mid + (d + go * q).normalized() * .4, g) for q, g in ((-.12, .012), (.12, .05), (.32, .065), (.5, .1 + r.uniform(0, .035)))]
        lock(m, [tuple(p) for p in P], .078, .42, lift=True, tone=.74 + .26 * (i % 3) / 2, root=.75)
    fringe(m, [(-.27, .32), (-.17, .37), (-.05, .36), (.07, .39), (.18, .37), (.27, .33)], root=(-.05, .08, .6), spread=.5, wide=.07)


@hair(6)
def _(m, hat):
    cap(m, .42, .0, -.6, .04)
    r = random.Random(6)
    for i in range(96):
        h = 1 - (i + .5) / 96 * 1.62
        a = i * 2.39996
        s = math.sqrt(max(0, 1 - h * h))
        d = (math.cos(a) * s, math.sin(a) * s, h)
        if d[1] > .25 and h < .42 or d[1] > -.05 and h < -.05:
            continue
        p = on_head((d[0] * .3, d[1] * .3, .3 + h * .3), .055)
        q = .056 + r.uniform(0, .014)
        m.ball(tuple(p), (q * 1.12, q * 1.12, q), 'strands', mix('#ded9e1', '#ffffff', r.random()), 16)


@hair(7)
def _(m, hat):
    cap(m, .5, .16, -.5, .018)
    around(m, 11, .13, wide=.075, a0=math.pi * 1.0, a1=TAU, grow=.022, wave=.0)
    for i in range(6):
        t = i / 5
        lock(m, [(.2 - .03 * t, -.02 + .1 * t, .56), (.08 - .06 * t, .12 + .09 * t, .57 - .02 * t), (-.1 - .02 * t, .2 + .06 * t, .53 - .04 * t), (-.27 + .06 * t, .2 + .08 * t, .43 - .015 * t)], .072, .4, grow=.034 + i * .003, tone=.75 + .25 * (i % 2))
    for x, z in ((.2, .43), (.26, .39)):
        lock(m, [(.17, .02, .59), (.21, .16, .54), (x, .24, z)], .06, .4, grow=.034, tone=.8)


# Clothes. The trunk is wider at the hem than at the shoulders.

def trunk(m, mat, color, grow=0, hem=-.02, flare=0, nv=26, folds=0):
    rows = [(hem, .150 + flare, .120 + flare), (.05, .150 + flare * .6, .124 + flare * .5), (.13, .138 + flare * .15, .113), (.21, .121, .096), (.275, .108, .082), (.315, .078, .066), (.34, .056, .052)]
    s = spline(rows, 40)
    def S(u, v):
        z = hem + (.34 - hem) * v
        w = np.interp(z, s[:, 0], s[:, 1]) + grow * (1 if v < .9 else .4)
        d = np.interp(z, s[:, 0], s[:, 2]) + grow * (1 if v < .9 else .4)
        a = u * TAU
        c, q = math.cos(a), math.sin(a)
        e = 1 + folds * math.sin(a * 11) * (1 - v) ** 1.5
        belly = .012 * math.exp(-((z - .08) / .08) ** 2) * max(0, q)
        return (math.copysign(abs(c) ** .9, c) * w * e, math.copysign(abs(q) ** .9, q) * d * e + belly, z)
    m.skin(S, (0, 1), (0, 1), mat, color, nu=56, nv=nv, angle=180)
    m.skin(lambda u, v: tuple(np.array(S(u, 0)) * np.array([1 - v * .98, 1 - v * .98, 1]) + np.array([0, 0, .02 * v])), (0, 1), (1, 0), mat, mix(color, '#8f86a0', .5), nu=40, nv=3, angle=180)
    return S


def shoulders(m, mat, color, grow=0):
    for s in (-1, 1):
        m.ball((s * .102, 0, .262), (.056 + grow, .056 + grow, .054 + grow), mat, color, 24, ao=1)


@model(False)
def torso_tee(m):
    trunk(m, 'top', '#ffffff')
    shoulders(m, 'top', '#ffffff')
    m.ring((0, .002, .327), .068, .013, 'top', '#dcdce6', scale=(1, .92, 1))
    m.ring((0, 0, -.012), .149, .008, 'top', '#e4e4ec', scale=(1, .81, 1), seg=40)


@model(False)
def torso_sweater(m):
    trunk(m, 'top', '#ffffff', .01)
    shoulders(m, 'top', '#ffffff', .006)
    for k in range(2):
        m.ring((0, .002, .325 + k * .022), .073 - k * .003, .017, 'top', '#e6e6ee', scale=(1, .92, 1))
    n = 40
    for i in range(n):
        a = TAU * i / n
        m.tube([(math.cos(a) * .158, math.sin(a) * .128, -.03), (math.cos(a) * .161, math.sin(a) * .131, .012)], .0125, 'top', '#e2e2ea', seg=6)


@model(False)
def torso_overalls(m):
    trunk(m, 'top', '#ffffff')
    shoulders(m, 'top', '#ffffff')
    m.ring((0, .002, .327), .068, .013, 'top', '#dcdce6', scale=(1, .92, 1))
    rows = [(-.04, .158, .131), (.04, .159, .136), (.1, .152, .128)]
    s = spline(rows, 12)
    def S(u, v):
        z = -.04 + .14 * v
        a = u * TAU
        return (math.copysign(abs(math.cos(a)) ** .9, math.cos(a)) * np.interp(z, s[:, 0], s[:, 1]), math.copysign(abs(math.sin(a)) ** .9, math.sin(a)) * np.interp(z, s[:, 0], s[:, 2]) + .014 * max(0, math.sin(a)), z)
    m.skin(S, (0, 1), (0, 1), 'bottom', '#ffffff', nu=48, nv=8, angle=180)
    m.ring((0, .006, .1), .152, .009, 'bottom', '#dfdfe8', scale=(1, .9, 1), seg=40)
    m.box((0, .118, .165), (.082, .012, .07), 'bottom', '#ffffff', .011, 3, rot=(11, 0, 0))
    m.box((0, .131, .155), (.045, .006, .034), 'bottom', '#e4e4ec', .005, 2, rot=(11, 0, 0))
    for q in (-1, 1):
        m.tube([(q * .066, .108, .225), (q * .075, .088, .29), (q * .074, .03, .333), (q * .064, -.05, .31), (q * .03, -.105, .2), (q * .012, -.128, .1)], .016, 'bottom', '#ffffff', seg=8, flat=.45, steps=30)
        m.drum((q * .066, .121, .222), .014, .006, 'metal', '#f4c451', .002, seg=14, rot=(-79, 0, 0))


@model(False)
def torso_dress(m):
    trunk(m, 'top', '#ffffff', 0, -.13, .075, 30, .05)
    shoulders(m, 'top', '#ffffff')
    m.ring((0, .004, .126), .15, .012, 'cloth', '#fff6ea', scale=(1, .82, 1), seg=40)
    m.ring((0, .002, .325), .07, .016, 'cloth', '#fffaf2', scale=(1, .92, 1))
    m.ball((0, .082, .305), .014, 'metal', '#f4c451', 10)


@model(False)
def torso_suit(m):
    trunk(m, 'top', '#ffffff', .012, -.05)
    shoulders(m, 'top', '#ffffff', .008)
    m.plate([(-.05, .16), (0, 0), (.05, .16), (.03, .185), (-.03, .185)], .014, 'cloth', '#fffaf4', .003, at=(0, .112, .14), rot=(17, 0, 180))
    m.ring((0, .002, .327), .068, .014, 'cloth', '#fffaf4', scale=(1, .92, 1))
    m.plate([(-.012, .13), (-.018, .02), (0, 0), (.018, .02), (.012, .13)], .008, 'cloth', '#d1493f', .002, at=(0, .125, .155), rot=(17, 0, 180))
    m.ball((0, .1, .3), (.018, .013, .016), 'cloth', '#d1493f', 12)
    for q in (-1, 1):
        m.plate([(0, 0), (.03, .1), (.06, .125), (.045, .185), (.07, .19), (.075, .1)][::1], .014, 'top', '#e2e2ec', .004, at=(q * .004, .118, .128), rot=(17, 0, 180), scale=(-q, 1, 1))
    for z in (.1, .05):
        m.drum((0, .152, z), .011, .006, 'metal', '#f4c451', .002, seg=12, rot=(-90, 0, 0))
    m.box((-.075, .108, .2), (.024, .004, .008), 'cloth', '#fffaf4', .003, 1, rot=(14, 0, 25))


def sleeve(m, end, r0, r1, mat='top'):
    m.tube([(0, 0, 0), (0, 0, end * .5), (0, 0, end)], [r0, (r0 + r1) / 2 + .002, r1], mat, '#ffffff', seg=20, ao=1)


@model(False)
def arm_upper(m):
    sleeve(m, -.12, .047, .05)


def hand(m):
    m.ball((0, .002, -.142), (.036, .04, .043), 'skin', SKIN, 22, ao=1)
    m.tube([(0, .018, -.118), (0, .04, -.135), (0, .046, -.15)], [.018, .016, .013], 'skin', SKIN, seg=12, ao=1)


@model(False)
def arm_lower_bare(m):
    m.tube([(0, 0, .01), (0, 0, -.06), (0, 0, -.12)], [.038, .034, .031], 'skin', SKIN, seg=18, ao=1)
    hand(m)


@model(False)
def arm_lower_long(m):
    m.tube([(0, 0, 0), (0, 0, -.05), (0, 0, -.095)], [.049, .047, .047], 'top', '#ffffff', seg=20, ao=1)
    m.ring((0, 0, -.1), .036, .015, 'top', '#e0e0ea', seg=20)
    m.tube([(0, 0, -.09), (0, 0, -.12)], .03, 'skin', SKIN, seg=14)
    hand(m)


@model(False)
def leg_upper(m):
    m.tube([(0, 0, .015), (0, 0, -.06), (0, 0, -.135)], [.066, .066, .062], 'bottom', '#ffffff', seg=22, ao=1)


def shoe(m):
    sole = spline([(-.045, -.055), (.0, -.075), (.045, -.055), (.056, .02), (.05, .09), (.0, .122), (-.05, .09), (-.056, .02), (-.045, -.055)], 40)[:-1][:, :2]
    m.plate(sole, .026, 'matte', '#fffaf0', .008, at=(0, .012, -.182), rot=(-90, 0, 0), angle=70)
    def S(u, v):
        a = u * TAU
        q = sole[int(u * 40) % 40]
        k = math.cos(v * math.pi / 2) ** .55
        front = max(0, q[1]) / .12
        return (q[0] * .97 * k, (q[1] * .97 + .012) * k + (1 - k) * -.02, -.172 + math.sin(v * math.pi / 2) * (.088 - .03 * front))
    m.skin(S, (0, 1), (0, 1), 'shoe', '#ffffff', nu=40, nv=12, angle=180)
    m.ring((0, -.018, -.098), .046, .014, 'shoe', '#e6e6ee', seg=20)
    for y, z in ((.045, -.112), (.066, -.122)):
        m.tube([(-.026, y - .006, z - .004), (0, y, z + .002), (.026, y - .006, z - .004)], .005, 'cloth', '#ffffff', seg=6)


@model(False)
def leg_lower_long(m):
    m.tube([(0, 0, .005), (0, 0, -.05), (0, 0, -.1)], [.062, .061, .061], 'bottom', '#ffffff', seg=22, ao=1)
    m.ring((0, 0, -.104), .05, .012, 'bottom', '#e2e2ea', seg=22)
    shoe(m)


@model(False)
def leg_lower_bare(m):
    m.tube([(0, 0, .02), (0, 0, -.04), (0, 0, -.11)], [.046, .042, .037], 'skin', SKIN, seg=16)
    m.tube([(0, 0, -.065), (0, 0, -.12)], .043, 'cloth', '#fffaf0', seg=16)
    m.ring((0, 0, -.062), .038, .009, 'cloth', '#fff3e4', seg=18)
    shoe(m)


@model(False)
def moustache(m):
    for s in (-1, 1):
        lock(m, [(s * .004, .318, .178), (s * .05, .322, .172), (s * .1, .3, .162), (s * .128, .285, .178)], .026, .6, lift=True, root=.9)


@model(False)
def glasses(m):
    c = '#c9973f'
    for s in (-1, 1):
        m.ring((s * .118, .322, .27), .068, .007, 'metal', c, rot=(90, 0, s * -20), seg=30)
        m.tube([(s * .18, .298, .285), (s * .3, .2, .29), (s * .365, .02, .275)], .006, 'metal', c, seg=6)
    m.tube([(-.054, .338, .28), (0, .345, .292), (.054, .338, .28)], .006, 'metal', c, seg=6)


@model(False)
def bowler(m):
    c = '#3e3d55'
    m.lathe(spline([(.27, .5), (.36, .478), (.405, .5), (.41, .512), (.36, .5), (.285, .512), (.282, .6), (.262, .7), (.17, .772), (.001, .79)], 50), 'cloth', c, 44, at=(0, -.015, 0), scale=(1, .96, 1), angle=180)
    m.lathe([(.41, .505), (.33, .485), (.1, .5)][::-1], 'cloth', c, 44, at=(0, -.015, 0), scale=(1, .96, 1), angle=180)
    m.lathe([(.288, .512), (.293, .52), (.29, .572), (.284, .578)], 'cloth', '#c4433a', 44, at=(0, -.015, 0), scale=(1, .96, 1), angle=90)


@model(False)
def driver_cap(m):
    c = '#2c304a'
    m.lathe(spline([(.335, .44), (.372, .47), (.366, .52), (.378, .565), (.4, .6), (.39, .632), (.26, .665), (.001, .672)], 40), 'cloth', c, 44, at=(0, -.02, 0), scale=(1, .95, 1), rot=(5, 0, 0), angle=180)
    m.lathe([(.372, .462), (.379, .47), (.374, .512), (.368, .52)], 'cloth', '#d8a64c', 44, at=(0, -.02, 0), scale=(1, .95, 1), rot=(5, 0, 0), angle=90)
    def S(u, v):
        a = math.pi * (.16 + .68 * u)
        r = .355 + .13 * v * math.sin(math.pi * u) ** .5
        return (math.cos(a) * r * 1.03, math.sin(a) * r - .015, .485 - v * .055 * math.sin(math.pi * u) ** .5)
    m.skin(S, (0, 1), (0, 1), 'gloss', '#20212c', nu=26, nv=6, angle=180)
    m.skin(S, (0, 1), (1, 0), 'gloss', '#20212c', nu=26, nv=6, angle=180, out=.01)
    m.plate([(math.cos(math.pi / 2 + i * math.pi / 5) * (.045 if i % 2 == 0 else .022), math.sin(math.pi / 2 + i * math.pi / 5) * (.045 if i % 2 == 0 else .022)) for i in range(10)], .012, 'chrome', '#f4c451', .003, at=(0, .375, .55), rot=(-20, 0, 0))


@model(False)
def pilot_cap(m):
    c = '#9a5f3a'
    def S(u, v):
        a = u * TAU
        f = math.sin(a)
        e = -.5 if f < 0 else -.5 + 1.0 * min(1, f / .55) ** 1.5
        h = math.sin(math.asin(e) + (math.pi / 2 - math.asin(e)) * v)
        return skull(a, h, .048)
    m.skin(S, (0, 1), (0, 1), 'cloth', c, nu=72, nv=26, angle=180)
    m.skin(S, (0, 1), (0, .1), 'cloth', '#f3dfc0', nu=72, nv=3, angle=180, out=.004)
    rim = [Vector(S(i / 72, 0)) for i in range(73)]
    m.tube([tuple(p) for p in rim[::2]], .02, 'cloth', '#f3dfc0', seg=8, steps=72)
    for s in (-1, 1):
        m.ball((s * .375, -.0, .17), (.03, .075, .11), 'cloth', c, 16)
        p = Vector((s * .11, .27, .535))
        with m.at(tuple(p), (-52, 0, -s * 16)):
            m.lathe(soft([(.055, 0), (.088, 0), (.082, .04), (.066, .045), (.055, .03)], .008), 'metal', '#d8a64c', 24)
            m.lathe([(.066, .03), (.04, .042), (0, .046)], 'glass', '#a9dcec', 22, angle=180)
    m.tube([(-.2, .23, .5), (-.32, .06, .47), (-.33, -.12, .46), (-.2, -.3, .45), (0, -.36, .445), (.2, -.3, .45), (.33, -.12, .46), (.32, .06, .47), (.2, .23, .5)], .02, 'cloth', '#5b3b2c', seg=8, flat=1.4, steps=50)
    m.tube([(-.04, .3, .54), (.04, .3, .54)], .012, 'metal', '#d8a64c', seg=8)


@model(False)
def scarf(m):
    for k in range(2):
        m.ring((0, .006, .31 + k * .034), .092 - k * .006, .031, 'stripes', '#ee6f45', rot=(k * 6 - 3, k * 5, 0), seg=30)
    m.box((.07, .125, .2), (.036, .014, .095), 'stripes', '#ee6f45', .012, 3, rot=(14, -8, -16))
    for i in range(6):
        m.tube([(.05 + i * .01, .148, .11), (.05 + i * .011, .152, .08)], .005, 'cloth', '#fff0dc', seg=5)
    m.ball((.05, .1, .305), (.034, .03, .034), 'stripes', '#ee6f45', 14)


@model(False)
def letter(m):
    m.box((0, 0, 0), (.12, .003, .15), 'matte', '#fff6df', .002, 1)
    for i in range(6):
        m.box((-.03 if i == 5 else 0, -.004, .1 - i * .036), (.05 if i == 5 else .085, .001, .004), 'matte', '#a9907a', .001, 1)
    m.drum((.07, -.003, -.11), .018, .004, 'gloss', '#c8372f', .001, seg=14, rot=(90, 0, 0))
