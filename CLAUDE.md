# CLAUDE.md

Builds `musicbrainz-sample-db`: a multi-arch (amd64, arm64) Docker image of `postgres:latest`
with the official MusicBrainz **sample dump** preloaded, so `docker run` gives a queryable DB with no import step.

Repo: `git@github.com:jinahya/musicbrainz-sample-db-docker.git` (branch `main`).
Image: `ghcr.io/jinahya/musicbrainz-sample-db:{YYYYMMDD,latest}` (published by CI).

This repo is only the Docker image and its build. Keep application code and examples out of it.

## Files

- `scripts/build-data.sh [linux/<arch>]` — starts `postgres:latest` + the official
  `metabrainz/musicbrainz-docker-musicbrainz` image on a private network, runs
  `createdb.sh -sample -fetch`, VACUUM ANALYZE, trims WAL, clean stop, exports
  `build/pgdata-<arch>.tar`, `build/SAMPLE_VERSION` and `build/COPYING`. Default platform = Docker host's native arch.
- `scripts/smoke-test.sh <image> [platform]` — runs the image, fails if the entrypoint ran initdb or core
  tables are empty. CI runs it before pushing. ~15 s.
- `Dockerfile` — `FROM postgres:${POSTGRES_TAG}`; `ADD build/pgdata-${TARGETARCH}.tar` into `PGDATA`;
  copies `build/COPYING` + `NOTICE` to `/usr/share/doc/musicbrainz-sample-db/`.
- `.github/workflows/build.yml` — monthly cron (2nd, 06:00 UTC) + manual dispatch (`force` input).
  Jobs: `check` (read sample/LATEST, skip if tag exists) → `build` matrix on native
  `ubuntu-24.04` / `ubuntu-24.04-arm` runners (frees disk, imports, removes the MB image, builds,
  smoke-tests, pushes `:<tag>-<arch>`) → `manifest` merges into `:<tag>` and `:latest`.
  Uses `GITHUB_TOKEN` (packages: write), no extra secrets.
- `compose.yaml` — runs `ghcr.io/jinahya/musicbrainz-sample-db:latest` on `127.0.0.1:5432`.
  Override with `TAG=` (pin a dump) / `IMAGE=musicbrainz-sample-db` (local build).
- `NOTICE` — data attribution, shipped in the image. `LICENSE` — MIT, repo code only.
- `build/` — gitignored build output (~3.6 GB tar per arch).

## Local build / run

```bash
scripts/build-data.sh                       # ~20-30 min, mostly the 349 MB download (slow server)
docker build --build-arg SAMPLE_VERSION="$(cat build/SAMPLE_VERSION)" -t musicbrainz-sample-db:latest .
scripts/smoke-test.sh musicbrainz-sample-db:latest
IMAGE=musicbrainz-sample-db docker compose up -d
```

Connection: `localhost:5432`, database `musicbrainz_db`, schema `musicbrainz`, user/password `musicbrainz`.

## Non-obvious decisions (don't undo without reason)

- **Plain `postgres:latest`, not `metabrainz/musicbrainz-docker-db`.** The MetaBrainz DB image is
  just stock postgres + sudo and is amd64-only. The schema needs only contrib extensions
  (`cube`, `earthdistance`, `unaccent`). `latest` is currently PostgreSQL 19.0 — verified working.
- **`MUSICBRAINZ_STANDALONE_SERVER=1`** is required for `createdb.sh -sample`; the default (mirror mode)
  refuses with "Only full data can be loaded in mirror mode".
- **`PGDATA=/var/lib/musicbrainz-sample/pgdata`** — outside the base image's `VOLUME /var/lib/postgresql`,
  otherwise the baked-in data is discarded.
- **`RUN chown/chmod 700 "$PGDATA"`** in Dockerfile — `ADD` creates the target dir as root:755;
  files inside keep the tar's postgres ownership. Without this, the entrypoint chowns at runtime.
- **WAL trim before shutdown** (temporary `min_wal_size=32MB`/`max_wal_size=64MB`, switch WAL +
  CHECKPOINT x3, then RESET). Without it, `pg_wal` was 1.1 GB and every container copied ~1.14 GB
  into its writable layer on startup. After: pg_wal 65 MB, image 4.4 GB, container layer ~1.2 MB.
- **Per-arch import.** PostgreSQL data files are architecture-specific; each platform imports separately.
- **Tag = sample dump date** (`20261101-000001` → `20261101`), so users can pin exact data.
- **License files in the image.** The dump's `COPYING` (CC BY-NC-SA 3.0 US) is extracted by `build-data.sh`,
  which fails if it is anything else, and shipped with `NOTICE`. OCI label: `LicenseRef-CC-BY-NC-SA-3.0-US`.
  The image is unofficial; don't name/brand it as MetaBrainz.

## Maintenance

- `MB_IMAGE` in `scripts/build-data.sh` is pinned to `v-2026-09-21.0-build0`. When MusicBrainz ships a
  schema change (~yearly, e.g. May), bump it to a release matching the new sample dump or the import fails.
  Check tags: `https://hub.docker.com/r/metabrainz/musicbrainz-docker-musicbrainz/tags`.
- Sample dump: `https://data.metabrainz.org/pub/musicbrainz/data/sample/` (monthly, `LATEST` file).

## Status (2026-11-28)

- First CI run passed ([run 46127379366](https://github.com/jinahya/musicbrainz-sample-db-docker/actions/runs/46127379366)):
  both arches built (~12 min each), smoke-tested and pushed; `ghcr.io/jinahya/musicbrainz-sample-db:20261101`
  and `:latest` are multi-arch (amd64 + arm64). PG 19.0.
- Runner disk is not a constraint: ubuntu-24.04 runners have 145 GB, 85-106 GB free before cleanup.

## Next steps

- Nothing pending. The package is public (anonymous pull works). Monthly cron builds new dumps automatically;
  watch for failures after MusicBrainz schema changes (bump `MB_IMAGE`).
