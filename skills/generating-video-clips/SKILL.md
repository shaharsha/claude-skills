---
name: generating-video-clips
description: Use when turning a still image, illustration, comic panel or character art into a short animated clip (image-to-video), choosing a video model or provider (Gemini Omni, Veo, Seedance, Kling, ElevenLabs Flows) or hitting their API gates, lip-syncing a character's mouth to existing dialogue audio (Sync, fal.ai, active speaker), or fixing a generated clip with artifacts - duplicated props, a door or a second figure appearing, hands through bodies, glowing eyes, a gesture repeated at the start, a sudden scene cut.
---

# Generating video clips (still to clip, then lip-sync)

## Overview

A finished still becomes a 3-15 s clip with an image-to-video model. Then, if a character talks on screen, a lip-sync model re-times their mouth to your own dialogue. You cannot watch the result: judge every clip from extracted frames (`scripts/take_sheet.py`, and the viewing-videos skill), and let the human have the final say on motion.

**Requirements:** Python 3 (stdlib only) and ffmpeg/ffprobe. Keys go in env vars: `GEMINI_API_KEY` (a Google AI Studio key; an image-scoped one works, and `GEMINI_IMAGE_API_KEY` is read as a fallback) for Omni, `FAL_KEY` (the full key exactly as fal shows it) for Kling, Seedance and Sync 3, and `ELEVENLABS_API_KEY` with the lip-sync read and write permissions for Eleven Lipsync. Never print them.

## Choose the model

| Model | Reached through | Use for | Notes |
|---|---|---|---|
| **Gemini Omni 1.2 Flash** (`gemini-omni-1.2-flash`) | Google Interactions API, AI Studio key | **Default** for illustrated, anime and cartoon stills; also held real people's faces through a whole realistic video (dozens of 3-8 s clips, none retaken because of a face; 2026-12, judged on frames) | keeps art style and faces; any input aspect (a 2:3 still came back as clean 9:16, so no need to outpaint or crop first); 9:16 or 16:9 at 360p, 720p, 1080p or 4k; 3-15 s, set with `duration` (default 10 s); synchronous, ~25-35 s per clip; always adds its own audio (mute it). Requests to 1.1 have gone to 1.2 since 2026-12-03 |
| **Kling 4.5 Preview** (`kling/v4.5-preview/image-to-video`) | fal, `scripts/fal_video.py` | **A hero shot that has to act**: a big change of mood, a shout, a hard gesture | ~3.5x Omni's price per second ($0.246 at 1080p); real 1080p; ~200 s per clip. In a same-panel test it played every beat of the timeline, while Omni flattened the strongest one until its prompt was sharpened, so sharpen first |
| Seedance 2.6 Flash (`bytedance/seedance-2.6/flash/image-to-video`) | fal, `scripts/fal_video.py` | the same, when 720p is enough or Kling refuses | ~$0.20/s at 720p, ~75 s per clip; acted as strongly as Kling in the same test. Full Seedance 2.6 is ~$0.51/s |
| Veo 3.1 / Veo 3.1 Fast | Gemini API, image as the start frame | photoreal stills | not used in our runs; check current docs first |
| Any model inside ElevenLabs Flows | ElevenLabs API | one key for everything | API access needs the Pro plan (402 `paid_plan_required`) and the key's `image_video_generation` permission (401 without it); Omni there is app-only |

For lip-sync, choose by how many faces the part shows. Both models work video-to-video, so they keep the clip's motion and re-time only the mouth:
- **One visible face: Eleven Lipsync** (`scripts/lipsync_eleven.py`), less than half the price of Sync 3 and the one the human preferred on a photoreal clip synced with both (2026-12). On a drawn face it looked as clean in the frames, so get the human's verdict on the first drawn shot.
- **Two or more faces: Sync 3 on fal** (`scripts/lipsync_fal.py`), the one that takes a point on the speaker's face.

Comparison and prices: `references/providers.md` and `references/lipsync.md`.

## Animate a still

