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

# Data license (CC BY-NC-SA 3.0 US, verbatim from the dump) and attribution.
COPY build/COPYING NOTICE /usr/share/doc/musicbrainz-sample-db/

LABEL org.opencontainers.image.title="musicbrainz-sample-db" \
      org.opencontainers.image.description="Unofficial. PostgreSQL with the MusicBrainz sample dump (${SAMPLE_VERSION}) preloaded. Data: MusicBrainz / MetaBrainz Foundation, CC BY-NC-SA 3.0 US, see /usr/share/doc/musicbrainz-sample-db/. Database: musicbrainz_db, user/password: musicbrainz." \
      org.opencontainers.image.version="${SAMPLE_VERSION}" \
      org.opencontainers.image.licenses="LicenseRef-CC-BY-NC-SA-3.0-US"
