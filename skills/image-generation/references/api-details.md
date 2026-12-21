# API Technical Details

## Google Gemini Image Generation

### Endpoint
```
POST https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent
```

### Authentication
Header: `x-goog-api-key: YOUR_API_KEY`

### Request Format
The Gemini API uses a unified `generateContent` endpoint. Images are passed as `inlineData` parts alongside text parts. Multiple input images become multiple `inlineData` parts (up to 14) ahead of the text part; the same payload shape serves both editing and reference-based generation — there is no separate edit endpoint.

```json
{
  "contents": [
    {
      "parts": [
        {
          "inlineData": {
            "mimeType": "image/png",
            "data": "<base64-encoded-image>"
          }
        },
        {
          "text": "Edit instruction here"
        }
      ]
    }
  ],
  "generationConfig": {
    "responseModalities": ["TEXT", "IMAGE"],
    "imageConfig": {
      "aspectRatio": "16:9",
      "imageSize": "2K"
    },
    "thinkingConfig": {
      "thinkingLevel": "minimal"
    }
  }
}
```

### Optional Parameters (generationConfig)

| Parameter | Values | Notes |
|-----------|--------|-------|
| `responseModalities` | `["TEXT", "IMAGE"]` or `["IMAGE"]` | Default is both; `["IMAGE"]` suppresses text response |
| `imageConfig.aspectRatio` | 14 ratios (see below) | Default `1:1` |
| `imageConfig.imageSize` | `512`, `1K`, `2K`, `4K` | **UPPERCASE required** — lowercase is a hard API rejection. Default `1K`. `512` exclusive to `gemini-3.1-flash-image`; Pro supports `1K`/`2K`/`4K`. |
| `thinkingConfig.thinkingLevel` | `minimal` (default) or `High` | Capital H. Higher levels improve complex compositions, increase latency. |
| `thinkingConfig.includeThoughts` | boolean | Controls whether thought images/text appear in response |

**14 aspect ratios** (Nano Banana 3 and 3.1 Flash): `1:1`, `16:9`, `9:16`, `4:3`, `3:4`, `3:2`, `2:3`, `4:5`, `5:4`, `21:9`, `1:4`, `4:1`, `1:8`, `8:1`. The 4 extreme ratios are on Nano Banana 3 (Google's model page lists all 14, and `1:8` drew 352x2816 on 2026-12-09) and the Nano Banana 2 models (3.1 Flash, 3.1 Flash Lite and 2.1; OpenRouter's `/api/v1/images/models` lists all 14 for each, read 2026-11-27); the Pro image model supports only 10 ratios. `gemini.sh` refuses a ratio its model does not draw before the request.

### Google Search Grounding (Gemini 3 image models; Image Search on 3.1 Flash only)
Top-level `tools` field (REST uses `google_search`, SDKs use `googleSearch`):

```json
{
  "contents": [...],
  "generationConfig": {...},
  "tools": [{"google_search": {}}]
}
```

3.1 Flash also supports Image Search grounding:

```json
"tools": [{"googleSearch": {"searchTypes": {"webSearch": {}, "imageSearch": {}}}}]
```

Pricing: 5,000 grounding prompts/month free across Gemini 3 models, then $14 per 1,000 queries.

### Response Format
```json
{
  "candidates": [
    {
      "content": {
        "parts": [
          {"text": "Description of generated image"},
          {
            "inlineData": {
              "mimeType": "image/png",
              "data": "<base64-encoded-output>"
            }
          }
        ]
      }
    }
  ],
  "usageMetadata": {
    "promptTokenCount": 12,
    "candidatesTokenCount": 1126,
    "candidatesTokensDetails": [
      {"modality": "TEXT", "tokenCount": 6},
      {"modality": "IMAGE", "tokenCount": 1120}
    ],
    "thoughtsTokenCount": 200,
    "totalTokenCount": 1338
  }
}
```

The gallery estimates a frame's cost from `usageMetadata`: `promptTokenCount` as input, `thoughtsTokenCount` and the `TEXT` candidate tokens as text output, and the `IMAGE` candidate tokens as image output, at the rates in `scripts/image-prices.json`. The API leaves out a count of zero (see Frame cost in `docs/GALLERY.md`).

