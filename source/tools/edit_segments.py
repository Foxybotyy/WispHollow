"""Cut the SEG_START/SEG_END shots out of a tour take and join them with crossfades.
usage: python edit_segments.py <take.avi> <log.txt> <out.mp4> [skip_names...]"""
import re, subprocess, sys, json

FF = r"C:\Users\badfo\AppData\Local\Microsoft\WinGet\Packages\Gyan.FFmpeg_Microsoft.Winget.Source_8wekyb3d8bbwe\ffmpeg-9.0.2-full_build\bin\ffmpeg.exe"
FPS, XF = 60, 0.7
CAP = {"swing": 13.0, "campfire": 12.0}
take, log, out = sys.argv[1:4]
skip = set(sys.argv[4:])

starts, segs = {}, []
for line in ([] if log.endswith(".json") else open(log, encoding="utf-8", errors="ignore")):
    m = re.search(r"SEG_(START|END) (\w+) frame=(\d+)", line)
    if not m:
        continue
    kind, name, fr = m.group(1), m.group(2), int(m.group(3))
    if kind == "START":
        starts[name] = fr
    elif name in starts and name not in skip:
        d = (fr - starts[name]) / FPS
        cut = max(0.0, d - CAP.get(name, 11.5)) * 0.5          # trim long shots evenly at both ends
        segs.append((name, starts[name] / FPS + cut, d - 2 * cut))
if log.endswith(".json"):          # explicit shot list: [[take, start_s, dur_s, name], ...]
    segs = [(x[3], x[1], x[2], x[0]) for x in json.load(open(log))]
else:
    segs = [(n, a, d, take) for n, a, d in segs]
print("segments:", [(n, round(a, 2), round(d, 2)) for n, a, d, _ in segs])

inputs, vf, af = [], [], []
for i, (n, a, d, tk) in enumerate(segs):
    inputs += ["-ss", "%.4f" % a, "-t", "%.4f" % d, "-i", tk]
    vf.append("[%d:v]scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709:"
              "flags=lanczos+accurate_rnd+full_chroma_int,format=yuv420p,setpts=PTS-STARTPTS,fps=60[v%d]" % (i, i))
    af.append("[%d:a]aresample=48000,asetpts=PTS-STARTPTS[a%d]" % (i, i))
# chain crossfades
vlast, alast, t = "v0", "a0", segs[0][2]
for i in range(1, len(segs)):
    off = t - XF
    vf.append("[%s][v%d]xfade=transition=fade:duration=%.2f:offset=%.4f[vx%d]" % (vlast, i, XF, off, i))
    af.append("[%s][a%d]acrossfade=d=%.2f:c1=tri:c2=tri[ax%d]" % (alast, i, XF, i))
    vlast, alast = "vx%d" % i, "ax%d" % i
    t = off + segs[i][2]
total = t
vf.append("[%s]fade=t=in:st=0:d=0.5,fade=t=out:st=%.3f:d=1.2,format=yuv420p[vout]" % (vlast, total - 1.2))
afade = "afade=t=in:st=0:d=0.5,afade=t=out:st=%.3f:d=1.6" % (total - 1.6)
print("length %.1f s" % total)

# pass 1: loudness
graph1 = ";".join(af + ["[%s]%s,loudnorm=I=-18:TP=-1.5:LRA=14:print_format=json[aout]" % (alast, afade)])
r = subprocess.run([FF, "-hide_banner", "-nostats"] + inputs + ["-filter_complex", graph1, "-map", "[aout]", "-f", "null", "-"],
                   capture_output=True, text=True)
js = json.loads(r.stderr[r.stderr.rindex("{"):r.stderr.rindex("}") + 1])
print("measured", js["input_i"], js["input_tp"])
ln = ("loudnorm=I=-18:TP=-1.5:LRA=14:measured_I=%s:measured_TP=%s:measured_LRA=%s:measured_thresh=%s:offset=%s:linear=true"
      % (js["input_i"], js["input_tp"], js["input_lra"], js["input_thresh"], js["target_offset"]))
graph2 = ";".join(vf + af + ["[%s]%s,%s,aresample=48000[aout]" % (alast, afade, ln)])
cmd = [FF, "-hide_banner", "-y"] + inputs + ["-filter_complex", graph2, "-map", "[vout]", "-map", "[aout]",
       "-c:v", "libx264", "-preset", "slow", "-crf", "23", "-maxrate", "80M", "-bufsize", "160M",
       "-profile:v", "high", "-level:v", "5.1", "-g", "120", "-bf", "3",
       "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv",
       "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-movflags", "+faststart",
       "-metadata", "title=Wisp Hollow - scenery", out]
r2 = subprocess.run(cmd, capture_output=True, text=True)
print(r2.stderr[-1500:])
