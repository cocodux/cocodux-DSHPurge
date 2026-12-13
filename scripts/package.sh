#!/usr/bin/env bash
# Build the release artifacts into dist/:
#
#   <repo>-<version>.tar.gz               the whole source tree, deployable
#   dsh-system-monitor-<ver>.tgz          the sidebar bundle, as its own project packs it
#   dsh-workspace-porter-<ver>.tgz        the sidebar bundle, as its own project packs it
#   SHA256SUMS                            checksums for all of the above
#
# The source tarball is a clean snapshot: no .git, no node_modules, no dist,
# no DSH home, no credential, no session log. A release tag is not required —
# without one the archive is taken from the working tree minus the ignored
# paths, so an uncommitted edit is packaged exactly as it is.
#
#   bash scripts/package.sh [--from-head]
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

FROM_HEAD=0
[[ "${1:-}" == "--from-head" ]] && FROM_HEAD=1

VERSION="$(node -p 'require("./package.json").version')"
DIST="$REPO_ROOT/dist"
rm -rf "$DIST"
mkdir -p "$DIST"

EXCLUDES=(
  --exclude=./.git --exclude=./.git/*
  --exclude=./node_modules --exclude=./node_modules/*
  --exclude=./dist --exclude=./dist/*
  --exclude='*.tgz' --exclude='*.tar.gz'
  --exclude=./dsh-home --exclude=./dsh-home/*
  --exclude=./profiles --exclude=./profiles/*
  --exclude='.DS_Store'
)

# ---- source release ---------------------------------------------------------
REPO_NAME="$(node -p 'require("./package.json").name')"
SOURCE_NAME="$REPO_NAME-$VERSION"
STAGE="$DIST/$SOURCE_NAME"
mkdir -p "$STAGE"

if [[ $FROM_HEAD -eq 1 ]]; then
  git archive --format=tar HEAD | tar -x -C "$STAGE"
else
  tar -cf - "${EXCLUDES[@]}" . | tar -x -C "$STAGE"
fi

tar -czf "$DIST/$SOURCE_NAME.tar.gz" -C "$DIST" "$SOURCE_NAME"
rm -rf "$STAGE"
echo "built dist/$SOURCE_NAME.tar.gz"

# ---- the two sidebar bundles ship as their own tarballs --------------------
# They are separate projects; this repo carries the built artifacts so the
# install stays offline-capable. The source lives in their own repositories.
for tgz in bundles/*.tgz; do
  [ -f "$tgz" ] || continue
  cp -a "$tgz" "$DIST/"
  echo "carried $(basename "$tgz")"
done

# ---- checksums --------------------------------------------------------------
( cd "$DIST" && sha256sum ./*.tar.gz ./*.tgz > SHA256SUMS )
echo
cat "$DIST/SHA256SUMS"
echo
echo "artifacts in $DIST"