### Models
- `gemini-nano-banana-3` (default): "Nano Banana 3", GA 2026-12-08, which Google's model page calls its flagship image generation and editing model. 14 aspect ratios (incl. extreme 1:4, 4:1, 1:8, 8:1; `1:8` drew 352x2816 on 2026-12-09), `1K`, `2K` and `4K` through `--image-size` (the page also lists 8K, which the plugin does not send), 14 reference images recommended. The model page gives no per-image price; see Pricing below for its token rates.
- `gemini-3-pro-image`: "Nano Banana Pro", GA 2026-05-28. Premium tier, professional asset production, 10 aspect ratios, up to 14 reference images.
- `gemini-3.1-flash-image`: "Nano Banana 2", GA 2026-05-28. 4K output, 14 aspect ratios (incl. extreme 1:4, 4:1, 1:8, 8:1), thinking, search grounding. Also supports `512` resolution.
- `gemini-3.1-flash-lite-image`: "Nano Banana 2 Lite". Cheapest tier, about $0.034 per 1K image.
- `gemini-3-pro-image-preview` and `gemini-3.1-flash-image-preview`: the pre-GA IDs. Still answer as of 2026-09-02 but passed their earliest shutdown date (2026-06-25) and are gone from the model tables.
- `gemini-2.5-flash-image`: Previous generation, 1K only, with no `imageSize`: `gemini.sh` and `openrouter.sh` refuse a size for it before the request. **Earliest shutdown 2027-03-15**. Google names `gemini-3.1-flash-lite-image` as its replacement.
- `gemini-nano-banana-2.1`: "Nano Banana 2.1", released 2026-10-06, Flash tier, Google's named replacement for `gemini-3.1-flash-image`. The plugin's fallback when the default is unavailable to the key.
- An unknown or retired model answers HTTP 404 with `{"error": {"code": 404, "message": "models/<id> is not found for API version v1beta, or is not supported for generateContent. ...", "status": "NOT_FOUND"}}` (captured 2026-11-05).

### Pricing (gemini-3.1-flash-image, Standard tier)
| Resolution | Cost per image | Output tokens |
|------------|----------------|---------------|
| 512        | $0.045         | 747           |
| 1K         | $0.067         | 1,120         |
| 2K         | $0.101         | 1,680         |
| 4K         | $0.151         | 2,520         |

Token rates: input $0.50/MTok, output text+thinking $3.00/MTok, output images $60.00/MTok. Batch API: 50% discount.

### Pricing (gemini-nano-banana-3 and gemini-nano-banana-2.1, Standard tier)

Token rates: input $1.50/MTok, output text+thinking $7.50/MTok, output images $30.00/MTok, the same for both models (read 2026-12-12). `scripts/image-prices.json` holds these rates for the gallery's cost estimates.

### Pricing (gemini-3-pro-image, Standard tier)
| Resolution | Cost per image | Output tokens |
|------------|----------------|---------------|
| 1K, 2K     | $0.134         | 1,120         |
| 4K         | $0.24          | 2,000         |

Token rates: input text/image $2.00/MTok (about $0.0011 per input image), output text+thinking $12.00/MTok, output images $120.00/MTok.

### Rate Limits
- **Free tier: image generation not available** (IPM dropped to 0 in December 2025)
- Paid tier limits now dynamic — check AI Studio dashboard for current numbers
- Tier qualification: Tier 1 ($5 paid), Tier 2 ($100 + 3 days), Tier 3 ($1,000 + 30 days)

### Constraints
- Max input image: 7 MB per image
- Max request size: 20 MB
- Input images auto-scaled to max 3072x3072
- **SynthID watermark is mandatory** — embedded in every image, cannot be disabled
- ONE image per API call (use Batch API for bulk)
- Multi-image input: up to 14 refs (10 object + 4 character on 3.1 Flash; 6 object + 5 character + 3 style on Pro)
- No transparent backgrounds, no negative prompts, no function calling/structured outputs/caching
- Text rendering: keep under 25 characters for reliable output

### finishReason codes (response field)
- `STOP`: success
- `SAFETY`: output blocked — check `safetyRatings.blocked`, rephrase and retry
- `PROHIBITED_CONTENT`: topic blocked, do not retry
- `RECITATION`: copyright detected, rephrase

---

## OpenAI GPT Image

### Endpoints
- Generation: `POST https://api.openai.com/v1/images/generations`
- Editing: `POST https://api.openai.com/v1/images/edits`

### Authentication
Header: `Authorization: Bearer YOUR_API_KEY`

