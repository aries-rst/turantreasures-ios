"""Store pictures: a simulator screen in a golden frame with a title. store_pics.py <folder with png> (see tools/shots.txt)"""
import os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageEnhance
src, W, H = sys.argv[1], 1320, 2868
FONT = "/usr/share/fonts/truetype/google-fonts/ofl/playfairdisplay/PlayfairDisplay[wght].ttf"
T = [("blast", "4_shahrisabz", "Три в ряд на\nШёлковом пути", "Match three on\nthe Silk Road"), ("map1", "6_termez", "60 уровней\nс караваном", "60 levels with\nyour caravan"),
     ("city", "5_kokand", "Соберите шесть\nсокровищ", "Restore six\nlost treasures"), ("world", "3_khiva", "Шесть древних\nгородов", "Six ancient\ncities"),
     ("game6", "1_samarkand", "Особые фишки\nи солнце", "Special tiles and\nthe power of the sun"), ("game3", "4_shahrisabz", "Замки, лёд и\nчетыре инструмента", "Locks, ice and\nfour tools"),
     ("intro", "6_termez", "История каждого\nгорода", "The story of\nevery city"), ("reward", "1_samarkand", "Небесный конь\nв награду", "Win the\nheavenly horse")]
for loc, lang, col in (("ru", "ru", 2), ("en-US", "en", 3)):
    os.makedirs(f"store/{loc}", exist_ok=True)
    for n, t in enumerate(T, 1):
        bg = Image.open(f"Turan/Res/bg_{t[1]}.webp").convert("RGB"); k = max(W / bg.width, H / bg.height)
        bg = bg.resize((round(bg.width * k) + 1, round(bg.height * k) + 1)); bg = bg.crop(((bg.width - W) // 2, 0, (bg.width - W) // 2 + W, H)).filter(ImageFilter.GaussianBlur(14))
        bg = Image.blend(ImageEnhance.Brightness(bg).enhance(0.75), Image.new("RGB", (W, H), (11, 23, 48)), 0.45)
        shot = Image.open(f"{src}/{t[0]}_{lang}.png").convert("RGB"); w = 1080; h = round(shot.height * w / shot.width); shot = shot.resize((w, h), Image.LANCZOS)
        x, y, r = (W - w) // 2, H - h - 70, 90
        sh = Image.new("RGBA", (W, H)); ImageDraw.Draw(sh).rounded_rectangle((x - 10, y + 10, x + w + 10, y + h + 30), r, fill=(0, 0, 0, 190)); bg.paste(sh.convert("RGB"), (0, 0), sh.split()[3].filter(ImageFilter.GaussianBlur(30)))
        d = ImageDraw.Draw(bg); d.rounded_rectangle((x - 14, y - 14, x + w + 14, y + h + 14), r + 14, fill=(122, 82, 16)); d.rounded_rectangle((x - 11, y - 11, x + w + 11, y + h + 11), r + 11, fill=(255, 216, 121))
        m = Image.new("L", (w * 2, h * 2)); ImageDraw.Draw(m).rounded_rectangle((0, 0, w * 2 - 1, h * 2 - 1), r * 2, fill=255); bg.paste(shot, (x, y), m.resize((w, h), Image.LANCZOS))
        size = 118
        while True:
            f = ImageFont.truetype(FONT, size); f.set_variation_by_axes([800])
            if max(d.textlength(s, font=f) for s in t[col].split("\n")) <= W - 100: break
            size -= 4
        lh = round(size * 1.16); top = (y - 14 - lh * 2) // 2
        for i, s in enumerate(t[col].split("\n")): d.text((W // 2, top + i * lh + lh // 2), s, font=f, anchor="mm", fill=(255, 231, 163), stroke_width=5, stroke_fill=(44, 26, 2))
        bg.save(f"store/{loc}/{n:02d}_{t[0]}.jpg", quality=90)
