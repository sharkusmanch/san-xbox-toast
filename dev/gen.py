import json, math, os
HERE = os.path.dirname(os.path.abspath(__file__))
C = json.load(open(os.path.join(HERE, 'counts.json')))
BKI = 'cubic-bezier(0.45,0,0.75,-0.3)'  # BackEase Amplitude=0.5 EaseIn
def S(*a): return 'cubic-bezier(%s)' % ','.join(str(x) for x in a)
css = []; kf = []
# XAML ExponentialEase. The two-way transitions use the default exponent (2).
def expo(t, power=7):
    return math.expm1(power*t) / math.expm1(power)

def sampled(fn):
    return 'linear(' + ','.join(str(round(fn(i/100), 6)) for i in range(101)) + ')'

# Chromium ignores var() for keyframe timing functions, so emit literal curves.
E7I = sampled(expo)
E7O = sampled(lambda t: 1 - expo(1-t))
EIO = sampled(lambda t: expo(2*t, 2)/2 if t < .5 else 1 - expo(2-2*t, 2)/2)

def anim(name, prop, keys, end=None):
    """keys: [(t, value, ease_into_this_key)] in seconds from the animation start"""
    if end and keys[-1][0] < end: keys = keys + [(end, keys[-1][1], None)]
    T = keys[-1][0]
    if keys[0][0] > 0: keys = [(0, keys[0][1], None)] + keys
    lines = []
    for i, (t, v, _) in enumerate(keys):
        nxt = keys[i + 1][2] if i + 1 < len(keys) else None
        tf = f' animation-timing-function: {nxt};' if nxt else ' animation-timing-function: linear;'
        lines.append(f'  {100 * t / T:.3f}% {{ {prop}: {v};{tf} }}')
    kf.append(f'@keyframes {name} {{\n' + '\n'.join(lines) + '\n}')
    return T
def use(sel, *items):
    """items: (keyframe name, duration s, delay css, extra)"""
    parts = [f'{n} {d:.3f}s {dl} {ex}'.strip() for n, d, dl, ex in items]
    css.append(f'{sel} {{ animation: {", ".join(parts)}; }}')

HIDE = 'var(--hide)'
EXPAND = 'var(--expand-delay)'
# ---------- show: ripples ----------
rip = {
 'light': [(0, 0, None), (0.533, 1.12, S(.54,0,.81,1)), (0.867, 1, S(.36,.12,.5,1))],
 'med':   [(0, 0, None), (0.1, 0, S(.71,0,1,1)), (0.633, 1.12, S(.54,0,.81,1)), (0.967, 1, S(.36,.12,.5,1))],
 'dark':  [(0.2, 0, None), (0.733, 1.12, S(.54,0,.81,1)), (1.067, 1, S(.36,.12,.5,1))],
 'med2':  [(0.3, 0, None), (0.833, 1.12, S(.54,0,.81,1)), (1.167, 1, S(.36,.12,.5,1))],
}
ripoff = {'light': 0.967, 'med': 1.067, 'dark': 1.167, 'med2': 1.433}
hide_rip = {
 'dark':  ([(0.267, 1, None), (0.866, 1, None), (1.366, 0, E7I)], (0.267, 1.366)),
 'med':   ([(0.9, '.97 .98', None), (1.5, 0, BKI)], (0.9, 1.5)),
 'light': ([(0.933, '.97 .98', None), (1.633, 0, BKI)], (0.933, 1.633)),
}
for k, keys in rip.items():
    T = anim(f'xr-{k}-s', 'scale', keys)
    off = ripoff[k]; Tv = anim(f'xr-{k}-v', 'opacity', [(0, 1, None), (off, 1, None), (off + 0.001, 0, None)])
    items = [(f'xr-{k}-s', T, '0s', 'both'), (f'xr-{k}-v', Tv, '0s', 'both')]
    if k in hide_rip:
        hk, (a, b) = hide_rip[k]
        Th = anim(f'xr-{k}-hs', 'scale', hk)
        Thv = anim(f'xr-{k}-hv', 'opacity', [(0, 0, None), (a, 0, None), (a + 0.001, 1, None), (b, 1, None), (b + 0.001, 0, None)])
        items += [(f'xr-{k}-hs', Th, HIDE, 'forwards'), (f'xr-{k}-hv', Thv, HIDE, 'forwards')]
    use(f'#xb .rip.{k}', *items)
