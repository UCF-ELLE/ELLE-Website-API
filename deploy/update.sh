#!/bin/sh
# Rebuilds the ELLE images from this checkout and restarts them, keeping the
# previous images for rollback. The database and media are not touched.
#
# Usage: deploy/update.sh [api|web|languagetool|db ...]    (default: api web)
#
# languagetool and db change only when their Containerfiles do; build them on
# the first deployment and after such a change. Back up before rebuilding db.

set -eu

cd "$(dirname "$0")/.."

services=${*:-api web}

for s in $services; do
  case $s in
    api|web|languagetool|db) ;;
    *) echo "Unknown service $s (use api, web, languagetool or db)." >&2; exit 1 ;;
  esac
  img=localhost/elle-$s
  if podman image exists "$img:current"; then
    podman tag "$img:current" "$img:previous"
  fi
  # Context is the repo root; .containerignore there admits only what the images use.
  podman build -t "$img:current" -f "deploy/containers/$s.Containerfile" .
done

for s in $services; do
  systemctl --user restart "elle-$s.service"
done

# Each rebuild leaves untagged layers behind, which would slowly fill the disk.
# :current and :previous are tagged, so they stay.
podman image prune -f > /dev/null

for s in $services; do
  echo "Updated elle-$s. To roll back: podman tag localhost/elle-$s:previous localhost/elle-$s:current && systemctl --user restart elle-$s.service"
done
