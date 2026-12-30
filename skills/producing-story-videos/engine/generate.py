"""Asset generation driven by episode.json: pure request builders (also dumped by `episode.py prompts`) and runners
that call the sibling skills' scripts. Paid calls happen only in run_* functions."""
import importlib.util, json, os, re, shutil, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor

SKILLS = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def tool(skill, *rel):
    p = os.path.join(SKILLS, skill, *rel)
    if not os.path.exists(p):
        raise SystemExit(f"missing {p}: install the {skill} skill next to producing-story-videos")
    return p


def _module(skill, script):
    p = tool(skill, "scripts", script)
    sys.path.insert(0, os.path.dirname(p))
    spec = importlib.util.spec_from_file_location(script[:-3], p)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def pron(ep, text):
    for a, b in ep.data.get("pronounce", []):
        text = text.replace(a, b)
    return text


# ---------------------------------------------------------------- characters
def char_face_args(ep, key):
    c, P = ep.characters[key], ep.prompts
    refs = c.get("refs", [])
    if refs:
        intro = P["char_face_refs_many"] if len(refs) > 1 else P["char_face_refs_one"]
        prompt = P["char_face"].format(refs=intro, likeness=c["likeness"], style=P["char_style"], no_text=P["char_no_text"])
    else:
        prompt = P["char_face_text"].format(likeness=c["likeness"], style=P["char_style"], no_text=P["char_no_text"])
    args = ["--size", "1024x1536", "--n", "2", "--draft", "--output", f"{ep.paths['cards']}/{key}-face.png", "--prompt", prompt]
    for f in refs:
        args += ["--ref", f"{ep.paths['faces']}/{f}.png"]
    return args


def char_card_args(ep, key, face_file, n=1):
    c, P = ep.characters[key], ep.prompts
    keep = P["char_card_keep_adjusted"].format(adjust=c["face_adjust"]) if c.get("face_adjust") else P["char_card_keep"]
    prompt = P["char_card"].format(body=c["body"], pose=c["pose"], outfit=c["outfit"], bg=c.get("background", c.get("color")),
                                   keep=keep, no_text=P["char_no_text"])
    return ["--size", "1024x1536", "--n", str(n), "--draft", "--output", f"{ep.paths['cards']}/{key}-card.png",
            "--ref", f"{ep.paths['cards']}/{face_file}", "--prompt", prompt]


def char_final_args(ep, key):
    c = ep.characters[key]
    prompt = ep.prompts["char_final"].format(bg=c.get("background", c.get("color")))
    return ["--size", "1024x1536", "--output", f"{ep.paths['characters']}/{key}.png",
            "--ref", f"{ep.paths['cards']}/{key}-card.png", "--prompt", prompt]


# ---------------------------------------------------------------- panels
def panel_prompt(ep, pid):
    p, P = ep.data["panels"][pid], ep.prompts
    chars, scene, exc = p.get("chars", []), p["scene"], p.get("text_exception")
    parts = []
    if chars:
        names = [ep.characters[c]["panel_name"] for c in chars]
        parts.append("\n".join(P["panel_ref"].format(i=i + 1, name=n) for i, n in enumerate(names)))
        for i, n in enumerate(names):  # tie each name's first mention to its card
            scene = re.sub(rf"\b{re.escape(n)}\b", P["panel_bind"].format(i=i + 1, name=n), scene, count=1)
        parts.append(P["panel_task"].format(n=len(chars), noun=P["person_one"] if len(chars) == 1 else P["person_many"]))
    t = P["panel_no_text_base"] + (P["panel_no_text_except"].format(exception=exc) if exc else "")
    parts += [scene, P["panel_style"], P["panel_no_text"].format(t=t), P["panel_footer"]]
    return "\n".join(parts)


def panel_draft_args(ep, pid, hq):
    quality = ["--quality", "high"] if hq else ["--draft"]  # Sunburst high for 2+ characters; Flare drops all but Image 1
    args = ["--size", ep.data.get("panel_size", "1152x2048"), *quality, "--output", f"{ep.paths['panels_draft']}/{pid}.png",
            "--prompt", panel_prompt(ep, pid)]
    for c in ep.data["panels"][pid].get("chars", []):
        args += ["--ref", f"{ep.paths['characters']}/{c}.png"]
    return args


