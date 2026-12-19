# Consuming the OpenHarmony ASP.NET Core runtime pack

The OpenHarmony shared framework is shipped as
`Microsoft.AspNetCore.App.Runtime.openharmony-arm64` (currently 11.0.1) plus the
matching runtime tarball. It is not published to nuget.org; consume it from the
fork release or the OpenHarmony workload feed.

## Release assets

`springmin/aspnetcore-ohos` release `v11.0.1-ohos` contains:

| Asset | Use |
|---|---|
| `Microsoft.AspNetCore.App.Runtime.openharmony-arm64.11.0.1.nupkg` | NuGet runtime pack for publish/restore |
| `Microsoft.AspNetCore.App.Runtime.openharmony-arm64.11.0.1.symbols.nupkg` | symbols |
| `aspnetcore-runtime-11.0.1-openharmony-arm64.tar.gz` | shared-framework tarball (ASP.NET Core + runtime layout) |
| `SHA256SUMS` | verify every asset before use |

The matching runtime packs (`Microsoft.NETCore.App.Ref/Runtime/Host`) are in the
`springmin/runtime-ohos` release `v11.0.1-openharmony-r2`; the ASP.NET Core pack
is built from this repo's `release/ohos-11.0.1`.

## Workload path (recommended for HAP apps)

Install the OpenHarmony workload (1.0.6 or later). Its manifest pins
`Microsoft.AspNetCore.App.Runtime.openharmony-arm64` to 11.0.1 and
`OpenHarmony.PlatformItems.targets` maps `Microsoft.AspNetCore.App` for
`net11.0-openharmony` projects. A Web SDK HAP publishes out of the box:

```xml
<Project Sdk="Microsoft.NET.Sdk.Web">
  <PropertyGroup>
    <TargetFramework>net11.0-openharmony26.0</TargetFramework>
    <RuntimeIdentifier>openharmony-arm64</RuntimeIdentifier>
  </PropertyGroup>
</Project>
```

or `dotnet publish -r openharmony-arm64 -p:OpenHarmonyHapPackage=true`.
`test/hello-web` in `ohos-workload` is the reference app and device test.

## Local feed path (non-HAP / repo builds)

```bash
mkdir -p /tmp/ohos-aspnet-feed
cp Microsoft.AspNetCore.App.Runtime.openharmony-arm64.11.0.1.nupkg /tmp/ohos-aspnet-feed/
# plus the runtime packs from runtime-ohos, or use eng/ohos/prepare-runtime-feed.sh
```

Add the folder as a NuGet source and set the pack version explicitly:

```bash
dotnet publish -r openharmony-arm64 \
  -p:RuntimeFrameworkVersion=11.0.1 \
  -p:RestoreAdditionalProjectSources=/tmp/ohos-aspnet-feed
```

For a repo build, use `eng/ohos/build-openharmony.sh`; it wires the runtime feed,
the SDK RID graph and the runtime tarball pre-placement.

## Tarball path

`aspnetcore-runtime-11.0.1-openharmony-arm64.tar.gz` contains a `dotnet` layout
with `shared/Microsoft.AspNetCore.App` and the matching
`shared/Microsoft.NETCore.App`/host files. Extract it over an existing
OpenHarmony `dotnet` root at your own risk and verify `dotnet --info` reports
RID `openharmony-arm64` and both frameworks. HAP apps normally use the workload
pack and do not need the tarball.

## Known limitations (11.0.1)

- **arm64 only.** `openharmony-x64` is in the build RID list for future/emulator
  work but no x64 pack is published; `openharmony-arm` (32-bit) is intentionally
  out of scope.
- **HTTP/3 is unavailable.** The runtime pack has no `libmsquic.so`; Kestrel
  serves HTTP/1.1 and HTTP/2. `hello-web` reports `quic=false`/`http3=false`.
- **Invariant globalization unless ICU is present.** The HAP host probes
  `libicuuc.so`, sets `DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1` if missing, and
  honors `DOTNET_OHOS_ICU=0|1`. Localized apps need ICU shipped in the runtime
  line; direct apphost launches need the same switch or environment variable.
- **ReadyToRun.** The shipped pack is R2R (the full build overlays crossgen2
  output). The repo-local `build-openharmony.sh` produces IL-only output; the
  R2R overlay and ELF signing are release-pipeline steps. The overlay currently
  has no ASP.NET Core PGO mibc, so startup/perf tuning is left for a later
  line.
- **NativeAOT.** `PublishAot` for user apps uses the runtime ILCompiler pack;
  repo-side tools/E2E AOT are enabled now that the OpenHarmony NativeAOT gate
  is removed (`NativeAotSupported=true`).

## Verification

```bash
sha256sum -c SHA256SUMS
unzip -p Microsoft.AspNetCore.App.Runtime.openharmony-arm64.11.0.1.nupkg \
  runtimes/openharmony-arm64/lib/net11.0/Microsoft.AspNetCore.Mvc.Core.dll \
  | head -c 4 | xxd    # RTR\0 = ReadyToRun
```

The `hello-web` device test is the functional check:
`ohos-workload/test/hello-web/run-device.sh`.
