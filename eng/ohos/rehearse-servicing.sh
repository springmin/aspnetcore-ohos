#!/usr/bin/env bash
# Read-only merge rehearsal for the OpenHarmony servicing line.
#
# Fetches (optionally) the upstream release branch and runs
# `git merge-tree` against the local OpenHarmony release branch. It never
# modifies the worktree or creates a merge commit.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LOCAL_REF="release/ohos-11.0.1"
UPSTREAM_REF="upstream/release/11.0"
REMOTE_URL="${GITHUB_PROXY-https://ghfast.top/}https://github.com/dotnet/aspnetcore.git"
FETCH=0
DEPTH=200

usage() {
    sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'
    cat <<'EOF'
Options:
  --local <ref>       local servicing branch (default release/ohos-11.0.1)
  --upstream <ref>    remote-tracking upstream ref (default upstream/release/11.0)
  --fetch             fetch/refresh the upstream ref first
  --depth <n>         fetch depth (default 200; increase if merge-base is missing)
  --remote <url>      upstream git URL (default the fork's ghfast mirror)
EOF
    exit "${1:-0}"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --local) LOCAL_REF="${2:-}"; shift 2 ;;
        --upstream) UPSTREAM_REF="${2:-}"; shift 2 ;;
        --fetch) FETCH=1; shift ;;
        --depth) DEPTH="${2:-}"; shift 2 ;;
        --remote) REMOTE_URL="${2:-}"; shift 2 ;;
        -h|--help) usage 0 ;;
        *) echo "unknown argument: $1" >&2; usage 2 ;;
    esac
done

cd "$ROOT"
git rev-parse --verify "$LOCAL_REF" >/dev/null 2>&1 \
    || { echo "local ref not found: $LOCAL_REF" >&2; exit 1; }

if [ "$FETCH" = 1 ] || ! git rev-parse --verify "$UPSTREAM_REF" >/dev/null 2>&1; then
    echo "fetching $REMOTE_URL $UPSTREAM_REF (depth $DEPTH)"
    git fetch --depth="$DEPTH" "$REMOTE_URL" \
        "release/11.0:refs/remotes/$UPSTREAM_REF"
fi

BASE="$(git merge-base "$LOCAL_REF" "$UPSTREAM_REF" 2>/dev/null || true)"
if [ -z "$BASE" ]; then
    echo "no merge base (the repository may be shallow); re-run with --fetch --depth 500" >&2
    exit 1
fi

echo "local:     $LOCAL_REF $(git rev-parse --short "$LOCAL_REF")"
echo "upstream:  $UPSTREAM_REF $(git rev-parse --short "$UPSTREAM_REF")"
echo "merge-base:$BASE $(git show -s --format='%ci %s' "$BASE")"
echo

set +e
OUT="$(git merge-tree --write-tree --name-only "$LOCAL_REF" "$UPSTREAM_REF" 2>&1)"
RC=$?
set -e
printf '%s\n' "$OUT"

if [ "$RC" -eq 0 ]; then
    echo
    echo "rehearsal: clean (no conflicts)"
    exit 0
fi

CONFLICTS="$(printf '%s\n' "$OUT" | sed -n '/^CONFLICT/p' | wc -l | tr -d ' ')"
echo
echo "rehearsal: $CONFLICTS conflict line(s); resolve using"
echo "docs/plans/2026-12-07-ohos-11.0.2-servicing-rehearsal.md"
exit 0