### Generation Request
```json
{
  "model": "gpt-image-2",
  "prompt": "description",
  "n": 1,
  "size": "1024x1024",
  "quality": "high",
  "output_format": "png",
  "background": "auto",
  "moderation": "auto",
  "output_compression": 80
}
```

### Edit Request (multipart/form-data)
```
model=gpt-image-2
prompt=edit instruction
image[]=@path/to/first.png
image[]=@path/to/second.png
size=1024x1024
quality=high
background=auto
output_format=png
moderation=auto
```

Multiple input images are sent as repeated `image[]` fields (up to 16). The generation endpoint accepts no image parameters, so reference-based composition goes through `/v1/images/edits`.

### Edit Request (JSON body alternative, available since 2026-02-09)
```json
POST /v1/images/edits
Content-Type: application/json

{
  "model": "gpt-image-2",
  "prompt": "...",
  "images": [
    {"image_url": "https://example.com/source.png"},
    {"file_id": "file-abc123"}
  ]
}
```
Accepts either `image_url` (URL or base64 data URL, max 20MB) or `file_id` (Files API upload). Multipart form format still supported in parallel.

### Optional Parameters

| Parameter | Values | Notes |
|-----------|--------|-------|
| `size` | `auto` or `WxH` | Plugin default `1024x1024`. gpt-image-2 and the two gpt-image-2.5 models take any size with both edges multiples of 16, max edge 3840, long-to-short ratio at most 3:1 and 655,360 to 8,294,400 total pixels (such as `2048x1152`, `3840x2160`); OpenAI calls sizes above `2560x1440` experimental on the 2.5 models. OpenAI's guide (read 2026-11-27) gives Sunburst and Flare in GPT-Image-2.6 and 2.5 the same rules: edges multiples of 16, ratio between 1:3 and 3:1, no edge over 3840, 655,360 to 8,294,400 pixels. `openai.sh` turns `--aspect-ratio` and `--size-tier` into one of these sizes from a table in `scripts/aspect-ratios.sh` (16:9 at 2K is `2736x1536`) |
| `quality` | `auto`, `low`, `medium`, `high`, `xhigh`, `max` | Plugin default `high`. `xhigh` and `max` exist only on the gpt-image-2.5 and 2.6 models; older models stop at `high` |
| `background` | `auto`, `transparent`, `opaque` | `transparent` supported on the two gpt-image-2.5 models and, in preview, on gpt-image-2 (`png` or `webp` output only; `jpeg` is not supported with it). OpenAI's guide does not state it for the 2.6 models; `gpt-image-2.6-sunburst` returned a PNG with transparent pixels on 2026-11-05 |
| `output_format` | `png`, `jpeg`, `webp` | `jpeg` is faster than `png` |
| `output_compression` | integer 0-100 | Only applies to `jpeg`/`webp` |
| `moderation` | `auto` (default), `low` | Less restrictive filtering; gpt-image models only |
| `input_fidelity` | `low` (default), `high` | Edit only; every model of the gpt-image-2 family rejects it with HTTP 400 `does not support the 'input_fidelity' parameter`: gpt-image-2, which always uses high fidelity, the two gpt-image-2.5 models and both 2.6 models, the default included (the 2.5 models and gpt-image-2.6-flare checked 2026-12-09). `openai.sh` refuses the flag for them before the request. `high` preserves faces/logos/textures. |
| `partial_images` | integer 0-3 | SSE streaming, +100 output tokens per partial |

### Response Format
```json
{
  "data": [
    {
      "b64_json": "<base64-encoded-image>"
    }
  ],
  "usage": {
    "total_tokens": 1106,
    "input_tokens": 50,
    "input_tokens_details": {"text_tokens": 50, "image_tokens": 0},
    "output_tokens": 1056,
    "output_tokens_details": {"text_tokens": 0, "image_tokens": 1056}
  }
}
```

The gallery estimates a frame's cost from `usage`: `input_tokens_details.text_tokens` and `image_tokens` as text and image input, and `output_tokens_details.image_tokens` as image output, at the rates in `scripts/image-prices.json`. An answer without `output_tokens_details` has its `output_tokens` priced as image output; one that counts text output tokens gets no estimate (see Frame cost in `docs/GALLERY.md`).

