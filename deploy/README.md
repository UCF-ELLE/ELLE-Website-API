# Production deployment (containers)

Runs ELLE at `https://chdr.cs.ucf.edu/elle` as six rootless Podman containers,
managed by systemd and started at boot. It replaces the old setup (pm2 running
`python3 __init__.py`, `next start`, LanguageTool and llama.cpp straight from
the `elle` account's home folder). The layout copies the other CHDR sites
(VLP, PRINT): see `ucf-cah/docs` for the shared conventions.

> **Status (2026-12-16): live on chdr** (cutover 2026-12-16), after a
> rehearsal in the `elle-sandbox` VM on humanities that followed this README
> with the production dump and files.

Needs Podman 4.5 or newer (chdr has 4.9.3). The paths assume the dedicated
account `elle`, with this repository at `~/elle-app` and the files that are not
in git at `~/elle-files`. With rootless containers, the account is the security
boundary: nobody else logs in as `elle`, and its password is locked.

| Container | Serves | Loopback port | Data |
| --- | --- | --- | --- |
| `elle-web` (Next.js) | `/elle` | `127.0.0.1:3001` | `~/elle-files/games`, `~/elle-files/videos` (read-only) |
| `elle-api` (Flask, gunicorn) | `/elleapi` | `127.0.0.1:5050` | `~/elle-files/media` (`images`, `audios`, `user_audio_files`, `temp_uploads`, `deletes`) |
| `elle-db` (MySQL 8.4, see `containers/db.Containerfile`) | database | none (network `elle-net` only) | volume `elle-db-data` |
| `elle-redis` | cache for the API | none | none (memory only) |
| `elle-languagetool` | grammar check and language detection for Talking With Tito | none | none |
| `elle-llm` (llama.cpp) | Tito's replies (Qwen3.5-4B, CPU) | none | `~/elle-files/models` (read-only) |

Apache already sends `/elle` to port 3001 and `/elleapi` to port 5050
(`/etc/apache2/sites-enabled/cah-ssl.conf`), so the containers use the same
ports and Apache needs no change. `deploy/apache/elle-locations.conf` is the
reference copy of those rules.

Files stay owned by `elle` on the host: the app containers run as uid 1000
inside, mapped to `elle` (`UserNS=keep-id`).

## First deployment

1. An admin sets up the account. (Done 2026-12-16 by `elle-phase0.sh`.)

       sudo loginctl enable-linger elle
       grep '^elle:' /etc/subuid /etc/subgid     # both must have a line
       sudo install -d -o elle -g elle -m 700 /backups/elle

2. As `elle`, clone the repository:

       git clone https://github.com/UCF-ELLE/ELLE-Website-API.git ~/elle-app

3. Create the two env files. Generate every value on the server
   (`openssl rand -hex 32`); don't reuse values from the old `.env` files,
   from git history or from another site. Store them in 1Password.

       mkdir -p ~/.config/elle
       umask 077
       cat > ~/.config/elle/db.env <<END
       MYSQL_ROOT_PASSWORD=<root password>
       MYSQL_DATABASE=elle2020
       MYSQL_USER=elle
       MYSQL_PASSWORD=<app password>
       END
       cat > ~/.config/elle/api.env <<END
       MYSQL_DATABASE_USER=elle
       MYSQL_DATABASE_PASSWORD=<app password>
       MYSQL_DATABASE_DB=elle2020
       SECRET_KEY=<new random value, at least 32 characters>
       CORS_ORIGINS=https://chdr.cs.ucf.edu
       END

   Only `elle-db` gets `db.env`, so the API never holds the root password. The
   database user must be called `elle`: the triggers in the dump run as
   `'elle'@'%'`. A new `SECRET_KEY` logs everyone out once; that is intended,
   since the old key is in the repository's public history. Add `SMTP_SERVER`,
   `SMTP_PORT`, `SMTP_USERNAME` and `SMTP_PASSWORD` if password-reset mail is
   needed (the old server's mail relay was down).

4. Install the units (this also creates `~/elle-files/*`), then build the
   database image and start the database (`update.sh db` starts it; the first
   start takes a few minutes while MySQL initializes):

       ~/elle-app/deploy/install.sh
       ~/elle-app/deploy/update.sh db

5. Load the data, then bring the schema up to date with every file in
   `db/migrations` that the dump predates, oldest first:

       ~/elle-app/deploy/restore-db.sh /path/to/elle2020-<date>.sql.gz
       ~/elle-app/deploy/restore-db.sh ~/elle-app/db/migrations/2026-12-16-add-game-wallet-and-mouthgame.sql

6. Put the files that are not in git into `~/elle-files` (on chdr they were in
   the old checkout, `~/ELLE-2024-Website-API`, and in `~/TWT`):

   | Copy from | To |
   | --- | --- |
   | `images/`, `audios/`, `user_audio_files/` | `~/elle-files/media/images`, `audios`, `user_audio_files` |
   | `templates/public/games/` (9 Unity builds, 1.6 GB) | `~/elle-files/games` |
   | `templates/public/static/videos/` (all of it) | `~/elle-files/videos` |
   | `~/TWT/llm_model/gguf_model/Qwen3.5-4B-UD-Q6_K_XL.gguf` | `~/elle-files/models` |

   Copy with `cp -a` (or `rsync -a`) and compare checksums afterwards. The
   model's sha256 is
   `87f58d94410b81429268d8389a3d686e6c6bffecf7852772720fbea059cbbb9d`.

7. Build the other images and start everything. **On chdr**, the network
   can't reach languagetool.org or GitHub's container storage (ghcr.io image
   blobs), so `update.sh languagetool` and the first start of `elle-llm` fail
   there. Build and pull those two on a machine that can (humanities has
   Docker), then copy them over:

       # on humanities, in a checkout of this repo
       cp .containerignore .dockerignore
       docker build -t localhost/elle-languagetool:current -f deploy/containers/languagetool.Containerfile .
       rm .dockerignore
       docker pull ghcr.io/ggml-org/llama.cpp:server-v1.1.0
       docker save localhost/elle-languagetool:current ghcr.io/ggml-org/llama.cpp:server-v1.1.0 \
         | gzip -1 | ssh elle@chdr.cs.ucf.edu 'gzip -dc | podman load'

   then on chdr build only `api web`:


       ~/elle-app/deploy/update.sh api web languagetool    # chdr: api web
       systemctl --user start elle-redis elle-languagetool elle-llm

   The first start of each new image can take a few minutes on chdr.

8. Check it:

       ~/elle-app/deploy/smoke-test.sh https://chdr.cs.ucf.edu

## Publishing changes

Code reaches the site only by rebuilding an image, from `main`:

    cd ~/elle-app && git pull
    deploy/update.sh              # api and web
    deploy/update.sh web          # or just one

`update.sh` prints the rollback command for each image. Editing files on the
server has no effect on the running site.

A pull that adds a file to `db/migrations` also needs
`deploy/restore-db.sh db/migrations/<file>` (after `deploy/backup.sh`). A pull
that changes `deploy/quadlet/` or `deploy/systemd/` also needs
`deploy/install.sh`, then a restart of the changed services.

New game builds and videos go straight into `~/elle-files/games` or
`~/elle-files/videos`, then `systemctl --user restart elle-web` (Next.js lists
its public files when it starts).

## Scheduled jobs

| Timer | When | What |
| --- | --- | --- |
| `elle-backup.timer` | daily 03:30 | `deploy/backup.sh`, see below |
| `elle-weekly-backup.timer` | Sundays 05:30 | `deploy/weekly-backup.sh`, copy to `/backups/elle` for tape |
| `elle-cleanup.timer` | Sundays 06:30 | `deploy/cleanup.sh`: deletes student voice files past their expiry date (set by the app) and the combined recordings made for professors' downloads |
| `elle-llm-restart.timer` | daily 02:00 | restarts `elle-llm`, as the old server did, because the model server's cache fills up |

All run up to 15 minutes late on purpose. `systemctl --user list-timers` shows
them; `journalctl --user -u elle-backup` shows a job's output. A failed backup is
tried again every 10 minutes, up to 3 more times.

## Backups

`deploy/backup.sh` saves, to `~/elle-backups`:

- the database, every day (`elle-db-<date>.sql.gz`);
- student voice files, every day (`elle-voice-<date>.tar.gz`);
- uploaded images and audio (about 1.5 GB), only when something changed since
  the last copy (`elle-media-<date>.tar`).

It keeps 14 days, and always the newest media copy. Game builds, videos and
the model are not backed up: they change only by hand, so keep their originals
off the server. **These copies are on the same machine as the site**; the
weekly job copies the newest of each to `/backups/elle/<date>/` with a
`SHA256SUMS` file and keeps 8 weeks. The server's tape job reads `/backups`.
To check a copy: `cd /backups/elle/<date> && sha256sum -c SHA256SUMS`.

To restore the database:

    deploy/restore-db.sh ~/elle-backups/elle-db-<date>.sql.gz

To restore media:

    tar -C ~/elle-files/media -xf ~/elle-backups/elle-media-<date>.tar
    tar -C ~/elle-files/media -xzf ~/elle-backups/elle-voice-<date>.tar.gz

## Checking on it

    systemctl --user status elle-web elle-api elle-db elle-redis elle-languagetool elle-llm
    podman ps                       # health shows in STATUS
    journalctl --user -u elle-api -f

Health checks only report, in `podman ps`; nothing restarts on them. `elle-db`
used to be killed when its check failed, but the check also fails when chdr's
disk stalls, so healthy databases were killed. A container whose program exits
is still restarted by systemd. If `elle-db` stays unhealthy while the others are
healthy, look at `journalctl --user -u elle-db`, then
`systemctl --user restart elle-db`.

**If the API is very slow** (every request takes several seconds), run the smoke
test. If it says a container has more than one address in Podman's DNS, entries
of removed containers were left behind. This removes them without a restart:

    f=$XDG_RUNTIME_DIR/containers/networks/aardvark-dns/elle-net
    cp "$f" ~/elle-net-dns.before
    { head -n 1 "$f"; podman ps -q --no-trunc | grep -Ff - "$f"; } > ~/elle-net-dns.new
    cat ~/elle-net-dns.new        # the first line, then one line per running container
    cat ~/elle-net-dns.new > "$f"
    pkill -HUP -u "$(id -un)" aardvark-dns

`elle-llm` is limited to 8 CPUs and 8 GB of memory, and `elle-languagetool` to
2 CPUs and 2 GB, so Tito can't starve the other sites on chdr.

## Local development

Unchanged: see the top-level README. `python __init__.py` runs the API on
127.0.0.1:5050 with the settings from a local `.env`, and `npm run dev` in
`templates/` runs the website, which forwards `/elleapi` to it.
