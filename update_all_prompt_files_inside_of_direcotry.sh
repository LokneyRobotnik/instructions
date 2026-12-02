#!/usr/bin/env bash
# Usage: bash update_all_prompt_files_inside_of_direcotry.sh DIRECTORY
# Recursively find .github/instructions directories under DIRECTORY, including
# one directly under it, while excluding Git metadata directories.
# Run git pull origin devel from each match. This updates the containing
# repository's current branch, not just its instruction files.
# After each successful pull, move up two directories, stage .github/*,
# commit prompt changes, and push origin on the parent repository's current branch.
# Skip the commit when there are no staged prompt changes. Do not commit unrelated
# staged changes. Detached HEADs are rejected because there is no current branch.
# Continue after failures and exit nonzero if any update fails.
set -euo pipefail

if [[ $# -ne 1 || ! -d "$1" ]]; then
  printf 'Usage: bash %s DIRECTORY\n' "$0" >&2
  exit 1
fi

root=$(cd -- "$1" && pwd -P)
directories=$(mktemp)
trap 'rm -f -- "$directories"' EXIT

find "$root" -type d -name .git -prune -o \
  -type d -path '*/.github/instructions' -print0 > "$directories"

count=0
status=0
while IFS= read -r -d '' directory; do
  count=$((count + 1))
  printf '\nPulling origin devel from %s\n' "$directory"
  if ! git -C "$directory" pull origin devel; then
    printf 'ERROR: Pull failed in %s\n' "$directory" >&2
    status=1
    continue
  fi

  if ! (
    cd -- "$directory" && cd .. && cd .. || exit 1
    branch=$(git symbolic-ref --quiet --short HEAD) || {
      printf 'ERROR: Cannot determine current branch in %s\n' "$PWD" >&2
      exit 1
    }
    git add -- '.github/*' || exit 1
    if git diff --cached --quiet -- .github; then
      printf 'No staged prompt changes in %s; skipping commit.\n' "$PWD"
    else
      diff_status=$?
      if [[ $diff_status -ne 1 ]]; then
        exit "$diff_status"
      fi
      git commit -m 'Updated global prompts submodule' || exit 1
    fi
    git push origin "$branch" || exit 1
  ); then
    printf 'ERROR: Parent repository update failed for %s\n' "$directory" >&2
    status=1
  fi
done < "$directories"

if [[ $count -eq 0 ]]; then
  printf 'No .github/instructions directories found under %s\n' "$root"
fi

exit "$status"
