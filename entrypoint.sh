#!/bin/sh
set -e

# Required fields
[ -z "$HOST_1" ] && echo "HOST_1 is required." && exit 1
[ -z "$USER_1" ] && echo "USER_1 is required." && exit 1
[ -z "$PASSWORD_1" ] && echo "PASSWORD_1 is required." && exit 1
[ -z "$HOST_2" ] && echo "HOST_2 is required." && exit 1
[ -z "$USER_2" ] && echo "USER_2 is required." && exit 1
[ -z "$PASSWORD_2" ] && echo "PASSWORD_2 is required." && exit 1

# Optional SSL
ssl1=""
ssl2=""

if [ "$SSL_1" = "yes" ]; then ssl1="--ssl1"; fi
if [ "$SSL_2" = "yes" ]; then ssl2="--ssl2"; fi

# Optional extra imapsync options.
# xargs honours quotes and backslashes without executing anything, and prints
# one argument per line. It fails on unmatched quotes, which stops the script.
if [ -n "$EXTRA_OPTIONS" ]; then
  parsed=$(printf '%s\n' "$EXTRA_OPTIONS" | xargs printf '%s\n') || {
    echo "EXTRA_OPTIONS is invalid: check for unmatched quotes."
    exit 1
  }
  # Split on newlines only, with globbing off, so "*" stays literal.
  set -f
  IFS='
'
  # Command line arguments go last, so they can override EXTRA_OPTIONS.
  set -- $parsed "$@"
  unset IFS
  set +f
fi

echo "Starting IMAP sync..."
status=0
imapsync --host1 "$HOST_1" --user1 "$USER_1" --password1 "$PASSWORD_1" $ssl1 \
         --host2 "$HOST_2" --user2 "$USER_2" --password2 "$PASSWORD_2" $ssl2 \
         "$@" || status=$?
echo "IMAP sync finished with exit code $status."
exit "$status"
