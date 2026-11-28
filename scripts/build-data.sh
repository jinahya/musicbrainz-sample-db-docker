#!/usr/bin/env bash
# Import the official MusicBrainz sample dump into a fresh PostgreSQL data
# directory and export it as build/pgdata-<arch>.tar for the Dockerfile.
#
# Usage: scripts/build-data.sh [platform]     (default: the Docker host's native platform)
#   e.g. scripts/build-data.sh linux/arm64
#
# Environment:
#   POSTGRES_TAG  postgres image tag to import into (default: latest)
#   MB_IMAGE      MusicBrainz server image providing createdb.sh. Its schema
#                 must match the sample dump's schema sequence.
set -euo pipefail

POSTGRES_TAG="${POSTGRES_TAG:-latest}"
MB_IMAGE="${MB_IMAGE:-metabrainz/musicbrainz-docker-musicbrainz:v-2026-09-21.0-build0}"
SAMPLE_URL="https://data.metabrainz.org/pub/musicbrainz/data/sample"

PLATFORM="${1:-linux/$(docker version --format '{{.Server.Arch}}')}"
ARCH="${PLATFORM#linux/}"
NAME="mbsample-build-${ARCH}"
OUT_DIR="$(cd "$(dirname "$0")/.." && pwd)/build"
mkdir -p "$OUT_DIR"

cleanup() {
  docker rm -f "${NAME}-db" >/dev/null 2>&1 || true
  docker volume rm "${NAME}-pgdata" "${NAME}-dump" >/dev/null 2>&1 || true
  docker network rm "$NAME" >/dev/null 2>&1 || true
}
trap cleanup EXIT
cleanup

LATEST="$(curl -fsSL "${SAMPLE_URL}/LATEST")"
echo "==> Sample dump ${LATEST}, platform ${PLATFORM}, postgres:${POSTGRES_TAG}"

docker pull --quiet --platform "$PLATFORM" "postgres:${POSTGRES_TAG}" >/dev/null
docker pull --quiet --platform "$PLATFORM" "$MB_IMAGE" >/dev/null

docker network create "$NAME" >/dev/null
docker volume create "${NAME}-pgdata" >/dev/null
docker volume create "${NAME}-dump" >/dev/null

# PGDATA is deliberately outside the image's declared VOLUME so the final
# Dockerfile can bake it in at the same path.
docker run -d --name "${NAME}-db" --platform "$PLATFORM" \
  --network "$NAME" --network-alias db \
  -e POSTGRES_USER=musicbrainz -e POSTGRES_PASSWORD=musicbrainz \
  -e PGDATA=/var/lib/musicbrainz-sample/pgdata \
  -v "${NAME}-pgdata:/var/lib/musicbrainz-sample" \
  --shm-size 1g \
  "postgres:${POSTGRES_TAG}" >/dev/null

echo "==> Importing (download + load + indexes)"
docker run --rm --platform "$PLATFORM" --network "$NAME" \
  -e MUSICBRAINZ_STANDALONE_SERVER=1 \
  -v "${NAME}-dump:/media/dbdump" \
  "$MB_IMAGE" createdb.sh -sample -fetch -wget-opts "--progress=dot:giga"

# The dump's license text, shipped in the image (CC BY-NC-SA 3.0 US). COPYING is near the
# start of the archive, so --occurrence=1 stops without decompressing the rest.
docker run --rm --platform "$PLATFORM" -v "${NAME}-dump:/media/dbdump:ro" --entrypoint tar \
  "$MB_IMAGE" -xJOf /media/dbdump/mbdump-sample.tar.xz --occurrence=1 COPYING > "${OUT_DIR}/COPYING"
grep -q "Attribution-NonCommercial-ShareAlike 3.0" "${OUT_DIR}/COPYING" \
  || { echo "Unexpected license in the dump's COPYING, review it before publishing" >&2; exit 1; }

echo "==> Analyzing, trimming WAL and shutting down cleanly"
psql_db() { docker exec "${NAME}-db" psql -U musicbrainz -d musicbrainz_db -qAt "$@"; }
psql_db -c "VACUUM ANALYZE"
# Drop the import's leftover WAL segments (~1 GB). Otherwise they bloat the image
# and get copied into every container's writable layer when Postgres recycles them.
psql_db -c "ALTER SYSTEM SET min_wal_size = '32MB'" -c "ALTER SYSTEM SET max_wal_size = '64MB'" -c "SELECT pg_reload_conf()" >/dev/null
for _ in 1 2 3; do psql_db -c "SELECT pg_switch_wal()" -c "CHECKPOINT" >/dev/null; done
psql_db -c "ALTER SYSTEM RESET min_wal_size" -c "ALTER SYSTEM RESET max_wal_size"
docker exec "${NAME}-db" sh -c 'echo "pg_wal: $(du -sh "$PGDATA/pg_wal" | cut -f1)"'
docker stop -t 300 "${NAME}-db" >/dev/null

echo "==> Exporting ${OUT_DIR}/pgdata-${ARCH}.tar"
docker run --rm --platform "$PLATFORM" -v "${NAME}-pgdata:/src:ro" "postgres:${POSTGRES_TAG}" \
  tar -C /src/pgdata --numeric-owner -cf - . > "${OUT_DIR}/pgdata-${ARCH}.tar"
echo "$LATEST" > "${OUT_DIR}/SAMPLE_VERSION"
ls -lh "${OUT_DIR}/pgdata-${ARCH}.tar"