def panel_final_args(ep, pid):
    exc, P = ep.data["panels"][pid].get("text_exception"), ep.prompts
    prompt = P["panel_final"] + (P["panel_final_keep"].format(exception=exc) if exc else P["panel_final_notext"])
    return ["--size", ep.data.get("panel_size", "1152x2048"), "--output", f"{ep.paths['panels_final']}/{pid}.png",
            "--ref", f"{ep.paths['panels_draft']}/{pid}.png", "--prompt", prompt]


# ---------------------------------------------------------------- voices, sound, clips
def voice_of(ep, lid, who):
    """A character's voice, or a speaker's (a narrator is a speaker with a voice, never drawn)."""
    v = ep.characters.get(who, {}).get("voice") or ep.speakers.get(who, {}).get("voice")
    if not v:
        raise SystemExit(f'line {lid}: {who} has no voice: give that character or speaker a "voice", or list the line in "groups"')
    return v


def line_jobs(ep, only=None):
    groups, jobs = ep.data.get("groups", {}), []
    for l in ep.data.get("lines", []):
        if (only and l["id"] not in only) or l.get("split_from") or l.get("at"):  # cut from a take or from the song, never voiced
            continue
        text = pron(ep, l["text"])
        if l["id"] in groups:  # a crowd line: one take per voice, mixed later
            jobs += [[f"{l['id']}__{k}", voice_of(ep, l["id"], k), text] for k in groups[l["id"]]]
        else:
            jobs.append([l["id"], voice_of(ep, l["id"], l["who"]), text])
    return jobs


def line_scripts(ep, only=None):
    """{clip: the exact TTS text}: what elevenlabs-tts check_tags_spoken.py compares the takes against."""
    return {clip: text for clip, _, text in line_jobs(ep, only)}


def sound_requests(ep, only=None):
    gm = _module("elevenlabs-tts", "generate_music_and_sfx.py")
    out = {}
    for kind, key in (("music", "music"), ("sfx", "sfx")):
        for name, spec in ep.data.get(key, {}).items():
            if not only or name in only:
                out[name] = list(gm.request_for(name, {"type": kind, **spec}))
    return out


OMNI_PER_S = 0.07         # Gemini Omni 1.2 Flash, 720p, USD per second of clip (list price 2026-12)
OMNI_DEFAULT_S = 10       # the clip length the model makes, and bills, when a shot has no dur


def animate_jobs(ep, only=None):
    """{shot: {panel, prompt, duration}}; duration is the shot's optional `dur` (whole seconds, 3-15) or None."""
    A, jobs = ep.data.get("animate", {}), {}
    for sid, j in A.get("shots", {}).items():
        if only and sid not in only:
            continue
        d = j.get("dur")
        if d is not None and (isinstance(d, bool) or not isinstance(d, (int, float)) or d != int(d) or not 3 <= d <= 15):
            raise SystemExit(f"animate.shots.{sid}.dur must be whole seconds from 3 to 15, got {d!r}")
        jobs[sid] = {"panel": j["panel"], "prompt": A.get("base", "") + j["motion"], "duration": None if d is None else int(d)}
    return jobs


def prompts_dump(ep):
    P = ep.data.get("panels", {})
    return {"char_face": {k: char_face_args(ep, k) for k in ep.characters},
            "char_card": {k: char_card_args(ep, k, f"{k}-face.png") for k in ep.characters},
            "char_final": {k: char_final_args(ep, k) for k in ep.characters},
            "panel_draft": {p: panel_draft_args(ep, p, False) for p in P},
            "panel_drafthq": {p: panel_draft_args(ep, p, True) for p in P},
            "panel_final": {p: panel_final_args(ep, p) for p in P},
            "lines": line_jobs(ep), "sound": sound_requests(ep), "animate": animate_jobs(ep)}


# ---------------------------------------------------------------- runners (paid)
def _need(var):
    if not os.environ.get(var):
        raise SystemExit(f"set {var} first")


ASPECTS = {"2:3": 2 / 3, "9:16": 9 / 16, "16:9": 16 / 9, "3:2": 3 / 2, "1:1": 1.0, "3:4": 3 / 4, "4:3": 4 / 3,
           "4:5": 4 / 5, "5:4": 5 / 4, "21:9": 21 / 9}


