# Rebuilds the generated art and sound in assets/.  Run from the repo root: python3 tools/make_assets.py
import os, wave
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

rng = np.random.default_rng(7)
def path(*p):
    f = os.path.join('assets', *p); os.makedirs(os.path.dirname(f), exist_ok=True); return f
def tint(alpha, color):
    a = (np.clip(alpha, 0, 1) * 255).astype(np.uint8)
    img = np.zeros(a.shape + (4,), np.uint8); img[..., :3] = color; img[..., 3] = a
    return Image.fromarray(img)
def noise(w, h, cell):
    small = Image.fromarray((rng.random((h // cell + 2, w // cell + 2)) * 255).astype(np.uint8))
    return np.asarray(small.resize((w, h), Image.BICUBIC), float) / 255
def blob(w, h, sx=1.0, sy=1.0):
    y, x = np.mgrid[0:h, 0:w]
    return np.clip(1 - np.hypot((x - w / 2) / (w / 2 * sx), (y - h / 2) / (h / 2 * sy)), 0, 1)
def shape(size, draw):
    big = Image.new('L', (size[0] * 4, size[1] * 4), 0)
    draw(ImageDraw.Draw(big), 4)
    return np.asarray(big.resize(size, Image.LANCZOS), float) / 255
def poly(pts, size=(256, 256)):
    return shape(size, lambda d, k: d.polygon([(x * k, y * k) for x, y in pts], fill=255))

for i in range(1, 5):
    a = blob(512, 256) * 1.8 + noise(512, 256, 48) * 0.9 + noise(512, 256, 16) * 0.35 - 1.15
    tint(a * (blob(512, 256) > 0), (245, 247, 252)).save(path('02_sky_weather', 'clouds', f'cloud_{i:02}.png'))
rain = shape((256, 512), lambda d, k: [d.line([(x*k, y*k), ((x-4)*k, (y+22)*k)], fill=170, width=4) for x, y in rng.random((140, 2)) * (256, 490)])
tint(rain, (190, 210, 235)).save(path('02_sky_weather', 'rain_lightning', 'rain_streaks.png'))
for i in range(1, 4):
    xs = 128 + np.cumsum(rng.uniform(-28, 28, 16)); pts = list(zip(xs, range(0, 512, 32)))
    bolt = shape((256, 512), lambda d, k: d.line([(x*k, y*k) for x, y in pts], fill=255, width=5*k))
    glow = np.asarray(Image.fromarray((bolt * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(9)), float) / 255
    tint(bolt + glow * 2, (220, 232, 255)).save(path('02_sky_weather', 'rain_lightning', f'lightning_{i:02}.png'))
tint(blob(512, 256) * noise(512, 256, 64) * 1.3, (205, 215, 225)).save(path('02_sky_weather', 'fog_wind', 'sea_mist.png'))
tint(blob(512, 64, 1, 0.3) * noise(512, 64, 20), (255, 255, 255)).save(path('02_sky_weather', 'fog_wind', 'wind_streak.png'))

sea = {
    'fish': ((60, 130, 170), [(40,128),(90,92),(160,96),(200,122),(232,92),(224,128),(232,164),(200,134),(160,160),(90,164)]),
    'shark': ((90, 105, 118), [(16,132),(90,104),(120,56),(142,104),(200,118),(240,70),(226,128),(236,170),(198,136),(132,156),(118,190),(100,154),(52,148)]),
    'dolphin': ((105, 130, 160), [(14,140),(48,126),(80,96),(124,82),(150,48),(154,88),(196,110),(228,150),(250,140),(238,172),(250,196),(222,174),(186,142),(130,128),(108,160),(92,126),(56,138)]),
    'whale': ((55, 75, 100), [(14,140),(30,100),(90,80),(160,96),(206,120),(224,86),(250,76),(236,112),(252,140),(224,132),(180,160),(100,178),(40,170)]),
    'seabird': ((240, 240, 240), [(10,100),(80,90),(128,130),(176,90),(246,100),(180,112),(134,156),(122,156),(76,112)]),
}
for name, (color, pts) in sea.items():
    tint(poly(pts), color).save(path('03_marine_life', name + '.png'))
turtle = shape((256, 256), lambda d, k: [d.ellipse([v*k for v in b], fill=255) for b in
    [(68,60,188,196),(108,20,148,70),(28,64,92,104),(164,64,228,104),(48,164,92,212),(164,164,208,212)]])
tint(turtle, (70, 115, 70)).save(path('03_marine_life', 'turtle.png'))

flag = Image.new('RGBA', (384, 256), (20, 18, 20, 255)); d = ImageDraw.Draw(flag); bone = (232, 224, 205)
for a, b in [((110,170),(274,230)), ((274,170),(110,230))]:
    d.line([a, b], fill=bone, width=18)
d.ellipse([132, 34, 252, 150], fill=bone); d.rectangle([162, 128, 222, 176], fill=bone)
for box in [(152,78,184,112), (200,78,232,112), (184,116,200,136)]:
    d.ellipse(box, fill=(20, 18, 20))
flag.save(path('05_ships_pirate_props', 'jolly_roger.png'))
y, x = np.mgrid[0:256, 0:256]
rope = Image.fromarray(np.dstack([150 + 60*np.sin((x+y)/8), 112 + 50*np.sin((x+y)/8), 68 + 35*np.sin((x+y)/8)]).astype(np.uint8))
rope.save(path('05_ships_pirate_props', 'rope_twist.png'))
canvas = 205 + noise(256, 256, 3) * 35 - ((x % 64) < 2) * 40
Image.fromarray(np.dstack([canvas, canvas * 0.95, canvas * 0.82]).clip(0, 255).astype(np.uint8)).save(path('05_ships_pirate_props', 'sail_canvas.png'))

gold, ink = (235, 190, 70), (40, 24, 10)
def icon(name, fn):
    img = Image.new('RGBA', (512, 512)); fn(ImageDraw.Draw(img)); img.resize((128, 128), Image.LANCZOS).save(path('06_ui_hud', name + '.png'))
icon('coin', lambda d: [d.ellipse([40,40,472,472], fill=gold, outline=ink, width=24), d.ellipse([130,130,382,382], outline=ink, width=20)])
icon('anchor', lambda d: [d.line([(256,120),(256,440)], fill=gold, width=44), d.ellipse([206,40,306,140], outline=gold, width=30), d.line([(160,190),(352,190)], fill=gold, width=36), d.arc([86,200,426,440], 0, 180, fill=gold, width=44)])
icon('x_mark', lambda d: [d.line([(90,90),(422,422)], fill=(170,20,12), width=80), d.line([(422,90),(90,422)], fill=(170,20,12), width=80)])
icon('compass', lambda d: [d.ellipse([20,20,492,492], outline=gold, width=20), d.polygon([(256,40),(300,256),(212,256)], fill=(170,20,12)), d.polygon([(256,472),(300,256),(212,256)], fill=gold), d.polygon([(40,256),(256,226),(256,286)], fill=gold), d.polygon([(472,256),(256,226),(256,286)], fill=gold)])

tint(blob(128, 128) ** 1.5, (255, 255, 255)).save(path('07_particles_vfx', 'soft_dot.png'))
tint(blob(128, 128) * noise(128, 128, 14) * 2, (200, 200, 200)).save(path('07_particles_vfx', 'smoke_puff.png'))
tint(blob(128, 128, 1, 0.08) + blob(128, 128, 0.08, 1) + blob(128, 128, 0.25, 0.25), (255, 235, 160)).save(path('07_particles_vfx', 'sparkle.png'))
tint(np.clip(1 - np.abs(blob(128, 128) - 0.3) * 9, 0, 1), (220, 240, 255)).save(path('07_particles_vfx', 'ripple_ring.png'))

R = 22050
def t(s): return np.arange(int(R * s)) / R
def save(name, s):
    s = s / max(np.abs(s).max(), 1e-6) * 0.8
    with wave.open(path('09_audio_music', name + '.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((s * 32767).astype('<i2').tobytes())
def smooth(n, k): return np.convolve(rng.uniform(-1, 1, n), np.ones(k) / k, 'same')
x = t(8); waves_ = smooth(len(x), 14) * (0.35 + 0.65 * np.sin(np.pi * x / 4) ** 2); save('ocean_waves_loop', waves_)
g = t(1.4); cry = np.zeros_like(g)
for start in (0.0, 0.45, 0.85):
    m = (g >= start) & (g < start + 0.35); u = g[m] - start
    cry[m] = np.sin(2*np.pi*(1500*u - 900*u*u) + 3*np.sin(2*np.pi*30*u)) * np.sin(np.pi*u/0.35)
save('seagull', cry)
c = t(0.5); save('coin_pickup', np.where(c < 0.08, np.sin(2*np.pi*988*c), np.sin(2*np.pi*1319*c)) * np.exp(-6*c))
h = t(4); save('thunder', smooth(len(h), 90) * np.exp(-h) * np.clip(h * 8, 0, 1))
# A short original sea tune
tune = [(62,1),(65,1),(69,2),(67,1),(65,1),(64,2),(62,1),(64,1),(65,1),(67,1),(69,2),(62,2)] * 2
out = []
for note, beats in tune:
    n = t(beats * 0.3); f = 440 * 2 ** ((note - 69) / 12)
    env = np.minimum(1, n * 40) * np.exp(-1.5 * n) * np.minimum(1, (n[-1] - n) * 40)
    out.append((np.sin(2*np.pi*f*n) + 0.3*np.sin(4*np.pi*f*n) + 0.45*np.sin(np.pi*f*n)) * env)
save('sea_shanty_theme', np.concatenate(out))
