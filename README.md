# musicbrainz-sample-db-docker

Builds [`ghcr.io/jinahya/musicbrainz-sample-db`](https://github.com/jinahya/musicbrainz-sample-db-docker/pkgs/container/musicbrainz-sample-db): PostgreSQL (latest) with the official [MusicBrainz](https://musicbrainz.org) [sample dump](https://data.metabrainz.org/pub/musicbrainz/data/sample/) preloaded.
Multi-architecture (`linux/amd64`, `linux/arm64`). Start it and query right away, no import step.

This is an unofficial convenience image, not affiliated with or endorsed by the MetaBrainz Foundation.
The import uses the official [`musicbrainz-docker`](https://github.com/metabrainz/musicbrainz-docker) tooling.

## Use

```bash
docker run -d --name musicbrainz -p 127.0.0.1:5432:5432 ghcr.io/jinahya/musicbrainz-sample-db:latest
# or, from a clone of this repository
docker compose up -d
```

| | |
|---|---|
| JDBC URL | `jdbc:postgresql://localhost:5432/musicbrainz_db?currentSchema=musicbrainz` |
| User / password | `musicbrainz` / `musicbrainz` |
| Main schema | `musicbrainz` (also `cover_art_archive`, `event_art_archive`, `wikidocs`, `statistics`) |

## Tags

| Tag | Contents |
|---|---|
| `YYYYMMDD` | Sample dump of that date (e.g. `20261101`). Pin this for reproducible examples. |
| `latest` | Most recent sample dump |

The sample dump is a subset of MusicBrainz, republished monthly; rows differ between dumps.

## Build

```bash
scripts/build-data.sh                 # native platform -> build/pgdata-<arch>.tar
docker build --build-arg SAMPLE_VERSION="$(cat build/SAMPLE_VERSION)" -t musicbrainz-sample-db .
scripts/smoke-test.sh musicbrainz-sample-db   # starts the image, checks the core tables have rows
IMAGE=musicbrainz-sample-db docker compose up -d
```

For a local multi-arch build, run `scripts/build-data.sh linux/amd64` and `scripts/build-data.sh linux/arm64`
(one is emulated and slow), then `docker buildx build --platform linux/amd64,linux/arm64 ...`.
PostgreSQL data files are architecture-specific, so each platform gets its own import.

CI (`.github/workflows/build.yml`) runs monthly on native amd64 and arm64 runners and pushes
`ghcr.io/jinahya/musicbrainz-sample-db:{YYYYMMDD,latest}`. It skips dumps that are already published.

### Maintenance

`MB_IMAGE` in `scripts/build-data.sh` pins the MusicBrainz server image that provides `createdb.sh`.
When MusicBrainz ships a schema change, bump it to a release matching the new sample dump,
or the import fails.

## License

**Data:** from [MusicBrainz](https://musicbrainz.org), provided by the [MetaBrainz Foundation](https://metabrainz.org).
The [sample dump](https://data.metabrainz.org/pub/musicbrainz/data/sample/) is distributed under
[CC BY-NC-SA 3.0 US](https://creativecommons.org/licenses/by-nc-sa/3.0/us/), so the image is too:
credit MusicBrainz, non-commercial use only, share adaptations under the same license.
MusicBrainz releases its core data (artists, releases, recordings, ...) as
[CC0](https://creativecommons.org/publicdomain/zero/1.0/). Its supplementary data, which this dump also
contains (annotations, tags, ratings, edit history, editor data), is CC BY-NC-SA 3.0.
See the [MusicBrainz data license](https://musicbrainz.org/doc/About/Data_License).
The license text and attribution are in the image at `/usr/share/doc/musicbrainz-sample-db/` (`COPYING`, [`NOTICE`](NOTICE)).

**Code** in this repository (scripts, Dockerfile, workflow, docs): [MIT](LICENSE).
