"""Trees, stones, flowers and what is picked up on the island."""
from kit import *


def crown(m, balls, low, mid, high, card_size=.74, per=30, seed=1):
    """Lush billowing painterly leaf-cluster clouds around a dark dappled heart.
    Each lobe is (x, y, z, radius). Smooth spherical crown normals make the whole tree light like a painted cloud.
    """
    r = random.Random(seed)
    top = max(b[2] + b[3] for b in balls)
    bottom = min(b[2] - b[3] for b in balls)
    span = max(top - bottom, .01)
    cx = sum(b[0] for b in balls) / len(balls)
    cy = sum(b[1] for b in balls) / len(balls)
    cz = sum(b[2] for b in balls) / len(balls)
    center = Vector((cx, cy, cz))

    for x, y, z, q in balls:
        # Soft shaded dappled leaf-core prevents any bald gaps inside the canopy.
        m.ball((x, y, z), (q * .84, q * .84, q * .76), 'leafcore', mix(low, '#143828', .32), seg=12, ao=.56)
        n = max(12, int(per * (q / .62) ** 2))
        for i in range(n):
            # Distribute puffs richly across the upper and outer canopy (skipping hidden deep bottom).
            h = 1 - (i + .5) / n * 1.48
            a = i * 2.39996 + seed * 1.7 + r.uniform(-.22, .22)
            s = math.sqrt(max(0, 1 - h * h))
            d = Vector((math.cos(a) * s, math.sin(a) * s, h))
            p = Vector((x, y, z)) + Vector((d.x * q, d.y * q, d.z * q * .86)) * r.uniform(.86, 1.03)
            # Skip cards deeply buried inside another lobe so clusters stay crisp and clean.
            if any((p - Vector(b[:3])).length < b[3] * .72 for b in balls if b[:3] != (x, y, z)):
                continue

            # Smooth blended spherical normal (lobe outward + whole-crown outward + soft upward skylight).
            whole = (p - center)
            whole = whole.normalized() if whole.length > .05 else Vector((0, 0, 1))
            smooth_n = (d * .52 + whole * .48 + Vector((0, 0, .38))).normalized()

            # Slight organic tilt on the card plane itself so overlapping clusters create lush 3D depth.
            card_n = (d * .72 + whole * .28 + Vector((r.uniform(-.22, .22), r.uniform(-.22, .22), .22))).normalized()
            t = max(0, min(1, (p.z - bottom) / span))
            # Sunlit upper-left puffs glow warmer golden-green; shaded underside stays deep lush forest emerald.
            sun_bias = max(-.15, min(.22, (-d.x * .12 - d.y * .08 + d.z * .26)))
            tone = max(0, min(1, t * .76 + sun_bias + r.uniform(-.12, .12)))
            col = mix(low, mid, tone * 2) if tone < .5 else mix(mid, high, (tone - .5) * 2)
            sz = card_size * (q / .65) ** .45 * r.uniform(.84, 1.18)
            ao = min(1, .50 + .34 * t + .22 * max(0, smooth_n.z))
            m.card(p, card_n, sz, 'canopy', col, spin=r.uniform(0, TAU), dome=.20, normals=tuple(smooth_n), ao=ao, aspect=r.uniform(.88, 1.12))


def trunk(m, points, radii, color, roots=5, seed=1):
    r = random.Random(seed)
    m.tube(points, radii, 'bark', color, seg=14, flat=1)
    b, w = points[0], radii[0]
    for i in range(roots):
        a = TAU * i / roots + r.uniform(-.25, .25)
        c, s = math.cos(a), math.sin(a)
        m.tube([(b[0] + c * w * .35, b[1] + s * w * .35, .36), (b[0] + c * w * .95, b[1] + s * w * .95, .1), (b[0] + c * w * 2.05, b[1] + s * w * 2.05, -.03)], [w * .52, w * .46, w * .16], 'bark', color, seg=8)


