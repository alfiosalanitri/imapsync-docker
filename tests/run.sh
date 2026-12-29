#!/bin/sh
# Usage: tests/run.sh IMAGE
# Runs the tests against an already built image.

IMAGE="${1:?Usage: tests/run.sh IMAGE}"
DIR=$(cd "$(dirname "$0")" && pwd)
ENV_FILE=$(mktemp)
trap 'rm -f "$ENV_FILE"' EXIT
failures=0

cat > "$ENV_FILE" <<'ENV'
HOST_1=host1
USER_1=user1
PASSWORD_1=pass word*1
HOST_2=host2
USER_2=user2
PASSWORD_2=pass2
ENV

BASE='[--host1][host1][--user1][user1][--password1][pass word*1][--host2][host2][--user2][user2][--password2][pass2]'

# Run the entrypoint with the fake imapsync. Arguments before "--" go to
# docker, the ones after it go to the container.
run() {
  opts=""
  while [ "$1" != "--" ]; do opts="$opts $1"; shift; done
  shift
  # shellcheck disable=SC2086
  docker run --rm --env-file "$ENV_FILE" $opts \
    -v "$DIR/fake-imapsync:/usr/local/bin/imapsync:ro" "$IMAGE" "$@" 2>&1
}

# Only the arguments received by imapsync, joined on one line.
args() { printf '%s\n' "$1" | grep '^\[' | tr -d '\n'; }

check() { # name expected actual
  if [ "$2" = "$3" ]; then
    echo "ok   - $1"
  else
    echo "FAIL - $1"
    echo "       expected: $2"
    echo "       actual:   $3"
    failures=$((failures + 1))
  fi
}

# Set EXTRA_OPTIONS through the env file, as users do, and check what is added.
check_extra() { # name value expected
  cp "$ENV_FILE" "$ENV_FILE.bak"
  printf 'EXTRA_OPTIONS=%s\n' "$2" >> "$ENV_FILE"
  out=$(run --)
  mv "$ENV_FILE.bak" "$ENV_FILE"
  check "$1" "$BASE$3" "$(args "$out")"
}

check "base arguments" "$BASE" "$(args "$(run --)")"

check "SSL flags" \
  '[--host1][host1][--user1][user1][--password1][pass word*1][--ssl1][--host2][host2][--user2][user2][--password2][pass2][--ssl2]' \
  "$(args "$(run -e SSL_1=yes -e SSL_2=yes --)")"

check_extra "empty EXTRA_OPTIONS" '' ''
check_extra "several options" '--subfolder2 Old --dry' '[--subfolder2][Old][--dry]'
check_extra "quoted value with spaces" '--exclude "Junk Items"' '[--exclude][Junk Items]'
check_extra "regex is left untouched" "--regextrans2 's,^(.*)\$,Old/\$1,'" '[--regextrans2][s,^(.*)$,Old/$1,]'
check_extra "no globbing" '--exclude *' '[--exclude][*]'
check_extra "no command execution" '--x $(id);id' '[--x][$(id);id]'

check "command line arguments come after EXTRA_OPTIONS" \
  "$BASE[--dry][--exclude][Sent Items]" \
  "$(args "$(run -e EXTRA_OPTIONS=--dry -- --exclude 'Sent Items')")"

cp "$ENV_FILE" "$ENV_FILE.bak"
printf 'EXTRA_OPTIONS=--exclude "Junk\n' >> "$ENV_FILE"
out=$(run --); code=$?
mv "$ENV_FILE.bak" "$ENV_FILE"
check "unmatched quote: exit code" 1 "$code"
check "unmatched quote: imapsync not started" "" "$(args "$out")"
printf '%s' "$out" | grep -q "EXTRA_OPTIONS is invalid"
check "unmatched quote: message" 0 "$?"

run -e FAKE_EXIT=161 -- >/dev/null; code=$?
check "imapsync exit code is propagated" 161 "$code"

out=$(run -e HOST_1= --); code=$?
check "missing variable: exit code" 1 "$code"
check "missing variable: message" "HOST_1 is required." "$out"

# Smoke tests with the real imapsync.
docker run --rm --entrypoint imapsync "$IMAGE" --version >/dev/null 2>&1; code=$?
check "real imapsync starts" 0 "$code"

docker run --rm --env-file "$ENV_FILE" -e HOST_1=127.0.0.1 -e HOST_2=127.0.0.1 \
  "$IMAGE" >/dev/null 2>&1; code=$?
[ "$code" -ne 0 ] && result=nonzero || result=zero
check "failed sync makes the container fail" nonzero "$result"

echo
[ "$failures" -eq 0 ] && echo "All tests passed." || echo "$failures test(s) failed."
[ "$failures" -eq 0 ]
