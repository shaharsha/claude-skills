# A music video for a finished song

Read this when the soundtrack already exists: a song from Suno, Lyria or a studio, with lyrics. In an episode the dialogue decides how long shots last. Here the song does, and it must reach the file unchanged.

What changes in `episode.json`:

```json
{"soundtrack": "audio/song.wav",
 "speakers": {"HOOK": {"display": null}},
 "lines": [{"id": "v1-1", "who": "maya", "text": "The last tram left without me", "at": [21.62, 24.10]},
           {"id": "h1-1", "who": "HOOK", "text": "Wait for the light!", "at": [24.40, 26.05]}],
 "styles": {"title": {"kind": "image", "image": "title/title.png", "width": 940, "center": [0.5, 0.2], "anim": "slam"}},
 "shots": [{"id": "S01", "img": "p01", "dur": 21.6, "overlays": [{"style": "title", "t0": 2.5, "t1": 7.5}]},
           {"id": "S02", "img": "p02", "dur": 2.7, "lines": ["v1-1"]}],
 "lipsync": {"shots": ["S02"], "one_face": ["S02"]}}
```
- **`soundtrack`** keeps its loudness and dynamics: no ducking, no normalizing, only the AAC encoding every mp4 needs. It replaces the engine's mix, so put any sound effect into the song file.
- **`at`** is a line's start and end in seconds of the song. The line is never voiced; it gives the subtitle and the lip-sync their time.
- **`dur`** is on every shot, and the sum is the song's length. The engine rounds the running total, so cuts stay on the beat to the last shot. A line must start inside its shot and may end at most 0.3 s after it; otherwise the build stops and names the line.

## Steps

1. **Take the song as the human chose it.** An odd intro or a repeated line may be what they like, so ask before trimming. A Suno download is an `.m4a` with the lyrics in its metadata; convert it once: `ffmpeg -i song.m4a -map 0:a:0 audio/song.wav`.
2. **Separate the vocals:** `POST https://api.elevenlabs.io/v1/music/stem-separation`, multipart, `file` plus `stem_variation_id=two_stems_v1`. It returns a zip with `vocals.mp3` and `instrumental.mp3`.
3. **Get the word times** with elevenlabs-stt on the **full song** (more accurate than on the vocals alone), then write each line's `at` from its first and last word, with your own spelling in `text`. In a shouted hook several words can share one time: check that each line's start is later than the one before.
4. **Replace the performers' voices, if asked** (below). Do it before the video: it changes what the mouths sync to.
5. **Find the beat** (`uv run --python 3.12 --with librosa --with "numpy<2.2" python`, `librosa.beat.beat_track` on the instrumental). Put each cut on the last beat before a line starts; one shot per line, 2-4 s, is a good base for rap.
6. **Direct it, then draw it:** `directing.md`, then the stills (pipeline phase 4). For a realistic look, it is simplest to write those prompts yourself, run image-generation's `gemini-image.sh` with 2-3 tight face crops per person, and save the results as `panels/final/<id>.png`.
7. **Animatic gate.** `build` with stills and the real song. The human hears the voices and sees every cut before any video spend.
8. **Animate** with each shot's length rounded up, plus a second when something has to land on a beat (a slammed door, a jump): find that moment on the sheet, then set `clip_off` so it falls on the beat. Write "raps" or "sings, mouth moving with every word" for anyone who will be synced.
9. **Lip-sync the solo lines:** `scripts/song_lines.py PROJECT vocals.wav` cuts every `at` line out of the **vocals**, then `lipsync prep` and `lipsync run`. Skip crowds, backs, and faces with a hand over the mouth. Fast rap lines synced cleanly on realistic faces, judged on frames.
10. **Build and deliver** as usual.

Cost of one realistic video made this way in 2026-12: about $7-8 per finished minute (stills $0.06 each, clips $0.07 a second, one-face lip-sync $0.055 a second, a few retakes; voice-changer credits not counted). Every clip is billed for at least 3 s, so faster cutting costs more.

## Real people's voices on the verses

Cut each performer's verse out of the vocals, convert it with elevenlabs-tts `scripts/change_voice.py` (several takes, best take per line, the original's loudness), then put it back:

```bash
ffmpeg -ss 21.50 -t 19.20 -i vocals.mp3 verse1.wav
python3 <elevenlabs-tts>/scripts/change_voice.py VOICE_ID verse1.wav verse1_lines.json verse1_new.wav --language-code he
ffmpeg -i audio/song.wav -i instrumental.mp3 -i verse1_new.wav -i vocals.mp3 -filter_complex "
 [0:a]asetnsamples=256,volume=0:enable='between(t,21.50,40.70)'[rest];
 [1:a]asetnsamples=256,volume=0:enable='not(between(t,21.50,40.70))'[beat];
 [2:a]pan=stereo|c0=c0|c1=c0,adelay=21500:all=1,asplit[n1][n2];
 [beat][n1]amix=2:normalize=0:duration=first,alimiter=limit=0.98:level=0[verse];
 [rest][verse]amix=2:normalize=0:duration=first[song];
 [3:a]asetnsamples=256,volume=0:enable='between(t,21.50,40.70)'[old];
 [old][n2]amix=2:normalize=0:duration=first[v]" \
 -map "[song]" song_1.wav -map "[v]" vocals_1.wav
```
Only the verse is rebuilt from the separated tracks; the rest stays the original recording. Repeat per performer from the last `song_N.wav` and `vocals_N.wav`; the last pair becomes the `soundtrack` and the input of `song_lines.py`. Put the borders in gaps between words.
- Only the lines in the JSON are kept: ad-libs, breaths and doubles between them become silence. List the ones you want as lines too.
- A **spoken** line with no beat under it (an outro, an aside) comes out clearer as fresh `eleven_v4` speech in that voice than as converted singing.
- Use a real person's voice only with their agreement, and remind the human of anyone who has not been asked before they share the video.
- The human judges the accent and the likeness. Hebrew rap came out well with cloned voices (one song, 2026-12). Say which lines Scribe misheard, with their times.

## The title

Make it as an image: GPT Image 2.6 with `--background transparent` draws a designed Hebrew or English title correctly most of the time; read every letter. Give it one idea from the song in its material (carved ice, neon tube, wet chrome). `"kind": "image"` with `"anim": "slam"` drops it in with a shake. Keep it off faces; at the end, the lower third is usually free.
