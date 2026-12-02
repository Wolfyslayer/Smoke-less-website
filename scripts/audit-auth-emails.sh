#!/usr/bin/env bash
set -euo pipefail

test -n "$SUPABASE_ACCESS_TOKEN"
endpoint='https://api.supabase.com/v1/projects/twbwxvtazortlxzxdvtt/config/auth'
request() {
  curl --fail --silent --show-error --max-time 30 \
    --header "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" "$@" "$endpoint"
}

matches_callback() {
  jq -e --arg key "$1" --arg route "$2" --arg purpose "$3" '
    (.[$key] // "") | contains("https://wolfyslayer.online/" + $route + "/?token_hash={{ .TokenHash }}") and
      (contains("&amp;type=" + $purpose) or contains("&type=" + $purpose))
  ' >/dev/null
}

confirmation='mailer_templates_confirmation_content'
recovery='mailer_templates_recovery_content'
current="$(request)"
jq -e --arg confirmation "$confirmation" --arg recovery "$recovery" 'has($confirmation) and has($recovery)' <<<"$current" >/dev/null
patch='{}'
if ! matches_callback "$confirmation" confirmemail signup <<<"$current"; then
  patch="$(jq -c --arg key "$confirmation" --rawfile html supabase/templates/confirmation.html '. + {($key):$html}' <<<"$patch")"
fi
if ! matches_callback "$recovery" recoverpassword recovery <<<"$current"; then
  patch="$(jq -c --arg key "$recovery" --rawfile html supabase/templates/recovery.html '. + {($key):$html}' <<<"$patch")"
fi
if [[ "$patch" != '{}' ]]; then
  request --request PATCH --header 'Content-Type: application/json' --data-binary "$patch" >/dev/null
fi

for attempt in 1 2 3 4 5; do
  current="$(request)"
  if matches_callback "$confirmation" confirmemail signup <<<"$current" &&
     matches_callback "$recovery" recoverpassword recovery <<<"$current"; then
    echo 'Verified signup and recovery callback links'
    break
  fi
  if [[ "$attempt" == 5 ]]; then echo '::error::Signup or recovery template did not match the application'; exit 1; fi
  sleep 3
done

jq -r '
  to_entries[]
  | select(.key | test("^mailer_templates_.*_content$"))
  | .key + ": " + (if ((.value // "") | length) == 0 then "default or empty"
    else "custom (link=" + ((.value | contains("href=")) | tostring)
      + ", code=" + ((.value | contains("{{ .Token }}")) | tostring) + ")" end)
' <<<"$current"
