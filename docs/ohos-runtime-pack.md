# Consuming the OpenHarmony ASP.NET Core runtime pack

The OpenHarmony shared framework is shipped as
`Microsoft.AspNetCore.App.Runtime.openharmony-arm64`; the current released pack is
**11.0.1** plus the matching runtime tarball. It is not published to nuget.org; consume it from
the fork release or the OpenHarmony workload feed. **Status 2026-12-22:** 11.0.2 source/branches
are prepared but the release is blocked on official upstream 11.0.2 runtime/aspnetcore packs
(expected 2027-01-12); 12.0 shared framework dev/pre-release builds exist in the standard
pipeline but official 12.0 assets/R2R signing/publication and final device gates are pending.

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

## Known limitations / current state (updated 2026-12-22)

- **arm64 only.** `openharmony-x64` is in the build RID list for future/emulator
  work but no x64 pack is published or validated; `openharmony-arm` (32-bit) is intentionally
  out of scope. API 22 phone validation covers the API 20–22 band compatibility (not a replacement
  for physical API 20/23 release gates); API 26 device validation is green.
- **HTTP/3 requires app-local `libmsquic`.** The runtime pack does not ship
  `libmsquic.so`; apps that need HTTP/3 stage `msquic-ohos` `libmsquic` via
  `-p:MsQuicLibrary=<path>` and the device round was verified with `curl --http3-only`
  (JIT + AOT). Without it Kestrel serves HTTP/1.1/HTTP/2.
- **ICU/globalization is supported with bundled assets.** Runtime ICU loader +
  workload Sdk pack ICU staging (API 11–22 -> ICU 72.1 / `OpenHarmony-v6.0.0.1-Release`;
  API >=23 -> ICU 74.2 / `OpenHarmony-v6.1-Release`) and TZDIR bundle (`OpenHarmonyTzDataDir`
  -> `tzdata.zip` -> `filesDir/tzdata` + `TZDIR`) are validated on API 26 real device and
  API 20/23/26 containers (API 22 ICU 72.1 probe passed). Missing ICU data/invariant is only an
  explicit fallback (`DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1`); the SDK wrapper `dotnet-ohos`
  selects the API-band ICU profile.
- **ReadyToRun.** The released 11.0.1 pack is R2R (the full build overlays crossgen2
  output). The repo-local `build-openharmony.sh` produces IL-only output; the
  R2R overlay and ELF signing are release-pipeline steps. The overlay currently
  has no ASP.NET Core PGO mibc, so startup/perf tuning is left for a later
  line. 12.0 dev builds are green but official 12.0 R2R/sign/publish is pending.
- **NativeAOT.** `PublishAot` for user apps uses the runtime ILCompiler pack;
  active `feature/openharmony` has removed the repo-side `NativeAotSupported=false`/Arcade
  deny override and the gate-guard passes. Frozen 11.0.2 branches keep the override until the
  post-official-packs backport.
- **Diagnostics/createdump.** JIT app-internal `createdump -f` is verified on the current
  API 26 image (2026-12-23 CI device run `51343797080`, HAD-W32, bundle `demo.example.com`:
  2,049,306,624-byte minidump, `Dump successfully written`, `DUMP` header). Follow-up
  2026-12-23 CI runs `51351989683` (host CLI probes) and `51355806403` (AOT negative control)
  recorded the boundaries: host CLI crash-time minidump failed with
  `open(/proc/<pid>/mem) FAILED Permission denied (13)` and external attach/EventPipe failed with
  `ServerNotAvailableException` (no reachable diagnostics IPC socket); AOT negative control
  passed (AOT HAP contains no `createdump`/`libcoreclr`/`libmscordaccore`; `DiagClient` reported
  `createdump missing` without crash). External attach/SOS/ptrace, HAP crash-time minidump and EventPipe
  remain unsupported or unverified per the runtime support matrix; AOT has no CoreCLR/DAC and
  cannot dump. Keep the external glibc runner + hilog logs as the fallback for attach/debugger
  workflows.
- **11.0.2 / 12.0 release status.** 11.0.2 waits official 11.0.2 packs (expected 2027-01-12);
  12.0 dev/pre-release shared framework/tools/PackageConsumer validation passed via the
  standard pipeline, but official 12.0 assets, shipping signing/publication, final device
  JIT+AOT/SignalR gates, and the platform TFM/KFR decision remain open.

## Verification

```bash
sha256sum -c SHA256SUMS
unzip -p Microsoft.AspNetCore.App.Runtime.openharmony-arm64.11.0.1.nupkg \
  runtimes/openharmony-arm64/lib/net11.0/Microsoft.AspNetCore.Mvc.Core.dll \
  | head -c 4 | xxd    # RTR\0 = ReadyToRun
```

The `hello-web` device test is the functional check:
`ohos-workload/test/hello-web/run-device.sh`.
