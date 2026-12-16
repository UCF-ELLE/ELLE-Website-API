#!/bin/sh
# Installs the systemd units for the current user and creates the media
# folders. Safe to re-run. Does not start anything; see deploy/README.md for
# the order of the first deployment.

set -eu

cd "$(dirname "$0")"

for f in "$HOME/.config/elle/db.env" "$HOME/.config/elle/api.env"; do
  [ -f "$f" ] || { echo "Missing $f; see deploy/README.md." >&2; exit 1; }
  [ "$(stat -c %a "$f")" = 600 ] || { echo "$f must have mode 600." >&2; exit 1; }
  if grep -q "$(printf '\r')" "$f"; then echo "$f has Windows line endings; run dos2unix on it." >&2; exit 1; fi
done

# Bind-mounted into the containers (see quadlet/). Files stay owned by this account.
for d in media/images media/audios media/user_audio_files media/temp_uploads media/deletes games videos models; do
  mkdir -p "$HOME/elle-files/$d"
done
chmod 750 "$HOME/elle-files"

mkdir -p "$HOME/.config/containers/systemd" "$HOME/.config/systemd/user"
cp quadlet/* "$HOME/.config/containers/systemd/"
cp systemd/* "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
for t in elle-backup elle-weekly-backup elle-cleanup elle-llm-restart; do
  systemctl --user enable --now "$t.timer"
done

if [ ! -d /backups/elle ] || [ ! -w /backups/elle ]; then
  echo "Warning: /backups/elle is missing or not writable, so the weekly copy for tape will fail. An admin must run: sudo install -d -o $(id -un) -g $(id -gn) -m 700 /backups/elle" >&2
fi
if [ "$(loginctl show-user "$(id -un)" -p Linger --value)" != yes ]; then
  echo "Warning: linger is off, so nothing will start at boot. An admin must run: sudo loginctl enable-linger $(id -un)" >&2
fi
if [ ! -f "$HOME/elle-files/models/Qwen3.5-4B-UD-Q6_K_XL.gguf" ]; then
  echo "Warning: the Tito model is missing from ~/elle-files/models, so elle-llm will not start. See deploy/README.md." >&2
fi
