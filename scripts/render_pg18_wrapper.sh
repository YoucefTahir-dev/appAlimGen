#!/bin/sh
set -eu
tool=${0##*/}
case "$tool" in pg_dump|pg_restore) ;; *) exit 126 ;; esac
root="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
# The preflight and Drive service intentionally do not inherit LD_LIBRARY_PATH.
# Limit the bundled libpq to this invocation rather than affecting Django.
export LD_LIBRARY_PATH="$root/usr/lib/x86_64-linux-gnu"
exec "$root/usr/lib/postgresql/18/bin/$tool" "$@"
