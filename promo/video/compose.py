"""Builds the GoNurse how-to video from the phone clips in raw/.

Each scene: a 1920x1080 card (step, title, what to do) with the phone
recording on the right and a red ring wherever a tap happened.
Run: python -I compose.py   ->  build/GoNurse_how_to_use.mp4
"""

import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
RAW = HERE / 'raw'
BUILD = HERE / 'build'
BUILD.mkdir(exist_ok=True)
W, H = 1920, 1080
FPS = 30

BG = (251, 246, 241)
INK = (31, 26, 23)
BODY = (90, 78, 70)
RED = (209, 40, 36)
BROWN = (186, 119, 73)
LINE = (228, 218, 208)

FONTS = Path('C:/Windows/Fonts')


def font(name, size):
    return ImageFont.truetype(str(FONTS / name), size)


BOLD = 'segoeuib.ttf'
REG = 'segoeui.ttf'
SEMI = 'seguisb.ttf' if (FONTS / 'seguisb.ttf').exists() else BOLD

# Phone recording: crop off the status bar and gesture bar, then scale.
CROP_X, CROP_Y, CROP_W, CROP_H = 16, 112, 1048, 2192
PH_H = 984
SCALE = PH_H / CROP_H
PH_W = round(CROP_W * SCALE) // 2 * 2
PH_X, PH_Y = 1250, (H - PH_H) // 2

RING = 74


def wrap(draw, text, f, width):
    lines = []
    for para in text.split('\n'):
        words, line = para.split(), ''
        for w in words:
            test = f'{line} {w}'.strip()
            if draw.textlength(test, font=f) <= width:
                line = test
            else:
                lines.append(line)
                line = w
        lines.append(line)
    return lines


def text_block(draw, x, y, step, title, body, width=900, note=None):
    if step:
        draw.text((x, y), step.upper(), font=font(SEMI, 30), fill=BROWN)
        y += 62
    f = font(BOLD, 72)
    for line in wrap(draw, title, f, width):
        draw.text((x, y), line, font=f, fill=INK)
        y += 88
    y += 26
    f = font(REG, 38)
    for line in wrap(draw, body, f, width):
        draw.text((x, y), line, font=f, fill=BODY)
        y += 56
    if note:
        y += 24
        f = font(REG, 30)
        for line in wrap(draw, note, f, width):
            draw.text((x, y), line, font=f, fill=BROWN)
            y += 44


