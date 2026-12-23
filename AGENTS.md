# PROJECT KNOWLEDGE BASE

**Generated:** 2026-12-07
**Commit:** c59101770f
**Branch:** feature/openharmony (upstream-sync / 12.0-alpha)
**Product line:** release/ohos-11.0.1 (ASP.NET Core 11.0.1)

## OVERVIEW

`aspnetcore-ohos`: fork of upstream `dotnet/aspnetcore` carrying the OpenHarmony port. The source adaptation is upstreamed: dotnet/aspnetcore **#69952** added `openharmony-x64`/`openharmony-arm64` to `SupportedRuntimeIdentifiers`, the explicit runtime/crossgen2 package lists, and the bundled-tool RIDs, and originally set repo-side `NativeAotSupported=false` for OpenHarmony (keyed on the target OS/RID). This fork removes that local override and syncs the vendored Arcade `NativeAotSupported.props` without the OpenHarmony rejection entry now that OpenHarmony NativeAOT packs exist. The 11.0.1 OpenHarmony ASP.NET Core runtime pack is shipped through the `springmin/runtime-ohos` + `springmin/aspnetcore-ohos` releases and the OpenHarmony workload.

`feature/openharmony` tracks upstream main and is now **12.0-alpha**; `release/ohos-11.0.1` is the product line. The fork carries no OpenHarmony-only product code on the current release; see `docs/plans/2026-12-07-ohos-aspnetcore-completion.md`. Kestrel is fully managed; the only native dependency of note is `libmsquic` for HTTP/3, which the OpenHarmony runtime pack does not ship.

Stack: C# / .NET 11 (`net11.0`; `net11.0-openharmony` for HAP apps), Arcade build, `AspNetCore.slnx` (XML solution). Upstream CI is Azure DevOps; fork-specific gates are GitHub Actions (SignalR, OpenHarmony build/device).

## STRUCTURE

```
./
├── src/                  # ALL product code; one dir per area (42 dirs)
│   ├── <Area>/           # each: src/, test/, build.sh|cmd; some: samples/, perf/, testassets/
│   ├── Shared/           # shared internal source compiled into MANY assemblies (see src/Shared/AGENTS.md)
│   ├── Framework/        # Shared Framework definition: App.Ref, App.Runtime, AspNetCoreAnalyzers
│   └── submodules/       # git submodules (googletest, MessagePack-CSharp) — UNINITIALIZED
├── eng/                  # build infra: Arcade (eng/common, read-only), targets/, tools/, helix/, scripts/, testing/
├── docs/                 # process docs; docs/README.md is index
├── .azure/pipelines/     # REAL CI (Azure DevOps): ci.yml, ci-public.yml, ci-unofficial.yml
├── .github/workflows/    # upstream triage + fork gates (ohos-signalr-verify, ohos-aspnetcore-*)
├── AspNetCore.slnx       # solution (slnx format; no root .sln)
├── Directory.Build.props # project classification (IsShipping*), RID list (line ~189)
├── eng/ohos/             # OpenHarmony runtime-feed + repo-local build scripts
├── global.json           # 12.0.100-alpha.1.26557.102 on feature; rc.3 on release/ohos-11.0.1
└── restore.sh|cmd, activate.sh|ps1, clean.sh|cmd   # dev entry points (no root build.sh)
```

## WHERE TO LOOK

| Task | Location |
|------|----------|
| HTTP abstractions / routing | `src/Http/` |
| Kestrel / IIS / HttpSys servers | `src/Servers/` (Kestrel transports: `src/Servers/Kestrel/Transport.*`) |
| MVC / Razor Pages / TagHelpers | `src/Mvc/`, `src/Razor/` |
| Blazor / Components | `src/Components/` (has its own upstream AGENTS.md) |
| SignalR / gRPC | `src/SignalR/`, `src/Grpc/` |
| Middleware (Diagnostics, CORS, StaticFiles, WebSockets…) | `src/Middleware/` |
| Security / Identity / DataProtection | `src/Security/`, `src/Identity/`, `src/DataProtection/` |
| dotnet CLI tools (dev-certs, user-secrets…) | `src/Tools/` |
| dotnet new templates | `src/ProjectTemplates/` |
| Tests for area X | `src/<Area>/test/` (never top-level `test/`) |
| Version pinning (darc-managed) | `eng/Version.Details.xml`, `eng/Version.Details.props`, `eng/Versions.props`, `Directory.Packages.props` |
| Build workarounds (must be issue-tracked) | `eng/Workarounds.props`, `eng/Workarounds.targets` |
| Test retry / quarantine config | `eng/test-configuration.json`, `eng/QuarantinedTests.*.props` |

