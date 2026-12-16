#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 4 || $1 != https://* ]]; then
  printf 'Usage: %s HTTPS_INGEST_ORIGIN APP_KEY_FILE IDEMPOTENCY_KEY EVENT_FILE\n' "$0" >&2
  exit 2
fi
origin=${1%/}
read -r key < "$2" || [[ -n ${key:-} ]]
if [[ ! "$key" =~ ^hr_live_[[:alnum:]]+$ || ! "$3" =~ ^[[:alnum:]_.:-]{1,255}$ ]]; then
  printf 'Invalid application key or idempotency key format\n' >&2
  exit 2
fi
printf 'header = "Authorization: Bearer %s"\nheader = "Idempotency-Key: %s"\n' "$key" "$3" |
  curl -q --config - --silent --show-error --fail-with-body --max-time 15 --request POST \
    --header 'Content-Type: application/json' --data-binary "@$4" "$origin/api/v1/events"