def gemini_args(args, cfg):
    """openai-image.sh arguments -> one gemini-image.sh argument list per image. The size becomes the nearest
    aspect ratio; --draft and --quality have no Nano Banana equivalent and are dropped; --n N becomes N calls,
    with the extras named <out>-2.png, <out>-3.png ... as openai-image.sh names them."""
    a, n, out, keep = list(args), 1, None, []
    i = 0
    while i < len(a):
        k = a[i]
        if k == "--draft":
            i += 1
            continue
        v = a[i + 1]
        if k == "--size":
            w, h = map(int, v.split("x"))
            keep += ["--aspect", min(ASPECTS, key=lambda r: abs(ASPECTS[r] - w / h))]
        elif k == "--n":
            n = int(v)
        elif k == "--output":
            out = v
        elif k != "--quality":
            keep += [k, v]
        i += 2
    base = ["--model", cfg.get("model", "nb3"), "--size", cfg.get("size", "2K"), *keep]
    stem, ext = os.path.splitext(out)
    return [base + ["--output", out if j == 0 else f"{stem}-{j + 1}{ext}"] for j in range(n)]


def _jpg_of(root, out):
    return os.path.splitext(os.path.join(root, out))[0] + ".jpg"


def _as_png(root, out):
    """Nano Banana 3 returns opaque images as JPEG and gemini-image.sh saves them as .jpg: the engine reads .png.
    A new image replaces the old .png (run_images deletes any stale .jpg before the call)."""
    jpg = _jpg_of(root, out)
    if os.path.exists(jpg):
        from PIL import Image
        Image.open(jpg).convert("RGB").save(os.path.join(root, out), "PNG")
        os.remove(jpg)


def run_images(ep, arglists, workers=5):
    """Every image call of the project. images.provider "gemini" sends them to Nano Banana 3 (gemini-image.sh)
    instead of GPT Image (openai-image.sh), with the same prompts and references."""
    cfg = ep.data.get("images", {})
    gemini = cfg.get("provider", "openai") == "gemini"
    if gemini:
        if not (os.environ.get("GEMINI_IMAGE_API_KEY") or os.environ.get("GEMINI_API_KEY")):
            raise SystemExit("set GEMINI_API_KEY first")
        script = tool("image-generation", "scripts", "gemini-image.sh")
        arglists = [g for a in arglists for g in gemini_args(a, cfg)]
    else:
        _need("OPENAI_IMAGE_API_KEY")
        script = tool("image-generation", "scripts", "openai-image.sh")
    total = 0.0

    def one(args):
        out = args[args.index("--output") + 1]
        os.makedirs(os.path.join(ep.root, os.path.dirname(out)), exist_ok=True)
        if gemini and os.path.exists(_jpg_of(ep.root, out)):
            os.remove(_jpg_of(ep.root, out))  # a leftover from an earlier call must not pass for this one's output
        r = subprocess.run(["bash", script, *args], cwd=ep.root, capture_output=True, text=True)
        if gemini and not r.returncode:
            _as_png(ep.root, out)
        cost = sum(map(float, re.findall(r"cost≈\$([0-9.]+)", r.stderr)))
        return out, r.returncode, (r.stderr.strip().splitlines() or [""])[-1], cost

    with ThreadPoolExecutor(workers) as ex:
        for out, rc, last, cost in ex.map(one, arglists):
            total += cost
            print(f"  {out:40} rc={rc} ${cost:.3f}  {last}", flush=True)
    print(f"  total ≈ ${total:.3f}")
    return total


def _ff(*a):
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *a], check=True)


def tts_cmd(V, gen, js, voice, work):
    cmd = [sys.executable, gen, js, voice, work, "--model", V["model"], "--stability", str(V["stability"]),
           "--concurrency", "1", "--prefix", ""]
    if V.get("similarity") is not None:
        cmd += ["--similarity", str(V["similarity"])]
    if V.get("language_code"):
        cmd += ["--language-code", V["language_code"]]
    return cmd


