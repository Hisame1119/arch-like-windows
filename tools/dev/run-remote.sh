#!/usr/bin/env bash
# Developer helper: copy this repository to a Windows test machine over ssh and run one script there
# with Windows PowerShell 5.1. The copy goes to ~/alw-dev on the remote side and is removed afterwards.
# Usage: tools/dev/run-remote.sh <ssh-host> <repo-relative .ps1> [args...]
set -euo pipefail
host="$1"; script="$2"; shift 2
root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
tarball="$(mktemp --suffix=.tar)"
trap 'rm -f "$tarball"' EXIT
git -C "$root" ls-files -co --exclude-standard -z -- ':!docs' | tar -C "$root" --null -T - -cf "$tarball"
scp -q -o BatchMode=yes "$tarball" "$host:alw-dev.tar"
winscript="${script//\//\\}"
# Quote every argument for the remote PowerShell (single quotes; a quote inside is doubled).
remote_args=""
for a in "$@"; do remote_args+=" '${a//\'/\'\'}'"; done
set +e
ssh -o BatchMode=yes "$host" "Remove-Item -Recurse -Force alw-dev -ErrorAction SilentlyContinue; New-Item -ItemType Directory alw-dev | Out-Null; tar -xf alw-dev.tar -C alw-dev; Remove-Item alw-dev.tar; powershell -NoProfile -ExecutionPolicy Bypass -File alw-dev\\$winscript$remote_args; \$code = \$LASTEXITCODE; Remove-Item -Recurse -Force alw-dev; exit \$code" 2>&1 | iconv -f cp932 -t utf-8 -c
code=${PIPESTATUS[0]}
exit "$code"
