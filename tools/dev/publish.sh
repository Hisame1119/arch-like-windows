#!/usr/bin/env bash
# Builds the public history: one commit per release on the branch "public", made from the current branch's tree
# without docs/ (the development records stay private). Push the branch to the public repository's main.
#   tools/dev/publish.sh "<commit message>"
# Author: the repository owner's public name and GitHub noreply address (PUBLIC_NAME / PUBLIC_EMAIL).
set -euo pipefail
msg="${1:?commit message}"
name="${PUBLIC_NAME:?set PUBLIC_NAME}"; email="${PUBLIC_EMAIL:?set PUBLIC_EMAIL}"
root="$(git rev-parse --show-toplevel)"; cd "$root"
[ -z "$(git status --porcelain)" ] || { echo "commit or stash your changes first" >&2; exit 1; }
index="$(mktemp)"; trap 'rm -f "$index"' EXIT
export GIT_INDEX_FILE="$index"
git read-tree HEAD
git rm -r --cached -q --ignore-unmatch docs
tree="$(git write-tree)"
unset GIT_INDEX_FILE
parent=()
if git rev-parse -q --verify refs/heads/public >/dev/null; then
  [ "$(git rev-parse public^{tree})" = "$tree" ] && { echo "public is already up to date"; exit 0; }
  parent=(-p public)
fi
commit="$(GIT_AUTHOR_NAME="$name" GIT_AUTHOR_EMAIL="$email" GIT_COMMITTER_NAME="$name" GIT_COMMITTER_EMAIL="$email" \
  git commit-tree "$tree" "${parent[@]}" -m "$msg")"
git update-ref refs/heads/public "$commit"
echo "public -> $commit"
git ls-tree -r --name-only public | grep -c '' | xargs echo "files:"