def check_line_paths(ep):
    """Tempo, trim and level write processed copies: raw and processed lines must live in different folders."""
    V = ep.data.get("voice", {})
    processed = V.get("tempo", 1.0) != 1.0 or any(l.get("trim") or l.get("level") or l.get("voice_fx")
                                                  for l in ep.data.get("lines", []))
    if processed and os.path.abspath(ep.path("lines_raw")) == os.path.abspath(ep.path("lines")):
        raise SystemExit("paths.lines_raw and paths.lines are the same folder, so tempo/trim/level would be skipped or "
                         "applied twice: give them different folders (defaults: audio/lines_raw and audio/lines)")


VOICE_FX = {
    # an inner voice: a short, soft double echo, with a quarter second of tail so it doesn't cut off
    "thought": "aecho=0.85:0.6:45|90:0.22|0.12,highpass=f=120,apad=pad_dur=0.25",
    # a voice on the phone: telephone band, squeezed, a little louder to make up for the lost lows
    "phone": "highpass=f=350,lowpass=f=3200,acompressor=threshold=-20dB:ratio=4,volume=2dB",
}


def voice_fx_filter(name):
    if name not in VOICE_FX:
        raise SystemExit(f'unknown voice_fx "{name}": use one of {sorted(VOICE_FX)}')
    return VOICE_FX[name]


