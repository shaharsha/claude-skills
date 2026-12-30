# The pipeline, phase by phase

Every command below is `python3 <this-skill-dir>/engine/episode.py PROJECT <command>`, written as `episode.py ...`. PROJECT is the folder holding `episode.json`. Costs and times were measured in 2026-10; a "gate" is a stop where you send something to the human and wait.

## 1. Story and script

- **In:** the request, plus any source material (a chat export, photos, notes).
- **Do:** draft `script.md` from `templates/script.template.md` (rules: `script-writing.md`).
- **Gate:** the human approves the script and answers the open questions. Every private or sensitive detail you found in the source is confirmed or dropped.
- **Out:** `script.md`, then the `lines` list and a first `shots` list in `episode.json`.

## 2. Character bible

- **Do:** fill `templates/characters.template.md`, and copy each character's prompt fields into `episode.json` `characters`.
- **For real people:** collect 1-3 photos each. Crop the faces with image-generation's `scripts/crop_faces.py photos/ faces/ --sheet faces/_sheet.jpg`, ask which crop is whom, rename the chosen ones `faces/<id>-1.png`, and list them in `refs`.
- **For invented characters:** leave `refs` empty; the face prompt then works from `likeness` alone.

## 3. Faces, cards, promote

```bash
episode.py PROJECT chars face            # 2 face options per character (Flare)
episode.py PROJECT chars card maya=maya-face-2.png ido=ido-face.png   # costume card from the chosen face
episode.py PROJECT chars final maya ido  # promote approved cards (Sunburst max) into characters/final/
```
- **Gate:** the likeness of every card, on one sheet (`ffmpeg -pattern_type glob -i 'characters/*-card.png' -vf scale=256:-2,tile=6x3 cards.jpg`). Judge faces on zoomed crops. Expect retakes on about one card in four. When the human asks for a change ("a bit fuller face"), put it in `face_adjust` and rerun only that card.
- **Cost:** about $0.30 per character with retakes; under a minute per batch of 5.

## 4. Panels

First fill the shot plan in `directing.md`: the still decides the angle, and no motion prompt can change it later.

```bash
episode.py PROJECT panels draft          # 2+ characters: Sunburst high, otherwise Flare
episode.py PROJECT panels final p01 p02  # promote the approved ones
```
With `"images": {"provider": "gemini"}` the same commands use Nano Banana 3 instead (about $0.07 per 2K panel, ~30 s); see the config reference. A real photo is a panel too: save it as `panels/final/<id>.png`.
- **Gate:** every panel, on a sheet. A recurring room or prop is described once and pasted verbatim (see image-generation, multi-character scenes).
- **Check that the still is physically possible before you animate it.** The clip model keeps what the still shows, so a still that is wrong stays wrong: a notebook showing both its back cover and its open pages, a phone already at the ear in a shot where it should ring first. Redraw the still; don't try to fix it in the motion prompt.
- **Text that must sit on an object** (a name written on a page, a sign) comes out garbled from every image model in Hebrew and often in English. Composite it onto the finished still yourself, in the object's perspective, and tell the clip model that the writing never changes.
- **Cost:** about $0.25-0.30 per panel with retakes.

## 5. Voices

- One sample line per voice, in that character's register: add them to `lines` (ids like `00-maya`) and run `episode.py PROJECT lines 00-maya 00-ido`. Without ids, `lines` regenerates every line.
- **Gate:** the human hears every voice before any batch.
- Settle the shared `voice` settings (one model, one stability, `language_code`, `tempo`).

## 6. Lines

```bash
episode.py PROJECT lines                 # all lines; or: episode.py PROJECT lines 02-1 05-3
```
This generates every line in its speaker's voice, mixes crowd lines, applies the tempo, then trims and levels the lines marked `trim`/`level`. The originals stay in `paths.lines_raw`, each folder with a `_scripts.json` (the exact TTS text of the takes it holds), so the leak check runs as is, plus once on `parts/` when there are crowd lines:
```bash
python3 <elevenlabs-tts>/scripts/check_tags_spoken.py audio/lines_raw/_scripts.json audio/lines_raw --prefix "" --language-code he
python3 <elevenlabs-tts>/scripts/check_tags_spoken.py audio/lines_raw/parts/_scripts.json audio/lines_raw/parts --prefix "" --language-code he
```
A take that fails is not processed, and the command ends with the failed ids and a non-zero exit: rerun just those (`lines 02-2`). The other lines are already done.

