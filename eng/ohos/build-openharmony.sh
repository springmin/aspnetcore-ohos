#!/usr/bin/env bash
# Build Microsoft.AspNetCore.App.Runtime.<rid> from this checkout.
#
# This is the repo-local equivalent of stage 3 of
# sdk-ohos/eng/ohos-install/build/build-ohos-all.sh. It does not produce the
# shipping R2R/signed layout; the full build applies the crossgen2 overlay and
# ELF signing after this step.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ARCH="arm64"
CONFIG="Release"
RUNTIME_VERSION="11.0.2"
FEED="$ROOT/artifacts/ohos-runtime-feed"
RELEASE_TAG="v11.0.2-openharmony"
DOWNLOAD=1
RESTORE=1
DRY_RUN=0
Mibc=""
DOTNET="${DOTNET:-}"

usage() {
    sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'
    cat <<'EOF'
Options:
  --arch <arm64|x64>        target architecture (default arm64)
  --configuration <cfg>     build configuration (default Release)
  --runtime-version <ver>   runtime/ref pack version (default 11.0.1)
  --runtime-feed <dir>      local feed (default artifacts/ohos-runtime-feed)
  --release-tag <tag>       runtime-ohos release tag for the feed download
  --no-download             do not call prepare-runtime-feed.sh
  --no-restore              skip the restore pass
  --mibc <file>             reserved for the R2R overlay (not used by this build)
  --dotnet <path>           dotnet host/SDK to use (default: .dotnet/dotnet, then PATH)
  --dry-run                 resolve the SDK/feed and print the build command without running it
EOF
    exit "${1:-0}"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --arch) ARCH="${2:-}"; shift 2 ;;
        --configuration) CONFIG="${2:-}"; shift 2 ;;
        --runtime-version) RUNTIME_VERSION="${2:-}"; shift 2 ;;
        --runtime-feed) FEED="${2:-}"; shift 2 ;;
        --release-tag) RELEASE_TAG="${2:-}"; shift 2 ;;
        --no-download) DOWNLOAD=0; shift ;;
        --no-restore) RESTORE=0; shift ;;
        --mibc) Mibc="${2:-}"; shift 2 ;;
        --dotnet) DOTNET="${2:-}"; shift 2 ;;
        --dry-run) DRY_RUN=1; shift ;;
        -h|--help) usage 0 ;;
        *) echo "unknown argument: $1" >&2; usage 2 ;;
    esac
done

case "$ARCH" in
    arm64) RID="openharmony-arm64" ;;
    x64) RID="openharmony-x64" ;;
    *) echo "unsupported --arch '$ARCH' (expected arm64 or x64)" >&2; exit 2 ;;
esac

if [ -z "$DOTNET" ]; then
    if [ -x "$ROOT/.dotnet/dotnet" ]; then
        DOTNET="$ROOT/.dotnet/dotnet"
    else
        DOTNET="dotnet"
    fi
fi

command -v "$DOTNET" >/dev/null 2>&1 || {
    echo "dotnet not found: $DOTNET" >&2
    echo "Run ./restore.sh (or source activate.sh) first, or pass --dotnet <path>." >&2
    exit 1
}

[ -d "$ROOT/eng" ] || { echo "run from an aspnetcore checkout: $ROOT" >&2; exit 1; }

if [ "$DRY_RUN" = 0 ] && [ "$(uname -s)" != "Linux" ] && [ "${ALLOW_NON_LINUX_BUILD:-0}" != 1 ]; then
    echo "error: Arcade's eng/common/tools.sh rejects this host OS ($(uname -s));" >&2
    echo "the OpenHarmony shared-framework build is a Linux cross-build." >&2
    echo "Use a Linux host/container, or set ALLOW_NON_LINUX_BUILD=1 to try anyway." >&2
    exit 1
fi

if [ "$DOWNLOAD" = 1 ] && [ ! -f "$FEED/Microsoft.NETCore.App.Runtime.$RID.$RUNTIME_VERSION.nupkg" ]; then
    "$ROOT/eng/ohos/prepare-runtime-feed.sh" \
        --release-tag "$RELEASE_TAG" \
        --runtime-version "$RUNTIME_VERSION" \
        --rid "$RID" \
        --out "$FEED"
fi