def run_lines(ep, only=None, workers=4):
    """TTS every line (crowd lines per voice, then mixed), then tempo, then optional trim and level per line.
    Only lines whose takes all succeeded are processed; returns the failed line ids (their old files are untouched)."""
    _need("ELEVENLABS_API_KEY")
    check_line_paths(ep)
    V = {"model": "eleven_v4", "stability": 0.5, "tempo": 1.0, **ep.data.get("voice", {})}
    raw, final = ep.path("lines_raw"), ep.path("lines")
    gen, groups = tool("elevenlabs-tts", "scripts", "generate_tts.py"), ep.data.get("groups", {})

    def tts(job):
        clip, voice, text = job
        work = os.path.join(raw, "_work", clip)
        os.makedirs(work, exist_ok=True)
        js = os.path.join(work, "line.json")
        json.dump({clip: text}, open(js, "w", encoding="utf-8"), ensure_ascii=False)
        r = subprocess.run(tts_cmd(V, gen, js, voice, work), capture_output=True, text=True)
        src = os.path.join(work, f"{clip}.mp3")
        if r.returncode or not os.path.exists(src):
            return clip, (r.stdout + r.stderr).strip().splitlines()[-1:] or ["failed"]
        dst = os.path.join(raw, "parts") if "__" in clip else raw
        os.makedirs(dst, exist_ok=True)
        shutil.copy(src, os.path.join(dst, f"{clip}.mp3"))
        return clip, None

    jobs = line_jobs(ep, only)
    scripts = line_scripts(ep, only)
    for folder, keep in ((raw, lambda c: "__" not in c), (os.path.join(raw, "parts"), lambda c: "__" in c)):
        part = {c: t for c, t in scripts.items() if keep(c)}
        if part:  # each folder gets the scripts of the takes it holds, for the leak check
            os.makedirs(folder, exist_ok=True)
            json.dump(part, open(os.path.join(folder, "_scripts.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"  {len(jobs)} takes, {sum(len(t) for _, _, t in jobs)} characters billed (tags included)")
    failed = set()
    with ThreadPoolExecutor(workers) as ex:
        for clip, err in ex.map(tts, jobs):
            print(f"  {clip}: {'OK' if not err else 'FAIL ' + ' '.join(err)}", flush=True)
            if err:
                failed.add(clip.split("__")[0])  # a crowd line fails with any of its voices
    ids = [l["id"] for l in ep.data["lines"]
           if (not only or l["id"] in only) and l["id"] not in failed and not l.get("split_from") and not l.get("at")]
    for lid in ids:
        if lid in groups:  # crowd: stagger the voices 0-160 ms apart
            parts = [os.path.join(raw, "parts", f"{lid}__{k}.mp3") for k in groups[lid]]
            ins = [x for p in parts for x in ("-i", p)]
            fc = "".join(f"[{i}]adelay={i * 37 % 160}|{i * 37 % 160},volume=0.9[a{i}];" for i in range(len(parts)))
            fc += "".join(f"[a{i}]" for i in range(len(parts))) + f"amix=inputs={len(parts)}:normalize=0,loudnorm=I=-16:TP=-1.5[o]"
            _ff(*ins, "-filter_complex", fc, "-map", "[o]", "-ar", "44100", "-ac", "1", "-b:a", "128k", os.path.join(raw, f"{lid}.mp3"))
    os.makedirs(final, exist_ok=True)
    for lid in ids:
        src, dst = os.path.join(raw, f"{lid}.mp3"), os.path.join(final, f"{lid}.mp3")
        if os.path.abspath(src) != os.path.abspath(dst):
            if V["tempo"] != 1.0:
                _ff("-i", src, "-af", f"atempo={V['tempo']}", "-ar", "44100", "-b:a", "160k", dst)
            else:
                shutil.copy(src, dst)
    flagged = {k: [l["id"] for l in ep.data["lines"] if l.get(k) and l["id"] in ids] for k in ("trim", "level")}
    if flagged["trim"]:
        keep = os.path.join(final, "_pre_trim"); os.makedirs(keep, exist_ok=True)
        for lid in flagged["trim"]:
            shutil.copy(os.path.join(final, f"{lid}.mp3"), os.path.join(keep, f"{lid}.mp3"))
        js = os.path.join(keep, "lines.json")
        json.dump({l["id"]: pron(ep, l["text"]) for l in ep.data["lines"] if l["id"] in flagged["trim"]},
                  open(js, "w", encoding="utf-8"), ensure_ascii=False)
        subprocess.run([sys.executable, tool("elevenlabs-tts", "scripts", "trim_to_words.py"), js, keep, final, "--prefix", ""])
    fx = {l["id"]: voice_fx_filter(l["voice_fx"]) for l in ep.data["lines"] if l.get("voice_fx") and l["id"] in ids}
    if fx:  # after trim, before level (so a leveled line keeps its level); the take without it stays in <lines>/_dry/
        dry = os.path.join(final, "_dry"); os.makedirs(dry, exist_ok=True)
        for lid, af in fx.items():
            shutil.copy(os.path.join(final, f"{lid}.mp3"), os.path.join(dry, f"{lid}.mp3"))
            _ff("-i", os.path.join(dry, f"{lid}.mp3"), "-af", af, "-ar", "44100", "-b:a", "160k", os.path.join(final, f"{lid}.mp3"))
    if flagged["level"]:
        keep = os.path.join(final, "_pre_level"); os.makedirs(keep, exist_ok=True)
        for lid in flagged["level"]:
            shutil.copy(os.path.join(final, f"{lid}.mp3"), os.path.join(keep, f"{lid}.mp3"))
        subprocess.run([sys.executable, tool("elevenlabs-tts", "scripts", "level_clips.py"), keep, final,
                        "--target", str(V.get("level_target", -18)), "--only", *flagged["level"]])
    if failed:
        bad = sorted(failed)
        print(f"  {len(bad)} line(s) failed: {bad}; their old files were left as they were. "
              f"Rerun them: episode.py PROJECT lines {' '.join(bad)}")
    return sorted(failed)


def run_sound(ep, only=None, force=False):
    """Generate missing music cues and SFX (with force: regenerate the named ones, e.g. after raising `seconds`)."""
    _need("ELEVENLABS_API_KEY")
    gen = tool("elevenlabs-tts", "scripts", "generate_music_and_sfx.py")
    for kind, dest in (("music", "music"), ("sfx", "sfx")):
        spec = {n: {"type": kind, **v} for n, v in ep.data.get(kind, {}).items() if not only or n in only}
        for n in [n for n in spec if not force and os.path.exists(ep.path(dest, f"{n}.mp3"))]:
            print(f"  {n}: exists, skipped (--force to regenerate it)")
            del spec[n]
        if not spec:
            continue
        print(f"  {kind}: {len(spec)} item(s), {sum(v['seconds'] for v in spec.values()):.0f} s requested (billed in ElevenLabs credits)")
        os.makedirs(ep.path(dest), exist_ok=True)
        f = ep.path(dest, "_spec.json")
        json.dump(spec, open(f, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        subprocess.run([sys.executable, gen, f, ep.path(dest)] + (["--force"] if force else []))


def run_animate(ep, only=None, takes=1, force=False):
    """Clips for shots whose files are missing (a partial run fills the gaps). With force, the shot's existing clip or
    takes move to <clips>/_old/ first and new ones are made."""
    if not (os.environ.get("GEMINI_API_KEY") or os.environ.get("GEMINI_IMAGE_API_KEY")):
        raise SystemExit("set GEMINI_API_KEY first")
    jobs, missing = {}, []
    for sid, j in animate_jobs(ep, only).items():
        img = ep.path("panels_final", f"{j['panel']}.png")
        if os.path.exists(img):
            jobs[sid] = {"image": img, "prompt": j["prompt"]}
            if j["duration"] is not None:
                jobs[sid]["duration"] = j["duration"]
        else:
            missing.append(j["panel"])
    if missing:
        raise SystemExit(f"promote these panels first (panels final): {sorted(set(missing))}")
    for sid in list(jobs):
        names = [f"{sid}.mp4"] if takes == 1 else [f"{sid}_t{t}.mp4" for t in range(1, takes + 1)]
        have = [ep.path("clips", n) for n in names if os.path.exists(ep.path("clips", n))]
        if force and have:
            os.makedirs(ep.path("clips", "_old"), exist_ok=True)
            stamp = time.strftime("%Y%m%d-%H%M%S")
            for f in have:
                shutil.move(f, ep.path("clips", "_old", f"{stamp}-{os.path.basename(f)}"))
        elif len(have) == len(names):
            more = f", or --takes {takes + 2} to add 2 more" if takes > 1 else ""
            print(f"  {sid}: {', '.join(names)} already exist{'s' if len(names) == 1 else ''}, skipped "
                  f"(--force makes new ones and moves these to {ep.paths['clips']}/_old/{more})")
            del jobs[sid]
    if not jobs:
        return
    os.makedirs(ep.path("clips"), exist_ok=True)
    f = ep.path("clips", "_jobs.json")
    json.dump({"base": "", "jobs": jobs}, open(f, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    before = {p: os.path.getmtime(p) for p in _clip_files(ep)}
    no_dur = sorted(sid for sid, j in jobs.items() if "duration" not in j)
    if no_dur:
        print(f"  no dur, so {OMNI_DEFAULT_S} s clips: {', '.join(no_dur)} (set animate.shots.<id>.dur to the shot's length)")
    asked = takes * sum(j.get("duration", OMNI_DEFAULT_S) for j in jobs.values())
    print(f"  {len(jobs)} shot(s) x {takes} take(s), {asked} s of clip: about ${asked * OMNI_PER_S:.2f} at 720p "
          f"(~${OMNI_PER_S:.2f}/s)")
    cw, ch = map(int, ep.video["clip_size"])   # the model defaults to 9:16, so a landscape project must ask for 16:9
    subprocess.run([sys.executable, tool("generating-video-clips", "scripts", "omni_generate.py"), f, ep.path("clips"),
                    "--takes", str(takes), "--aspect", "16:9" if cw > ch else "9:16"])
    new = [p for p in _clip_files(ep) if before.get(p) != os.path.getmtime(p)]
    secs = sum(float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", p],
                                    capture_output=True, text=True).stdout or 0) for p in new)
    print(f"  generated {len(new)} clip(s), {secs:.1f} s: about ${secs * OMNI_PER_S:.2f}")


def _clip_files(ep):
    d = ep.path("clips")
    return [os.path.join(d, f) for f in os.listdir(d) if f.endswith(".mp4")] if os.path.isdir(d) else []


def pick_take(ep, sid, k):
    src, dst = ep.path("clips", f"{sid}_t{k}.mp4"), ep.path("clips", f"{sid}.mp4")
    if not os.path.exists(src):
        raise SystemExit(f"no take {src}")
    if os.path.exists(dst):
        os.makedirs(ep.path("clips", "_old"), exist_ok=True)
        shutil.move(dst, ep.path("clips", "_old", f"{sid}-{time.strftime('%Y%m%d-%H%M%S')}.mp4"))
    shutil.copy(src, dst)
    print(f"  {sid}: take {k} installed")
