#!/usr/bin/env python3
"""Give a sung or rapped verse another voice, and keep the cleanest take of every line.

  ELEVENLABS_API_KEY=... python3 change_voice.py VOICE_ID verse.wav lines.json out.wav \
      [--singing 3] [--speech 2] [--language-code he]
      lines.json: [{"text": "the words of line one", "start": 0.0, "end": 2.6}, ...]   seconds inside verse.wav

verse.wav is ONE performer's clean vocals (stem separation first), without the music and without other voices.
The voice changer (eleven_voice_changer_v2) keeps the timing but garbles a few words, and different ones in every
take. So this makes several takes in both modes, transcribes each with Scribe, counts the script's words that came
through line by line, and builds out.wav from the best take of each line, at the original's loudness line by line.
Anything outside the listed lines (breaths, ad-libs) becomes silence.

The table it prints includes the original recording: a line that scores low there too is one Scribe can't read, not a
bad take. Takes stay in <out>_takes/ and are reused, so a rerun with more takes only pays for the new ones.
Scribe checks words, not accent: have a native speaker compare a line of out.wav with the original.
Stdlib only; needs ffmpeg.
"""
import argparse, difflib, json, os, subprocess, sys, time, unicodedata, urllib.error, urllib.request, uuid
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from check_tags_spoken import transcribe, words
from el_common import api_key

MODEL = "eleven_voice_changer_v2"
FADE, LEAD, TAIL = 0.02, 0.03, 0.15


def plain(text):
    """Lower-case words without punctuation, accents or Hebrew vowel points."""
    return words("".join(c for c in unicodedata.normalize("NFD", text) if not unicodedata.combining(c)))


def score(lines, heard):
    """[(script words heard in order, script words), ...] for each line."""
    script = [(i, w) for i, l in enumerate(lines) for w in plain(l["text"])]
    got = [0] * len(lines)
    heard = [w for h in heard for w in plain(h)]
    for m in difflib.SequenceMatcher(None, [w for _, w in script], heard, autojunk=False).get_matching_blocks():
        for i, _ in script[m.a:m.a + m.size]:
            got[i] += 1
    return [(g, len(plain(l["text"]))) for g, l in zip(got, lines)]


def pick(scores):
    """The best take of each line; on a tie, the take that is best overall, so the voice switches takes less often."""
    total = {t: sum(g for g, _ in s) for t, s in scores.items()}
    n = len(next(iter(scores.values())))
    return [max(scores, key=lambda t: (scores[t][i][0], total[t])) for i in range(n)]


def _ff(*a):
    subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y", *a], check=True)


def _mean(path, start, length):
    r = subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-ss", f"{start:.3f}", "-t", f"{length:.3f}", "-i", path,
                        "-af", "volumedetect", "-f", "null", "-"], capture_output=True, text=True).stderr
    return float(r.split("mean_volume:")[1].split("dB")[0]) if "mean_volume:" in r else -91.0


def _seconds(path):
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path],
                                capture_output=True, text=True, check=True).stdout)


def compose(source, takes, chosen, lines, out):
    """Each line from its chosen take, gained to the source's level on that line; silence between lines."""
    names = sorted(set(chosen))
    ins = [x for n in names for x in ("-i", takes[n])]
    graph = []
    for i, (l, t) in enumerate(zip(lines, chosen)):
        a = max(0.0, l["start"] - LEAD)
        b = l["end"] + TAIL if i + 1 == len(lines) else min(l["end"] + TAIL, max(l["end"], lines[i + 1]["start"]))
        gain = max(-24.0, min(24.0, _mean(source, l["start"], l["end"] - l["start"])
                              - _mean(takes[t], l["start"], l["end"] - l["start"])))
        graph.append(f"[{names.index(t)}:a]atrim={a:.4f}:{b:.4f},asetpts=PTS-STARTPTS,aresample=44100,"
                     f"aformat=channel_layouts=mono,volume={gain:.2f}dB,afade=t=in:d={FADE},"
                     f"afade=t=out:st={b - a - FADE:.4f}:d={FADE},adelay={round(a * 1000)}[l{i}]")
    total = _seconds(source)
    graph.append("".join(f"[l{i}]" for i in range(len(lines)))
                 + f"amix=inputs={len(lines)}:normalize=0,alimiter=limit=0.97:level=0,apad=whole_dur={total:.4f}[o]")
    _ff(*ins, "-filter_complex", ";".join(graph), "-map", "[o]", "-t", f"{total:.4f}", out)


