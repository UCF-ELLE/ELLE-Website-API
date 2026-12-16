#!/bin/sh
# Weekly Talking With Tito housekeeping, as pm2 ran it on the old server:
#   - delete student voice files past their expiry date (tito_voice_message.
#     audioExpireDate, set by the app) and mark those messages as text-only;
#   - delete the combined per-student recordings made for professors' downloads.
# Runs inside elle-api, which has the database settings and the voice folder.

set -eu

podman exec elle-api python scripts/cleanup_inactive.py
podman exec elle-api python scripts/delete_concat_user_audio_files.py
