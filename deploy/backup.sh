#!/bin/bash
# Saves the database and the student voice files daily, and the uploaded
# images and audio whenever they changed since the last copy, to BACKUP_DIR
# (default ~/elle-backups). Deletes copies older than KEEP_DAYS (default 14),
# but always keeps the newest media copy.
#
# Not backed up: the game builds, videos and the Tito model in ~/elle-files
# (they change only by hand; keep their originals off the server).
#
# These copies are on the same machine as the site. They protect against
# mistakes, not against losing the machine (see weekly-backup.sh). They hold
# student data and password hashes.

set -euo pipefail

backup_dir="${BACKUP_DIR:-$HOME/elle-backups}"
keep_days="${KEEP_DAYS:-14}"
media="$HOME/elle-files/media"
stamp=$(date +%Y-%m-%d_%H%M%S)

umask 077
mkdir -p "$backup_dir"

db_file="$backup_dir/elle-db-$stamp.sql.gz"
voice_file="$backup_dir/elle-voice-$stamp.tar.gz"
media_file="$backup_dir/elle-media-$stamp.tar"
trap 'rm -f "$db_file.tmp" "$voice_file.tmp" "$media_file.tmp"' EXIT

podman exec elle-db sh -c \
  'exec mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction --routines --triggers --events --hex-blob --default-character-set=utf8mb4 "$MYSQL_DATABASE"' \
  2> >(grep -v 'Using a password on the command line' >&2) \
  | gzip > "$db_file.tmp"

# mysqldump writes this last line only after a complete dump.
if ! gzip -dc "$db_file.tmp" | tail -n 1 | grep -q '^-- Dump completed'; then
  echo "Database dump looks incomplete; keeping the older backups." >&2
  exit 1
fi
mv "$db_file.tmp" "$db_file"

tar -C "$media" -czf "$voice_file.tmp" user_audio_files
mv "$voice_file.tmp" "$voice_file"
saved="$db_file and $voice_file"

# Images and audio (about 1.5 GB, already compressed formats): copy only when
# something changed since the newest copy.
last_media=$(ls -1t "$backup_dir"/elle-media-*.tar 2>/dev/null | head -n 1 || :)
if [ -z "$last_media" ] || [ -n "$(find "$media/images" "$media/audios" -newer "$last_media" -print -quit)" ]; then
  tar -C "$media" -cf "$media_file.tmp" images audios
  mv "$media_file.tmp" "$media_file"
  last_media=$media_file
  saved="$saved and $media_file"
fi

find "$backup_dir" -maxdepth 1 -type f \
  \( -name 'elle-db-*.sql.gz' -o -name 'elle-voice-*.tar.gz' -o -name 'elle-media-*.tar' \) \
  -mtime +"$keep_days" ! -path "$last_media" -delete

echo "Saved $saved"
