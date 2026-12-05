# Gemini Omni 1.2 Flash: image to clip

`gemini-omni-1.2-flash` through Google's **Interactions API**, with a Google AI Studio key. It replaced 1.1 (released 2026-11-05); since 2026-12-03 every request to `gemini-omni-1.1-flash` is routed to 1.2 and billed at 1.2 rates. The prompting below was worked out on 1.1 across a full animated episode in 2026-10, and 1.2 calls with it came back as expected in 2026-12. Inside ElevenLabs Flows the model is app-only; through Google it is a plain synchronous HTTP call.

## Request

```
POST https://generativelanguage.googleapis.com/v1beta/interactions
x-goog-api-key: $GEMINI_API_KEY
Content-Type: application/json
```
```json
{"model": "gemini-omni-1.2-flash",
 "input": [{"type": "image", "data": "<base64 JPEG, fitted inside 1080x1920>", "mime_type": "image/jpeg"},
           {"type": "text", "text": "<base prompt> + <timeline>"}],
 "response_format": {"type": "video", "aspect_ratio": "9:16", "resolution": "720p", "duration": "6s"},
 "store": false, "background": false, "stream": false}
```
- **`duration`** is whole seconds from `"3s"` to `"15s"`. Without it the clip is 10 s, and you pay for 10 s. It wins over any length the prompt states; over 15 s is an invalid-argument error.
- **`resolution`** is `360p`, `720p` (default), `1080p` or `4k`. 1080p and 4k are upsampled, cost more (see Cost) and take longer.
- The call is synchronous: about 25-35 s at 720p, so allow a long timeout (the script uses 900 s).
- The video is at `steps[]` with `type == "model_output"`, then `content[].data`, as a base64 mp4.
- The output is 720x1280 (9:16) at 24 fps for 720p, **always with an audio track the model invented**. Mute it: your dialogue comes from TTS.
- Retry 429, 500 and 503 with a pause. Never retry a 400 (bad key or bad body) or a 403.
- No system instructions, temperature or negative-prompt parameter. Put negatives in the prompt: "Do not ...", "No ...".
- **Rate limits (2026-12, paid tiers only):** Tier 1 is 8 requests a minute and **40 a day**; Tier 2 is 16 and 200; Tier 3 is 40 and 2,000. An episode of 30 shots with retakes does not fit in one Tier 1 day, so check your tier before you plan the batch.
- **Large outputs:** the video comes back inline as base64. Google says responses over 4 MB (1080p and 4k) should use `"delivery": "uri"` with `"store": true`, then poll the file until `ACTIVE` and download it. The script only does inline delivery; it was checked at 720p (3-5 s clips, 1.5 MB for 3 s).
- **Inputs Google blocks:** images of certain recognizable people, and in the EEA, Switzerland and the UK, images containing minors. Prompts are evaluated in English; other languages may work but are untested by Google.
- **No audio inputs.** The API takes no voice or audio references, so in-model lip-sync to your own dialogue is not available; keep lip-sync as a separate step (`references/lipsync.md`).

`scripts/omni_generate.py` does all of this, with takes, skip-existing and `duration`.

### More than one image

A request takes up to 6 reference images, up to 3 per character for up to 2 characters. The model binds each image to its role by its order in `input` and by what the prompt says about it, so name each role in plain words:
```text
Use the first image as the starting frame. Use the other images as character references for the woman in the red jacket.
```
The `<FIRST_FRAME>` and `<IMAGE_REF_N>` tags from older examples are deprecated; don't use them. `omni_generate.py` sends one image, the starting frame; for character references, add more image items to `input` after it.

## Prompt anatomy

**Base**, prefixed to every shot:
```text
Use this image as the starting frame and bring it to life as it is: same art style, palette, light and layout, and every character keeps the face, hair, build and clothes they have in it. Natural, fluid movement. A single continuous shot, no scene cuts. Nothing written on screen, no speech bubbles, nobody new. No dialogue, no music.
```
- **"A single continuous shot, no scene cuts"**: by default the model turns a prompt into a short multi-shot story, with new angles. For a clip that animates one still, ask for one shot.
- **"No dialogue, no music"**: the model always generates audio. This keeps the track quiet, but mute it downstream anyway.

