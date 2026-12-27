#!/usr/bin/env bash
# Run the real publisher in a temporary artifact directory with an offline gh.
set -euo pipefail
publish="$(cd "$(dirname "$0")" && pwd)/publish.sh"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"
export PATH="$tmp:$PATH"
export GITHUB_REPOSITORY=example/laps TAG=v1.2.3
export GITHUB_REF=refs/heads/main GITHUB_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
export TAG_SHA=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
export DRAFT_SHA="$TAG_SHA" VERSION=1.2.3
cat > gh <<'SH'
#!/usr/bin/env bash
set -eu
case "$*" in
  "api repos/$GITHUB_REPOSITORY/commits/refs/tags/$TAG --jq .sha") echo "$TAG_SHA" ;;
  "api repos/$GITHUB_REPOSITORY/contents/version.txt?ref=$TAG_SHA "*) echo "$VERSION" ;;
  "release view $TAG "*)
    jq -nr --arg sha "$DRAFT_SHA" --argjson draft "${DRAFT:-true}" \
      "{targetCommitish: \$sha, isDraft: \$draft} | ${!#}" ;;
  "workflow run "*|"release upload "*|"release edit "*) echo "$*" >> actions ;;
  *) echo "Unexpected gh arguments: $*" >&2; exit 1 ;;
esac
SH
chmod +x gh

# An older main run created the newer commit's draft. Its archives must never
# be uploaded, even when the release commit's own main run was superseded.
bash "$publish"
diff -u - actions <<EOF
workflow run release.yml --repo example/laps --ref v1.2.3 -f release_sha=$TAG_SHA
EOF

# Both a matching main run and the dispatched tag run publish once, then
# start Homebrew. Use real tarballs so the archive and checksum checks run.
echo binary > laps
for file in laps_{darwin,linux}_{amd64,arm64}.tar.gz; do
  tar -czf "$file" laps
done
export GITHUB_SHA="$TAG_SHA"
expect_publication() {
  : > actions
  bash "$publish"
  diff -u - actions <<EOF
release upload v1.2.3 -R example/laps ./laps_darwin_amd64.tar.gz ./laps_darwin_arm64.tar.gz ./laps_linux_amd64.tar.gz ./laps_linux_arm64.tar.gz checksums.txt --clobber
release edit v1.2.3 -R example/laps --draft=false
workflow run homebrew.yml --repo example/laps --ref v1.2.3
EOF
  test "$(wc -l < checksums.txt)" -eq 4
  sha256sum -c checksums.txt
}
expect_publication
export GITHUB_REF=refs/tags/v1.2.3 RELEASE_SHA="$TAG_SHA"
expect_publication

expect_rejection() {
  : > actions
  if bash "$publish" > output 2>&1 || [[ -s actions ]]; then
    echo "Expected publisher to stop before any writes: $1" >&2
    cat output actions >&2
    exit 1
  fi
}

# The tag moved after dispatch, before the runner even started.
RELEASE_SHA=cccccccccccccccccccccccccccccccccccccccc expect_rejection "unexpected dispatch SHA"
GITHUB_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa expect_rejection "stale tag run must not dispatch itself"
GITHUB_REF=refs/heads/other expect_rejection "unrelated branch"
DRAFT=false expect_rejection "already public"
DRAFT_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa expect_rejection "tag differs from draft"
VERSION=1.2.2 expect_rejection "wrong version"
mv laps_linux_arm64.tar.gz missing
expect_rejection "missing archive"
echo "Release publishing tests passed"
