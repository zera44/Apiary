"""Знімки екранів уроків із полями: дорисувати клавіатуру й скласти по 2 в ряд."""
import json, os, sys
from PIL import Image, ImageDraw, ImageFont

src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)
recs = [json.loads(l) for l in open(os.path.join(src, 'index.jsonl'), encoding='utf-8')]
try:
    font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 16)
except Exception:
    font = ImageFont.load_default()
out = []
for r in recs:
    p = os.path.join(src, r['file'])
    if not os.path.exists(p):
        continue
    im = Image.open(p).convert('RGB')
    if r['kb']:
        d = ImageDraw.Draw(im)
        top = im.height - int(r['kb'])
        d.rectangle([0, top, im.width, im.height], fill=(233, 232, 223))
        d.text((im.width // 2 - 50, top + 20), 'клавіатура', fill=(90, 90, 90), font=font)
    bar = Image.new('RGB', (im.width, 40), (30, 30, 30))
    bd = ImageDraw.Draw(bar)
    ok = not r['problems']
    bd.text((8, 2), r['file'], fill=(255, 200, 60), font=font)
    bd.text((8, 20), 'ок' if ok else '; '.join(r['problems']), fill=(120, 220, 120) if ok else (255, 90, 90), font=font)
    page = Image.new('RGB', (im.width, im.height + 40))
    page.paste(bar, (0, 0)); page.paste(im, (0, 40))
    name = r['file'].replace('.png', '.jpg')
    page.save(os.path.join(dst, name), quality=80)
    out.append(f"{r['file']}: {'ок' if ok else '; '.join(r['problems'])}")
open(os.path.join(dst, 'summary.txt'), 'w', encoding='utf-8').write('\n'.join(out) + '\n')
print('\n'.join(out))
