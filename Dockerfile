# syntax=docker/dockerfile:1
# PostgreSQL with the official MusicBrainz sample data preloaded.
# Run scripts/build-data.sh first to produce build/pgdata-<arch>.tar.
ARG POSTGRES_TAG=latest
FROM postgres:${POSTGRES_TAG}

ARG TARGETARCH
ARG SAMPLE_VERSION=unknown

# Not under the base image's VOLUME (/var/lib/postgresql), so the data stays in the image.
ENV PGDATA=/var/lib/musicbrainz-sample/pgdata

ADD build/pgdata-${TARGETARCH}.tar ${PGDATA}/
# ADD creates the target directory as root:755; files inside keep the tar's postgres ownership.
RUN chown postgres:postgres "$PGDATA" && chmod 700 "$PGDATA"

LABEL org.opencontainers.image.title="musicbrainz-sample-db" \
      org.opencontainers.image.description="PostgreSQL with the MusicBrainz sample dump (${SAMPLE_VERSION}) preloaded. Database: musicbrainz_db, user/password: musicbrainz." \
      org.opencontainers.image.version="${SAMPLE_VERSION}" \
      org.opencontainers.image.licenses="CC0-1.0"