**Timeline**, one bracket per beat, ending at the clip's `duration` (3-15 s; set the duration, the timeline alone does not decide the length).

Example 1: a two-person dialogue panel (both will be lip-synced):
```text
[0-3s] The woman in the red jacket on the left leans forward and talks, excited, gesturing with one hand. The friend in the green hoodie on the right listens and nods. [3-6s] The friend in the green hoodie talks back, shrugging; the woman in the red jacket crosses her arms. Subtle camera push-in.
```
- Characters are named by **what they wear and where they are**. The model doesn't know who "Maya" is.
- Each speaker **"talks"** in their own bracket, so their mouth is already moving where the lip-sync will go.
- The listener gets a small reaction, not stillness.

Example 2: a stormy-night scene with every pin it needed (a fictional version of a real shot):
```text
Static camera; the set never changes and has a single window, in the left wall, and no other window or door. Only ONE hooded figure exists, always outside that window: an unlit dark form with no visible face or eyes and no light on it, carrying one lantern. [0-4s] A lighthouse keeper in a yellow raincoat dozes at the desk, takes a sip from a mug and peers at the window. [4-6s] The hooded figure stops and glances at her. [6-9s] The hooded figure backs away into the rain and is gone; the keeper looks straight at the camera, defeated. Nobody else appears, no extra window, no glowing eyes.
```
Each sentence before the timeline answers a failure of an earlier take (see `failure-modes.md`). Pins go **before** the timeline, so they frame everything after them.

## Takes

- One take is fine for simple motion.
- After any failure, use `--takes 3`: same prompt, three clips, `S09_t1.mp4` to `S09_t3.mp4`.
- Compare them on one sheet (`take_sheet.py sheet`), pick, copy the winner to `S09.mp4`, and keep the rest in `_old/`.
- The script never overwrites, so a rerun after a partial failure only pays for what is missing.

## Limits seen

Seen on 1.1 in 2026-10; not yet re-checked one by one on 1.2. Third-party tests of 1.2 (2026-11) add two:
- **The still is a starting point, not an anchor.** With a prompt about something else, a 1.2 clip opened on the still and then moved to the scene the prompt described (1.1 ignored the still instead). Describe what is in the image, then how it moves.
- **About one instruction in four gets skipped** in a long prompt, most often a background change or a final camera move. Keep the timeline short and check each beat on the sheet.

- Faces and outfits hold well up to about 8 s. Past that, drift starts.
- **Drift also starts with framing.** When a clip ends on a closer view of a face than the still had, the model invents detail at the larger size and the face turns rounder and more generic (seen at ~5 s on a photoreal still). Pin the distance: "the camera keeps the same distance; the face never gets larger than in the first frame", or end at the source scale.
- **Small facial actions can be skipped**, especially in the last beat: "[4-6s] ... a quick wink" never appeared (one test). Give a small action its own beat, not the final one, and look for it on the sheet.
- **Input aspect doesn't have to match.** A 2:3 still sent with `--aspect 9:16` came back as a clean 720x1280 clip, and it looked better than a version pre-outpainted to 9:16 (one test each).
- **Moderation differs by provider.** A costume still that OpenAI's output filter refused to produce as a variant was accepted by Google for animation (one case). If GPT Image refuses a variant, the GPT still you already have can still be animated.
- Wide shots with many people get more hand and body errors than two-shots. Keep crowd motion small ("the people around them nod").
- Text inside the still (signs, phone screens) gets garbled when it moves. Keep text out of the panel and overlay it in the edit.
- Gestures at the start of a clip often happen once, stop, and happen again. Plan to start the clip after the first one (see `failure-modes.md`).

## Cost

Google's list price (2026-12) is $12.00 per 1M video output tokens at 5,792 tokens per second of 720p, about **$0.07 per second of video**, 30% below 1.1's $0.10. A 6 s clip is about $0.42, and a clip with no `duration` is 10 s, about $0.70. Other resolutions: 360p ~$0.023/s, 1080p ~$0.104/s, 4k ~$0.209/s. 360p is a cheap way to test a prompt, but a 720p rerun is a new clip, not the same one. Refused requests are not billed. There is no free tier. Plan about 1.5 calls per shot for retakes, and check the current pricing page (aistudio.google.com/docs/pricing) before a large batch.
