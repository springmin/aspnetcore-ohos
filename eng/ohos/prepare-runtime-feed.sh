#!/usr/bin/env bash
# Download the OpenHarmony runtime packs needed by the ASP.NET Core shared
# framework build into a local NuGet feed, and verify the release checksums.
#
# The runtime release also contains the ASP.NET Core runtime pack; that is an
# output of this repo and is intentionally not downloaded here.
set -euo pipefail

REPO="springmin/runtime-ohos"
RELEASE_TAG="v11.0.2-openharmony"
RID="openharmony-arm64"
RUNTIME_VERSION="11.0.2"
OUT="artifacts/ohos-runtime-feed"

usage() {
    sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
    cat <<'EOF'
Options:
  --release-tag <tag>       runtime-ohos GitHub release tag
  --runtime-version <ver>   runtime version in the asset names (default 11.0.1)
  --rid <rid>               openharmony-arm64 (default) or openharmony-x64
  --out <dir>               output feed directory
  --repo <owner/repo>       runtime repo (default springmin/runtime-ohos)
  --no-verify               skip the SHA256SUMS check (not recommended)
EOF
    exit "${1:-0}"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --release-tag) RELEASE_TAG="${2:-}"; shift 2 ;;
        --runtime-version) RUNTIME_VERSION="${2:-}"; shift 2 ;;
        --rid) RID="${2:-}"; shift 2 ;;
        --out) OUT="${2:-}"; shift 2 ;;
        --repo) REPO="${2:-}"; shift 2 ;;
        --no-verify) VERIFY=0; shift ;;
        -h|--help) usage 0 ;;
        *) echo "unknown argument: $1" >&2; usage 2 ;;
    esac
done

VERIFY="${VERIFY:-1}"
[ -n "$RELEASE_TAG" ] && [ -n "$RID" ] && [ -n "$RUNTIME_VERSION" ] && [ -n "$OUT" ] \
    || { echo "empty argument" >&2; exit 2; }

case "$RID" in
    openharmony-arm64|openharmony-x64) ;;
    *) echo "unsupported RID '$RID' (expected openharmony-arm64 or openharmony-x64)" >&2; exit 2 ;;
esac

command -v curl >/dev/null || { echo "curl is required" >&2; exit 1; }
command -v sha256sum >/dev/null || { echo "sha256sum is required" >&2; exit 1; }

mkdir -p "$OUT"
# Some OpenHarmony hosts cannot reach the GitHub release-asset redirector.
# GITHUB_PROXY is a URL prefix (default ghfast.top, the mirror used by the
# fork's git remote); set GITHUB_PROXY= to fetch from github.com directly.
PROXY="${GITHUB_PROXY-https://ghfast.top/}"
BASE="${PROXY}https://github.com/${REPO}/releases/download/${RELEASE_TAG}"
FILES=(
    "dotnet-runtime-${RUNTIME_VERSION}-${RID}.tar.gz"
    "Microsoft.NETCore.App.Ref.${RUNTIME_VERSION}.nupkg"
    "Microsoft.NETCore.App.Runtime.${RID}.${RUNTIME_VERSION}.nupkg"
    "Microsoft.NETCore.App.Host.${RID}.${RUNTIME_VERSION}.nupkg"
    "productVersion.txt"
    "productCommit-${RID}.txt"
)

echo "runtime feed: $REPO $RELEASE_TAG ($RID, $RUNTIME_VERSION)"
echo "output: $OUT"

curl -fsSL --retry 3 --connect-timeout 20 --no-progress-meter \
    -o "$OUT/RUNTIME-SHA256SUMS" "$BASE/RUNTIME-SHA256SUMS"

for f in "${FILES[@]}"; do
    if [ -f "$OUT/$f" ]; then
        echo "keep $f"
        continue
    fi
    echo "download $f"
    curl -fsSL --retry 3 --connect-timeout 20 --no-progress-meter \
        -o "$OUT/$f" "$BASE/$f"
done

if [ "$VERIFY" = 1 ]; then
    # The release sums also cover the ASP.NET Core pack (an output of this repo)
    # and the runtime tarball. Verify only the files this feed downloads.
    grep -E "dotnet-runtime-|Microsoft.NETCore.App.(Ref|Runtime|Host)|productVersion|productCommit" \
        "$OUT/RUNTIME-SHA256SUMS" > "$OUT/SHA256SUMS.feed"
    ( cd "$OUT" && sha256sum -c SHA256SUMS.feed )
fi

echo
echo "feed ready: $OUT"
echo "pass -p:RestoreAdditionalProjectSources=$(cd "$OUT" && pwd) to the build"