# ---------- show: icon background, pill, shadow, image grid, text ----------
Tb1 = anim('xb-iconbg-o', 'opacity', [(0, 0, None), (0.167, 1, None)])
Tb2 = anim('xb-iconbg-s', 'scale', [(0.667, 0, None), (1.433, 1, S(.36,.12,.5,1))])
Tb3 = anim('xb-iconbg-ho', 'opacity', [(0, 1, None), (0.8, 0, E7I)])
use('#xb #iconbg', ('xb-iconbg-o', Tb1, '0s', 'both'), ('xb-iconbg-s', Tb2, '0s', 'both'), ('xb-iconbg-ho', Tb3, HIDE, 'forwards'))
Tp = anim('xb-pill-s', 'scale', [(1.433, '0 1', None), (2.433, '1 1', E7O)])
Tph = anim('xb-pill-h', 'scale', [(0, '1 1', None), (0.667, '0 1', E7I)])
kf.append('@keyframes xb-collapse { from { visibility: visible; } to { visibility: hidden; } }')
use('#xb #pill', ('xb-collapse', .650, HIDE, 'step-end forwards'), ('xb-pill-s', Tp, EXPAND, 'both'), ('xb-pill-h', Tph, HIDE, 'forwards'))
Tsh = anim('xb-shadow-o', 'opacity', [(0.127, 0, None), (0.167, 1, None)])
Tshh = anim('xb-shadow-ho', 'opacity', [(0.3, 1, None), (0.667, 0, E7I)])
# At zero width Chromium squeezes both shadow edges into a dark bar.
# Attenuate the first six expanding frames independently of the XAML opacity.
kf.append('@keyframes xb-shadow-edge { from { filter: opacity(0); } to { filter: opacity(1); } }')
use('#xb #shadow', ('xb-shadow-edge', .1, f'calc(1.433s + {EXPAND})', 'linear backwards'), ('xb-collapse', .667, HIDE, 'step-end forwards'), ('xb-pill-s', Tp, EXPAND, 'both'), ('xb-shadow-o', Tsh, '0s', 'both'), ('xb-pill-h', Tph, HIDE, 'forwards'), ('xb-shadow-ho', Tshh, HIDE, 'forwards'))
Ti = anim('xb-img-x', 'left', [(1.433, 'calc(50% - 50px)', None), (2.433, '-65px', E7O)])
Tih = anim('xb-img-hx', 'left', [(0, '-65px', None), (0.667, 'calc(50% - 50px)', E7I)])
use('#xb #imagegrid', ('xb-img-x', Ti, EXPAND, 'both'), ('xb-img-hx', Tih, HIDE, 'forwards'))
Tt1 = anim('xb-text-o', 'opacity', [(1.733, 0, None), (2.333, 1, None)])
Tt2 = anim('xb-text-x', 'translate', [(1.333, '900px 0', None), (2.333, '0 0', E7O)])
kf.append('@keyframes xb-text-ho { from { opacity: 1; } to { opacity: 0; } }')
css.append(f'#xb #textgrid {{ animation: xb-text-o {Tt1:.3f}s {EXPAND} both, xb-text-x {Tt2:.3f}s {EXPAND} both, '
           'xb-text-ho var(--text-fade, .001s) linear var(--text-exit, var(--hide)) forwards; }')