```bash
python3 <this-skill-dir>/scripts/omni_generate.py jobs.json clips/ [--takes 3] [--only S05] [--duration 6]
```
```json
{"base": "Use this image as the starting frame and bring it to life as it is: same art style, palette, light and layout, and every character keeps the face, hair, build and clothes they have in it. Natural, fluid movement. A single continuous shot, no scene cuts. Nothing written on screen, no speech bubbles, nobody new. No dialogue, no music. ",
 "jobs": {"S05": {"image": "panels/p05.png", "duration": 6,
                  "prompt": "[0-3s] The woman in the red jacket lifts the phone and talks, excited. [3-6s] The friend in the green hoodie leans back on the sofa and laughs. Slow camera push-in."}}}
```
How to write the prompt (full guide with examples in `references/gemini-omni.md`):
- **Set the length.** `duration` (per job, or `--duration` for all) is whole seconds, 3-15, and wins over any length in the prompt. Without it every clip is 10 s, and you pay for all 10.
- **Ask for one shot.** The model builds a multi-shot story by default; "a single continuous shot, no scene cuts" keeps it on the still.
- **A per-second timeline**, one beat per bracket, ending at the `duration`.
- **Name people by what they wear**, never by name: the model doesn't know who "Dana" is.
- **Say "talks"** for anyone who will be lip-synced, so the mouth already moves.
- **Pin what must not change**: "the camera stays still", "one single window on the left wall", "exactly ONE hooded figure", "her hands stay flat on the table". Each pin in `references/failure-modes.md` came from a real failure.
- **Write negatives into the prompt** ("Do not ...", "No ..."). There is no negative-prompt parameter.

### A shot that needs more acting

Stay on Omni first, because a sharper prompt usually fixes it. Give the big moment a full 2 s beat of its own, and spell out the whole face and body: "[4-6s] She suddenly shouts at the top of her lungs, talking with her mouth wide open, eyebrows up, eyes wide, fist thrust into the air." Run it with `--takes 3`. In a 2026-12 test a plain "shouts triumphantly" came out flat, and this fuller wording gave a real shout in all three takes.

If Omni still plays it flat, and the human agrees to another provider, run the same panel and prompt on Kling or Seedance:
```bash
python3 <this-skill-dir>/scripts/fal_video.py kling/v4.5-preview/image-to-video panels/p05.png clips/S05_kling.mp4 \
  --prompt-file prompts/S05.txt --image-field start_image_url --args '{"duration": 6, "resolution": "1080p"}'
python3 <this-skill-dir>/scripts/fal_video.py bytedance/seedance-2.6/flash/image-to-video panels/p05.png clips/S05_sd.mp4 \
  --prompt-file prompts/S05.txt --args '{"duration": "6", "generate_audio": false}'
```
The prompt file holds the base text **and** the timeline, since there is no `jobs.json` to add the base. Both models take their aspect from the image, so give them a 9:16 panel for a 9:16 shot, and mute the result. `--args` goes into the request as it is. Field names and types differ per model, so read `https://fal.ai/models/<model>/llms.txt` before using another one.

## Review every take before using it

```bash
python3 <this-skill-dir>/scripts/take_sheet.py sheet review/S09.jpg clips/S09_t1.mp4 clips/S09_t2.mp4 clips/S09_t3.mp4 --times 0.3,1,2,3,4,5,6
```
Read the sheet: rows are takes, columns are times. Look for props that double, doors or people that appear, hands crossing bodies, faces that drift, and a gesture done twice. Name the exact second of each problem, because the fix depends on where it is.

A hard cut is easy to miss between sampled frames. List them directly; no output means one continuous shot:
```bash
ffmpeg -i clips/S09_t1.mp4 -vf "select='gt(scene,0.3)',showinfo" -an -f null - 2>&1 | grep pts_time
```

## Fit a clip to its shot

An edit needs a clip that fills its shot exactly, at the edit's frame rate:

| Problem | Fix |
|---|---|
| Bad start (a gesture done before its line, a doubled prop in the first second) | Start later: `--off 1.5`. |
| Too short after trimming | Slow it with `--speed 1.22` (up to ~1.25 reads fine); the last frame is held. |
| Bad middle | Split the shot: play the first line on a crop that keeps the problem out of frame, then cut back after it. |
| Unfixable (a door appears, a second person walks in) | Regenerate with a pinned prompt, 2-3 takes, and pick on a sheet. |

`lipsync_parts.py normalize clip.mp4 shot.mp4 --frames N --off S --speed K` does the offset, speed, fps, scale (cover and center-crop, never stretch) and last-frame hold in one step, and always returns exactly N frames.

## Lip-sync dialogue

