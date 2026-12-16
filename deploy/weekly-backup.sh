#!/bin/sh
# Weekly copy for tape. Runs deploy/backup.sh (which checks its own output),
# then copies the newest database, voice and media backups into
# WEEKLY_DIR/<date>/ (default /backups/elle) with a SHA256SUMS file, and keeps
# the newest KEEP_WEEKS weekly folders (default 8). The server's tape job reads
# /backups.
#
# An admin creates the folder once:
#   sudo install -d -o elle -g elle -m 700 /backups/elle

set -eu
src="$HOME/elle-backups"
dest_root="${WEEKLY_DIR:-/backups/elle}"
keep="${KEEP_WEEKS:-8}"
day=$(date +%F)
cd "$(dirname "$0")"

if [ ! -d "$dest_root" ] || [ ! -w "$dest_root" ]; then
  echo "$dest_root is missing or not writable by $(id -un). An admin creates it once:" >&2
  echo "  sudo install -d -o $(id -un) -g $(id -gn) -m 700 $dest_root" >&2
  exit 1
fi

umask 077
incoming="$dest_root/.incoming-$day"
trap 'rm -rf "$incoming"' EXIT

./backup.sh

rm -rf "$incoming"
mkdir "$incoming"
for pattern in 'elle-db-*.sql.gz' 'elle-voice-*.tar.gz' 'elle-media-*.tar'; do
  f=$(ls -1t "$src"/$pattern 2>/dev/null | head -n 1 || :)
  [ -n "$f" ] || { echo "No $pattern in $src" >&2; exit 1; }
  name=$(basename "$f")
  printf '%s  %s\n' "$(sha256sum < "$f" | cut -d' ' -f1)" "$name" >> "$incoming/SHA256SUMS"
  cp "$f" "$incoming/$name"
done
(cd "$incoming" && sha256sum --check --quiet SHA256SUMS)

rm -rf "${dest_root:?}/$day"
mv "$incoming" "$dest_root/$day"

# Keep the newest $keep weekly folders.
ls -1 "$dest_root" | grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' | sort | head -n -"$keep" |
  while IFS= read -r old; do rm -rf "${dest_root:?}/$old"; done

echo "Copied to $dest_root/$day:"
sed 's/^[0-9a-f]*  /  /' "$dest_root/$day/SHA256SUMS"
