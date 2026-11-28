# CLAUDE.md

Builds `musicbrainz-sample-db`: a multi-arch (amd64, arm64) Docker image of `postgres:latest`
with the official MusicBrainz **sample dump** preloaded, so `docker run` gives a queryable DB with no import step.
Intended use: sample data for a JPA book (real relational schema: artist, release_group, release,
medium, track, recording, artist_credit, link tables, lookup tables).

Repo: `git@github.com:jinahya/musicbrainz-sample-db-docker.git` (branch `main`).
Image: `ghcr.io/jinahya/musicbrainz-sample-db:{YYYYMMDD,latest}` (published by CI).

## Files

- `scripts/build-data.sh [linux/<arch>]` — starts `postgres:latest` + the official
  `metabrainz/musicbrainz-docker-musicbrainz` image on a private network, runs
  `createdb.sh -sample -fetch`, VACUUM ANALYZE, trims WAL, clean stop, exports
  `build/pgdata-<arch>.tar`, `build/SAMPLE_VERSION` and `build/COPYING` (dump's license). Default platform = Docker host's native arch.
- `scripts/smoke-test.sh <image> [platform]` — runs the image, fails if the entrypoint ran initdb or core
  tables are empty. CI runs it before pushing. ~15 s.
- `docs/SCHEMA.md` — which tables to map for the JPA book (core hierarchy, lookups, extras, mapping notes).
- `Dockerfile` — `FROM postgres:${POSTGRES_TAG}`; `ADD build/pgdata-${TARGETARCH}.tar` into `PGDATA`;
  copies `build/COPYING` + `NOTICE` to `/usr/share/doc/musicbrainz-sample-db/`.
- `NOTICE` — data attribution and licenses, shipped in the image.
- `.github/workflows/build.yml` — monthly cron (2nd, 06:00 UTC) + manual dispatch (`force` input).
  Jobs: `check` (read sample/LATEST, skip if tag exists) → `build` matrix on native
  `ubuntu-24.04` / `ubuntu-24.04-arm` runners (frees disk first, removes the MB image after import,
  smoke-tests, then pushes `:<tag>-<arch>`) → `manifest` merges into
  `:<tag>` and `:latest`. Uses `GITHUB_TOKEN` (packages: write), no extra secrets.
- `compose.yaml` — runs the built image on `127.0.0.1:5432`. Override with `IMAGE=` / `TAG=`.
- `build/` — gitignored build output (~3.6 GB tar per arch).

## Local build / run

```bash
scripts/build-data.sh                       # ~20-30 min, mostly the 349 MB download (slow server)
docker build --build-arg SAMPLE_VERSION="$(cat build/SAMPLE_VERSION)" -t musicbrainz-sample-db:latest .
docker compose up -d
```

JDBC: `jdbc:postgresql://localhost:5432/musicbrainz_db?currentSchema=musicbrainz`, user/password `musicbrainz`.

## Non-obvious decisions (don't undo without reason)

- **Plain `postgres:latest`, not `metabrainz/musicbrainz-docker-db`.** The MetaBrainz DB image is
  just stock postgres + sudo and is amd64-only. The schema needs only contrib extensions
  (`cube`, `earthdistance`, `unaccent`). `latest` is currently PostgreSQL 19.0 — verified working.
- **`MUSICBRAINZ_STANDALONE_SERVER=1`** is required for `createdb.sh -sample`; the default (mirror mode)
  refuses with "Only full data can be loaded in mirror mode".
- **`PGDATA=/var/lib/musicbrainz-sample/pgdata`** — outside the base image's `VOLUME /var/lib/postgresql`,
  otherwise the baked-in data is discarded.
- **`RUN chown/chmod 700 "$PGDATA"`** in Dockerfile — `ADD` creates the target dir as root:755;
  files inside keep the tar's postgres ownership (verified: 0 files not owned by postgres).
  Without this, the entrypoint chowns at runtime.
- **WAL trim before shutdown** (temporary `min_wal_size=32MB`/`max_wal_size=64MB`, switch WAL +
  CHECKPOINT x3, then RESET). Without it, `pg_wal` was 1.1 GB and every container copied ~1.14 GB
  into its writable layer on startup. After: pg_wal 65 MB, image 4.4 GB, container layer ~1.2 MB.
- **Per-arch import.** PostgreSQL data files are architecture-specific; each platform imports separately.
- Tag = sample dump date (`20261101-000001` → `20261101`) so book examples can pin exact data.

## Maintenance

- `MB_IMAGE` in `scripts/build-data.sh` is pinned to `v-2026-09-21.0-build0`. When MusicBrainz ships a
  schema change (~yearly, e.g. May), bump it to a release matching the new sample dump or the import fails.
  Check tags: `https://hub.docker.com/r/metabrainz/musicbrainz-docker-musicbrainz/tags`.
- Sample dump: `https://data.metabrainz.org/pub/musicbrainz/data/sample/` (monthly, `LATEST` file).
- **Data license: CC BY-NC-SA 3.0 US, not CC0.** The sample dump's own `COPYING` is BY-NC-SA, and the dump
  includes supplementary tables (tags, ratings, annotations, edits, editor data). Only MusicBrainz *core*
  data is CC0. `build-data.sh` extracts `COPYING` into `build/` and fails if it isn't BY-NC-SA, as a signal
  to re-check. The Dockerfile ships `COPYING` + `NOTICE` in `/usr/share/doc/musicbrainz-sample-db/`, and
  the OCI license label is `LicenseRef-CC-BY-NC-SA-3.0-US` (SPDX has no US port).
  Image is unofficial; don't name/brand it as MetaBrainz. Repo code license (LICENSE) is separate (MIT).

## Status (2026-11-28)

- Verified locally on arm64: image `musicbrainz-sample-db:20261101` (dump `20261101-000001`, PG 19.0),
  262,918 artists / 29,965 releases / 2,993,362 recordings / 587,914 tracks, DB 3.6 GB.
- **Not yet verified:** amd64 build, and the CI workflow (never run). Workflow passes actionlint,
  scripts pass shellcheck; smoke test passes on the local arm64 image.

## Next steps

1. Trigger first CI run: `gh workflow run build -R jinahya/musicbrainz-sample-db-docker` (or Actions tab),
   watch it, fix failures (likely spots: runner disk space, ghcr login/permissions, `imagetools create`).
2. Make the ghcr package public (Package settings → Change visibility); it is private by default.
3. Add LICENSE (MIT) for the repo code; README already links to it.
