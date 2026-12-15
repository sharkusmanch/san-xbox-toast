"""Run after install.ps1 -BuildOnly. Requires Playwright, Pillow and Chrome or Edge."""
import argparse
import io
import json
from pathlib import Path
from urllib.parse import urlencode

from PIL import Image, ImageChops
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
# Window duration, start of expansion, start of text roll and start of collapse.
# The XAML moves the title out in 267 ms. The recordings give the rollover time.
REGULAR = (11, 1.483, 4.083, 8.533)
MYTHIC = (13, 1.500, 4.100, 10.100)
TYPES = dict(main=REGULAR, semi=REGULAR, rare=(11, 1.466, 4.000, 8.500),
             plat=MYTHIC, set=MYTHIC)
OPTIONS = argparse.ArgumentParser(description=__doc__)
OPTIONS.add_argument('--browser', default='chrome', choices=['msedge', 'chrome', 'chromium'])
OPTIONS.add_argument('--build', type=Path, default=ROOT / 'build')
OPTIONS.add_argument('--capture', action='store_true', help='Save inspection frames under the build directory')
args = OPTIONS.parse_args()
preview = (args.build / 'preview.html').resolve()
assert preview.is_file(), 'Run install.ps1 -BuildOnly first'
errors = []


def load(page, kind, **params):
    page.goto(preview.as_uri() + '?' + urlencode(dict(type=kind, clean=1, t=0, **params)))
    page.evaluate("document.fonts.ready")
    page.evaluate("new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(()=>resolve())))")
    assert not errors, errors


def frame(page, t, name):
    page.evaluate('t => window.seek(t)', t)
    data = page.screenshot()
    if args.capture:
        folder = args.build / 'frames'
        folder.mkdir(exist_ok=True)
        (folder / f'{name}-{t:g}.png').write_bytes(data)
    return Image.open(io.BytesIO(data)).convert('RGB')


def check_controls(page):
    page.goto(preview.as_uri() + '?type=rare&t=2.65&layer=shadow')
    assert page.locator('form input[name=t]').bounding_box()['height'] <= 36
    assert page.locator('#shadow').is_visible() and not page.locator('#pill').is_visible()
    page.evaluate("window.seek(8.6)")
    assert not page.locator('#pill').is_visible()
    page.select_option('select[name=type]', 'plat')
    page.select_option('select[name=layer]', 'all')
    page.fill('input[name=duration]', '12')
    page.check('input[name=ss]')
    page.click('form button')
    page.wait_for_selector('body[plat][ss]')
    assert page.evaluate("getComputedStyle(document.body).getPropertyValue('--displaytime')") == '12s'


def check_audio(page):
    for kind, time in [('rare',9.2), ('plat',11.8)]:
        page.goto(preview.as_uri() + '?type=' + kind)
        # Exercise real local decoding without playing sound through the test machine.
        page.evaluate("""async () => {
            const audio = document.querySelector('audio');
            audio.muted = true;
            await audio.play();
        }""")
        page.wait_for_function("document.querySelector('audio').currentTime > .1")
        page.evaluate("t => document.querySelector('audio').currentTime = t", time)
        page.wait_for_function("""t => {
            const audio = document.querySelector('audio');
            const anim = document.getElementById('pill').getAnimations()[0];
            return audio.currentTime >= t && Math.abs(anim.currentTime - audio.currentTime*1000) < 100;
        }""", arg=time, timeout=4000)
        page.evaluate("document.querySelector('audio').pause()")
        assert not page.locator('#pill').is_visible()


def check_strips():
    for name, count in json.loads((ROOT/'dev/counts.json').read_text()).items():
        with Image.open(preview.parent / 'xboxone/img' / (name+'.png')) as im:
            w = im.width // count
            assert w*count == im.width
            # Mythic starts on a transparent frame, while the icon is still scaled to zero.
            for i in range(int(name == 'mythic-intro'), count):
                assert im.crop((i*w,0,(i+1)*w,im.height)).getbbox(), (name, i)


def check_regular_durations(page):
    # Fit both transitions inside short windows. Longer durations extend the description.
    for kind, seconds, roll, hide in [('main', 5, 2.5, 3.35), ('semi', 7, 3.5, 4.533),
                                      ('main', 11, 4.083, 8.533), ('semi', 20, 4.083, 17.533)]:
        load(page, kind, duration=seconds)
        delays = page.evaluate("""() => Object.fromEntries(document.getAnimations()
            .map(a => [a.animationName, a.effect.getTiming().delay]))""")
        for name, delay in [('xb-front', roll), ('xb-back', roll), ('xb-pill-h', hide),
                            ('xb-img-hx', hide), ('xb-shadow-ho', hide), ('xb-text-ho', hide+.35)]:
            assert abs(delays[name] - delay*1000) < 1, (kind, seconds, name, delays[name])