### Models
- `gpt-image-2.6-sunburst` (default): The 2.6 model for detailed work and precise edits; `gpt-image-2.6-flare` is the faster one. Generation and edit endpoints only, no dated snapshot, same per-token price as `gpt-image-2`. Sent `input_fidelity`, it answers HTTP 400 `"The model 'gpt-image-2.6-sunburst' does not support the 'input_fidelity' parameter."` (captured 2026-11-05)
- `gpt-image-2`: Snapshot: `gpt-image-2-2026-04-21`
- `gpt-image-1.5` (snapshot `gpt-image-1.5-2025-12-16`), `gpt-image-1-mini` and `chatgpt-image-latest`: shut down 2026-12-01, and gone from `/v1/models` (checked 2026-12-09)
- `gpt-image-1`: Retired 2026-10-23, and gone from `/v1/models` (checked 2026-11-05). OpenAI named `gpt-image-2.5-sunburst` or `gpt-image-2.5-flare` as the replacement for `gpt-image-1` and the three above
- `dall-e-2` and `dall-e-3`: gone from `/v1/models` (checked 2026-12-09)
- `gpt-image-2.5-sunburst`: "most capable model for image generation and editing", same per-token price as `gpt-image-2`, no announced shutdown. The plugin's fallback when the default is unavailable to the key. Every 2K and 4K size in the `openai.sh` table holds more pixels than `2560x1440`, so on this fallback they are sizes OpenAI calls experimental.
- An unknown or retired model answers HTTP 400 with `{"error": {"message": "The model '<id>' does not exist.", "type": "image_generation_user_error", "param": "model", "code": "invalid_value"}}` on both endpoints (captured 2026-11-05 for an unknown id and for `dall-e-3`).

### Pricing

**gpt-image-2** token pricing (standard): input image $8/MTok, input text $5/MTok, output image $30/MTok (cached input $2 image, $1.25 text; Batch halves each). OpenAI publishes no flat per-image price for it; see the cost calculator in its image generation guide.

### Rate Limits (IPM/TPM, applies to all gpt-image models)
| Tier | Qualification | IPM | TPM |
|------|---------------|-----|-----|
| Free | — | Not supported | — |
| 1 | $5 paid | 5 | 100K |
| 2 | $50 + 7 days | 20 | 250K |
| 3 | $100 + 7 days | 50 | 800K |
| 4 | $250 + 14 days | 150 | 3M |
| 5 | $1,000 + 30 days | 250 | 8M |

Batch API (available since 2026-02-10) does NOT count against IPM limits.

### Constraints
- Prompt max: 32,000 characters
- Up to 10 images per generation request
- Up to 16 input images for editing (multipart: repeated `image[]` fields; JSON: `images` array)
- Organization verification required

---

## xAI Grok Image

### Endpoints
- Generation: `POST https://api.x.ai/v1/images/generations`
- Editing: `POST https://api.x.ai/v1/images/edits` (dedicated edit endpoint, added 2026-01-28)

The plugin posts generation to `/v1/images/generations` and editing to `/v1/images/edits` (edit mode previously went through the generations endpoint with a single `image_url` — that legacy form still works). The edit endpoint supports multi-image editing (up to 5 images on grok-imagine-image-2.0, which the plugin allows).

### Authentication
Header: `Authorization: Bearer YOUR_API_KEY`

### Generation Request
```json
{
  "model": "grok-imagine-image-2.0",
  "prompt": "description",
  "n": 1,
  "response_format": "b64_json",
  "resolution": "2k",
  "aspect_ratio": "16:9"
}
```

Substitute `grok-imagine-image` for the standard-tier model. It takes the same parameters except `quality` and the `21:9` and `5:2` ratios; `xai.sh` refuses those two ratios for it before the request.

### Edit Request — legacy `image_url` via generations endpoint
```json
{
  "model": "grok-imagine-image-2.0",
  "prompt": "edit instruction",
  "n": 1,
  "response_format": "b64_json",
  "image_url": "data:image/png;base64,<base64-encoded-image>"
}
```

### Edit Request — dedicated `/v1/images/edits` endpoint (used by the plugin)
Single image:
```json
{
  "model": "grok-imagine-image-2.0",
  "prompt": "edit instruction",
  "image": {"type": "image_url", "url": "https://..."}
}
```

Multi-image (up to 5):
```json
{
  "model": "grok-imagine-image-2.0",
  "prompt": "...",
  "images": [
    {"type": "image_url", "url": "..."},
    {"type": "image_url", "url": "..."}
  ],
  "aspect_ratio": "3:2"
}
```