# RotateMessages
Tf = anim('xb-front', 'translate', [(0, '0 0', None), (0.267, '0 -100px', E7I)])
Tbk = anim('xb-back', 'translate', [(0, '0 100px', None), (0.233, '0 100px', None), (0.833, '0 0', E7O)])
use('#xb #front', ('xb-front', Tf, 'var(--rot)', 'forwards'))
use('#xb #back', ('xb-back', Tbk, 'var(--rot)', 'both'))
# ---------- icon flipbooks ----------
Tin_o = anim('xb-intro-o', 'opacity', [(0, 0, None), (0.667, 1, E7I), (2.6, 1, None), (2.7, 0, None)])
Tin_om = anim('xb-intro-om', 'opacity', [(0, 0, None), (0.667, 1, E7I), (4.0, 1, None), (4.001, 0, None)])
Tin_s = anim('xb-intro-s', 'scale', [(0.7, 0, None), (1.067, 1.2, S(.52,0,.59,1)), (1.333, 1, S(.34,.05,.69,1))])
Tam_o = anim('xb-amb-o', 'opacity', [(2.5, 0, None), (2.6, 1, None)])
Tam_om = anim('xb-amb-om', 'opacity', [(3.999, 0, None), (4.0, 1, None)])
Tam_h = anim('xb-amb-h', 'opacity', [(0, 1, None), (0.5, 0, E7I)])
Tex_v = anim('xb-exit-v', 'opacity', [(0, 1, None), (0.001, 1, None)])
Tex_s = anim('xb-exit-s', 'scale', [(0.767, 1, None), (1.367, 0, E7I)])
def flip(name, fw, n, loop=False, fps=30):
    if n == 1: return None
    if loop:
        kf.append(f'@keyframes {name} {{ from {{ background-position-x: 0; }} to {{ background-position-x: -{fw*n}px; }} }}')
        return f'{name} {n / fps:.4f}s steps({n}) {{delay}} infinite'
    kf.append(f'@keyframes {name} {{ from {{ background-position-x: 0; }} to {{ background-position-x: -{fw*(n-1)}px; }} }}')
    return f'{name} {n / fps:.4f}s steps({n}, jump-none) {{delay}} both'
for kind, fw, sel in (('trophy', 68, 'body:not([rare]):not([plat])'), ('diamond', 84, 'body[rare]'), ('mythic', 160, 'body[plat]')):
    intro, idle, exitn = (C[f'{kind}-intro'], C[f'{kind}-idle'], C.get(f'{kind}-exit', C.get(f'{kind}-outro')))
    m = kind == 'mythic'
    def sprite(file):
        # Mythic uses two pseudo-elements inheriting the same flipbook position.
        return '' if m else f'background-image: url("img/{file}.png"); '
    css.append(f'{sel} #xb .fb {{ width: {fw}px; height: {fw}px; }}')
    css.append(f'{sel} #xb #intro {{ {sprite(kind+"-intro")}animation: {flip(f"xf-{kind}-in", fw, intro).format(delay="0s")}, '
               f'{"xb-intro-om" if m else "xb-intro-o"} {(Tin_om if m else Tin_o):.3f}s 0s both, xb-intro-s {Tin_s:.3f}s 0s both; }}')
    lp = flip(f'xf-{kind}-idle', fw, idle, loop=True)
    css.append(f'{sel} #xb #ambient {{ {sprite(kind+"-idle")}animation: {(lp.format(delay="0s") + ", ") if lp else ""}'
               f'{"xb-amb-om" if m else "xb-amb-o"} {(Tam_om if m else Tam_o):.3f}s 0s both, xb-amb-h {Tam_h:.3f}s {HIDE} forwards; }}')
    css.append(f'{sel} #xb #exit {{ {sprite(kind+"-exit")}animation: {flip(f"xf-{kind}-ex", fw, exitn).format(delay=HIDE)}, '
               f'xb-exit-v {Tex_v:.3f}s {HIDE} forwards, xb-exit-s {Tex_s:.3f}s {HIDE} forwards; }}')
    if m:
        for layer, phase in [('intro', 'intro'), ('ambient', 'idle'), ('exit', 'outro')]:
            css.append(f'{sel} #xb #{layer} {{ --base: url("img/mythic-{phase}.png"); --highlights: url("img/mythic-{phase}-highlights.png"); }}')
