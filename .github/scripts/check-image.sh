#!/usr/bin/env bash
# What a plain mistake in the development images looks like without building
# them: a Dockerfile's syntax and its hadolint errors, a COPY whose source is not
# there, a script or a JSON file that does not parse. ci.yml builds the image, on
# a promotion.
#
# Only findings of level "error" are refused: the files hold warnings that predate
# this. The base image of the Dockerfile follows :latest on purpose.
#
# Usage: check-image.sh [<image folder>]   Needs hadolint, shellcheck and jq.
set -euo pipefail

cd "${1:-.devcontainer/images}"
failed=0
fail() { echo "::error::$1"; failed=1; }

# What docker-images.yml stages into the folder before it builds.
staged=' features/ image-template-version.json image-template-files.json '

for dockerfile in Dockerfile Dockerfile.base; do
  hadolint --failure-threshold error "$dockerfile" || fail "hadolint refuses $dockerfile"

  # COPY [--option=…] <source>… <destination>, or ["<source>", …, "<destination>"],
  # on one line. A copy from another stage reads nothing of this folder.
  while read -r line; do
    rest="${line#COPY }"
    while [[ "$rest" == --* ]]; do
      case "$rest" in --from=*) continue 2 ;; esac
      rest="${rest#* }"
    done
    if [[ "$rest" == \[* ]]; then
      # One element a line: a path may hold spaces.
      parsed=$(jq -r '.[]' <<<"$rest") || { fail "cannot read: $line"; continue; }
      sources=()
      while IFS= read -r element; do sources+=("$element"); done <<<"$parsed"
    else
      read -r -a sources <<<"$rest"
    fi
    [ "${#sources[@]}" -ge 2 ] || { fail "cannot read: $line"; continue; }
    unset 'sources[${#sources[@]}-1]'
    for source in "${sources[@]}"; do
      case "$staged" in *" $source "*) continue ;; esac
      [ -e "$source" ] || fail "COPY $source: no such file in the image folder"
    done
  done < <(grep -E '^COPY ' "$dockerfile")
done

while IFS= read -r -d '' file; do
  case "$file" in
    *.sh) { bash -n "$file" && shellcheck -S error "$file"; } || fail "$file" ;;
    *.json) jq -e type "$file" > /dev/null || fail "$file is not valid JSON" ;;
  esac
done < <(git ls-files -z)

[ "$failed" = 0 ] && echo "the images' files hold together"
