#!/usr/bin/env bash
# Container entrypoint: make sure both bundles are installed in the profile,
# then hand the process over to the Harness web app.
#
#   DSH_HOME   default /dsh-home   (mount a volume here)
#   DSH_PROFILE default web
#   DSH_PORT   default 3080
#   DSH_HOST   default: the container's first non-loopback IPv4
#
# The web app refuses a wildcard bind address, so the container address is
# resolved instead of 0.0.0.0. Publishing DSH_PORT from the host reaches it.
set -euo pipefail

export DSH_HOME="${DSH_HOME:-/dsh-home}"
export DSH_PROFILE="${DSH_PROFILE:-web}"
DSH_PORT="${DSH_PORT:-3080}"
REPO_DIR="${DSH_BUNDLES_DIR:-/opt/cocodux-DSHPurge}"

mkdir -p "$DSH_HOME"

# First boot creates the profile from the shipped template; later boots reuse it.
if [[ ! -d "$DSH_HOME/profiles/$DSH_PROFILE" ]]; then
  echo "initialising profile $DSH_PROFILE in $DSH_HOME"
  dsh --profile "$DSH_PROFILE" --dump-config >/dev/null 2>&1 || true
fi

for name in dsh-system-monitor dsh-workspace-porter; do
  if [[ ! -d "$DSH_HOME/profiles/$DSH_PROFILE/node_modules/$name" ]]; then
    tgz="$(ls "$REPO_DIR/bundles/$name"-*.tgz 2>/dev/null | tail -1 || true)"
    if [[ -n "$tgz" ]]; then
      echo "installing $name from $(basename "$tgz")"
      dsh plugin --profile "$DSH_PROFILE" add "$tgz"
    else
      echo "no $REPO_DIR/bundles/$name-*.tgz, skipping $name" >&2
    fi
  fi
done
node "$REPO_DIR/scripts/register-bundles.mjs" "$DSH_HOME/profiles/$DSH_PROFILE" add \
  dsh-system-monitor dsh-workspace-porter

if [[ -z "${DSH_HOST:-}" ]]; then
  DSH_HOST="$(hostname -i 2>/dev/null | awk '{print $1}')"
fi
if [[ -z "${DSH_HOST:-}" ]]; then
  echo "could not resolve a container address; set DSH_HOST to the address to bind" >&2
  DSH_HOST="127.0.0.1"
fi

printf '%s\n' "$DSH_HOST" > /tmp/dsh-host
echo "starting dsh --profile $DSH_PROFILE --host $DSH_HOST --port $DSH_PORT"
exec dsh --profile "$DSH_PROFILE" --host "$DSH_HOST" --port "$DSH_PORT" --no-open "$@"
