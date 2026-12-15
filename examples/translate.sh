#!/usr/bin/env bash
# Dub one audio or video file with the DubSync REST API.
#
#   DUBSYNC_API_KEY=... ./translate.sh clip.mp4 es
#
# Needs curl (7.76+), jq and split. The key needs the uploads:write, projects:read and
# projects:write permissions (create it at https://dubsync.me/settings/developer).
# Nothing uses seconds until you type "yes" at the confirmation prompt.
# Operation keys are derived from the file's hash: running the script again for the same
# file resumes an interrupted upload, and the same translation is never started twice.

set -euo pipefail

FILE=${1:?usage: translate.sh <file> <language-code>}
LANG_CODE=${2:?usage: translate.sh <file> <language-code>  (codes: curl -s https://dubsync.me/api/public/v1/languages)}
API=${DUBSYNC_API:-https://dubsync.me/api/public/v1}
: "${DUBSYNC_API_KEY:?set DUBSYNC_API_KEY first}"
AUTH="Authorization: Bearer $DUBSYNC_API_KEY"
UA="User-Agent: dubsync-example/1.0"
CHUNK=6291456   # every chunk except the last must be exactly 6 MiB

[ -f "$FILE" ] || { echo "No such file: $FILE" >&2; exit 1; }
command -v jq >/dev/null || { echo "Please install jq" >&2; exit 1; }

if command -v sha256sum >/dev/null; then HASH=$(sha256sum "$FILE" | cut -c1-24)
else HASH=$(shasum -a 256 "$FILE" | cut -c1-24); fi
SIZE=$(wc -c < "$FILE" | tr -d ' ')
NAME=$(basename "$FILE")

case "$(echo "${NAME##*.}" | tr '[:upper:]' '[:lower:]')" in
  mp4) MIME=video/mp4 ;; mov) MIME=video/quicktime ;; webm) MIME=video/webm ;; mkv) MIME=video/x-matroska ;;
  mp3) MIME=audio/mpeg ;; m4a) MIME=audio/mp4 ;; wav) MIME=audio/wav ;; flac) MIME=audio/flac ;;
  ogg|opus) MIME=audio/ogg ;; aac) MIME=audio/aac ;; *) MIME="" ;;
esac

call() { # call <curl args...>: prints the body, or the error body and fails
  local out
  if ! out=$(curl -s --fail-with-body -H "$AUTH" -H "$UA" "$@"); then
    echo "DubSync request failed: $out" >&2; return 1
  fi
  printf '%s' "$out"
}
post() { # post <url> <json-body> [idempotency-key]
  local args=(-X POST "$1" -H "Content-Type: application/json" -d "$2")
  if [ -n "${3:-}" ]; then args+=(-H "Idempotency-Key: $3"); fi
  call "${args[@]}"
}

echo "1/6 Creating the upload for $NAME ($SIZE bytes)"
BODY=$(jq -n --arg n "$NAME" --arg m "$MIME" --argjson s "$SIZE" \
  '{fileName: $n, sizeBytes: $s} + (if $m == "" then {} else {mimeType: $m} end)')
UPLOAD=$(post "$API/uploads" "$BODY" "upload-$HASH")
ASSET_ID=$(jq -r .assetId <<<"$UPLOAD")
UPLOAD_URL=$(jq -r .uploadUrl <<<"$UPLOAD")
COMPLETE_URL=$(jq -r .completeUrl <<<"$UPLOAD")

echo "2/6 Sending the bytes"
OFFSET=$(curl -s -I "$UPLOAD_URL" -H "$AUTH" -H "$UA" -H "Tus-Resumable: 1.0.0" \
  | awk -F': *' 'tolower($1)=="upload-offset" {gsub("\r",""); print $2}')
OFFSET=${OFFSET:-0}
if [ $((OFFSET % CHUNK)) -ne 0 ] && [ "$OFFSET" -lt "$SIZE" ]; then
  echo "Unexpected upload offset $OFFSET; start again with a fresh copy of the file." >&2; exit 1
fi
while [ "$OFFSET" -lt "$SIZE" ]; do
  LEN=$(( SIZE - OFFSET < CHUNK ? SIZE - OFFSET : CHUNK ))
  dd if="$FILE" bs="$CHUNK" skip=$((OFFSET / CHUNK)) count=1 2>/dev/null \
    | call -X PATCH "$UPLOAD_URL" -H "Tus-Resumable: 1.0.0" \
      -H "Content-Type: application/offset+octet-stream" -H "Upload-Offset: $OFFSET" --data-binary @- >/dev/null
  OFFSET=$((OFFSET + LEN))
  printf '   %s of %s bytes\n' "$OFFSET" "$SIZE"
done

echo "3/6 Preparing the media"
while :; do
  DONE=$(post "$COMPLETE_URL" '{"protocol":"tus"}' "complete-$HASH")
  [ "$(jq -r '.preparing // false' <<<"$DONE")" = "true" ] || break
  sleep 10
done

echo "4/6 Quote for language '$LANG_CODE'"
QUOTE=$(post "$API/quotes" "$(jq -n --arg a "$ASSET_ID" --arg l "$LANG_CODE" '{sourceAssetId: $a, targetLanguage: $l}')")
jq '{sourceSeconds: (.sourceDurationMs / 1000 | floor), requiredSeconds: .full.requiredSeconds,
     availableSeconds: .remainingSeconds, missingSeconds: .full.deficitSeconds}' <<<"$QUOTE"

echo
echo "This sends the video/audio of $NAME to DubSync for AI dubbing into '$LANG_CODE'"
echo "and uses the seconds shown above."
read -r -p "Do you have the rights to this content and every speaker's permission, and want to start? Type yes: " OK
[ "$OK" = "yes" ] || { echo "Stopped. Nothing was started."; exit 0; }

echo "5/6 Starting the translation"
PROJECT=$(post "$API/projects" "$(jq -n --arg a "$ASSET_ID" --arg l "$LANG_CODE" --arg t "$NAME ($LANG_CODE)" \
  '{sourceAssetId: $a, targetLanguage: $l, title: $t, consentAccepted: true}')" "project-$HASH-$LANG_CODE")
PROJECT_ID=$(jq -r .projectId <<<"$PROJECT")
echo "   project $PROJECT_ID"

echo "6/6 Waiting for the result"
while :; do
  STATUS=$(call "$API/projects/$PROJECT_ID/status")
  if [ "$(jq -r '.resultReady' <<<"$STATUS")" = "true" ]; then break; fi
  if jq -e '.billingRequired or .recoveryRequired or (.sourceUploadRequired // false) or (.actionRequired != null) or (.error != null)' <<<"$STATUS" >/dev/null; then
    echo "DubSync needs you to continue in the app: $(jq -r .projectUrl <<<"$STATUS")"
    jq '{stage, error, billingRequired, recoveryRequired, actionRequired}' <<<"$STATUS"
    exit 2
  fi
  printf '   %s %s\n' "$(jq -r '.stage // "working"' <<<"$STATUS")" "$(jq -c '.progress // empty' <<<"$STATUS")"
  sleep 20
done

call "$API/projects/$PROJECT_ID/result" \
  | jq -r '.exports[] | "\(.format // "file")\t\(.url)"' \
  | while IFS=$'\t' read -r FORMAT URL; do
      EXT=$(echo "$FORMAT" | tr -cd 'a-z0-9'); OUT="dubsync-$(printf %s "$PROJECT_ID" | tr -c 'A-Za-z0-9_-' '_').${EXT:-bin}"
      curl -s --fail -L -o "$OUT" "$URL" && echo "Saved $OUT"
    done
echo "Done. Review the result before you publish it."