## CONVENTIONS

- **Tests**: `src/<Area>/test/*.Tests.csproj`; framework is xunit v3 + Moq injected centrally via `eng/targets/CSharp.Common.props` — NEVER add xunit/MSTest packages to a unit-test csproj. MSTest only in Components.Testing E2E infra.
- **Per-area build**: `src/<Area>/build.sh` (add `-test`). Repo-level: `./eng/build.sh -all -pack -arch x64`.
- **Bootstrap**: `source activate.sh` before ANY `dotnet` command; `./restore.sh` installs local SDK to `.dotnet/`.
- **TFM**: `net11.0` (`$(DefaultNetCoreTargetFramework)`); HAP apps use `net11.0-openharmony`. `SupportedRuntimeIdentifiers` at `Directory.Build.props` includes `openharmony-x64`/`openharmony-arm64`; `openharmony-arm` (32-bit) is intentionally not shipped.
- **Style**: file-scoped namespaces, `var` everywhere, braces always, throw expressions DISALLOWED, `_camelCase` private fields, XML docs required for shipping code (`.editorconfig`, `.globalconfig`).
- **NuGet**: dnceng Azure DevOps feeds for upstream packages; `nuget.org` is not a configured source. The OpenHarmony runtime packs are not on dnceng — use `eng/ohos/prepare-runtime-feed.sh` (runtime-ohos release assets) and pass the feed via `-p:RestoreAdditionalProjectSources`.
- **Versions**: darc dependency flow — never hand-edit `eng/Version.Details.xml`/`Versions.props`. The OpenHarmony release line stays on `release/ohos-11.0.x` until runtime/SDK/workload 12.0 packs exist.
- **Submodules**: `git submodule update --init` required (currently uninitialized; `src/submodules/Directory.Build.props` is an empty `<Project/>` to break MSBuild inheritance).

## ANTI-PATTERNS (THIS PROJECT)

