#!/usr/bin/env bash
# Start a built image and check that the preloaded data is queryable.
#
# Usage: scripts/smoke-test.sh <image> [platform]
#   e.g. scripts/smoke-test.sh musicbrainz-sample-db:latest
set -euo pipefail

IMAGE="${1:?usage: $0 <image> [platform]}"
PLATFORM="${2:-}"
NAME="mbsample-smoke-$$"

cleanup() { docker rm -f "$NAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT

docker run -d --name "$NAME" ${PLATFORM:+--platform "$PLATFORM"} --shm-size 1g "$IMAGE" >/dev/null

echo "==> Waiting for PostgreSQL"
ready=false
for _ in $(seq 1 60); do
  if docker exec "$NAME" pg_isready -U musicbrainz -d musicbrainz_db -q 2>/dev/null; then
    ready=true
    break
  fi
  sleep 2
done
if [[ "$ready" != true ]]; then
  docker logs "$NAME" | tail -50
  echo "FAIL: PostgreSQL did not become ready" >&2
  exit 1
fi

q() { docker exec "$NAME" psql -U musicbrainz -d musicbrainz_db -qAt -c "$1"; }

# The entrypoint must not have re-initialized an empty cluster.
if docker logs "$NAME" 2>&1 | grep -q "initdb"; then
  echo "FAIL: entrypoint ran initdb, baked-in data was not used" >&2
  exit 1
fi

echo "PostgreSQL: $(q 'SHOW server_version')"
fail=0
for t in artist artist_credit release_group release medium track recording; do
  n="$(q "SELECT count(*) FROM musicbrainz.${t}")"
  printf '  %-15s %10s\n' "$t" "$n"
  [[ "$n" -gt 0 ]] || fail=1
done
# Join across the core hierarchy, so the indexes and FKs are usable.
n="$(q "SELECT count(*) FROM musicbrainz.track t
        JOIN musicbrainz.medium m ON m.id = t.medium
        JOIN musicbrainz.release r ON r.id = m.release
        JOIN musicbrainz.recording rec ON rec.id = t.recording")"
printf '  %-15s %10s\n' "track join" "$n"
[[ "$n" -gt 0 ]] || fail=1

if [[ "$fail" -ne 0 ]]; then
  echo "FAIL: empty tables" >&2
  exit 1
fi
echo "OK"
