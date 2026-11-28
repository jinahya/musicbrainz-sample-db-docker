# Tables to map with JPA

The `musicbrainz` schema has 374 tables and 770 foreign keys. A JPA model only needs a small part of it.
This file lists that part, with notes on what each table teaches.

Row counts are from sample dump `20261101-000001`. Core tables are exact counts; the rest are
`pg_stat` estimates. Counts change with every monthly dump.

Columns shared by most entities, which you can usually leave out of the mapping:
`edits_pending` (int), `last_updated` (timestamptz), `comment` (disambiguation text, `''` when unused).
Every main entity has a surrogate `id` (int, PK) and a public `gid` (uuid, unique). The `gid` is the MBID
used on musicbrainz.org.

## Core hierarchy

```
artist ──< artist_credit_name >── artist_credit
                                      │ (referenced by release_group, release, recording, track)
release_group ──< release ──< medium ──< track >── recording
```

| Table | Rows | Key columns | Notes |
|---|---:|---|---|
| `artist` | 262,918 | `name`, `sort_name`, `type`→`artist_type`, `gender`→`gender`, `area`/`begin_area`/`end_area`→`area` | Three FKs to the same table. Partial dates (see below). |
| `artist_credit` | 294,279 | `name`, `artist_count`, `ref_count` | The credit as printed, e.g. "Simon & Garfunkel". |
| `artist_credit_name` | 676,717 | PK (`artist_credit`, `position`); `artist`→`artist`, `name`, `join_phrase` | Composite key (`@IdClass`/`@EmbeddedId` + `@MapsId`), ordered list (`@OrderColumn`/`@OrderBy position`). |
| `release_group` | 23,632 | `name`, `artist_credit`, `type`→`release_group_primary_type` | The abstract album. |
| `release_group_secondary_type_join` | ~7,925 | PK (`release_group`, `secondary_type`), `created` | Join table with an extra column, so it needs its own entity rather than `@ManyToMany`. |
| `release` | 29,965 | `name`, `release_group`, `artist_credit`, `status`, `packaging`, `language`, `script`, `barcode`, `quality` | A concrete edition. Many optional lookup FKs (nullable `@ManyToOne`). |
| `medium` | 49,087 | `release`, `position`, `format`→`medium_format`, `name`, `track_count` | Disc/side. `position` orders mediums within a release. |
| `track` | 587,914 | `medium`, `recording`, `position`, `number` (text, e.g. "A1"), `name`, `artist_credit`, `length` (ms), `is_data_track` | |
| `recording` | 2,993,362 | `name`, `artist_credit`, `length` (ms), `video` | Much larger than `track`: many recordings are not on any sample release. Good for pagination/fetch-size examples. |

## Lookup tables (small, read-only, good for caching / `@Immutable`)

All of these share `id`, `name`, `parent` (self-FK, hierarchy), `child_order`, `description`, `gid`:

| Table | Rows | Used by |
|---|---:|---|
| `artist_type` | 6 | `artist.type` |
| `gender` | 5 | `artist.gender` |
| `area_type` | 9 | `area.type` |
| `release_group_primary_type` | 5 | `release_group.type` |
| `release_group_secondary_type` | 12 | `release_group_secondary_type_join` |
| `release_status` | 7 | `release.status` |
| `release_packaging` | 24 | `release.packaging` |
| `medium_format` | 115 | `medium.format` (also has `year`, `has_discids`) |
| `label_type` | 12 | `label.type` |

Two lookup tables have a different shape: `language` (~7,846; ISO codes, `frequency`) and `script` (159; `iso_code`, `iso_number`, `frequency`).

The common shape suits a `@MappedSuperclass`, and the `parent` column suits a self-referencing `@ManyToOne`.

## Optional extras

| Table | Rows | Why |
|---|---:|---|
| `area` | ~17,897 | Countries/cities. Target of several FKs. |
| `release_country` | ~52,585 | PK (`release`, `country`→`country_area`), `date_year/month/day`. **Release dates live here**, not in `release`. |
| `release_unknown_country` | ~1,765 | PK `release`, date columns. A shared-PK one-to-one (`@MapsId`). |
| `label`, `release_label` | ~24,626 / ~34,760 | `release_label.label` is nullable, and `catalog_number` can be set with no label. |
| `artist_alias` | ~160,098 | `@OneToMany` from `artist`, `locale`, `primary_for_locale`. |
| `tag`, `artist_tag` | ~23,270 / ~201,601 | Many-to-many with a payload (`count`). |
| `isrc` | ~656,472 | `@OneToMany` from `recording`. |
| `link_type`, `link`, `l_artist_recording` | 697 / ~256,854 / ~1,957,850 | The relationship model: `l_<entity0>_<entity1>(entity0, entity1, link)`, `link`→`link_type`. There are many `l_*_*` tables with the same shape, which is a use case for a generic `@MappedSuperclass`. |

## Mapping notes

- **Partial dates.** Dates are stored as three nullable smallints (`begin_date_year`, `begin_date_month`,
  `begin_date_day`, and the same for `end_date_*`), plus an `ended` boolean. Map them as an `@Embeddable`
  `PartialDate` with `@AttributeOverrides` for begin and end. A `LocalDate` does not fit, because the month
  and day are often null.
- **Lengths** (`track.length`, `recording.length`) are milliseconds and nullable. This suits an
  `AttributeConverter` to `Duration`.
- **IDs** come from sequences (`artist_id_seq`, …), which matters only if your examples insert rows.
- The schema also has 7 PostgreSQL enum types and some triggers. The core tables above don't use the enums.
- Use `hibernate.hbm2ddl.auto=validate` (or `none`), never `update`/`create`, against this database.
