"""Contact sheets of a recorded take: python take_sheets.py <frames_dir> <fps> <start_frame> <every_s> <out_prefix>
Labels each tile with seconds since the take started."""
import sys, glob, os
from PIL import Image, ImageDraw

d, fps, start, every, out = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), float(sys.argv[4]), sys.argv[5]
frames = sorted(glob.glob(os.path.join(d, "f*.png")))
picks = []
k = 0
while True:
    idx = start + int(round(k * every * fps))
    if idx >= len(frames):
        break
    picks.append((k * every, frames[idx]))
    k += 1
W, H, COLS = 640, 360, 4
for s in range(0, len(picks), 12):
    part = picks[s:s + 12]
    rows = (len(part) + COLS - 1) // COLS
    sheet = Image.new("RGB", (COLS * W, rows * H))
    dr = ImageDraw.Draw(sheet)
    for i, (sec, f) in enumerate(part):
        im = Image.open(f).convert("RGB").resize((W, H), Image.LANCZOS)
        x, y = (i % COLS) * W, (i // COLS) * H
        sheet.paste(im, (x, y))
        dr.rectangle([x, y, x + 64, y + 18], fill=(0, 0, 0))
        dr.text((x + 4, y + 3), "%.0fs" % sec, fill=(255, 255, 0))
    sheet.save("%s_%d.png" % (out, s // 12))
print(len(picks), "tiles from", len(frames), "frames")
