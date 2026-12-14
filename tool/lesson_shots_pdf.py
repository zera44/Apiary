"""Знімки кроків уроків -> по одному PDF на рівень шрифту (сторінка = крок)."""
import json, os, sys, hashlib
from PIL import Image, ImageDraw, ImageFont

src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)
ORDER = ['basics', 'apiaries', 'params', 'templates', 'qr', 'stock', 'finance', 'assistant', 'settings', 'feedback']
NAMES = {'basics': 'Базові поняття', 'apiaries': 'Мої пасіки', 'params': 'Групи показників', 'templates': 'Шаблони',
         'qr': 'QR-код', 'stock': 'Склад', 'finance': 'Фінанси', 'assistant': 'ШІ-помічник',
         'settings': 'Налаштування', 'feedback': "Зворотний зв'язок"}
recs = [json.loads(l) for l in open(os.path.join(src, 'index.jsonl'), encoding='utf-8')]
try:
    font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 22)
except Exception:
    font = ImageFont.load_default()
for lvl in sorted({r['font'] for r in recs}):
    pages, report = [], []
    for lid in ORDER:
        rs = [r for r in recs if r['font'] == lvl and r['lesson'] == lid]
        seen, n = set(), 0
        for r in rs:
            p = os.path.join(src, r['file'])
            if not os.path.exists(p):
                continue
            im = Image.open(p).convert('RGB')
            h = hashlib.md5(im.tobytes()).hexdigest()
            if h in seen:
                continue
            seen.add(h)
            n += 1
            bar = Image.new('RGB', (im.width, 44), (30, 30, 30))
            ImageDraw.Draw(bar).text((12, 9), f"{NAMES[lid]} - крок {n}", fill=(255, 200, 60), font=font)
            page = Image.new('RGB', (im.width, im.height + 44), (0, 0, 0))
            page.paste(bar, (0, 0)); page.paste(im, (0, 44))
            pages.append(page)
        report.append(f"{NAMES[lid]}: {n}")
    print('font', lvl, '; '.join(report))
    if pages:
        pages[0].save(os.path.join(dst, f'lessons_font{lvl}.pdf'), save_all=True, append_images=pages[1:], resolution=100)
