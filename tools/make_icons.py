from PIL import Image, ImageDraw, ImageFont
import os
im = Image.new('RGB', (1024, 1024), (20, 20, 28)); d = ImageDraw.Draw(im)
d.rectangle([0, 620, 1024, 1024], fill=(45, 45, 50))
for x in range(0, 1024, 160): d.rectangle([x + 40, 800, x + 120, 830], fill=(230, 230, 220))
for (x, h) in [(60, 420), (300, 520), (560, 380), (780, 560)]:
    d.rectangle([x, 620 - h, x + 200, 620], fill=(170, 170, 165))
    for wy in range(620 - h + 30, 600, 60):
        for wx in range(x + 25, x + 180, 55):
            d.rectangle([wx, wy, wx + 30, wy + 35], fill=(255, 210, 120) if (wx + wy) % 3 else (60, 70, 90))
try:
    f = ImageFont.load_default(size=230)
except TypeError:
    f = ImageFont.load_default()
d.text((512, 880), 'RP', font=f, fill=(230, 30, 30), anchor='mm', stroke_width=12, stroke_fill=(0, 0, 0))
im.save('icon.png')
os.makedirs('icons', exist_ok=True)
for s in [1024, 180, 167, 152, 120, 87, 80, 76, 60, 58, 40]:
    im.resize((s, s), Image.LANCZOS).save(f'icons/{s}.png')