# ---------- rare + mythic: gleam and laurel ----------
Tg = anim('xb-gleam-x', 'translate', [(1, '-100px 0', None), (3, '100px 0', None)])
Tgo = anim('xb-gleam-o', 'opacity', [(1, 0, None), (2, 0.8, None), (3, 0, None)])
sp = 1.3
css.append(f'body[rare] #xb #gleam {{ display: block; animation: xb-gleam-x {Tg/sp:.3f}s 2.631s 2 both, xb-gleam-o {Tgo/sp:.3f}s 2.631s 2 both; }}')
# LaurelHalf runs in code. Approximate the observed growth from the centre
# after expansion, retracting from the tips before the icon moves back.
kf.append('@keyframes xb-stem { from { stroke-dashoffset: 1; } to { stroke-dashoffset: 0; } }')
kf.append('@keyframes xb-leaf { 0% { scale: 0; rotate: -25deg; } 70% { scale: 1.12; rotate: 4deg; } 100% { scale: 1; rotate: 0deg; } }')
kf.append('@keyframes xb-leaf-out { from { scale: 1; rotate: 0deg; } to { scale: 0; rotate: -25deg; } }')
css.append('#xb #laurel .stem { animation: xb-stem .45s linear 2.53s both, xb-stem .30s linear calc(var(--hide) + .16s) reverse forwards; }')
for tier, count in [(1, 5), (2, 9)]:
    for i in range(count):
        progress = i / (count-1)
        css.append(f'#xb #laurel .t{tier} .l{i} {{ animation: xb-leaf .22s cubic-bezier(.3,0,.4,1) {2.55 + .38*progress:.3f}s both, '
                   f'xb-leaf-out .15s ease-in calc(var(--hide) + {.32 - .16*progress:.3f}s) forwards; }}')
# ---------- mythic extras ----------
spk = {1: [(1, .3, .3, 0), (1.85, 2, 1.6, 1), (2.75, .3, .3, 0)], 2: [(1.3, .3, .3, 0), (2.1, 1.6, 2.4, 1), (2.9, .3, .3, 0)],
       3: [(1.4, .3, .3, 0), (2.35, 3, 3, 1), (3.3, .3, .3, 0)], 4: [(1.75, .3, .3, 0), (2.55, 2.2, 1.6, 1), (3.4, .3, .3, 0)],
       5: [(1.95, .3, .3, 0), (2.85, 2.4, 1.8, 1), (3.75, .3, .3, 0)], 6: [(2.2, .3, .3, 0), (3.05, 2.7, 3, 1), (3.95, .3, .3, 0)]}
# All children repeat together at the last keyframe of the parent storyboard.
end = max(ks[-1][0] for ks in spk.values())
def shimmer(selector, names):
    parts = [f'{name} {end/sp:.3f}s 2.631s 2 both' for name in names]
    css.append(f'body[plat] #xb {selector} {{ display: block; animation: {", ".join(parts)}; }}')
anim('xm-gleam-x', 'translate', [(1, '-100px 0', None), (3, '100px 0', None)], end)
anim('xm-gleam-o', 'opacity', [(1, 0, None), (2, .8, None), (3, 0, None)], end)
shimmer('#gleam', ['xm-gleam-x', 'xm-gleam-o'])
for i, ks in spk.items():
    anim(f'xs{i}-s', 'scale', [(t, f'{x} {y}', E7I if o else None) for t,x,y,o in ks], end)
    anim(f'xs{i}-o', 'opacity', [(t, o, None) for t,x,y,o in ks], end)
    shimmer(f'.spark.s{i}', [f'xs{i}-s', f'xs{i}-o'])
