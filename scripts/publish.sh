#!/usr/bin/env bash
set -euo pipefail

fail() { echo "::error::$*" >&2; exit 1; }

[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Invalid release tag: $TAG"
sha="$(gh api "repos/$GITHUB_REPOSITORY/commits/refs/tags/$TAG" --jq .sha)"
draft="$(gh release view "$TAG" -R "$GITHUB_REPOSITORY" --json isDraft,targetCommitish --jq 'select(.isDraft) | .targetCommitish')"
[[ "$sha" =~ ^[0-9a-f]{40}$ && "$draft" == "$sha" ]] || fail "$TAG must be a draft targeting the tagged commit"
version="$(gh api "repos/$GITHUB_REPOSITORY/contents/version.txt?ref=$sha" -H 'Accept: application/vnd.github.raw+json')"
[[ "v$version" == "$TAG" ]] || fail "$TAG does not match version.txt at $sha"

# Release Please sees the latest merged release PR, even in an older main run.
# A tag dispatch builds its own archives and never runs Release Please again.
if [[ "$GITHUB_REF" == refs/heads/main && "$GITHUB_SHA" != "$sha" ]]; then
  echo "Built $GITHUB_SHA, but $TAG points to $sha. Starting a build at $TAG."
  gh workflow run release.yml --repo "$GITHUB_REPOSITORY" --ref "$TAG" -f release_sha="$sha"
  exit 0
fi
if [[ "$GITHUB_REF" != refs/heads/main ]]; then
  [[ "$GITHUB_REF" == "refs/tags/$TAG" && "${RELEASE_SHA:-}" == "$sha" ]] || fail "Unexpected ref or commit for dispatched $TAG"
fi
[[ "$GITHUB_SHA" == "$sha" ]] || fail "Refusing to publish archives built at $GITHUB_SHA for $TAG"

for file in laps_{darwin,linux}_{amd64,arm64}.tar.gz; do
  test -s "$file"
  tar -tzf "$file" laps
done
sha256sum ./*.tar.gz > checksums.txt
gh release upload "$TAG" -R "$GITHUB_REPOSITORY" ./*.tar.gz checksums.txt --clobber
gh release edit "$TAG" -R "$GITHUB_REPOSITORY" --draft=false
# Releases published with GITHUB_TOKEN need an explicit tap dispatch.
gh workflow run homebrew.yml --repo "$GITHUB_REPOSITORY" --ref "$TAG"