[ -f "$FEED/Microsoft.NETCore.App.Runtime.$RID.$RUNTIME_VERSION.nupkg" ] || {
    echo "missing runtime pack in feed: $FEED/Microsoft.NETCore.App.Runtime.$RID.$RUNTIME_VERSION.nupkg" >&2
    echo "Run eng/ohos/prepare-runtime-feed.sh or pass --runtime-feed." >&2
    exit 1
}

# The ASP.NET Core archive build downloads the runtime tarball unless it is
# already under BaseIntermediateOutputPath. Pre-place it to keep the build
# offline; this is the shortcut documented in the old cross-compile plan.
TARBALL="$FEED/dotnet-runtime-$RUNTIME_VERSION-$RID.tar.gz"
[ -f "$TARBALL" ] || { echo "missing runtime tarball: $TARBALL" >&2; exit 1; }
mkdir -p "$ROOT/artifacts/obj/aspnetcore-runtime"
cp -f "$TARBALL" "$ROOT/artifacts/obj/aspnetcore-runtime/"

# Sfx.Common.targets sets RuntimeIdentifierGraphPath to the
# microsoft.netcore.platforms NuGet package, which is not in this feed. The SDK
# graph already contains the openharmony RIDs; pass it as a global property so
# the project-level assignment cannot override it.
# `dotnet --version` fails when global.json pins an SDK that is not installed;
# `--list-sdks` still works and is enough to locate the RID graph. The actual
# build requires the pinned SDK (the CI workflow installs it with setup-dotnet).
SDK_INFO="$("$DOTNET" --list-sdks | tail -1)"
SDK_DIR="$(printf '%s\n' "$SDK_INFO" | sed -E 's/^([^ ]+) \[(.*)\]$/\2\/\1/')"
[ -n "$SDK_DIR" ] || { echo "cannot resolve the SDK directory from: $SDK_INFO" >&2; exit 1; }
RID_GRAPH="$SDK_DIR/PortableRuntimeIdentifierGraph.json"
[ -f "$RID_GRAPH" ] || { echo "portable RID graph not found: $RID_GRAPH" >&2; exit 1; }
grep -q '"openharmony"' "$RID_GRAPH" || {
    echo "the SDK RID graph has no openharmony entry: $RID_GRAPH" >&2
    echo "Use the OpenHarmony bootstrap SDK (see sdk-ohos/eng/ohos-install/versions.env)." >&2
    exit 1
}

[ -n "$Mibc" ] && echo "note: --mibc is recorded for the R2R overlay; this build uses PublishReadyToRun=false"

ARGS=(
    --os-name openharmony
    --arch "$ARCH"
    -c "$CONFIG"
    --no-build-nodejs
    # 12.0 moved the bundled web assets to the SDK static-web-assets manifest; the
    # runtime-pack-only build has no NodeJS pipeline, so exclude components web assets
    # (matches sdk-ohos eng/ohos-install/build/build-ohos-all.sh stage3).
    "-p:IncludeComponentsWebAssets=false"
    --projects "$ROOT/src/Framework/App.Runtime/src/aspnetcore-runtime.proj"
    "-p:RuntimeIdentifierGraphPath=$RID_GRAPH"
    "-p:RestoreAdditionalProjectSources=$(cd "$FEED" && pwd)"
    "-p:MicrosoftNETCoreAppRefVersion=$RUNTIME_VERSION"
    "-p:PublishReadyToRun=false"
)
if [ "$RESTORE" = 1 ]; then
    ARGS+=(--restore)
else
    ARGS+=(--no-restore)
fi

echo "dotnet: $DOTNET"
echo "sdk:    $SDK_DIR"
echo "rid:    $RID"
echo "feed:   $FEED"
echo "build:  ${ARGS[*]}"

if [ "$DRY_RUN" = 1 ]; then
    echo "dry-run: DOTNET_ROOT=$(dirname "$(command -v "$DOTNET")") $ROOT/eng/build.sh ${ARGS[*]}"
    exit 0
fi

DOTNET_ROOT="$(dirname "$(command -v "$DOTNET")")" \
    "$ROOT/eng/build.sh" "${ARGS[@]}"

echo
echo "shipping artifacts:"
find "$ROOT/artifacts/packages/$CONFIG/Shipping" -maxdepth 1 \
    \( -name "Microsoft.AspNetCore.App.Runtime.openharmony-$ARCH*" -o \
       -name "aspnetcore-runtime-*-$RID.tar.gz" \) 2>/dev/null | sort || true