1. **Normalize** the clip to the shot: `python3 <this-skill-dir>/scripts/lipsync_parts.py normalize clip.mp4 shot.mp4 --frames 132 --off 1.5 --speed 1.22`.
2. **Split** at line boundaries so each part has one speaker.
   - Write `shot.json`: each line with its start/end in the shot (seconds) and its speaker; `frames` equals the `--frames` you normalized to. Add `"skip": true` for a speaker seen from behind, off screen, or a crowd shout:
     ```json
     {"id": "S05", "video": "shot.mp4", "fps": 24, "frames": 132,
      "lines": [{"id": "05-1", "audio": "lines/05-1.mp3", "start": 0.72, "end": 2.31, "speaker": "maya"},
                {"id": "05-2", "audio": "lines/05-2.mp3", "start": 2.43, "end": 4.10, "speaker": "ido"}]}
     ```
   - Run `lipsync_parts.py split shot.json parts/`. Besides the parts it writes `parts/S05_lipsync_jobs.json`: one entry per **non-skip** part, with absolute paths, `out` already named the way join expects (`synced/S05_<k>.mp4`), and `face: null`.
3. **Point at the speaker** in each part, and write it into that jobs file as `"face": "x,y@<mid>"` (`mid` is in each entry).
   - Pick a pixel on their face on the part's middle frame.
   - Confirm it: `take_sheet.py point parts/S05_1.mp4 check.jpg --frame 30 --xy 410,560`, then read the image.
   - Face detectors are unreliable on drawn faces, so pick and confirm by eye. Leave `null` only when one face is visible.
4. **Sync**: run both on the same jobs file, in this order. `lipsync_eleven.py --jobs parts/S05_lipsync_jobs.json` does the parts whose `face` is null, so leave it null only when one face is visible (~$0.055 per second, ~45 s per part). An account runs two of these at a time; the script waits for a free slot, so a higher `--concurrency` gains nothing. Then `lipsync_fal.py --jobs parts/S05_lipsync_jobs.json` does the parts with a point and skips the finished ones. Expect ~$0.13 per second and ~70-150 s per part; 6 run in parallel. Existing outputs are skipped. To redo one part after correcting its face, run that part alone: `lipsync_fal.py parts/S05_1.mp4 parts/S05_1.wav synced/S05_1.mp4 --face 410,560@30 --force` (`--force` with `--jobs` would redo every part).
5. **Join**: `lipsync_parts.py join parts/S05_plan.json synced/ final/S05.mp4`. Each part is forced to its exact frame count, skipped parts keep their original frames, a part with no synced file is reported (`--strict` makes that an error), and the total frame count is checked.

Details, model choice and failure cases: `references/lipsync.md`.

## Costs and times (Omni, Kling, Seedance, Eleven Lipsync: 2026-12; Sync 3: 2026-10)

| Step | Count | Cost | Time |
|---|---|---|---|
| Omni clip | per second of output video at 720p (a 6 s clip is ~$0.42; plan ~1.5 calls per shot for retakes) | ~$0.07 | ~30 s per call, 4 in parallel |
| Kling 4.5 Preview clip | per second at 1080p (480p draft: $0.066) | $0.246 | ~200 s per call |
| Seedance 2.6 Flash clip | per second at 720p | ~$0.20 | ~75 s per call |
| Eleven Lipsync | per second | ~$0.055 | ~45 s per part, 2 in parallel |
| Sync 3 lip-sync | per second of output (a part is typically 3-6 s) | ~$0.13 | ~70-150 s per part, 6 in parallel |

## Common mistakes

| Mistake | Result | Fix |
|---|---|---|
| Naming characters in the video prompt | the wrong person moves | describe them by clothes |
| Keeping Omni's audio | invented voices and music under your dialogue | prompt "No dialogue, no music", and still mute it (`-an`) |
| No `duration` | every clip is 10 s and billed as 10 s | set `duration` to the shot's length |
| A prompt without "single continuous shot" | the model cuts to new angles mid-clip | ask for a single continuous shot, no scene cuts |
| Using a take without a sheet | doubled props and new doors ship | sheet every take |
| Re-rolling the whole clip for a bad first second | new problems elsewhere | offset plus slow-down |
| Lip-syncing a whole two-speaker shot | one mouth moves for both lines | split at line boundaries, one speaker per part |
| Letting the model pick the speaker | the wrong face talks | `--face X,Y@FRAME` |
| Shortening the fal key | 401 | pass the key exactly as fal shows it |
| Joining parts without fixing frame counts | the shot drifts out of sync with the edit | `lipsync_parts.py join` |

## Related skills

- [image-generation](../image-generation): the stills (character cards, panels).
- [elevenlabs-tts](../elevenlabs-tts): the dialogue the mouths sync to.
- [viewing-videos](../viewing-videos): frame extraction for reviewing clips.
- [producing-story-videos](../producing-story-videos): the whole story-video workflow (episodes, photo stories) that uses these clips.
