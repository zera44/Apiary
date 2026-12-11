"""Аудит: зі знімків test_bench/full_audit_test.dart - аркуші-зведення (JPEG)
і вивід у журнал CI (звіт і аркуші base64 між мітками), бо артефакти
не завжди можна завантажити.
python3 tool/audit_sheets.py <audit_out> <lang>"""
import base64, io, json, os, sys
from PIL import Image, ImageDraw

src, lang = sys.argv[1], sys.argv[2]
recs = [json.loads(l) for l in open(os.path.join(src, f'report_{lang}.jsonl'), encoding='utf-8')]
for r in recs:
    print('AUDITREC ' + json.dumps({k: v for k, v in r.items() if k != 'shots'}, ensure_ascii=False))
by = {}
for r in recs:
    by.setdefault(r['screen'], []).append(r)
W = 150


def emit(name, im):
    b = io.BytesIO()
    im.save(b, 'JPEG', quality=62)
    data = base64.b64encode(b.getvalue()).decode()
    print(f'AUDITIMG-BEGIN {name}')
    for i in range(0, len(data), 4000):
        print('AUDITIMG ' + data[i:i + 4000])
    print(f'AUDITIMG-END {name}')


for scr, rs in by.items():
    tiles = []
    for size in ['360x780', '412x915', '915x412']:
        line = []
        for r in sorted([r for r in rs if r['size'] == size], key=lambda r: r['font']):
            shots = r.get('shots') or []
            p = os.path.join(src, shots[0]) if shots else ''
            if not p or not os.path.exists(p):
                continue
            im = Image.open(p).convert('RGB')
            w = W if im.width < im.height else W * 2
            line.append((r, im.resize((w, int(im.height * w / im.width)))))
        if line:
            tiles.append(line)
    if not tiles:
        continue
    width = max(sum(im.width + 6 for _, im in l) for l in tiles) + 6
    height = sum(max(im.height for _, im in l) + 22 for l in tiles) + 6
    sheet = Image.new('RGB', (width, height), (40, 34, 30))
    d = ImageDraw.Draw(sheet)
    y = 6
    for l in tiles:
        x = 6
        for r, im in l:
            d.text((x, y), f"{r['size']} f{r['font'] + 1}", fill=(240, 170, 60))
            sheet.paste(im, (x, y + 16))
            x += im.width + 6
        y += max(im.height for _, im in l) + 22
    emit(f'{scr}.jpg', sheet)
    big = [r for r in rs if r['size'] == '360x780' and r['font'] == 4]
    if big and len(big[0].get('shots') or []) > 1:
        ims = [Image.open(os.path.join(src, s)).convert('RGB') for s in big[0]['shots'] if os.path.exists(os.path.join(src, s))]
        ims = [im.resize((W + 40, int(im.height * (W + 40) / im.width))) for im in ims]
        sh = Image.new('RGB', (sum(i.width + 6 for i in ims) + 6, max(i.height for i in ims) + 12), (40, 34, 30))
        x = 6
        for im in ims:
            sh.paste(im, (x, 6))
            x += im.width + 6
        emit(f'{scr}__pages_f5.jpg', sh)