def oak(name, seed, low, mid, high, balls, bark='#e8d2be'):
    @model(name=name)
    def _(m):
        trunk(m, [(0, 0, -.05), (.02, 0, .52), (.04, .01, 1.05), (.02, 0, 1.82)], [.22, .165, .145, .105], bark, 5, seed)
        m.tube([(.02, 0, 1.05), (-.22, -.05, 1.42), (-.52, -.06, 1.8)], [.095, .078, .052], 'bark', bark, seg=8)
        m.tube([(.03, 0, 1.1), (.25, .07, 1.46), (.56, .06, 1.82)], [.095, .078, .052], 'bark', bark, seg=8)
        crown(m, balls, low, mid, high, card_size=.84, per=28, seed=seed)


# Lush generous billowing canopies in rich storybook forest, emerald, and warm sunlit olive greens.
oak('oak_a', 3, '#2b6134', '#4e8836', '#92b949',
    [(0, 0, 2.48, .92), (-.76, -.10, 2.02, .72), (.76, -.04, 2.04, .72), (.06, -.56, 1.98, .66), (.08, .54, 2.12, .66), (-.18, .08, 2.96, .62), (.26, -.06, 2.90, .58)])
oak('oak_b', 8, '#23583c', '#3e7f47', '#7db04e',
    [(0, 0, 2.52, .90), (-.68, -.20, 2.00, .70), (.68, .14, 2.02, .68), (.14, -.56, 2.06, .62), (-.12, .50, 2.18, .64), (-.14, .06, 3.10, .62), (.20, -.08, 3.04, .56)])
oak('oak_c', 13, '#34682f', '#609236', '#a8c44c',
    [(0, 0, 2.34, .94), (-.82, .06, 2.10, .70), (.80, -.10, 2.14, .70), (0, -.58, 1.98, .64), (.24, .52, 2.22, .66), (.34, 0, 2.88, .62), (-.36, .04, 2.80, .58)])


