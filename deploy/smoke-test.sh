#!/bin/sh
# Read-only checks of a running ELLE deployment: containers, the Apache
# routes, media, games, and the Talking With Tito services. Writes nothing to
# the database. Run as the deploy user on the server.
#
# Usage: deploy/smoke-test.sh [SITE_URL]
#   SITE_URL  where Apache serves the site (default http://127.0.0.1)

set -u

site=${1:-http://127.0.0.1}
fails=0

check() {  # check <label> <expected> <actual>
  if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: expected $2, got $3"; fails=$((fails + 1)); fi
}
code() { curl -s -o /dev/null -w '%{http_code}' --max-time 60 "$@"; }
in_api() { podman exec elle-api python -c "$1" 2>/dev/null; }

for c in elle-db elle-redis elle-api elle-web elle-languagetool elle-llm; do
  check "$c is running" running "$(podman inspect -f '{{.State.Status}}' "$c" 2>/dev/null || echo missing)"
done

check "container elle-api healthz" 200 "$(code http://127.0.0.1:5050/elleapi/healthz)"
check "container elle-web home page" 200 "$(code http://127.0.0.1:3001/elle/home)"
check "apache /elleapi/healthz" 200 "$(code "$site/elleapi/healthz")"
check "apache /elle/home" 200 "$(code "$site/elle/home")"
check "API needs a login (/elleapi/users)" 401 "$(code "$site/elleapi/users")"

img=$(ls -1 "$HOME/elle-files/media/images" 2>/dev/null | head -n 1)
if [ -n "$img" ]; then
  check "image $img" 200 "$(code "$site/elleapi/images/$img")"
else
  echo "FAIL  no files in ~/elle-files/media/images"; fails=$((fails + 1))
fi
# templates/middleware.ts sends /elle/games/* to the login page unless the
# browser has a currentUser cookie that hasn't expired, as a logged-in browser does.
login_cookie='currentUser={"expiredAt":99999999999999}'
check "game file without login goes to login" 307 "$(code "$site/elle/games/Audibelle/AudibELLE-WebGL.loader.js")"
check "game file (Audibelle loader)" 200 "$(code -b "$login_cookie" "$site/elle/games/Audibelle/AudibELLE-WebGL.loader.js")"
check "game file (AnimELLE wasm)" 200 "$(code -b "$login_cookie" "$site/elle/games/AnimELLE-Crossing/Build.wasm")"
check "tutorial video" 200 "$(code "$site/elle/static/videos/AudibELLETutorial.mp4")"
check "Tito music" 200 "$(code "$site/elle/TitoAudios/techno.mp3")"

check "API reaches redis" PONG "$(in_api 'import redis; print("PONG" if redis.StrictRedis(host="elle-redis").ping() else "no")')"
check "API reaches LanguageTool (detects Spanish)" Spanish "$(in_api '
import requests
r = requests.post("http://elle-languagetool:8082/v2/check", data={"text": "Hola, me llamo Tito y me gusta hablar contigo.", "language": "auto"}, timeout=30)
print(r.json()["language"]["name"].split()[0])')"
check "API reaches the Tito model" 200 "$(in_api '
import requests
print(requests.get("http://elle-llm:8083/health", timeout=30).status_code)')"

# More than one address means Podman's DNS kept entries of removed containers.
# Each dead one can add about 3 s per connection (see deploy/README.md).
for c in elle-db elle-redis elle-languagetool elle-llm; do
  check "$c has one address in Podman's DNS" 1 "$(in_api "import socket; print(len(socket.gethostbyname_ex('$c')[2]))")"
done

echo
[ "$fails" -eq 0 ] && echo "All checks passed." || echo "$fails check(s) failed."
exit "$fails"
