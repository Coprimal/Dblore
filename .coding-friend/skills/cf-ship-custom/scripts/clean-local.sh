#!/usr/bin/env bash
# clean-local.sh — after a release, delete this Mac's orphan Dblore builds.
#
# Usage: bash clean-local.sh <version>
#   e.g. bash clean-local.sh 0.10.4
#
# Refuses unless v<version> is the latest v* tag on origin/main, is published
# on GitHub (not a draft) and the appcast on origin/main lists <version>:
# until then a rerun may still need the build. Then it deletes:
#   - dist/Dblore-*.dmg, dist/SQLNotebook-*.dmg and their .sha256, except
#     dist/Dblore-<version>.dmg(.sha256)
#   - ~/Library/Developer/Xcode/DerivedData/Dblore-* folders whose source
#     (info.plist WorkspacePath) no longer exists, or that have no info.plist
# It keeps dist/deps (SQL Server plugin libraries), dist/plugins, dist/archive
# and dist/export (overwritten by the next build), the main checkout's
# DerivedData (release-local.sh takes generate_appcast from it) and the
# installed app.

set -euo pipefail

# scripts -> cf-ship-custom -> skills -> .coding-friend -> repo root = four levels.
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
REPO="Coprimal/Dblore"
VERSION="${1:-}"

fail() {
  echo "error: $*" >&2
  exit 1
}

[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "usage: bash clean-local.sh <X.Y.Z>"
cd "$REPO_ROOT"

[[ "$(gh release view "v$VERSION" --repo "$REPO" --json isDraft -q .isDraft 2>/dev/null)" == false ]] ||
  fail "v$VERSION is not published on GitHub yet: its build may still be needed"
git fetch -q origin main
[[ "$(git describe --tags --abbrev=0 --match 'v[0-9]*' origin/main)" == "v$VERSION" ]] ||
  fail "v$VERSION is not the latest release tag: a newer release's build may still be needed"
git show origin/main:appcast.xml 2>/dev/null |
  grep -qF "<sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>" ||
  fail "the appcast on origin/main has no $VERSION item yet: its build may still be needed"

before="$(du -sk dist 2>/dev/null | cut -f1)"
shopt -s nullglob
for f in dist/Dblore-*.dmg dist/Dblore-*.dmg.sha256 dist/SQLNotebook-*.dmg dist/SQLNotebook-*.dmg.sha256; do
  case "$f" in
    "dist/Dblore-$VERSION.dmg" | "dist/Dblore-$VERSION.dmg.sha256") ;;
    *) echo "delete $f"; rm -f "$f" ;;
  esac
done
echo "dist: $((${before:-0} / 1024)) MB -> $(($(du -sk dist | cut -f1) / 1024)) MB (kept Dblore-$VERSION.dmg)"

for d in "$HOME"/Library/Developer/Xcode/DerivedData/Dblore-*/; do
  d="${d%/}"
  ws="$(/usr/libexec/PlistBuddy -c "Print :WorkspacePath" "$d/info.plist" 2>/dev/null || true)"
  if [[ -z "$ws" || ! -e "$ws" ]]; then
    echo "delete $d ($(du -sh "$d" | cut -f1), source ${ws:-unknown} is gone)"
    rm -rf "$d"
  fi
done
shopt -u nullglob