def pine(name, seed, height, tiers, radius):
    """Soft, lush, painterly storybook conifer with overlapping feathery pine-bough clusters seamlessly tapering to the crown."""
    @model(name=name)
    def _(m):
        r = random.Random(seed)
        trunk(m, [(0, 0, -.05), (0, 0, .52), (0, 0, height * .76)], [.18, .135, .055], '#cfa98b', 5, seed)
        for l in range(tiers):
            t = l / (tiers - 1)
            z = .86 + (height - 1.15) * t ** .94
            q = radius * (1 - t) ** .78 * .82 + radius * .18
            # Deep lush conifer inner heart so there are no empty gaps between tiers.
            m.lathe([(q * .72, z - q * .08), (q * .52, z + q * .34), (.03, z + q * .84)], 'leafcore', mix('#1c4a38', '#2f6a47', t), 14, angle=180, ao=.58)
            n = max(6, round(12 - t * 5))
            for ring, (reach, lift, tone) in enumerate([(1.0, 0, 0), (.76, .16, .24)]):
                for i in range(n):
                    a = TAU * (i + ring * .5 + l * .37) / n + r.uniform(-.09, .09)
                    d = Vector((math.cos(a), math.sin(a), 0))
                    p = d * q * .18 + Vector((0, 0, z + q * (.44 + lift)))
                    along = (d + Vector((0, 0, -.24 + t * .18))).normalized()
                    c_t = min(1, max(0, t * .65 + tone + (-d.x * .1 + r.uniform(-.06, .14))))
                    col = mix('#235a41', '#47864f', c_t * 1.4) if c_t < .65 else mix('#47864f', '#82b158', (c_t - .65) / .35)
                    # Curved painterly bough card using the soft alpha-clipped 'pine' texture.
                    m.leaf(p, along, (0, 0, 1), q * reach * r.uniform(.96, 1.16), q * .86 + .16, 'pine', col, bend=.34, cup=-.16, n=4,
                           shape=lambda s: 1.0,
                           normals=tuple((d * .60 + Vector((0, 0, .80))).normalized()),
                           ao=[min(1, .56 + .44 * (k // 3) / 4 + ring * .08) for k in range(15)])
        # Seamless downward-draped top spire tier that closes the pine crown into a soft storybook peak.
        peak_z = .86 + (height - 1.15)
        m.lathe([(.18, peak_z + .08), (.09, peak_z + .34), (.008, peak_z + .52)], 'leafcore', '#38764a', 12, angle=180, ao=.85)
        for i in range(6):
            a = TAU * i / 6 + seed
            d = Vector((math.cos(a), math.sin(a), 0))
            m.leaf(Vector((0, 0, peak_z + .48)), (d * .52 + Vector((0, 0, -.85))).normalized(), d, .46, .26, 'pine',
                   mix('#4a8a4f', '#88b65a', .45 + (i % 2) * .35), bend=-.06, cup=-.10, n=3,
                   shape=lambda s: 1.0, normals=tuple((d * .45 + Vector((0, 0, .9))).normalized()), ao=.94)


pine('pine_a', 2, 3.8, 7, 1.12)
pine('pine_b', 6, 3.1, 6, 1.02)


def palm(name, seed, top):
    @model(name=name)
    def _(m):
        r = random.Random(seed)
        x, y, h = top
        n = 15
        for i in range(n):
            t = i / n
            p, q = Vector((x * t * t, y * t * t, h * t)), Vector((x * (t + 1 / n) ** 2, y * (t + 1 / n) ** 2, h * (t + 1 / n)))
            w = .15 - t * .055 + (.05 if i == 0 else 0)
            m.tube([tuple(p), tuple(q + (q - p) * .25)], [w * .9, w * 1.12], 'bark', '#e2c5a2' if i % 2 else '#cba983', seg=12, round_=False)
        c = Vector((x, y, h + .06))
        m.ball(tuple(c), .13, 'bark', '#a38059', 12)
        for i in range(11):
            a = TAU * i / 11 + seed
            d = Vector((math.cos(a), math.sin(a), 0))
            side = Vector((-d.y, d.x, 0))
            lift = r.uniform(.3, .75)
            rib = [c + d * (1.45 * s) + Vector((0, 0, lift * math.sin(s * 2.0) - s * s * .95)) for s in [k / 10 for k in range(11)]]
            m.tube([tuple(p) for p in rib[::2]], [.03, .026, .02, .015, .01, .005], 'plant', '#5f9a44', seg=6, steps=10)
            for k in range(1, 11):
                s = k / 10
                along = (rib[k] - rib[k - 1]).normalized()
                w = .42 * math.sin(math.pi * min(1, s * .8 + .16)) ** .7
                for e in (-1, 1):
                    for half in (0, .5):
                        p = rib[k - 1].lerp(rib[k], half)
                        m.leaf(p, (side * e + along * .75 - Vector((0, 0, .25))).normalized(), (0, 0, 1), w + .08, .1, 'needles', mix('#2f7842', '#86ba4c', s * .7 + r.uniform(0, .3)), bend=.35, cup=.1, n=3,
                               normals=tuple((Vector((0, 0, 1)) + side * e * .3).normalized()), ao=.58 + s * .42)
        for i in range(4):
            a = TAU * i / 4 + 1
            m.ball((x + math.cos(a) * .15, y + math.sin(a) * .15, h - .03), (.105, .105, .115), 'paint', '#7a4b2c', 14)


palm('palm_a', 3, (.4, .1, 2.6))
palm('palm_b', 7, (-.34, -.15, 2.25))


@model()
def stump(m):
    m.lathe(spline([(.27, -.03), (.215, .05), (.185, .14), (.182, .27)], 12), 'bark', '#e2ccb4', 26, angle=180, wave=lambda a, t: 1 + .07 * math.sin(a * 5) * (1 - t))
    m.lathe([(.184, .262), (.186, .285), (.176, .297), (0, .299)], 'rings', '#f5e2c2', 26)
    for i in range(5):
        a = TAU * i / 5 + .3
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * .15, s * .15, .085), (c * .28, s * .28, .035), (c * .4, s * .4, -.03)], [.07, .05, .02], 'bark', '#e2ccb4', seg=9)


for n, s, size, col in [('rock_a', 11, (.44, .38, .34), '#bdb6a8'), ('rock_b', 23, (.54, .47, .46), '#afa89d'), ('rock_c', 37, (.36, .42, .27), '#cac0b0'), ('boulder', 53, (.88, .78, .8), '#a6a098')]:
    def build(m, s=s, size=size, col=col):
        m.rock((0, 0, size[2] * .62), size, 'stone', col, s, 13, 4 if size[0] > .5 else 3)
        r = random.Random(s)
        m.rock((size[0] * .85, -size[1] * .45, size[2] * .14), tuple(q * .26 for q in size), 'stone', mix(col, '#ede2cc', .22), s + 1, 9, 2)
        m.rock((-size[0] * .8, size[1] * .5, size[2] * .12), tuple(q * .2 for q in size), 'stone', col, s + 2, 9, 2)
        # Lush meadow blades nestled closely around the base of every stone.
        for i in range(18):
            a = r.uniform(0, TAU)
            p = (math.cos(a) * size[0] * .92, math.sin(a) * size[1] * .92, -.02)
            m.leaf(p, (math.cos(a) * .55, math.sin(a) * .55, 1), (math.cos(a), math.sin(a), .2), r.uniform(.14, .24), .045, 'plant', r.choice(['#467c2c', '#639436', '#7ba63e']), bend=.45, n=3, normals=(0, 0, 1))
    model(name=n)(build)


@model()
def bush_a(m):
    crown(m, [(-.24, 0, .30, .36), (.26, -.06, .27, .33), (.04, .16, .34, .34)], '#1f542f', '#428132', '#86b442', card_size=.52, per=24, seed=5)


@model()
def bush_b(m):
    crown(m, [(0, 0, .35, .42), (-.28, .05, .25, .28), (.29, -.05, .24, .27)], '#194d38', '#337444', '#72a84b', card_size=.50, per=24, seed=9)
    for i in range(16):
        a = i * 2.4
        z = m.r.uniform(.08, .84)
        s = math.sqrt(1 - z * z)
        p = (math.cos(a) * s * .46, math.sin(a) * s * .46, .35 + z * .40)
        m.ball(p, .042, 'paint', '#de4838' if i % 3 else '#f48646', 10)


@model()
def flower_a(m):
    """Lush cluster of crisp white meadow daisies rising from dark green leaves."""
    for i in range(10):
        a = i * 2.39996
        m.leaf((math.cos(a) * .04, math.sin(a) * .04, .0), (math.cos(a) * .9, math.sin(a) * .9, .65), (0, 0, 1), m.r.uniform(.16, .25), .075, 'leaves', mix('#285b28', '#4a8532', m.r.random()), bend=.48, cup=.16, n=4, normals=(0, 0, 1))
    for f in range(8):
        a = f * 2.39996 + .3
        rad = .04 + (f / 7) * .20
        h = .16 + m.r.uniform(0, .14) + (.04 if f < 3 else 0)
        p = Vector((math.cos(a) * rad, math.sin(a) * rad, h))
        m.tube([(p.x * .35, p.y * .35, 0), (p.x * .72, p.y * .72, h * .6), tuple(p)], [.01, .009, .007], 'plant', '#3f7630', seg=5)
        sz = m.r.uniform(.85, 1.15)
        for k in range(7):
            b = TAU * k / 7 + f
            m.leaf(p, (math.cos(b), math.sin(b), .28), (0, 0, 1), .068 * sz, .038 * sz, 'petal', '#fffdf5' if k % 2 else '#f5ecd8', bend=.18, cup=.14, n=3, normals=(0, 0, 1))
        m.ball((p.x, p.y, p.z + .012), (.022 * sz, .022 * sz, .016 * sz), 'matte', '#eda426', 8)


@model()
def flower_b(m):
    """Cheerful warm marigold-orange and golden buttercup wildflower cluster."""
    for i in range(9):
        a = i * 2.39996 + .5
        m.leaf((math.cos(a) * .04, math.sin(a) * .04, .0), (math.cos(a) * .85, math.sin(a) * .85, .72), (0, 0, 1), m.r.uniform(.15, .24), .068, 'leaves', mix('#2b6027', '#4e8a33', m.r.random()), bend=.46, cup=.16, n=4, normals=(0, 0, 1))
    tones = (('#f7a232', '#e07028', '#ffe47a'), ('#ffc244', '#f2902a', '#fff0a4'), ('#ee7b32', '#cf5626', '#ffd260'))
    for f in range(8):
        a = f * 2.39996 + .9
        rad = .035 + (f / 7) * .21
        h = .15 + m.r.uniform(0, .15)
        p = Vector((math.cos(a) * rad, math.sin(a) * rad, h))
        m.tube([(p.x * .35, p.y * .35, 0), (p.x * .72, p.y * .72, h * .6), tuple(p)], [.01, .009, .007], 'plant', '#3f7630', seg=5)
        pet, tip, heart = tones[f % 3]
        sz = m.r.uniform(.85, 1.18)
        for k in range(6):
            b = TAU * k / 6 + f
            m.leaf(p, (math.cos(b), math.sin(b), .42), (0, 0, 1), .066 * sz, .048 * sz, 'petal', pet if k % 2 else tip, bend=.16, cup=.2, n=3, normals=(0, 0, 1))
        m.ball((p.x, p.y, p.z + .013), (.02 * sz, .02 * sz, .016 * sz), 'matte', heart, 8)


@model()
def flower_c(m):
    """Tall lavender and periwinkle lupine flower spikes rising from dark green leaves."""
    for i in range(8):
        a = i * 2.39996
        m.leaf((math.cos(a) * .04, math.sin(a) * .04, .0), (math.cos(a) * .9, math.sin(a) * .9, .62), (0, 0, 1), m.r.uniform(.18, .28), .078, 'leaves', mix('#24562a', '#447c32', m.r.random()), bend=.46, cup=.18, n=3, normals=(0, 0, 1))
    for s in range(5):
        a = s * 2.39996 + .2
        rad = .03 + (s / 4) * .16
        h = .34 + (s % 3) * .08
        tx, ty = math.cos(a) * (rad + .05), math.sin(a) * (rad + .05)
        m.tube([(math.cos(a) * rad * .4, math.sin(a) * rad * .4, 0), (tx * .7, ty * .7, h * .55), (tx, ty, h)], [.012, .01, .006], 'plant', '#3c7233', seg=5)
        for tier in range(5):
            t = tier / 4
            z = h * (.44 + t * .54)
            bx = tx * (.55 + t * .45)
            by = ty * (.55 + t * .45)
            sz = (1 - t * .48) * .062
            col = mix('#6f5ec0', '#b8a8f6', t)
            for k in range(3):
                b = TAU * k / 3 + tier * 1.1 + s
                m.leaf((bx, by, z), (math.cos(b), math.sin(b), .45 + t * .3), (0, 0, 1), sz, sz * .82, 'petal', col, bend=.2, cup=.28, n=2, normals=(math.cos(b) * .4, math.sin(b) * .4, .9), ao=.8 + t * .2)
        m.ball((tx, ty, h + .018), (.03, .03, .04), 'petal', '#c4b6fb', 6, ao=1)


@model()
def tuft(m):
    """Lush dark-emerald broad-leaf foliage clump that adds rich botanical contrast inside the grass carpet."""
    for ring, (count, length, wide, lift) in enumerate(((7, .26, .095, .65), (5, .22, .085, 1.35))):
        for i in range(count):
            a = TAU * (i + ring * .5) / count + m.r.uniform(-.2, .2)
            d = Vector((math.cos(a), math.sin(a), lift)).normalized()
            col = mix('#225225', '#4c8432', ring * .4 + m.r.uniform(0, .35))
            m.leaf((math.cos(a) * .02, math.sin(a) * .02, -.01), tuple(d), (0, 0, 1), length * m.r.uniform(.85, 1.15), wide, 'leaves', col, bend=.52, cup=.22, n=5,
                   normals=(math.cos(a) * .25, math.sin(a) * .25, 1), ao=[.52 + .48 * (k // 3) / 5 for k in range(18)])


@model()
def reeds(m):
    for i in range(12):
        a = i * 2.4
        q = m.r.uniform(.02, .15)
        m.leaf((math.cos(a) * q, math.sin(a) * q, -.05), (math.cos(a) * .22, math.sin(a) * .22, 1), (math.cos(a), math.sin(a), .1), m.r.uniform(.6, .95), .048, 'plant', mix('#3b7334', '#7ca644', m.r.random()), bend=.3, n=6, normals=(0, 0, 1))
        if i % 3 == 0:
            x, y, h = math.cos(a) * q * 1.4, math.sin(a) * q * 1.4, m.r.uniform(.75, 1)
            m.tube([(x * .7, y * .7, 0), (x, y, h)], .011, 'plant', '#6b9445', seg=6)
            m.tube([(x * .97, y * .97, h - .18), (x, y, h - .02)], .034, 'cloth', '#6e4328', seg=10)


@model()
def branch(m):
    m.tube([(-.28, 0, .04), (-.08, .01, .055), (.1, .03, .05), (.27, .02, .07)], [.036, .034, .028, .014], 'bark', '#d8b798', seg=8)
    m.tube([(.02, .02, .05), (.1, .11, .075), (.15, .21, .1)], [.02, .017, .009], 'bark', '#d8b798', seg=7)
    m.tube([(-.13, 0, .05), (-.1, -.09, .08), (-.05, -.16, .09)], [.018, .015, .008], 'bark', '#d8b798', seg=7)
    for p, d in [((.15, .2, .1), (.6, 1, .5)), ((.13, .16, .09), (-.8, .6, .4)), ((-.05, -.15, .09), (.8, -.8, .4))]:
        m.leaf(p, d, (0, 0, 1), .12, .07, 'leaves', '#629b3e', n=3)


@model()
def shell_a(m):
    def S(u, v):
        a = (u - .5) * 2.3
        rib = 1 + .035 * math.cos(u * TAU * 8)
        return (math.sin(a) * v * .13 * rib, (math.cos(a) * v - .5) * .17 * rib, .012 + .06 * math.sin(math.pi * min(1, v * .86 + .1)) * math.cos(a * .62) * rib)
    m.skin(S, (0, 1), (.02, 1), 'paint', nu=64, nv=14, paint=lambda p: mix('#fff0e4', '#e88872', .5 + .5 * math.sin((p[0] ** 2 + (p[1] + .085) ** 2) ** .5 * 150)), angle=180)
    m.ball((0, -.082, .02), (.045, .02, .018), 'paint', '#f2baa4', 12)


@model()
def shell_b(m):
    pts = []
    for i in range(46):
        t = i / 45
        a = t * TAU * 4
        q = .062 * (1 - t) ** .9 + .002
        pts.append((-.07 + t * .19, math.cos(a) * q, .062 + math.sin(a) * q - t * .02, .042 * (1 - t) ** .8 + .004))
    m.tube([p[:3] for p in pts], [p[3] for p in pts], 'paint', seg=10, steps=90, paint=lambda p: mix('#fff0d6', '#d69468', .5 + .5 * math.sin(p[0] * 160)))


@model()
def log(m):
    m.lathe([(.108, -.24), (.112, -.1), (.108, .1), (.112, .24)], 'bark', '#e2c8ae', 20, at=(0, 0, .11), rot=(0, 90, 0))
    for s in (-1, 1):
        m.lathe([(.112, .235), (.1, .25), (0, .252)], 'rings', '#f5e2c2', 20, at=(0, 0, .11), rot=(0, 90 * s, 0))


@model()
def pebble(m):
    m.rock((0, 0, .1), (.17, .15, .12), 'stone', '#bdb6a8', 5, 11, 3)
    m.rock((.15, -.1, .05), (.08, .08, .06), 'stone', '#cec6b8', 6, 9, 2)


@model(False)
def bit_leaf(m):
    m.leaf((-.06, 0, 0), (1, 0, 0), (0, 0, 1), .13, .09, 'leaves', '#649e3c', n=3, ao=1)


@model(False)
def bit_wood(m):
    m.box((0, 0, 0), (.05, .02, .014), 'wood', '#dda872', .006)


@model(False)
def bit_stone(m):
    m.rock((0, 0, 0), (.055, .05, .045), 'stone', '#c4bcb0', 3, 8, 2, ao=1)


@model(False)
def bit_puff(m):
    for x, y, z, q in ((0, 0, 0, .085), (.045, .015, .01, .07), (-.04, .025, -.005, .072), (-.01, -.04, .015, .066), (.01, .01, .04, .068)):
        m.ball((x, y, z), q, 'puff', '#eadcc2', 14, ao=1)


@model(False)
def bit_drop(m):
    m.ball((0, 0, 0), (.035, .035, .05), 'water', '#dff6ff', 12, ao=1)


def cloud(name, seed, count):
    @model(False, name=name)
    def _(m):
        r = random.Random(seed)
        balls = []
        for i in range(count):
            x = (i - (count - 1) / 2) * .95
            e = 1 - abs(x) / (count * .56)
            balls.append((x, r.uniform(-.35, .35), .7 * e, .62 + e * .75))
            balls.append((x + r.uniform(-.3, .3), r.uniform(-.9, .9) * e, .35 * e, .5 + e * .5))
        for x, y, z, q in balls:
            m.ball((x, y, max(z, q * .32)), (q, q, q * .82), 'cloud', '#ffffff', 22, ao=1)


cloud('cloud_a', 3, 6)
cloud('cloud_b', 8, 4)


@model(False)
def hill(m):
    """A far hill, made once and used at any size."""
    def S(u, v):
        a, q = u * TAU, v
        w = 1 + .1 * math.sin(a * 3 + 1) + .06 * math.sin(a * 5)
        return (math.cos(a) * q * w, math.sin(a) * q * w, .5 * (math.cos(math.pi * q) + 1) / 2 * (1 + .1 * math.sin(a * 2)) - .01)
    m.skin(S, (0, 1), (1, .001), 'hill', nu=40, nv=14, angle=180, ao=1, paint=lambda p: mix('#4a7f3e', '#86b450', min(1, p[2] * 2.2)))


@model(False)
def bit_foam(m):
    for x, y, q in ((0, 0, .15), (.13, .05, .1), (-.1, .09, .11), (-.04, -.12, .09), (.09, -.09, .07)):
        m.ball((x, y, 0), (q, q, q * .28), 'puff', '#ffffff', 14, ao=1)


@model()
def weed_a(m):
    """A dandelion: jagged leaves flat on the ground, a yellow head and one that has gone to seed."""
    saw = lambda s: (math.sin(math.pi * min(1, s * .82 + .12)) ** .7) * (1 + .38 * (1 if int(s * 9) % 2 else -1) * (s < .9))
    for i in range(11):
        a = i * 2.4
        m.leaf((math.cos(a) * .02, math.sin(a) * .02, .015), (math.cos(a), math.sin(a), .55 + .4 * (i % 3 == 0)), (0, 0, 1), m.r.uniform(.24, .34), .1, 'needles', mix('#326a2a', '#6ea43c', m.r.random()), bend=.5, cup=.15, n=9, shape=saw, normals=(0, 0, 1))
    for x, y, h, old in ((.03, -.02, .3, 0), (-.08, .05, .24, 0), (.1, .08, .36, 1)):
        m.tube([(x * .2, y * .2, 0), (x * .8, y * .8, h * .6), (x, y, h)], .009, 'plant', '#6ea046', seg=7)
        if old:
            m.ball((x, y, h + .045), (.055, .055, .055), 'puff', '#f6f1e2', 14, ao=1)
            continue
        for ring, (q, up) in enumerate(((.062, .25), (.05, .7), (.034, 1.5))):
            for k in range(12):
                b = TAU * (k + ring * .5) / 12
                m.leaf((x, y, h + ring * .006), (math.cos(b), math.sin(b), up), (0, 0, 1), q, .022, 'petal', mix('#eba41c', '#ffd648', ring / 2), bend=.1, n=3, normals=(0, 0, 1))


@model()
def weed_b(m):
    """Broad leaves in a thick clump."""
    for ring, (n, long, up) in enumerate(((9, .3, .5), (7, .27, 1.1), (5, .22, 2.4))):
        for k in range(n):
            a = TAU * (k + ring * .5) / n + m.r.uniform(-.15, .15)
            d = Vector((math.cos(a), math.sin(a), up)).normalized()
            m.leaf((math.cos(a) * .015, math.sin(a) * .015, 0), tuple(d), (0, 0, 1), long * m.r.uniform(.9, 1.12), .125, 'leaves', mix('#265e2d', '#68a23c', ring * .35 + m.r.uniform(0, .3)), bend=.5, cup=.22, n=7, normals=(math.cos(a) * .3, math.sin(a) * .3, 1))


@model()
def weed_c(m):
    """Tall stalks with a purple brush on top."""
    for i in range(4):
        a = i * 2.1 + .5
        x, y, h = math.cos(a) * .1, math.sin(a) * .09, .34 + .09 * (i % 3)
        m.tube([(x * .3, y * .3, 0), (x * .8, y * .8, h * .55), (x, y, h)], [.014, .012, .01], 'plant', '#55843b', seg=7)
        for k in range(5):
            b = a + k * 2.4
            z = .04 + k * h * .16
            m.leaf((x * z / h, y * z / h, z), (math.cos(b), math.sin(b), .7), (0, 0, 1), .16 - k * .015, .05, 'needles', mix('#397034', '#72a642', m.r.random()), bend=.45, cup=.1, n=6, normals=(0, 0, 1))
        m.ball((x, y, h + .012), (.032, .032, .034), 'plant', '#4a7c38', 12)
        for k in range(16):
            b = k * 2.4
            t = k / 16
            m.leaf((x, y, h + .025), (math.cos(b) * (1 - t * .8), math.sin(b) * (1 - t * .8), .9 + t), (math.cos(b), math.sin(b), 0), .075, .016, 'petal', mix('#8354c4', '#c290ec', t), bend=.15, n=3, normals=(0, 0, 1))


@model()
def sapling(m):
    m.ball((0, 0, .0), (.17, .17, .055), 'matte', '#6b472d', 18)
    m.tube([(0, 0, 0), (.012, .005, .16), (0, 0, .36)], [.022, .018, .012], 'bark', '#d2ad8a', seg=9)
    crown(m, [(0, 0, .46, .16), (-.09, .0, .38, .10), (.09, .015, .37, .095)], '#286230', '#4f8c34', '#94c048', card_size=.22, per=18, seed=4)


@model()
def pine_sapling(m):
    m.ball((0, 0, .0), (.17, .17, .055), 'matte', '#6b472d', 18)
    m.tube([(0, 0, 0), (0, 0, .4)], [.022, .01], 'bark', '#cfa98b', seg=9)
    for l, (z, q) in enumerate(((.16, .22), (.27, .17), (.37, .12), (.46, .08))):
        m.lathe([(q * .6, z - .01), (.012, z + q * .7)], 'leafcore', '#1c503c', 12, angle=180, ao=.58)
        for k in range(9 - l):
            a = TAU * (k + l * .5) / (9 - l)
            d = Vector((math.cos(a), math.sin(a), 0))
            m.leaf((0, 0, z + q * .55), (d.x, d.y, -.32), (0, 0, 1), q * 1.18, q * .85, 'pine', mix('#1f5640', '#6ca454', l / 4 + m.r.uniform(0, .2)), bend=.3, cup=-.18, n=4,
                   shape=lambda s: 1.0, normals=tuple((d * .65 + Vector((0, 0, .75))).normalized()))


@model()
def sap(m):
    """A lump of golden sap on a bit of bark."""
    m.box((0, 0, .02), (.13, .1, .018), 'bark', '#b88e70', .014, 3, puff=.01)
    m.lathe(spline([(.0, .02), (.085, .03), (.1, .075), (.075, .135), (.03, .19), (.001, .225)], 18), 'gloss', '#e88b18', 26, angle=180)
    m.ball((.085, -.035, .05), (.036, .036, .034), 'gloss', '#f5a530', 16)
    m.ball((-.03, -.07, .12), (.014, .01, .024), 'glow', '#fff0c0', 10, ao=1)