A line marked `voice_fx` (`"thought"` for an inner voice, `"phone"` for a voice on a call) gets the effect after trim and before level; the take without it is copied to `<lines>/_dry/`. A long speech that should read as several subtitles: generate it as one line, list its parts with `split_from` (never voiced by `lines`), then cut it with `python3 <this-skill-dir>/scripts/split_line.py PROJECT <source id> <part ids...>` (see the config reference). Generate the whole speech as one take even when you will show it in parts: separate takes change the voice's energy between subtitles.

Read the leak check's transcripts, not only its verdict. Two things it passes that sound wrong: a stretched sound written as repeated letters ("Ahhh", "אחחח") often comes out as the word said twice, and a word the voice repeats on its own ("the door, the door") counts as close enough. Rewrite and regenerate those lines.
- **Gate:** the full set by ear, with timestamps. For names and loanwords, use A/B files (elevenlabs-tts `ab_concat.py`), and put the winning spelling in `pronounce`.
- **Cost:** ElevenLabs bills characters (tags included); `lines` prints the count.

## 7. Music and sound effects

```bash
episode.py PROJECT sound                 # every missing cue and effect
episode.py PROJECT sound theme --force   # regenerate one, e.g. after raising its seconds
```
Ask for each cue's window plus 2-4 s; the build warns when a cue is shorter than its window. Existing files are kept unless you pass `--force`.
- **Gate:** the music choice.
- **Cost:** ElevenLabs credits per second of music and per effect; `sound` prints what it requests. Compare your ElevenLabs usage before and after if you need exact figures.

## 8. Animatic (free)

```bash
episode.py PROJECT build                 # before any clips exist: every shot is its still panel with a camera move
```
The animatic has the real voices, timing, subtitles, cards, music and effects, with stills instead of motion. It is the cheapest place to change pace, order and line choice: a changed line costs cents now, but after animation it also costs the clips for that shot.
- **Gate:** the human watches the animatic and approves the pace, plus the video budget for the next two phases.
- **Then write the motion prompts from the real timing.** `build/timeline.json` has each shot's length and each line's start and end within it; make each shot's `[0-3s]` beats match (a character "talks" during their line, reacts outside it), and keep dialogue shots under about 8-9 s, the clip length a model holds well.
- **Give each animated shot a `dur`**: its length from the timeline, rounded up to whole seconds (3-15). It is sent as the clip's duration and wins over the timeline in the prompt. Without it every clip is 10 s, billed as 10 s, and longer than most shots.

## 9. Animation

```bash
episode.py PROJECT animate               # one take per shot, straight to video/omni/<shot>.mp4
episode.py PROJECT animate S05 --force   # a new clip for S05 (after editing its motion prompt); the old one moves to _old/
episode.py PROJECT animate S05 --takes 2 # a shot that failed: 2 takes, S05_t1.mp4 and S05_t2.mp4
episode.py PROJECT animate S05 --takes 4 # 2 more takes next to them (t3, t4); --takes 2 --force replaces t1 and t2
episode.py PROJECT animate pick S05 2    # install take 2 as video/omni/S05.mp4 (the old one moves to _old/)
```
Existing clips and takes are never regenerated without `--force`, so a rerun after a failure fills only the gaps.
Sheet every take (generating-video-clips `take_sheet.py`). For a whole batch at once, `python3 <this-skill-dir>/scripts/review_clips.py PROJECT [--name batch] [ids]` puts every clip on rows of six frames and lists the clips with a hard cut. Fix bad starts with `clip_off`, short clips with `clip_speed`, and bad middles by splitting the shot. Regenerate only what can't be fitted.