def logo(size):
    im = Image.open(HERE.parent / 'icon.png').convert('RGBA')
    # Keep only the rounded tile: the file has white corners around it.
    big = 4 * size
    im = im.resize((big, big), Image.LANCZOS)
    box = im.getbbox()
    mask = Image.new('L', (big, big), 0)
    w = [x for x in range(big) if im.getpixel((x, big // 2))[:3] < (240, 240, 240)]
    left, right = (w[0], w[-1]) if w else (0, big - 1)
    ImageDraw.Draw(mask).rounded_rectangle((left, left, right, right), radius=(right - left) * 0.22, fill=255)
    im.putalpha(mask)
    im = im.crop((left, left, right + 1, right + 1))
    return im.resize((size, size), Image.LANCZOS)


def shadow_frame(im, x, y, w, h):
    """A soft shadow and a thin border around the phone or the site picture."""
    sh = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    d.rectangle((x + 6, y + 14, x + w + 6, y + h + 14), fill=(60, 40, 30, 60))
    sh = sh.filter(ImageFilter.GaussianBlur(18))
    im.alpha_composite(sh)
    d = ImageDraw.Draw(im)
    d.rectangle((x - 3, y - 3, x + w + 2, y + h + 2), outline=LINE, width=3)
    d.rectangle((x, y, x + w - 1, y + h - 1), fill=(255, 255, 255))


def card_scene(step, title, body, note=None):
    im = Image.new('RGBA', (W, H), BG + (255,))
    shadow_frame(im, PH_X, PH_Y, PH_W, PH_H)
    d = ImageDraw.Draw(im)
    im.alpha_composite(logo(64), (120, 90))
    d.text((200, 98), 'GoNurse', font=font(BOLD, 40), fill=INK)
    text_block(d, 120, 300, step, title, body, note=note)
    return im


def ring_png():
    s = RING * 4
    im = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((8, 8, s - 8, s - 8), fill=RED + (70,), outline=RED + (235,), width=22)
    im = im.resize((RING, RING), Image.LANCZOS)
    p = BUILD / 'ring.png'
    im.save(p)
    return p


def run(args):
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode:
        print(r.stderr[-3000:])
        sys.exit(1)


def encode_still(png, seconds, out):
    run(['ffmpeg', '-y', '-v', 'error', '-loop', '1', '-t', str(seconds), '-i', str(png),
         '-vf', f'fps={FPS},format=yuv420p,fade=in:st=0:d=0.4,fade=out:st={seconds - 0.4}:d=0.4',
         '-c:v', 'libx264', '-crf', '18', '-preset', 'medium', '-r', str(FPS), str(out)])


def taps(name):
    p = RAW / f'{name}.taps'
    if not p.exists():
        return []
    out = []
    for line in p.read_text().split('\n'):
        if line.strip():
            t, x, y = line.split()
            out.append((float(t), int(x), int(y)))
    return out


def encode_clip(card_png, name, out, start=0.0, end=None, hold=1.6, boxes=()):
    """boxes: (x1, y1, x2, y2) in phone pixels, painted white (hides personal details)."""
    ring = ring_png()
    src = RAW / f'{name}.mp4'
    pre = []
    for x1, y1, x2, y2 in boxes:
        pre.append(f'drawbox=x={x1}:y={y1}:w={x2 - x1}:h={y2 - y1}:color=white:t=fill')
    trim = f'trim=start={start}' + (f':end={end}' if end else '') + ',setpts=PTS-STARTPTS'
    chain = ','.join([f'fps={FPS}', trim] + pre + [
        f'crop={CROP_W}:{CROP_H}:{CROP_X}:{CROP_Y}',
        f'scale={PH_W}:{PH_H}:flags=lanczos',
        f'tpad=stop_mode=clone:stop_duration={hold}',
    ])
    filt = [f'[1:v]{chain}[ph]', '[0:v][ph]overlay=x=%d:y=%d:shortest=1[v0]' % (PH_X, PH_Y)]
    last = 'v0'
    for i, (t, x, y) in enumerate(taps(name)):
        t -= start
        if t < 0 or (end and t > end - start):
            continue
        cx = PH_X + (x - CROP_X) * SCALE - RING / 2
        cy = PH_Y + (y - CROP_Y) * SCALE - RING / 2
        a, b = t + 0.1, t + 0.8
        filt.append(f"[{last}][2:v]overlay=x={cx:.0f}:y={cy:.0f}:enable='between(t,{a:.2f},{b:.2f})'[v{i + 1}]")
        last = f'v{i + 1}'
    dur = float(subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of',
                                'csv=p=0', str(src)], capture_output=True, text=True).stdout)
    total = (min(end, dur) if end else dur) - start + hold
    filt.append(f'[{last}]format=yuv420p,fade=in:st=0:d=0.4,fade=out:st={total - 0.4:.2f}:d=0.4[out]')
    run(['ffmpeg', '-y', '-v', 'error', '-loop', '1', '-i', str(card_png), '-i', str(src),
         '-loop', '1', '-i', str(ring), '-filter_complex', ';'.join(filt), '-map', '[out]',
         '-t', f'{total:.2f}', '-c:v', 'libx264', '-crf', '18', '-preset', 'medium',
         '-r', str(FPS), str(out)])


def intro():
    im = Image.new('RGBA', (W, H), BG + (255,))
    d = ImageDraw.Draw(im)
    im.alpha_composite(logo(200), ((W - 200) // 2, 200))
    def centre(text, f, y, fill):
        d.text(((W - d.textlength(text, font=f)) / 2, y), text, font=f, fill=fill)
    centre('GoNurse', font(BOLD, 120), 430, INK)
    centre('How to use the app, step by step', font(REG, 52), 600, BODY)
    centre('FOR THE ETHIOPIAN NURSING EXIT EXAM', font(SEMI, 32), 720, BROWN)
    return im


def install():
    im = Image.new('RGBA', (W, H), BG + (255,))
    site = Image.open(BUILD / 'site.png').convert('RGBA')
    sw, sh = 880, 550
    site = site.resize((sw, sh), Image.LANCZOS)
    x, y = 940, (H - sh) // 2 + 40
    shadow_frame(im, x, y, sw, sh)
    im.alpha_composite(site, (x, y))
    d = ImageDraw.Draw(im)
    im.alpha_composite(logo(64), (120, 90))
    d.text((200, 98), 'GoNurse', font=font(BOLD, 40), fill=INK)
    text_block(d, 120, 300, 'Step 1', 'Install GoNurse',
               'Open xvolv.github.io/gonurse-apk on your phone and tap Download for Android. '
               'Open the file and allow the install.', width=760,
               note='After that it works without internet.')
    return im


def outro():
    im = Image.new('RGBA', (W, H), BG + (255,))
    d = ImageDraw.Draw(im)
    im.alpha_composite(logo(160), ((W - 160) // 2, 190))
    def centre(text, f, y, fill):
        d.text(((W - d.textlength(text, font=f)) / 2, y), text, font=f, fill=fill)
    centre('Get GoNurse', font(BOLD, 100), 390, INK)
    centre('xvolv.github.io/gonurse-apk', font(BOLD, 64), 540, RED)
    centre('Pharmacology is free to read. Unlock everything with Telebirr.', font(REG, 42), 670, BODY)
    centre('Good luck on your exit exam.', font(SEMI, 36), 770, BROWN)
    return im


SCENES = [
    ('01_home', 'Step 2', 'Home',
     'Your notes, practice questions and the latest exit exam news, all in one place.', None, {}),
    ('02_library', 'Step 3', 'Read the notes',
     'Tap Study Notes, choose a course, then a unit. Scroll to read. Swipe left or right for the next unit.',
     None, {}),
    ('03_ask', 'Step 4', 'Ask AI about any part',
     'Double-tap a paragraph, then tap ChatGPT or DeepSeek. Hold the button to choose: '
     'Explain in Amharic, Simpler, or Quiz me.', None, {}),
    ('04_pen', 'Step 5', 'Mark your notes',
     'Tap the pen. Highlight, underline, undo, or clear all marks on the note.', None, {}),
    ('05_practice', 'Step 6', 'Practice by unit',
     'In Practice, choose a course and a unit. Tap an answer: you see the right one and why each option is right or wrong.',
     None, {}),
    ('06_papers', 'Step 7', 'Past exam papers',
     'Choose a paper by year. Practice shows the answer after each question. Exam mode is timed, like the real exam.',
     None, {}),
    ('07_mock', 'Step 8', 'Mock exam, like the real one',
     'Timer, flag question, question grid, then Submit all and finish. You get your score by subject and a review of every answer.',
     'For this demo we answered only two questions, so the score is low.', {}),
    ('08_unlock', 'Step 9', 'Unlock everything',
     'Send the price shown with Telebirr. Then paste the SMS from 127, or add a screenshot of the receipt, and tap Send.',
     None, {'end': 22.3, 'hold': 2.5,
            'boxes': [(150, 1760, 1000, 1890), (150, 1952, 1000, 2080)]}),
    ('09_settings', 'Step 10', 'Settings',
     'Switch to dark mode, choose ChatGPT or DeepSeek for Ask AI, and check for updates.', None, {}),
]


def main():
    parts = []
    p = BUILD / 'intro.png'; intro().save(p)
    encode_still(p, 4, BUILD / '00_intro.mp4'); parts.append(BUILD / '00_intro.mp4')
    p = BUILD / 'install.png'; install().save(p)
    encode_still(p, 7, BUILD / '00_install.mp4'); parts.append(BUILD / '00_install.mp4')
    for name, step, title, body, note, opts in SCENES:
        card = BUILD / f'{name}.png'
        card_scene(step, title, body, note).save(card)
        out = BUILD / f'{name}.mp4'
        encode_clip(card, name, out, **opts)
        parts.append(out)
        print('built', name, flush=True)
    p = BUILD / 'outro.png'; outro().save(p)
    encode_still(p, 6, BUILD / '99_outro.mp4'); parts.append(BUILD / '99_outro.mp4')
    lst = BUILD / 'list.txt'
    lst.write_text(''.join(f"file '{x.as_posix()}'\n" for x in parts))
    final = BUILD / 'GoNurse_how_to_use.mp4'
    run(['ffmpeg', '-y', '-v', 'error', '-f', 'concat', '-safe', '0', '-i', str(lst),
         '-c', 'copy', '-movflags', '+faststart', str(final)])
    print('done', final)


if __name__ == '__main__':
    main()
