# Contract: `GuitarRitual.YouTube` — platform lookup (outbound, INT-2)

Supplementary, display-only data for a clip. Never stored, never blocks add or save (FR-012,
FR-013). Decisions: research.md R-10, R-11.

## Elixir API

```elixir
@spec video_info(video_id :: String.t()) ::
        {:available, %{title: String.t()}} | :unavailable | :unknown

@spec thumbnail_url(video_id :: String.t()) :: String.t()
# "#{thumbnail_base}/#{video_id}/mqdefault.jpg"; default base "https://i.ytimg.com/vi"
```

`video_id/1` input must already match `^[A-Za-z0-9_-]{11}$`; anything else returns `:unknown`
without a request.

## Outbound request

```text
GET {oembed_url}?format=json&url=https%3A%2F%2Fwww.youtube.com%2Fwatch%3Fv%3D{video_id}
Accept: application/json
```

Default `oembed_url`: `https://www.youtube.com/oembed`. No credentials, no cookies, no retries.

## Response mapping

| Upstream outcome | Result |
|---|---|
| `200` and JSON body with binary `title` | `{:available, %{title: title}}` (title truncated to 200 codepoints, rendered as plain text) |
| `200` with missing/invalid body | `:unknown` |
| `400`, `401`, `403`, `404` | `:unavailable` (removed, nonexistent, private, embedding blocked) |
| any other status (`429`, `5xx`, …) | `:unknown` |
| transport error, DNS, TLS, connection refused | `:unknown` |
| no complete answer within `lookup_timeout` (default 3 000 ms, hard ceiling via `Task.yield` + `Task.shutdown`) | `:unknown` |

## Configuration (`config :guitar_ritual, :youtube, …`)

| Key | Default (prod/dev) | test | e2e |
|---|---|---|---|
| `oembed_url` | `https://www.youtube.com/oembed` | default (intercepted by plug) | `http://localhost:<port>/__test__/youtube/oembed` |
| `thumbnail_base` | `https://i.ytimg.com/vi` | default | `/__test__/youtube/thumb` |
| `lookup_timeout` | `3000` | `200` | `3000` |
| `req_options` | `[]` | `[plug: {Req.Test, GuitarRitual.YouTube}]` | `[]` |

## Logging

`:debug` only, metadata `event: "youtube.lookup"`, `outcome: :available | :unavailable |
:timeout | :transport | :status`. Never the video id, URL or title (R-14).