Tpu_s = anim('xm-pulse-s', 'scale', [(0, .6, None), (0.667, 1.35, S(.6,0,.1,1))])
Tpu_o = anim('xm-pulse-o', 'opacity', [(0, 0, None), (0.1, .9, None), (0.667, .7, None), (1.2, 0, None)])
css.append(f'body[plat] #xb #pulse1 {{ animation: xm-pulse-s {Tpu_s:.3f}s 0s both, xm-pulse-o {Tpu_o:.3f}s 0s both; }}')
css.append(f'body[plat] #xb #pulse2 {{ animation: xm-pulse-s {Tpu_s:.3f}s 0.35s both, xm-pulse-o {Tpu_o:.3f}s 0.35s both; }}')
Tri_s = anim('xm-ripimg-s', 'scale', [(0, 0, None), (1.5, 1.2, S(0,0,0,1))])
Tri_o = anim('xm-ripimg-o', 'opacity', [(0, 1, None), (1.4, 0, S(.4,0,.2,1))])
css.append(f'body[plat] #xb #ripimg {{ animation: xm-ripimg-s {Tri_s:.3f}s 2s both, xm-ripimg-o {Tri_o:.3f}s 2s both; }}')
Tgl = anim('xm-glow-o', 'opacity', [(0, 0, None), (0.9, 1, None), (3.3, 1, None), (4.5, .8, S(.4,0,.2,1))])
Tglh = anim('xm-glow-h', 'opacity', [(0, .8, None), (0.733, 0, E7I)])
Tglhs = anim('xm-glow-hs', 'scale', [(0, 1, None), (0.733, .75, EIO)])
css.append(f'body[plat] #xb #glow {{ animation: xm-glow-o {Tgl:.3f}s 0s both, xm-glow-h {Tglh:.3f}s {HIDE} forwards, xm-glow-hs {Tglhs:.3f}s {HIDE} forwards; }}')
kf.append('@keyframes xm-rot { from { rotate: 0deg; } to { rotate: 360deg; } }')
kf.append('@keyframes xm-rotr { from { rotate: 360deg; } to { rotate: 0deg; } }')
kf.append('@keyframes xm-ga-s { from { scale: .92; } to { scale: 1.08; } }')
kf.append('@keyframes xm-gb-s { from { scale: 1.08; } to { scale: .92; } }')
kf.append('@keyframes xm-ga-o { from { opacity: .55; } to { opacity: .85; } }')
kf.append('@keyframes xm-gb-o { from { opacity: .85; } to { opacity: .55; } }')
css.append('body[plat] #xb #glowa { animation: xm-rot 9s linear infinite, xm-ga-s 2.5s linear infinite alternate, xm-ga-o 3.3s linear infinite alternate; }')
css.append('body[plat] #xb #glowb { animation: xm-rotr 7s linear infinite, xm-gb-s 2s linear infinite alternate, xm-gb-o 2.3s linear infinite alternate; }')
au = C['aurora']
kf.append(f'@keyframes xm-au-f {{ from {{ background-position-x: 0; }} to {{ background-position-x: 100%; }} }}')
Tau = anim('xm-au-o', 'opacity', [(2.433, 0, None), (3.433, 1, EIO)])
Tauh = anim('xm-au-h', 'opacity', [(0, 1, None), (0.75, 0, EIO)])
Tauhs = anim('xm-au-hs', 'scale', [(0, 1, None), (0.75, .3, EIO)])
css.append(f'body[plat] #xb #aurora {{ display: block; }}')
css.append(f'body[plat] #xb #aurora .fbau {{ background-size: {100*au}% 100%; animation: xm-au-f {au / 8:.3f}s steps({au}, jump-none) 0s infinite, xm-au-o {Tau:.3f}s 0s both; }}')
css.append(f'body[plat] #xb #aurora {{ animation: xm-au-h {Tauh:.3f}s {HIDE} forwards, xm-au-hs {Tauhs:.3f}s {HIDE} forwards; }}')

static = open(os.path.join(HERE, 'static.css')).read()
open(os.path.join(HERE, '..', 'preset', 'styles.css'), 'w', newline='\n').write(static + '\n/* ---- generated from Game Bar EnhancedToastPanel / EnhancedGleamToastPanel / EnhancedAuroraToastPanel XAML ---- */\n' + '\n'.join(css) + '\n\n' + '\n'.join(kf) + '\n')
print('css rules', len(css), 'keyframes', len(kf))
