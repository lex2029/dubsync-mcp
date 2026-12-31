# DubSync MCP server and API

<img src="assets/dubsync-icon-400.png" alt="DubSync logo" width="96" height="96" align="right">

[DubSync](https://dubsync.me) translates video and audio into 28 languages and keeps each speaker's
voice, the music and the sound effects. This repository shows how to use it from an AI assistant, an
agent or your own code: connect any MCP client to the hosted server, or call the REST API with a key.

- **MCP server (remote, Streamable HTTP):** `https://dubsync.me/mcp`
- **REST API:** `https://dubsync.me/api/public/v1` ([OpenAPI](https://dubsync.me/openapi.json))
- **Developer page:** https://dubsync.me/developers
- **Official MCP Registry name:** `me.dubsync/video-translation`

The server is hosted by DubSync. There is nothing to install or run. This repository holds the
documentation, the registry `server.json` and a small example script.

## What you need

- A DubSync account. Sign in at https://dubsync.me with an email code, Google or Apple.
- Dubbing seconds in that account, from a one-time pack, a weekly or a monthly plan: https://dubsync.me/pricing.
  One second of the original, for one language, uses one second. Seconds are added in DubSync itself: the API and the MCP server never buy anything or change a subscription.
- A file you have the right to use, with every speaker's permission to dub their voice.
  Audio: MP3, M4A, WAV, FLAC, OGG, AAC or Opus. Video: MP4, MOV, WebM, MKV and other supported formats.
  Up to 1 GB and 150 minutes per file.

What you get back: a dubbed MP4 (plus M4A audio) for video, translated FLAC audio for audio, and SRT/VTT
subtitles in the new language for both. Each new voice is made from the speaker's original voice. Play the
whole result before you publish it.

## Connect an AI assistant (MCP)

Point your client at `https://dubsync.me/mcp`. On first use it opens DubSync's sign-in and consent page:
OAuth 2.1 with PKCE (S256) and dynamic client registration, so there is no client ID to copy. You choose
what the connection may do on the consent screen, and you can revoke it at any time at
https://dubsync.me/settings/developer.

**ChatGPT.** DubSync is in the ChatGPT app directory. Open the
[DubSync app](https://chatgpt.com/plugins/plugin_asdk_app_6b037a5db0a081919c00902acbbf273b), connect your
DubSync account, then attach a video or audio file and name the language. ChatGPT shows how many dubbing
seconds the dub uses, and nothing starts until you confirm.

**Claude (claude.ai and Claude Desktop, paid plans).** Settings → Connectors → **Add custom connector**,
name it DubSync, URL `https://dubsync.me/mcp`, then **Connect** and allow access in DubSync.

**Claude Code**

```sh
claude mcp add --transport http dubsync https://dubsync.me/mcp
# then run /mcp inside Claude Code and choose Authenticate for dubsync
```

**Cursor** (`~/.cursor/mcp.json`, or `.cursor/mcp.json` in a project)

```json
{
  "mcpServers": {
    "dubsync": { "url": "https://dubsync.me/mcp" }
  }
}
```

**VS Code** (`.vscode/mcp.json`)

```json
{
  "servers": {
    "dubsync": { "type": "http", "url": "https://dubsync.me/mcp" }
  }
}
```

**Any other MCP client.** The server speaks Streamable HTTP, is stateless and returns JSON. Use `POST`
for `initialize`, `tools/list` and `tools/call`; `GET` and `DELETE` return 405 because there is no SSE
session. Send `Accept: application/json, text/event-stream`. Listing tools and `dub_list_languages` work
without signing in. A protected tool called without a token returns an error whose
`_meta["mcp/www_authenticate"]` points to `https://dubsync.me/.well-known/oauth-protected-resource`,
which is how a client finds the sign-in. Requests from a web page on another origin are refused; desktop,
command-line and server-side clients send no `Origin` header and are not affected.

| Permission (scope) | What it allows |
|---|---|
| `account:read` | See the account and its available seconds |
| `projects:read` | See projects, progress, results and quotes |
| `projects:write` | Start a translation with seconds already in the account |
| `uploads:write` | Upload and prepare source media |

### Getting a file to DubSync

Media never travels inside MCP messages.

- **ChatGPT:** attach a video in the chat and ask to upload it. `dub_import_file` copies that attachment
  (up to 128 MiB) into your account after you allow it.
- **Coding agents** (Claude Code, Cursor, VS Code and others that can run commands): `dub_create_upload`
  returns an upload URL and the agent sends the bytes over HTTP, in 6 MiB chunks, up to 1 GB.
- **Chat-only assistants** without file access: upload on https://dubsync.me, then ask the assistant
  to check progress and fetch the results.

## Tools

| Tool | What it does | Permission |
|---|---|---|
| `dub_list_languages` | Lists the 28 target languages and their codes (30 codes: Spanish and Portuguese each have two regional versions). No sign-in needed | none |
| `dub_get_account` | Shows the connected DubSync account | `account:read` |
| `dub_get_balance` | Shows the seconds available in your account; only reads | `account:read` |
| `dub_list_projects` | Lists your recent projects (up to 100) | `projects:read` |
| `dub_get_project` | Reads one project by its ID | `projects:read` |
| `dub_get_project_status` | Checks the progress of a translation that has started | `projects:read` |
| `dub_get_project_result` | Returns the finished MP4 or FLAC as a private link that expires | `projects:read` |
| `dub_get_project_files` | Returns the saved SRT/VTT subtitles and the FLAC audio when available | `projects:read` |
| `dub_import_file` | Copies a video or audio file attached in ChatGPT (up to 128 MiB) into your account, after you allow it; does not start a translation | `uploads:write` |
| `dub_create_upload` | Creates a resumable upload for a file up to 1 GB; the client sends the bytes over HTTP | `uploads:write` |
| `dub_get_upload_status` | Returns the confirmed byte offset, to resume an interrupted upload | `uploads:write` |
| `dub_complete_upload` | Finishes an upload and prepares the media; does not start a translation | `uploads:write` |
| `dub_quote_translation` | Shows how many seconds a translation needs; starts nothing | `projects:read` |
| `dub_create_project` | Starts the translation and uses your seconds, only after you confirm | `projects:write` |

Only `dub_create_project` uses seconds. Before calling it, the assistant must tell you that the video and
audio will be sent for AI processing, and you confirm the file, the language, the seconds,
and that you have the rights to the content and the voices. Signing in or allowing an upload is not that
confirmation. Every tool has a title, read-only or write hints and an output schema. Write tools take an
idempotency key, so a retry after a timeout never starts a second job.

### Try it

- "Which languages can DubSync dub into?"
- "Upload this video to my DubSync account, but don't translate it yet." (ChatGPT, with the video attached)
- "Upload ~/Videos/interview.mp4 to DubSync, quote it for Spanish and ask me before you start."
- "How many seconds would this clip need in Portuguese?"
- "Show my recent DubSync projects and give me the links for the finished one."

## REST API quick start

Create a key at https://dubsync.me/settings/developer. Keys have a name, an expiry date and their own
permissions, and the full value is shown once. Keep it in a secret store, never in code, URLs or logs, and
send it as `Authorization: Bearer <key>`. Bodies are JSON.

```sh
export DUBSYNC_API_KEY=...            # injected from your secret store
API=https://dubsync.me/api/public/v1
AUTH="Authorization: Bearer $DUBSYNC_API_KEY"

# 0. Target languages (no key needed)
curl -s "$API/languages" | jq -r '.languages[] | "\(.code)\t\(.name)"'

# 1. Create an upload. Every POST except /quotes needs an Idempotency-Key (8-160 printable ASCII).
FILE=clip.mp4
SIZE=$(wc -c < "$FILE" | tr -d ' ')
curl -s --fail-with-body -X POST "$API/uploads" -H "$AUTH" -H "Content-Type: application/json" \
  -H "Idempotency-Key: upload-clip-0001" \
  -d "{\"fileName\":\"$FILE\",\"mimeType\":\"video/mp4\",\"sizeBytes\":$SIZE}" > upload.json
ASSET_ID=$(jq -r .assetId upload.json)
UPLOAD_URL=$(jq -r .uploadUrl upload.json)
COMPLETE_URL=$(jq -r .completeUrl upload.json)

# 2. Send the bytes (tus). Every chunk except the last is exactly 6 MiB.
split -b 6291456 "$FILE" part_
OFFSET=0
for PART in part_*; do
  curl -s --fail-with-body -X PATCH "$UPLOAD_URL" -H "$AUTH" -H "Tus-Resumable: 1.0.0" \
    -H "Content-Type: application/offset+octet-stream" -H "Upload-Offset: $OFFSET" \
    --data-binary @"$PART" -o /dev/null
  OFFSET=$((OFFSET + $(wc -c < "$PART")))
done
rm part_*
# Interrupted? A HEAD returns the confirmed Upload-Offset; resume from there:
# curl -s -I "$UPLOAD_URL" -H "$AUTH" -H "Tus-Resumable: 1.0.0"

# 3. Complete. While the answer says "preparing": true, wait and repeat with the same key and body.
curl -s --fail-with-body -X POST "$COMPLETE_URL" -H "$AUTH" -H "Content-Type: application/json" \
  -H "Idempotency-Key: complete-clip-0001" -d '{"protocol":"tus"}'

# 4. Quote: seconds needed, seconds available. Starts nothing.
curl -s --fail-with-body -X POST "$API/quotes" -H "$AUTH" -H "Content-Type: application/json" \
  -d "{\"sourceAssetId\":\"$ASSET_ID\",\"targetLanguage\":\"es\"}"

# 5. Start, only after the owner of the video agreed to AI processing, the language and the seconds,
#    and confirmed the rights to the content and voices.
curl -s --fail-with-body -X POST "$API/projects" -H "$AUTH" -H "Content-Type: application/json" \
  -H "Idempotency-Key: project-clip-es-0001" \
  -d "{\"sourceAssetId\":\"$ASSET_ID\",\"targetLanguage\":\"es\",\"title\":\"Clip (ES)\",\"consentAccepted\":true}" \
  > project.json   # 202: {"projectId": ..., "jobId": ...}
PROJECT_ID=$(jq -r .projectId project.json)

# 6. Poll with a pause between calls, then fetch the result links (they expire; fetch fresh ones when needed)
curl -s "$API/projects/$PROJECT_ID/status" -H "$AUTH"
curl -s "$API/projects/$PROJECT_ID/result" -H "$AUTH" | jq -r '.exports[] | "\(.format)\t\(.url)"'
```

If the status shows `billingRequired`, `recoveryRequired`, `sourceUploadRequired` or a non-null
`actionRequired`, stop polling and open the returned `projectUrl` in DubSync to continue.

[`examples/translate.sh`](examples/translate.sh) runs the whole flow for one file (curl and jq) and asks
you to confirm before anything uses seconds.

### Errors and retries

Errors share one shape: `{"error": {"code": "...", "message": "..."}}`.

| Status | Meaning |
|---|---|
| 401 | The key or connection is missing, expired or revoked |
| 402 | Not enough seconds in the account; add them in DubSync, the API cannot buy |
| 403 | `insufficient_scope`: the key or connection lacks a permission |
| 409 | Check the upload offset or the operation state before retrying |
| 422 | `idempotency_key_reuse`: the same key was sent with a different body |
| 429 | Too many requests; wait for `Retry-After` |

After a timeout, retry with the same idempotency key and the same body. A new key means a new operation.

## Limits

- Files up to 1 GB and 150 minutes; uploads in 6 MiB chunks. ChatGPT attachments up to 128 MiB.
- Project lists return the 100 most recent projects.
- Download links are private and temporary. Don't publish them.
- Keys and OAuth connections can be revoked at any time. Work already started may still finish.
- No tool or endpoint purchases seconds, starts a subscription or changes a plan.

## Support

- Help: https://dubsync.me/support or support@dubsync.me
- Privacy: https://dubsync.me/legal/privacy
- Terms: https://dubsync.me/legal/terms
- Plans: https://dubsync.me/pricing

## License

The documentation and examples in this repository are released under the [MIT License](LICENSE).
The DubSync service itself is covered by its [Terms](https://dubsync.me/legal/terms).