def check_shadow(page):
    load(page, 'main', bg='white')
    # The fully opaque shadow used to form a short bar over the icon as the pill opened.
    start = frame(page, REGULAR[1] + 1/60, 'shadow-start')
    top = start.crop((390,329,470,333)).convert('L')
    assert top.getextrema()[0] >= 248, top.getextrema()
    full = frame(page, 2.5, 'shadow-held')
    assert full.getpixel((430,332))[0] < 250
    load(page, 'rare', bg='black')
    for t in (0.127, 0.167, 1.433, 1.466, 1.55, 2.433):
        frame(page, t, 'rare')


# Seek every 60 Hz presentation time, including phases too short to assess in the GIF.
SCAN = """([seconds, opening, roll, hide]) => {
    const el = id => document.getElementById(id);
    const style = id => getComputedStyle(el(id));
    const scale = id => parseFloat(style(id).scale);
    const mythic = document.body.hasAttribute('plat');
    const failures = [];
    const fail = (t, name) => { if (failures.length < 4) failures.push([t,name]); };
    const expo = x => Math.expm1(7*x) / Math.expm1(7);
    const rare = document.body.hasAttribute('rare');
    const animations = document.getAnimations();
    const leaves = [...document.querySelectorAll(mythic ? '.t2 .base > g:first-child .leaf' :
                                                           '.t1 .base > g:first-child .leaf')];
    if ((rare || mythic) && leaves.length !== (mythic ? 9 : 5)) fail(0, 'laurel geometry');
    const ripple = name => getComputedStyle(document.querySelector('.rip.' + name));
    for (let i=0; i<=seconds*60; ++i) {
        const t = i/60;
        for (const a of animations) a.currentTime = t*1000;
        const x = t-opening;
        const h = t-hide;
        const target = h>=.667 ? 0 : h>=0 ? 1-expo(h/.667) :
            x>=1 ? 1 : x>=0 ? 1-expo(1-x) : 0;
        if (Math.abs(scale('pill')-target) > .001) fail(t,'pill');
        if (!mythic && Math.abs(scale('shadow')-target) > .001) fail(t,'shadow');
        if ((style('pill').visibility === 'hidden') !== (h>=.650-1e-6)) fail(t,'visibility');
        const bounds = el('main').getBoundingClientRect();
        const icon = el('imagegrid').getBoundingClientRect();
        if (Math.abs(icon.x+icon.width/2-(bounds.x+bounds.width/2-target*(bounds.width/2+15))) > .5)
            fail(t,'icon');
        if (x>.901 && h<0 && +style('textgrid').opacity < .999) fail(t,'text');
        if (t>roll+.834 && h<0 && el('back').getBoundingClientRect().y > bounds.bottom) fail(t,'rotation');
        if (rare || mythic) {
            const leaf = i => parseFloat(getComputedStyle(leaves.at(i)).scale);
            if (t < 2.5 && leaf(0) > 0) fail(t,'early laurel');
            if (t > 2.70 && t < 2.75 && !(leaf(0) > .65 && leaf(-1) === 0)) fail(t,'laurel growth');
            if (t > 3.24 && h < 0 && leaves.some((_,i) => leaf(i) !== 1)) fail(t,'laurel held');
            if (h > .35 && h < .39 && !(leaf(0) > .3 && leaf(-1) === 0)) fail(t,'laurel retraction');
            if (h > .5 && leaves.some((_,i) => leaf(i) > 0)) fail(t,'late laurel');
        }
        const front = el('front').getBoundingClientRect();
        if (t < roll && front.top < bounds.top-1) fail(t,'early roll');
        if (t < roll+.25 && front.bottom <= bounds.top) fail(t,'title gone too soon');
        if (t > roll+.267 && front.bottom > bounds.top+1) fail(t,'late roll');
        if (h < .34 && h > 0 && +style('textgrid').opacity < .99) fail(t,'early text fade');
        if (h > .5 && +style('textgrid').opacity > 0) fail(t,'late text fade');
        for (const [name,end] of [['med',1.50],['light',1.633]]) {
            if (h <= 1) continue;
            const r = ripple(name);
            const shown = +r.opacity > 0 && parseFloat(r.scale) > .001;
            if (Math.abs(h-end) > .001 && shown !== (h < end)) fail(t,name+' ripple');
        }
        let visible = false;
        for (const id of ['intro','ambient','exit']) {
            const s=style(id);
            if (+s.opacity<.001) continue;
            visible = true;
            const left = parseFloat(s.backgroundPositionX);
            const index = -left / parseFloat(s.width);
            const key = new URL((mythic ? getComputedStyle(el(id),"::before") : s).backgroundImage.slice(5,-2)).pathname.split('/').pop().slice(0,-4);
            if (index<0 || index>=window.counts[key] || !Number.isInteger(index)) fail(t,'sprite '+key);
            if (mythic && (getComputedStyle(el(id),'::before').backgroundPosition !== s.backgroundPosition ||
                           getComputedStyle(el(id),'::after').backgroundPosition !== s.backgroundPosition))
                fail(t,'highlight or tint offset');
        }
        if (!visible && t>1 && h<1.367) fail(t,'missing sprite');
    }
    return failures;
}"""