The plugin always sends the `images` array form — even for a single input image — with each entry a base64 data URI: `{"type": "image_url", "url": "data:image/png;base64,..."}`.

**Important quirk**: For single-image edits, the output aspect ratio matches the input image's ratio. You cannot override `aspect_ratio` on single-image edits. Multi-image edits allow override (defaults to first image's ratio). Given a ratio and one input image, `xai.sh` and `openrouter.sh` (for an `x-ai/` model) print a line that says xAI ignores it.

### Optional Parameters
| Parameter | Values | Notes |
|-----------|--------|-------|
| `aspect_ratio` | `1:1`, `16:9`, `9:16`, `4:3`, `3:4`, `3:2`, `2:3`, `2:1`, `1:2`, `19.5:9`, `9:19.5`, `20:9`, `9:20`, `21:9`, `5:2`, `auto` | `auto` lets model pick; `21:9` and `5:2` added 2026-08-28 with `grok-imagine-image-2.0`, so `xai.sh` refuses them for `grok-imagine-image`, the fallback, before the request |
| `resolution` | `1k`, `2k` | **LOWERCASE required** — opposite of Gemini! `grok-imagine-image` costs the same at both; the price of `grok-imagine-image-2.0` rises with resolution. `xai.sh` sends `2k` for a `4K` `--size-tier`, and prints a line that says so. |
| `quality` | `low`, `medium`, `auto` | `grok-imagine-image-2.0` only. Omitted means `auto`: `low` for generation, `medium` for edits |
| `n` | 1-10 | Images per request |
| `response_format` | `url`, `b64_json` | Default: `url` |

### Response Format
```json
{
  "data": [
    {
      "b64_json": "<base64-encoded-image>",
      "revised_prompt": "chat-model-revised version of your prompt"
    }
  ],
  "usage": {
    "cost_in_usd_ticks": 400000000
  }
}
```

The gallery takes a frame's cost from `usage.cost_in_usd_ticks`, xAI's charge for the request at 10,000,000,000 ticks to the dollar, so 400000000 is $0.04 (see Frame cost in `docs/GALLERY.md`).

When `response_format` is `"url"`, the response contains `url` instead of `b64_json`. URLs are temporary.

### Models
- `grok-imagine-image-2.0` (default): Flagship since 2026-08-07. Adds `quality` (`low`, `medium`, `auto`; omitted means `auto`, served as `low` for generation and `medium` for edits, billed as served), up to 5 reference images on edits (was 3), and the `21:9` and `5:2` ratios (2026-08-28 release notes).
- `grok-imagine-image-quality`: retired; the API answered HTTP 404 for it on 2026-11-26. xAI launched it 2026-05-06 as the quality mode, with aliases `grok-imagine-image-quality-20260403`, `grok-imagine-image-quality-latest` and `grok-imagine-image-pro` (xAI retired the pro slug 2026-05-15 and redirected it here).
- `grok-imagine-image`: Standard tier. Versioned as `grok-imagine-image-2026-03-02`. 1K/2K resolution, 300 RPM.
- `grok-2-image-1212` (aka `grok-2-image`): retired (deprecated 2026-02-28); the API answered HTTP 404 for it on 2026-11-05. Migration target is `grok-imagine-image`.
- The plugin falls back to `grok-imagine-image` when the default is unavailable to the key.
- An unknown or retired model answers HTTP 404 with `{"code": "not-found", "error": "The model <id> does not exist or your team <team id> does not have access to it. ..."}` on both endpoints (captured 2026-11-05 for an unknown id and for `grok-2-image`).

### Pricing
| Model | Output per image | Image input |
|-------|------------------|-------------|
| `grok-imagine-image-2.0` | $0.04 (1K, low) to $0.08 by resolution and quality | $0.01 |
| `grok-imagine-image` | $0.02 | $0.002 |

Multi-image edit example: 5 images on 2.0 at 1K low = `5 × $0.01 + $0.04 = $0.09`.

### Rate Limits
- **Free tier removed 2026-03-19** — API requires billing
- `grok-imagine-image`: 300 RPM
- `grok-imagine-image-2.0`: see the model page on docs.x.ai for the current limits
- Increased limits available by request form

### Batch API (2026-03-15)
Image generation and editing supported via `/v1/batches`. Batch URLs expire after 1 hour.

