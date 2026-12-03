"""يولّد أيقونات التطبيق من تصميم شعار أرباحي (نفس رسم ArbahiLogo في الواجهة).
الاستخدام: python3 tool/make_icons.py  (من جذر المشروع)"""
import os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = 1024

def logo(size=S, rounded=False):
    img = Image.new('RGBA', (size, size))
    # تدرج أخضر داكن
    top, bottom = (0x13, 0x73, 0x4D), (0x0B, 0x4D, 0x33)
    grad = Image.new('RGBA', (size, size))
    gd = ImageDraw.Draw(grad)
    for y in range(size):
        t = y / size
        gd.line([(0, y), (size, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
    if rounded:
        mask = Image.new('L', (size, size), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, size, size], radius=int(size * 0.22), fill=255)
        img.paste(grad, (0, 0), mask)
    else:
        img = grad
    w = h = size
    bw = w * 0.12
    base = h * 0.76
    bars = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    bd = ImageDraw.Draw(bars)
    for i, hh in enumerate([0.22, 0.34, 0.48]):
        x = w * (0.24 + i * 0.2)
        bd.rounded_rectangle([x, base - h * hh, x + bw, base], radius=int(bw / 3), fill=(255, 255, 255, 90))
    img = Image.alpha_composite(img, bars)
    d = ImageDraw.Draw(img)
    pts = [(w * 0.2, h * 0.6), (w * 0.42, h * 0.44), (w * 0.56, h * 0.52), (w * 0.8, h * 0.26)]
    lw = int(w * 0.07)
    d.line(pts, fill='white', width=lw, joint='curve')
    for p in pts:
        d.ellipse([p[0] - lw / 2, p[1] - lw / 2, p[0] + lw / 2, p[1] + lw / 2], fill='white')
    r = w * 0.06
    d.ellipse([pts[-1][0] - r, pts[-1][1] - r, pts[-1][0] + r, pts[-1][1] + r], fill='white')
    return img

master = logo()
master.convert('RGB').save(os.path.join(ROOT, 'assets/branding/icon-1024.png'))
logo(rounded=True).save(os.path.join(ROOT, 'assets/branding/logo-rounded.png'))

android = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
for k, px in android.items():
    master.resize((px, px), Image.LANCZOS).convert('RGB').save(
        os.path.join(ROOT, f'android/app/src/main/res/mipmap-{k}/ic_launcher.png'))

ios_dir = os.path.join(ROOT, 'ios/Runner/Assets.xcassets/AppIcon.appiconset')
for f in os.listdir(ios_dir):
    if f.endswith('.png'):
        dims = f.replace('Icon-App-', '').replace('.png', '')
        base, scale = dims.split('@')
        px = round(float(base.split('x')[0]) * int(scale.rstrip('x')))
        # iOS يرفض الشفافية في أيقونة التطبيق
        master.resize((px, px), Image.LANCZOS).convert('RGB').save(os.path.join(ios_dir, f))

for f in ['web/favicon.png', 'web/icons/Icon-192.png', 'web/icons/Icon-512.png',
          'web/icons/Icon-maskable-192.png', 'web/icons/Icon-maskable-512.png']:
    p = os.path.join(ROOT, f)
    if os.path.exists(p):
        px = Image.open(p).size[0]
        master.resize((px, px), Image.LANCZOS).convert('RGB').save(p)
print('icons generated')