def convert(voice, source, mode, out, key):
    b = uuid.uuid4().hex
    fields = [("model_id", MODEL)] + ([("voice_changer_mode", "singing")] if mode == "singing" else [])
    body = "".join(f'--{b}\r\nContent-Disposition: form-data; name="{n}"\r\n\r\n{v}\r\n' for n, v in fields).encode()
    body += (f'--{b}\r\nContent-Disposition: form-data; name="audio"; filename="a.wav"\r\nContent-Type: audio/wav\r\n\r\n').encode()
    body += open(source, "rb").read() + f"\r\n--{b}--\r\n".encode()
    req = urllib.request.Request(f"https://api.elevenlabs.io/v1/voice-changer/{voice}?output_format=mp3_44100_128", data=body,
                                 headers={"xi-api-key": key, "Content-Type": f"multipart/form-data; boundary={b}"})
    for attempt in range(6):
        try:
            with urllib.request.urlopen(req, timeout=300) as r:
                data = r.read()
            break
        except urllib.error.HTTPError as e:
            if e.code not in (429, 500, 502, 503) or attempt == 5:
                raise SystemExit(f"voice changer: HTTP {e.code} {e.read()[:300].decode('utf-8', 'replace')}")
            time.sleep(5 * (attempt + 1))
    with open(out + ".part", "wb") as fh:
        fh.write(data)
    os.replace(out + ".part", out)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("voice"); ap.add_argument("source"); ap.add_argument("lines"); ap.add_argument("out")
    ap.add_argument("--singing", type=int, default=3, help="takes in singing mode (follows the performance best)")
    ap.add_argument("--speech", type=int, default=2, help="takes in the default mode (sometimes clearer on fast lines)")
    ap.add_argument("--language-code", default=None, help="ISO code hint for Scribe, e.g. he")
    a = ap.parse_args()
    key, lines = api_key(), json.load(open(a.lines, encoding="utf-8"))
    folder = os.path.splitext(a.out)[0] + "_takes"
    os.makedirs(folder, exist_ok=True)
    src = os.path.join(folder, "_source.wav")
    _ff("-i", a.source, "-ac", "1", "-ar", "44100", src)
    takes = {f"{m}{i}": os.path.join(folder, f"{m}{i}.mp3") for m, n in (("singing", a.singing), ("speech", a.speech))
             for i in range(1, n + 1)}
    if not takes:
        ap.error("ask for at least one take")
    with ThreadPoolExecutor(3) as ex:
        list(ex.map(lambda t: os.path.exists(takes[t]) or convert(a.voice, src, t.rstrip("0123456789"), takes[t], key), takes))
        heard = dict(zip(["original", *takes], ex.map(lambda p: transcribe(p, key, a.language_code), [src, *takes.values()])))
    scores = {t: score(lines, h.split()) for t, h in heard.items()}
    for t, s in scores.items():
        print(f"  {t:10} " + "  ".join(f"{g}/{n}" for g, n in s))
    original = scores.pop("original")
    chosen = pick(scores)
    compose(src, takes, chosen, lines, a.out)
    print("  chosen     " + "  ".join(chosen))
    for i, (l, t) in enumerate(zip(lines, chosen)):
        g, n = scores[t][i]
        if g < min(n, original[i][0]):
            print(f"  line {i + 1}: only {g} of {n} words came through ({l['text'][:50]}): listen to it, or rerun with more takes")
    print(f"wrote {a.out}")


if __name__ == "__main__":
    main()