def check_layout(page, kind, ratio):
    duration, opening, roll, hide = TYPES[kind]
    load(page, kind, palette='steam')
    if ratio == 1:
        page.evaluate('c => window.counts=c', json.loads((ROOT/'dev/counts.json').read_text()))
        failures = page.evaluate(SCAN, TYPES[kind])
        assert not failures, (kind, failures)
    page.evaluate('window.seek(4.5)')
    pill = page.locator('#pill').bounding_box()
    assert pill['height'] == 100 and pill['width'] <= 630
    assert abs(pill['x'] + pill['width']/2 - 430) <= 1
    if kind in ('plat','set'):
        light = page.locator('.fbau').bounding_box()
        assert abs(light['y'] + light['height']/2 - pill['y'] - 50) < 1
        assert light['width'] <= min(624, pill['width']*1.5)+1
    held = frame(page, 4.5, f'{kind}-{ratio}')
    if kind == 'plat' and ratio == 1:
        # A blocked file:// mask used to leave the star grayscale. Test real pixels.
        style = page.add_style_tag(content='body[plat] #xb .fb::before { filter:none }')
        gray = frame(page, 4.5, 'untinted')
        style.evaluate('el=>el.remove()')
        assert sum(ImageChops.difference(held, gray).convert('L').histogram()[10:]) > 500
    if ratio == 1:
        for t in [opening+1/60, 2.7, roll+.267, roll+.9, hide, hide+.35, hide+.55, hide+1.45]:
            frame(page, t, kind)
        # The window must be transparent after the final ripple.
        before = frame(page,0,kind+'-start')
        after = frame(page,hide+1.65,kind+'-tail')
        assert not ImageChops.difference(before,after).getbbox(), kind
        load(page, kind, ss=1)
        first = frame(page,.25,kind+'-ss')
        last = frame(page,duration-.1,kind+'-ss')
        # Chromium occasionally varies edge rounding on translucent pixels by 1-2 levels.
        assert max(hi for _,hi in ImageChops.difference(first, last).getextrema()) <= 2
        assert page.locator('#title').inner_text()


check_strips()
with sync_playwright() as pw:
    browser = pw.chromium.launch(channel=args.browser, args=['--disable-gpu'])
    for ratio in [1,1.25,1.5,2]:
        page = browser.new_page(viewport=dict(width=860, height=440), device_scale_factor=ratio)
        page.on('pageerror', lambda e: errors.append(str(e)))
        page.on('requestfailed', lambda r: errors.append(r.url))
        if ratio == 1:
            check_controls(page)
            check_audio(page)
            check_regular_durations(page)
            check_shadow(page)
            base = page.evaluate("Array.from(document.styleSheets, s => s.href || '')")
            print('SAN styles:', [s.split('/')[-1] for s in base if 'customfiles' in s])
        for kind in TYPES:
            check_layout(page,kind,ratio)
        for theme, title in [('accent','X'),('steam','A very long title ' * 6),('build','Lantern Hollow')]:
            load(page,'plat',title=title,unlockmsg=title,desc=title,palette=theme,bg='light')
            frame(page, 5.1, f'{theme}-{ratio}')
            assert page.locator('#pill').bounding_box()['width'] <= 630
        print('Passed', ratio, 'x', ', '.join(TYPES))
        page.close()
    browser.close()
assert not errors, errors
print('Verified', sum(60*t[0]+1 for t in TYPES.values()), 'timeline samples')