Sampled frames miss fast glitches: an object that jumps for half a second, a hand that flips. When the human names one, extract the frames of that second at 0.2 s steps and read them before choosing the fix.
- **Gate:** motion, from sheets.
- **Cost:** about $0.07 per second of clip at 720p (Gemini Omni 1.2 Flash), per take: a 6 s shot is about $0.42 per take, so `--takes 2` on every shot doubles the bill. Start with one take and retake only what fails. `animate` prints an estimate before it starts, names the shots without a `dur`, and prints the cost of what it made. A Tier 1 Gemini key allows 40 clip requests a day, so a full episode with retakes may take more than a day or a higher tier.
- **A flat take on a key shot:** first sharpen its motion prompt (generating-video-clips, "A shot that needs more acting") and rerun `animate` with `--takes 3`. If that fails and the human agrees to another provider, make that one clip with `fal_video.py` from generating-video-clips (Kling 4.5 or Seedance 2.6 Flash), save it as `video/omni/<shot>.mp4`, and rebuild. Keep Omni for the rest: Kling costs about 3.5 times as much per second.

## 10. Lip-sync

First list the shots in `episode.json` (`"lipsync": {"shots": ["S05"]}`): `plan` and `prep` cover only those.
```bash
episode.py PROJECT lipsync plan          # the parts: one speaker each
episode.py PROJECT lipsync prep          # cut the parts, write each part's middle frame
python3 <this-skill-dir>/scripts/lipsync_points.py PROJECT   # Gemini boxes each speaker's face; writes lipsync.faces
#   (existing points are kept: after a new take or prep of S05, run it as `... PROJECT S05 --force`)
# read review/lipsync_points_N.jpg; for any wrong or missing point, read video/lipsync/parts/<shot>_<k>_mid.png,
# pick a pixel on the speaker's face, confirm it with
#   python3 <generating-video-clips>/scripts/take_sheet.py point video/lipsync/parts/S05_0.mp4 check.jpg --frame <mid> --xy 410,560
# and set it by hand: "lipsync": {"faces": {"S05|0": [410, 560]}}
episode.py PROJECT lipsync run           # prints the cost, runs Eleven Lipsync (one_face shots) and Sync 3 (parts with a point), joins
```
List every shot with exactly one visible face in `lipsync.one_face`: it needs no point, costs less than half, and the human preferred it on a realistic face. A painting, a mirror or a sharp face in the crowd counts as a second face.

Mark a line `skip` when its speaker is seen from behind, off screen, faceless, too small, or it's a crowd. A shout that is only a scream needs no lip-sync either: the open mouth already fits. The joined shots land in `video/lipsync/final/` and the build prefers them.

When a part fails (generating-video-clips `references/lipsync.md` lists the errors), the others still join. Fix the failed parts and run `lipsync run` again: it only syncs what is missing.

**After a review change to a lip-synced shot** (a new take, `clip_off` or `clip_speed`, a line retake), redo it: `lipsync prep S05` then `lipsync run S05`. Each joined shot keeps a record of what it was made from, so until you do, the build uses the raw clip and prints `S05 lip-sync is stale`; `prep` moves the old synced parts to `video/lipsync/out/_old/` and `run` re-syncs and prices them. A changed face point is re-synced by `run` alone.
- **Gate:** spot-check frames of each synced shot.
- **Cost:** about $0.055 per second for `one_face` shots (~35 s per part, 2 at a time) and $0.13 for the rest (70-150 s per part, 6 in parallel).

## 11. Edit and deliver

```bash
episode.py PROJECT check                 # assets, keys, sibling skills, overlay widths
episode.py PROJECT build                 # renders missing segments, mixes, muxes, checks durations
episode.py PROJECT build --only S05,S06  # re-render just these shots
episode.py PROJECT sheet                 # 3 frames per shot, for review
```
A full build of a 3-4 minute episode takes about 4 minutes on an M-series Mac; rebuilds re-render only the shots whose inputs changed (new clips after the animatic, a promoted panel, an edited line or shot).
- **Gate:** the human watches the mp4. Collect every note from one viewing, fix them all, and rebuild once.

Then deliver:

```bash
episode.py PROJECT deliver               # build/<output>_whatsapp.mp4, about 75 MB for 3.5 minutes
```
Send the file with your file-sending tool, and offer to reveal it in Finder.
