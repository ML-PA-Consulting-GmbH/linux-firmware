#!/usr/bin/env bash
# Sync `main` and release tags from upstream linux-firmware into this mirror.
#
# Safety rules (the Edge OS build pins firmware by tag and commit):
#   - `main` is only fast-forwarded; a rewritten upstream history fails the run.
#   - New tags are added; an existing tag is never moved or deleted. A tag that
#     points elsewhere upstream fails the run.
#   - Nothing is force-pushed.
#
# Usage: sync-upstream.sh <work-dir> <mirror-read-url> <mirror-push-url> <upstream-url>...
# The upstream URLs are tried in order; the first reachable one is used.
set -euo pipefail

WORK_DIR=$1 MIRROR_URL=$2 PUSH_URL=$3
shift 3
UPSTREAM_URLS=("$@")

# Abort stalled transfers instead of hanging: < 1 KB/s for 5 minutes.
export GIT_HTTP_LOW_SPEED_LIMIT=1000 GIT_HTTP_LOW_SPEED_TIME=300
export GIT_TERMINAL_PROMPT=0

summary() { echo "$*"; [ -n "${GITHUB_STEP_SUMMARY:-}" ] && echo "$*" >> "$GITHUB_STEP_SUMMARY"; return 0; }
fail() { summary "::error::$*"; exit 1; }

retry() {
  local n
  for n in 1 2 3; do
    "$@" && return 0
    echo "Attempt $n failed: $*" >&2
    sleep $((n * 30))
  done
  return 1
}

echo "Fetching current mirror state from $MIRROR_URL"
rm -rf "$WORK_DIR"
retry git clone --quiet --bare "$MIRROR_URL" "$WORK_DIR"
cd "$WORK_DIR"

source_url=""
for url in "${UPSTREAM_URLS[@]}"; do
  echo "Fetching upstream from $url"
  if retry git fetch --quiet --no-tags "$url" \
      "+refs/heads/main:refs/upstream/main" \
      "+refs/tags/*:refs/upstream-tags/*"; then
    source_url=$url
    break
  fi
done
[ -n "$source_url" ] || fail "No upstream source reachable: ${UPSTREAM_URLS[*]}"

old_main=$(git rev-parse refs/heads/main)
new_main=$(git rev-parse refs/upstream/main)
push_refs=()

if [ "$old_main" = "$new_main" ]; then
  main_msg="main unchanged at ${old_main:0:12}"
elif git merge-base --is-ancestor "$old_main" "$new_main"; then
  push_refs+=("refs/upstream/main:refs/heads/main")
  main_msg="main ${old_main:0:12} -> ${new_main:0:12} ($(git rev-list --count "$old_main..$new_main") commits)"
elif git merge-base --is-ancestor "$new_main" "$old_main"; then
  main_msg="main unchanged: $source_url is behind the mirror"
else
  fail "Upstream main (${new_main:0:12}) does not contain mirror main (${old_main:0:12}): history was rewritten. Review manually."
fi

new_tags=()
while read -r obj ref; do
  tag=${ref#refs/upstream-tags/}
  if mirror_obj=$(git rev-parse -q --verify "refs/tags/$tag"); then
    [ "$mirror_obj" = "$obj" ] || fail "Tag $tag moved upstream ($mirror_obj -> $obj). Mirror tags are never moved; review manually."
  else
    new_tags+=("$tag")
    push_refs+=("refs/upstream-tags/$tag:refs/tags/$tag")
  fi
done < <(git for-each-ref --format='%(objectname) %(refname)' refs/upstream-tags/)

if [ "${#push_refs[@]}" -gt 0 ]; then
  echo "Pushing ${#push_refs[@]} ref(s) to the mirror"
  retry git push --quiet "$PUSH_URL" "${push_refs[@]}"
fi

summary "### linux-firmware mirror sync"
summary "- Source: $source_url"
summary "- $main_msg"
if [ "${#new_tags[@]}" -gt 0 ]; then
  summary "- New tags: ${new_tags[*]}"
else
  summary "- No new tags"
fi