- **`eng/common/**` is Arcade-synced — do NOT edit locally; durable changes go upstream to dotnet/arcade** (per `eng/common/AGENTS.md`).
- Do NOT modify "BACKCOMPAT OVERLOAD -- DO NOT TOUCH" methods (e.g. `src/Mvc/Mvc.Core/src/ControllerBase.cs:1837,1952`, HealthChecks DI extensions) — binary compat.
- Do NOT remove overrides marked "DO NOT remove" (`TransportConnection.cs:64` Abort override = stack-overflow guard).
- Serialized formats are append-only: `OutputCacheEntryFormatter.cs:395` — never remove/reorder fields.
- Never change `global.json`, `package.json`, `package-lock.json`, `NuGet.config` unless explicitly asked; no new `InternalsVisibleTo`/`[UnsafeAccessor]` across assembly boundaries.
- Build workarounds must cite the tracking issue (see `eng/Workarounds.*` header) so they can be removed later.
- There is NO `TestTargetFramework` MSBuild property (only a C# helper in `src/Tools/NativeAot/test/`).
- Grep traps: `ohos` substrings in `NetworkToHostOrder`/`*Host*` and the `@rollup/rollup-openharmony-arm64` npm package are FALSE POSITIVES, not port markers.

## UNIQUE STYLES

- **OpenHarmony port status**: source adaptation done and upstreamed (#69952); 11.0.0/11.0.1 runtime packs, GitHub releases and workload 1.0.6 shipped. Device sign-off is green for JIT/AOT Kestrel, MVC/Razor, SignalR WebSocket, Blazor Server component/negotiate, cookie auth + DataProtection across restart, HTTP/2 (h2c), HTTPS/HTTP/2 and app-local-`libmsquic` HTTP/3 (`curl --http3-only` verified; runtime pack does not ship `libmsquic`). ICU loader + workload ICU assets/TZDIR are now implemented and validated (API 11–22 ICU 72.1, API >=23 ICU 74.2); invariant is only an explicit opt-out/missing-ICU fallback. Active `feature/openharmony` removed `NativeAotSupported=false` and vendored deny props with gate-guard; frozen 11.0.2 branches still need the minimal backport after official packs (expected 2027-01-12). 12.0 dev shared framework/tools/PackageConsumer passed via the standard pipeline, but official 12.0 assets/R2R/sign/publish and final device gates remain pending. JIT app-internal `createdump -f` was revalidated on API 26 on 2026-12-23 (CI run `51343797080`, scoped; external attach/SOS/ptrace, crash-time minidump, EventPipe and AOT dumps remain unsupported/unverified). Remaining: 11.0.2 servicing, 12.0 release closure, repo-local CI workflow run evidence, optional x64/PGO. Full status and runbook: `docs/plans/2026-12-07-ohos-aspnetcore-completion.md` and `docs/plans/2026-12-07-ohos-12.0-readiness.md`.
- **src/Shared/** = shared-source pattern: internal code compiled into multiple assemblies + `runtime/` files copied from dotnet/runtime (see `src/Shared/AGENTS.md`).

## COMMANDS

```bash
source activate.sh            # REQUIRED before dotnet commands (puts .dotnet/ on PATH)
./restore.sh                  # installs pinned SDK + runtimes (wraps eng/build.sh --all --restore --no-build)
cd src/Http && ./build.sh     # per-area build (add -test for tests)
./eng/build.sh -all -pack -arch x64   # full-tree package build
./eng/build.cmd -test -projects <abs path>.csproj   # targeted tests
npm run build                 # JS assets (SignalR TS clients, Blazor JS)
./clean.sh                    # git clean -dix, preserves .dotnet/ and .tools/
git submodule update --init   # populate src/submodules before building native code

# OpenHarmony (release branch; see docs/plans/2026-12-07-ohos-aspnetcore-completion.md)
./eng/ohos/prepare-runtime-feed.sh --release-tag v11.0.1-openharmony-r2 --rid openharmony-arm64 --out /tmp/ohos-runtime-feed
./eng/ohos/build-openharmony.sh --runtime-feed /tmp/ohos-runtime-feed --runtime-version 11.0.1
sh ../ohos-workload/test/hello-web/run-device.sh --mode jit --device <hdc-target>   # Kestrel HAP device test
gh workflow run ohos-aspnetcore-build.yml --repo springmin/aspnetcore-ohos
```

## NOTES

- No root `build.sh` exists — `eng/build.sh` is the canonical entry (Windows: `eng/build.cmd`/`eng/build.ps1`).
- Upstream CI is Azure DevOps (`.azure/pipelines/ci.yml`, `ci-public.yml` for forks). Fork gates: `ohos-signalr-verify.yml` (host Linux), `ohos-aspnetcore-build.yml` (self-hosted OpenHarmony), `ohos-aspnetcore-device.yml` (Kestrel HAP on a device). The proven full-stack build remains `sdk-ohos/eng/ohos-install/build/build-ohos-all.sh`.
- Local dev downloads preview .NET runtime from internal feed (CI uses `dotnetbuilds-internal` token); public mirror = `ci-public.yml`.
- Existing upstream AGENTS.md files (do not overwrite): `eng/common/AGENTS.md`, `src/Components/AGENTS.md`, `src/Components/Testing/AGENTS.md`.
- Native C++ tests (googletest submodule) exist only for Windows IIS ANCM. Kestrel is fully managed; there is no native Kestrel transport to port. HTTP/3 needs `libmsquic`; the runtime pack does not ship it, but the `msquic-ohos` build (static OpenSSL) is staged into a HAP with `-p:MsQuicLibrary=...`.
