# Video providers: access paths and gates

What it took to reach each model in 2026-10 (Omni re-checked and the fal rows from Kling 4.5 down to Eleven Lipsync added 2026-12). "Verified" means a real clip came back through that path.

| Model | ID / endpoint | Access path | Auth | Gate encountered | Verified | Notes |
|---|---|---|---|---|---|---|
| Gemini Omni 1.2 Flash | `gemini-omni-1.2-flash`, `POST /v1beta/interactions` | Google AI Studio | `x-goog-api-key` (an image-scoped key works) | none | **yes, 2026-12** (1.1 in 2026-10 on anime and photoreal stills) | 3-15 s via `response_format.duration` (default 10 s); 9:16 or 16:9 at 360p/720p/1080p/4k; up to 6 reference images; ~$0.07/s at 720p; Tier 1 limit 40 requests a day; any input aspect, ~25-35 s, synchronous; always adds an audio track; 1.1 accepted a still OpenAI's filter refused to vary. `gemini-omni-1.1-flash` has routed to 1.2 since 2026-12-03 |
| Gemini Omni (inside Flows) | - | ElevenLabs Flows | - | app-only, no API | no | use Google directly |
| Veo 3.1 / Veo 3.1 Fast | Gemini API, image as start frame | Google AI Studio | `x-goog-api-key` | - | no | photoreal stills; check current docs before use |
| Kling 4.5 Preview | `kling/v4.5-preview/image-to-video` | fal queue API | `Authorization: Key <full key>` | none | **yes, 2026-12** | first frame is `start_image_url`; `duration` is a number, 3-45, default 10; 1080p $0.246/s, 480p draft $0.066/s; ~200 s |
| Seedance 2.6 Flash | `bytedance/seedance-2.6/flash/image-to-video` | fal queue API | same | none | **yes, 2026-12** | `duration` is a string, "4" to "30"; `generate_audio: false`; ~$0.20/s at 720p; ~75 s. Full 2.6 (without `/flash`) ~$0.51/s, not tested |
| Muse Video 2 | `meta/muse-video-2/image-to-video` | fal queue API | same | content checker | no | $0.08/s at 720p. Refused our one test panel, a drawn character based on a real person, with `content_policy_violation`; Kling, Seedance and Omni accepted the same panel |
| Eleven Lipsync | `eleven_lipsync_v1`, `POST /v1/lipsync` | ElevenLabs API | `xi-api-key` with lip-sync read **and** write | 401 `missing_permissions` naming `lipsync_write`: a key made before the feature doesn't have it | **yes, 2026-12** | ~$0.055/s, ~45 s; no speaker point |
| Any video model in ElevenLabs Flows | Flows API | ElevenLabs API | `xi-api-key` with the `image_video_generation` permission | 401 `missing_permissions` without the permission; 402 `paid_plan_required` below Pro | no | one key for everything, if the plan allows |
| Sync 3 lip-sync | `fal-ai/sync-lipsync/v3` | fal queue API | `Authorization: Key <full key>` | none | **yes, 2026-10** | ~$0.133/s, 70-150 s per part |
| Descript lip-sync 2.5 | `descript/lipsync/v2.5` | fal | same | - | **yes, 2026-12** | $0.08/s, ~32 s; one visible face |
| Veed lip-sync 2 | `veed/lipsync/v2` | fal | same | - | **yes, 2026-12** | $0.07/s, ~33 s |
| HeyGen Avatar 6 | `heygen/avatar-6/ref-video-to-video` | fal | same | drawn characters only, no real people | **yes, 2026-12** | $0.10/s at 1080p; makes a new performance, see lipsync.md |
| Kling lip-sync | `fal-ai/kling-video/lipsync/audio-to-video` | fal | same | - | no | alternative, not compared |
| PixVerse lip-sync | `fal-ai/pixverse/lipsync` | fal | same | - | no | alternative, not compared |

## fal REST, without the SDK

`scripts/lipsync_fal.py` uses these (current as of 2026-10):
1. **Upload token:** `POST https://rest.fal.ai/storage/auth/token?storage_type=fal-cdn-v3` (`Authorization: Key <key>`, body `{}`), which returns `{token, token_type, base_url}`.
2. **Upload:** `POST https://v3.fal.media/files/upload` with the raw bytes and `Authorization: <token_type> <token>`, which returns `{access_url}`.
3. **Submit:** `POST https://queue.fal.run/fal-ai/sync-lipsync/v3`, which returns `{request_id, status_url, response_url}`.
4. **Poll** `status_url` until `COMPLETED`. A failed job is also `COMPLETED`, with an `error` field.
5. **Fetch** `response_url`, which returns `{video: {url}}`. Download it promptly: media URLs expire.

The older `storage/upload/initiate?storage_type=gcs` path now answers `400 Invalid storage type`.

## Check access before a batch

Make one cheap call per provider and read the error body:
- **401 / 403:** the key, or its permissions. Fix it in the dashboard.
- **402:** the plan.
- **429:** rate limit. Lower the concurrency.

Never retry a 401 or 402 in a loop: it will not start working, and some providers count failed calls.