### Constraints
- Max 10 images per generation request
- Multi-image editing: up to 5 images
- Generated URLs are temporary (download promptly)
- Per-image pricing (not token-based)
- Prompts are revised by a chat model before generation (returned as `revised_prompt`)
- `size`, `style`, `seed`, `negative_prompt`, `guidance_scale`, `mask`: not supported. Only `grok-imagine-image-2.0` takes `quality`
- **JPEG output quirk**: `response_format: "b64_json"` returns JPEG-encoded data regardless of filename. Files saved as `.png` contain JPEG content. Confirmed in official docs (examples save output with `.jpg` extension).
- **Content moderation tightened 2026-01**: two-layer guard (prompt + post-gen classifier). Expect `content_policy_violation` errors on prompts with real identifiable people in altered contexts.

## OpenRouter (gateway)

OpenRouter is not a first-party image API — it is a gateway that fronts many providers' models behind one key. It draws images through two endpoints: **chat completions**, for models that output images and text, and the **images** endpoint, for every image model. A model that outputs images and no text works only on the images endpoint: chat completions answered `openai/gpt-image-2` with HTTP 404, "openai/gpt-image-2 is an image generation model and cannot be used with the chat/completions endpoint. Use the /api/v1/images endpoint instead.", and `x-ai/grok-imagine-image-2.0` with HTTP 404, "No endpoints found that support the requested output modalities: image, text" (both 2026-11-26).

### Endpoints
- Generation and editing, every request first: `POST https://openrouter.ai/api/v1/chat/completions`
- Generation and editing, after chat completions turns the model away: `POST https://openrouter.ai/api/v1/images`

Neither has a separate edit endpoint; editing is generation with input images attached. The plugin sends every request to chat completions. When that answers HTTP 404 with either message above, it sends the same request once to the images endpoint and prints a line saying so. The second message does not prove that a model outputs only images: OpenRouter also sends it for a model with no endpoint that outputs images and text (captured 2026-11-05, see Models below), and the images request for such a model fails with its own error. For the default model, the fallback to `google/gemini-3.1-flash-image` on chat completions runs before this step, as for any 404, so a default run never reaches the images endpoint unless the fallback model gets one of the two answers as well.

### Authentication
- Header: `Authorization: Bearer $OPENROUTER_API_KEY`
- Optional attribution headers: `HTTP-Referer: <site-url>` and `X-Title: <site-name>` (the plugin sends these from `--site-url` / `--site-name` or `OPENROUTER_SITE_URL` / `OPENROUTER_SITE_NAME`)

### Request Format
The prompt is a normal chat message; image output is opted into with `modalities`. With no input images, `content` is a plain string:
```json
{
  "model": "google/gemini-3.1-flash-image",
  "modalities": ["image", "text"],
  "messages": [{"role": "user", "content": "a serene mountain landscape at sunset"}]
}
```
When the request carries input images, in either mode, `content` is an array whose first part is the text prompt, followed by one `image_url` part per input image. Each image is a base64 data URL (the plugin streams these via `jq --rawfile` and posts with `curl --data-binary @-` to stay under ARG_MAX, mirroring gemini.sh):
```json
{
  "model": "google/gemini-3.1-flash-image",
  "modalities": ["image", "text"],
  "messages": [{
    "role": "user",
    "content": [
      {"type": "text", "text": "change the sky to a starry night"},
      {"type": "image_url", "image_url": {"url": "data:image/png;base64,<...>"}}
    ]
  }]
}
```

### Response Format
On chat completions, the generated image comes back as a base64 data URL inside the assistant message's `images` array (not the OpenAI `data[].b64_json` shape):
```json
{
  "choices": [{
    "message": {
      "role": "assistant",
      "content": "",
      "images": [{"type": "image_url", "image_url": {"url": "data:image/png;base64,<...>"}}]
    }
  }],
  "usage": {
    "prompt_tokens": 12,
    "completion_tokens": 1120,
    "total_tokens": 1132,
    "cost": 0.067206
  }
}
```
The gallery takes a frame's cost from `usage.cost`, OpenRouter's charge for the request in dollars (see Frame cost in `docs/GALLERY.md`).

The plugin reads `.choices[0].message.images[0].image_url.url`, strips the `data:<mime>;base64,` prefix, and decodes the remainder. If no image is present it falls back to reporting `.choices[0].message.content` (a refusal or text-only reply). Errors come back as `.error.message`, except a failure upstream mid-generation: that arrives as HTTP 200 with `choices[0].error` (`code`, `message`), which the plugin reports by its code and message.

### Images Endpoint
Documented in OpenRouter's [OpenAPI spec](https://openrouter.ai/openapi.json) (`createImages`, schema `ImageGenerationRequest`) and the [image generation guide](https://openrouter.ai/docs/guides/overview/multimodal/image-generation). The request needs `model` and `prompt`. The plugin sends `response_format: "b64_json"`, the documented default, so the image comes back inline; `"url"` would return a signed link that expires within 24 hours. With input images, in either mode, it adds them as `input_references`, the same `image_url` parts chat completions takes, each a base64 data URL (the spec also allows HTTP(S) URLs, up to 16, fewer on many models):
```json
{
  "model": "openai/gpt-image-2",
  "prompt": "change the sky to a starry night",
  "response_format": "b64_json",
  "input_references": [
    {"type": "image_url", "image_url": {"url": "data:image/png;base64,<...>"}}
  ]
}
```
The spec also lists `aspect_ratio`, `resolution` (`512`, `768`, `1K`, `1.5K`, `2K`, `4K`, `8K`), `size`, `quality`, `n` (1-10), `background`, `output_format`, `seed` and `markup`. The plugin sends `aspect_ratio` and `resolution` from `--aspect-ratio` and `--size-tier`, and none of the others. The guide says providers clamp a ratio to the subset they support, so `openrouter.sh` checks the ratio itself for `google/` and `x-ai/` models before the request. `x-ai/grok-imagine-image-2.0` lists `resolution` `1K` and `2K` only, so the script sends `2K` for `4K` and prints a line that says so. `openai/` models list no `resolution` at all; the script sends the tier to them unchanged. `GET /api/v1/images/models` gives each model's `supported_parameters`, among them its `input_references` range: a range starting at 1 marks an edit-only model, and a model without the entry takes no input image.

The response holds the images in `data[]`:
```json
{
  "created": 1748372400,
  "data": [{"b64_json": "<...>", "media_type": "image/png"}],
  "usage": {"prompt_tokens": 0, "completion_tokens": 4175, "total_tokens": 4175, "cost": 0.04}
}
```
The plugin decodes `.data[0].b64_json`, and reports the whole body when that field is absent. Errors take the same `{"error": {"code": <status>, "message": "..."}}` shape as chat completions, with the statuses 400, 401, 402, 403, 404, 413, 429, 500, 502, 524 and 529 in the spec; the plugin reports them as `OpenRouter API returned HTTP <status>: <message>`. The guide adds that a generation that does not finish returns 502 rather than a partial image.

### Models
`--model` (or `OPENROUTER_IMAGE_MODEL`) accepts any OpenRouter slug that supports image output. Default: `google/gemini-nano-banana-3`. Others include `google/gemini-nano-banana-2.1`, `google/gemini-3.1-flash-image`, `google/gemini-3-pro-image` (drawn through chat completions), `x-ai/grok-imagine-image-2.0` and `openai/gpt-image-2` (answered HTTP 404 on chat completions, drawn through the images endpoint). See [openrouter.ai/models](https://openrouter.ai/models?fmt=cards&output_modalities=image).

When the default is unavailable to the key, the plugin falls back to `google/gemini-3.1-flash-image`. An unknown slug answers HTTP 400 with `{"error": {"message": "<slug> is not a valid model ID", "code": 400}}`; a deprecated model, or one with no endpoint for the requested modalities, answers HTTP 404 (`"Claude 3 Haiku was deprecated on Sep 10, 2026. ..."`, `"No endpoints found that support the requested output modalities: image, text"`). All three captured 2026-11-05.

### Constraints
- Aspect ratio and size: `--aspect-ratio` and `--size-tier` reach chat completions as `image_config: {"aspect_ratio": "16:9", "image_size": "2K"}` and the images endpoint as `aspect_ratio` and `resolution`. OpenRouter's spec types chat's `image_config` as provider-specific keys with `aspect_ratio` as its example; `image_size` is not in the spec; `google/gemini-nano-banana-2.1` drew `2752x1536` with `{"aspect_ratio": "16:9", "image_size": "2K"}` on 2026-11-27, and `1376x768` with neither. Quality stays model-dependent and prompt-driven
- Per-image cost, rate limits, and max input images depend on the underlying model, not OpenRouter itself
- Pricing/billing is per OpenRouter account and the selected model
