# OpenHarmony ASP.NET Core port — completion status and runbook

**Date:** 2026-12-07
**Updated:** 2026-12-23 (JIT app-internal `createdump` revalidated on the current API 26 image
by CI device run `51343797080`; follow-up CI probe run `51351989683` recorded host CLI crash-time
minidump and diagnostics-IPC/EventPipe failures, and run `51355806403` passed the AOT negative
control (AOT HAP contains no `createdump`/`libcoreclr`/`libmscordaccore`; `DiagClient` reported
`createdump missing` without crash); 11.0.2
still waits official packs expected 2027-01-12; 12.0 dev chain is green but official 12.0
assets/R2R/sign/publish and final device gates are still pending)
**Branch audited:** `feature/openharmony` @ `c59101770f` (upstream main merge, 2026-11-19)
**Product line:** `release/ohos-11.0.1` @ `8fe9879866` (ASP.NET Core 11.0.1 servicing)
**Scope:** what is already done, what remains, and the reproducible build/test/release steps.

This document is the current status record. The older
`2026-08-18-ohos-cross-compile.md` is a historical `linux-ohos` cross-compile log;
its build flags and RID names are superseded by this document.

> **2026-12-22 status snapshot:** Active `feature/openharmony` has removed the repo-side
> `NativeAotSupported=false` override and the vendored Arcade OpenHarmony deny entry, with
> `ohos-nativeaot-gate-guard.yml` passing (`50503861599`). ICU loader + workload ICU asset
> staging/TZDIR support replaced the old invariant-only path; HTTP/3 works on device with
> app-local `msquic-ohos` `libmsquic` (runtime pack still does not ship it). 12.0 dev
> `aspnetcore-runtime` shared framework, bundled tools AOT, NativeAOT test app and
> PackageConsumer (117 tests) passed via the standard product pipeline
> (`sdk-ohos` run `50494228448` SUCCESS; refreshed r8/1.0.22 standard full build run
> `50960686167` SUCCESS with SDK tarball SHA-256
> `ce5187c5a856c575c7cba46e80596113b33d584c6d38057a3001f3ba03e370b6`, 4,650 entries, OpenSSL
> 3.5.10 shared crypto shim); official 12.0 runtime/SDK/workload assets, shipping
> R2R/sign/publish, final 12.0 `hello-web` JIT+AOT/SignalR gates, and docs/checklist sync remain
> open. JIT app-internal `createdump -f` was revalidated on the current API 26 image by CI device
> run `51343797080` (2,049,306,624-byte minidump, `Dump successfully written`, `DUMP` header);
> follow-up CI runs `51351989683` and `51355806403` confirmed the boundaries (host CLI
> crash-time minidump `Permission denied` on `/proc/<pid>/mem`, external attach/EventPipe
> `ServerNotAvailableException`, AOT negative control passed: AOT HAP contains no
> `createdump`/`libcoreclr`/`libmscordaccore` and `DiagClient` reported `createdump missing`
> without crash). External attach/SOS/ptrace, HAP crash-time minidump and
> EventPipe remain unsupported/unverified, and AOT cannot dump.

## 1. Bottom line

The OpenHarmony source adaptation is complete and upstreamed:

- dotnet/aspnetcore PR **#69952** ("Add the openharmony RIDs and skip repo-side
  NativeAOT for openharmony") merged on **2026-11-09** (merge commit
  `016ec3b71ff386c555591ea94e131595141d49c7`).
- The fork no longer carries OpenHarmony-only product code. The remaining
  fork commits on the 11.0 line are release plumbing and the SignalR
  security backports; `feature/openharmony` is now a 12.0-alpha upstream-sync
  branch.

The released 11.0.1 runtime pack is good:

- `Microsoft.AspNetCore.App.Runtime.openharmony-arm64` **11.0.1** is built from
  `release/ohos-11.0.1` (`Microsoft.AspNetCore.App.versions.txt` records
  `8fe9879866350bd17621293bd8cdba30407a61b4`).
- The shipped pack is **ReadyToRun** (`RTR\0` header present in
  `Microsoft.AspNetCore.Mvc.Core.dll`), even though the repo build itself sets
  `PublishReadyToRun=false`; the R2R pass is applied by the full-build script.
- GitHub release `v11.0.1-ohos` (historical; the 11.0.2+ convention is
  `v<version>-openharmony`) has the runtime tarball, the runtime nupkg,
  symbols and `SHA256SUMS`.
- Workload manifest 1.0.6 (`ohos-workload/manifests/11.0.100`) references the
  11.0.1 ASP.NET Core runtime pack.

What remains is **verification, servicing, the next version line, and build
automation**, not another product source port.

## 2. Evidence

| Area | Evidence |
|---|---|
| RID lists | `Directory.Build.props:189` (`openharmony-x64;openharmony-arm64`), `src/Tools/Directory.Build.props:5`, `Directory.Packages.props:129,153` |
| NativeAOT gate | `Directory.Build.props:103-111` (`NativeAotSupported=false` for OpenHarmony targets) |
| E2E AOT guards | `src/Components/Testing/testassets/NativeAotTestApp/NativeAotTestApp.csproj`, `.../PackageConsumer/App/PackageConsumer.App.csproj` |
| Upstream PR | dotnet/aspnetcore #69952, merged 2026-11-09 |
| 11.0.1 pack | `~/.dotnet/packs/Microsoft.AspNetCore.App.Runtime.openharmony-arm64/11.0.1`; `Microsoft.AspNetCore.App.versions.txt`; R2R marker |
| Release assets | `springmin/aspnetcore-ohos` release `v11.0.1-ohos` (historical; 11.0.2+ uses `-openharmony`) with the tarball, nupkg, symbols and `SHA256SUMS` |
| Workload | `ohos-workload/manifests/11.0.100/microsoft.net.sdk.openharmony/WorkloadManifest.json` version `1.0.6` |
| Full build | `sdk-ohos/.github/workflows/ohos-full-build.yml`; `sdk-ohos/eng/ohos-install/build/build-ohos-all.sh` stage 3; R2R overlay at lines ~1817-1863 |
| Host smoke | `ohos-workload/test/hello-web` published as a HAP (`net11.0-openharmony26.0`, ASP.NET Core 11.0.1); direct Kestrel run returns `HTTP/1.1 200 OK`, MVC `/api/ping` and WebSocket `/ws` echo |
| Device JIT | 2026-12-08, HAD-W32, bundle `demo.example.com`, Huawei auto-signing: `/`, `/health`, `/api/ping`, `/razor` Razor view, `/blazor/render` component, `/hub` SignalR WebSocket invocation, `/blazor` negotiate, `/ws`, h2c `:5081`, HTTPS+HTTP/2+HTTP/3 `:5443`, and `quic:true`/`http3:true` all pass (HTTP/3 via `curl --http3-only` → `http_version=3`) |
| Device AOT | 2026-12-08, same device: minimal API `/`, `/health`, `/ws`, h2c `:5081`, HTTPS+HTTP/2+HTTP/3 `:5443`, `quic:true`/`http3:true`; app links static OpenSSL and `readelf -d` lists only `libc.so` |
| createdump | 2026-12-08 and revalidated 2026-12-23 CI device run `51343797080` (HAD-W32, current API 26, bundle `demo.example.com`, `mode=jit`, `dump=true`): `createdump` wrote a 2,049,306,624-byte minidump (`Dump successfully written`, `DUMP` header, exit=0) streamed over DiagClient; workflow ended `hello-web jit device round PASS`. Scoped to app-internal JIT; AOT is excluded (NativeAOT has no CoreCLR/DAC) and external attach/SOS/ptrace remains unsupported |
| SignalR security | `ohos-signalr-verify.yml`; CVE-2026-109481 / #70452 backport; identity-binding hardening `7f76fd3b4a` |

## 3. What remains

### P0 — product closure

1. **Device/HAP Kestrel end-to-end**
   - `ohos-workload/test/hello-web` now exists (Web SDK + HAP package +
     `network` permission + `/`, `/health`, `/diagnostics`).
   - It publishes a HAP successfully on the OpenHarmony host and uses the
     11.0.1 ASP.NET Core runtime pack.
   - Device installation passes on HAD-W32 with the DevEco/Huawei auto-signing
     profile (`SIGN_MODE=huawei SIGN_ARGS=$HOME/.ohos/config`, bundle
     `demo.example.com`). The earlier `fail to verify pkcs7 file` (9568257) was
     only the untrusted SDK test certificate; use `SIGN_MODE=huawei`,
     `SIGN_MODE=release` with AGC material, or a debug profile whose
     `device-ids` lists the device UDID.
   - The test runner is `test/hello-web/run-device.sh`; it fails closed on
     install/signature errors and leaves the device app uninstalled only with
     `--uninstall`.
   - 2026-12-08 device round: JIT and AOT both pass (see section 7).

2. **11.0.2 servicing**
   - Upstream `release/11.0` has moved past the fork's last merge
     (`ce27599a96` on `release/ohos-11.0.1`). Upstream tip at audit time:
     `917f53ed62` (2026-12-02), including #70884 (11.0.2 dependency flow),
     #70832, #70799, #70935.
   - Rehearsal `eng/ohos/rehearse-servicing.sh` (read-only `git merge-tree`)
     reports 7 conflicts (see `2026-12-07-ohos-11.0.2-servicing-rehearsal.md`).
   - Create `release/ohos-11.0.2`, resolve the version/test-asset conflicts,
     rebuild the pack + R2R overlay, re-sign, publish Release assets, update the
     workload `Microsoft.AspNetCore.App.Runtime.openharmony-arm64` version and
     `OpenHarmony.PlatformItems.targets` `DefaultRuntimeFrameworkVersion`, then
     run the SignalR gate.
   - Note: the 11.0.1 KFR pin only applies to `net11.0-openharmony` (HAP)
     projects. A plain `net11.0` project with `-r openharmony-arm64` currently
     resolves ASP.NET Core 11.0.0 (`hello-web.deps.json` evidence). If servicing
     must cover non-HAP server publishes, add a RID-based KFR update or require
     the platform TFM.
   - **2026-12-08 build status:** source preparation is complete, but the
     public release is intentionally waiting for upstream's official 11.0.2
     release (upstream `release/11.0` is at `PatchVersion=2`/`servicing`, while
     the published .NET release metadata is still 11.0.0 and there is no
     `v11.0.2` tag).
     - `runtime-ohos` `release/ohos-11.0.2` merged upstream runtime
       `release/11.0` tip `b959b66e4f5` in `7515360be92`; the OpenHarmony
       handle-inheritance fallback, HttpListener chunk-size validation and
       TypeMap serialized-name support were kept on top of the upstream
       refactors.
     - `aspnetcore-ohos` `release/ohos-11.0.2` was refreshed to upstream tip
       `0425189860` in `2118847042` (the earlier merge was `4ad99dc216`).
     - A validation runtime build was attempted on the OHOS host with
       `OHOS_FRAMEWORK_R2R=0`. It cannot run there: the bootstrap host runtime
       pack download/verification failed, and the fallback host subset was
       rejected by Arcade with `Unsupported OS harmonyos detected!`. The full
       runtime/aspnetcore build requires a **Linux x64 runner** (the same host
       assumption as the CI gate); the OHOS device can only build the test apps
       and the native static OpenSSL archive. The source branches are ready for
       that runner.
     - GitHub-hosted `ubuntu-24.04` is the intended build host. The
       `sdk-ohos/.github/workflows/ohos-full-build.yml` workflow dispatches
       `runtime_ref=release/ohos-11.0.2`,
       `aspnetcore_ref=release/ohos-11.0.2`,
       `sdk_ref=prep/11.0.2`, `skip_sdk=true`, `upload_release=false`
       (355-minute timeout, ~58-minute warm/full stage cache). It checks out the
       forks via `github.repository_owner`, so all three branches must be
       pushed to the fork first.
     - The runtime branch also needs the literal
       `<ProductVersion>11.0.2</ProductVersion>` for the workflow preflight
       (commit `b8fcf6bace5`); the SDK branch carries the 11.0.2
       `versions.env` pins (commit `ad251de1db`).
     - GitHub build attempts on 2026-12-08:
       - run `47968972430` failed in `ensure_bootstrap_ref_pack` because the
         fallback warning called an undefined `warn_echo`; fixed in
         `bdbe961ea3`.
       - run `47970915422` passed that path and reached the CoreLib ILLink
         step: `ILLink.Tasks` was built with a runtimeconfig requesting
         `Microsoft.NETCore.App 11.0.2`, but the runner/bootstrap SDK only
         provides 11.0.0, so `dotnet` exited 150 (`MSB6006` in
         `runtime/eng/illink.targets`). The `Microsoft.NETCore.App.Ref 11.0.2`
         pack is also not on the public dnceng feed yet.
       - This is the expected pre-release tooling gap, not a source merge or
         workflow bug. Re-run the same dispatch after the official 11.0.2
         release publishes the matching SDK/runtime/Ref/ILLink packages and
         update `BOOTSTRAP_SDK_VERSION`/`BOOTSTRAP_RUNTIME_VERSION`/host-pack
         pins in `versions.env` at that point.
     - Pre-release validation done on 2026-12-08:
       - MAUI 11.0.10 docs commit `74312df229` pushed to
         `springmin/maui-ohos` `slice/11.0.10`.
       - `ohos-signalr-verify` run `47973251471` on `release/ohos-11.0.2`:
         the SignalR C# build/tests and the Blazor auth test assets pass. The
         TypeScript job fails in CI setup (Node 20 is below the merged
         dependency's Node 22 floor, and npm returns E401); that is a CI
         environment issue, not an 11.0.2 source failure.
       - The workload bundle path was dry-run locally with the published
         11.0.1 nupkgs: `prepare-servicing-packs.sh` copied the Sdk pack
         1.0.3 -> 1.0.4, applied the idempotent version patch, used the local
         nupkg overrides, and produced
         `dist/openharmony-workload-1.0.7.tar.gz` (51 MB, sha256
         `4f5215b0e22822c950a83a0006a5662337ccfeeafc8a31a258bcacb408239165`).
         This is an 11.0.1 test bundle, not an 11.0.2 release artifact; it
         proves the 1.0.7/1.0.4 packaging path.
       - The MAUI 11.0.10 docs and the four 11.0.2 branches are now on the
         fork; the GitHub token has `repo` + `workflow` and can dispatch and
         monitor builds.
     - Pre-release operations added on 2026-12-08:
       - `sdk-ohos/.github/workflows/dotnet-11.0.2-watch.yml` +
         `eng/ohos-install/check-dotnet-11.0.2.sh` on the default
         `feature/openharmony` branch: a weekly/manual poll of the official
         release metadata and `v11.0.2` tags. A hit exits 10, so the scheduled
         workflow fails and GitHub sends the notification.
       - `ohos-full-build` gained a
         `Preflight: build tooling runtime for the requested patch` step. Run
         `47973954073` now fails in about three minutes with the explicit
         `Microsoft.NETCore.App 11.0.2 is not installed` message instead of a
         later `illink.targets` MSB6006/exit 150. The Bootstrap step also
         aliases the existing `VERSION_BAND` runtime to `RT_VERSION` in the
         repo and system SDKs for pre-release validation; the system alias did
         not register in this run, so the preflight correctly stopped it. The
         official 11.0.2 runtime supersedes the alias.
       - `runtime-ohos/.github/workflows/ohos-runtime-targeted-tests.yml`
         runs the `System.Net.HttpListener` tests (chunk-size whitespace and
         overflow validation) on the `release/ohos-11.0.2` source on a Linux
         runner: run `47974394050`. `hello-web` now exposes `/exec`
         (`Process.Start`) and its JIT + AOT device rounds return
         `exec-ok|0`, covering the OpenHarmony `pal_process.c`
         `RestrictHandleInheritance` fallback.
       - `sdk-ohos/eng/ohos-install/release-11.0.2.sh` is the post-release
         helper: `--apply` updates the bootstrap SDK/runtime pins (with a
         backup), `--dispatch` triggers `ohos-full-build` with the full or
         `--validation` shape, and `--verify` checks the
         `v11.0.2-openharmony` runtime/aspnetcore assets. The script prints the
         workload-bundle inputs and the remaining host/ref SHA pins; it never
         commits or pushes.
       - Tag convention: `ohos-full-build` publishes
         `v$RT_VERSION-openharmony` to both runtime-ohos and aspnetcore-ohos, and
         `prepare-servicing-packs.sh` downloads from exactly
         `v11.0.2-openharmony`. The historical 11.0.1 runtime tag
         `v11.0.1-openharmony-r2` must not be copied for 11.0.2.
       - The workload bundle dry-run (published 11.0.1 nupkgs) produced
         `openharmony-workload-1.0.7.tar.gz` (51 MB, sha256
         `4f5215b0...`); it is a packaging-path test, not an 11.0.2 release
         artifact.
     - Workload bundle release checklist:
       `ohos-workload/docs/plans/2026-12-08-ohos-workload-11.0.2-release.md`
       (bundle 1.0.7, Sdk pack 1.0.4, runtime/aspnetcore 11.0.2).
     - `ohos-workload` branch `prep/11.0.2` (`1c5afe5`) has manifest 1.0.7 and
       the 11.0.2 runtime pins prepared; it must not be published until the
       runtime and ASP.NET Core packs exist.

3. **12.0 line decision**
   - Historical 2026-12-07 state: `feature/openharmony` was 12.0.0-alpha;
     `release/ohos-11.0.1` was the product line and no 12.0 runtime/SDK/workload
     existed yet.
   - **2026-12-22 update:** 12.0 dev/prerelease runtime feed, SDK standard product
     build, workload 12.0.100 packs (`12.0.0-dev`) and 12.0 aspnetcore shared
     framework/bundled tools/PackageConsumer E2E now exist and pass. The shipped
     product line is still 11.0.x until official 12.0 assets are published and the
     SDK/workload pin flips; official 12.0 R2R overlay/ELF signing/publication and
     final 12.0 device gates (`hello-web` JIT+AOT, SignalR) remain pending. Do not
     treat dev/prerelease feed artifacts as GA or mix 11.0/12.0 packs.

### P1 — reproducibility and tests

4. **Repo-local OHOS build/test gate**
   - `eng/ohos/build-openharmony.sh` reproduces the full-build stage-3 recipe
     and can be run locally or from CI. It requires a bootstrap SDK and a
     runtime feed; `eng/ohos/prepare-runtime-feed.sh` downloads the runtime
     release assets and verifies `RUNTIME-SHA256SUMS`.
   - `.github/workflows/ohos-aspnetcore-build.yml` is a `workflow_dispatch`
     gate. It runs the script on a Linux runner with the pinned SDK and uploads
     the shipping nupkg/tarball. Arcade's `eng/common/tools.sh` rejects the
     OpenHarmony host (`Unsupported OS harmonyos detected!`), so the build and
     the device test are separate gates. It is intentionally not path-triggered
     on every PR until the runtime feed/bootstrap are fully hosted.
   - The proven end-to-end build remains
     `sdk-ohos/eng/ohos-install/build/build-ohos-all.sh --stage-only 3`.

5. **Build inputs / feed**
   - A clean aspnetcore checkout has no OpenHarmony runtime packs in its
     configured feeds (`NuGet.config` only has dnceng/nuget.org). The full build
     stages a local feed.
   - Use `eng/ohos/prepare-runtime-feed.sh` to create the feed from
     `springmin/runtime-ohos` release assets and pass
     `-p:RestoreAdditionalProjectSources=<feed>` plus the SDK RID graph path.
   - R2R is a post-build overlay in `build-ohos-all.sh` because the repo build
     uses `PublishReadyToRun=false`. Keep that step documented; moving it into
     the repo is optional future work.

6. **Test matrix**
   - Current OpenHarmony gates:

     | Area | Gate | Status |
     |---|---|---|
     | Kestrel HTTP/1.1 + MVC + WebSocket | `hello-web` HAP `/`, `/health`, `/api/ping`, `/ws` | all pass on device (JIT + AOT) |
     | ASP.NET Core runtime pack | `hello-web` binds the 11.0.1 pack via `net11.0-openharmony` | publish + device verified |
     | SignalR auth-refresh | `ohos-signalr-verify` (host Linux) | green |
     | SignalR WebSocket on device | `hello-web` `/hub` JSON negotiate + invocation | green (JIT) |
     | MVC/Razor on device | `hello-web` `/razor` view | green (JIT) |
     | Blazor Server on device | `hello-web` `/blazor` negotiate + `/blazor/render` component | green (JIT) |
     | Auth/DataProtection on device | `hello-web` `/login` + `/secure` + `/dp/protect`; unprotect after restart | green (JIT) |
     | R2R shared framework | full-build crossgen2 overlay | shipped pack has RTR header |
     | MAUI/Blazor device | `device-round.sh` suite | existing coverage; does not start Kestrel |
     | HTTP/2 (h2c) | `hello-web` second listener `:5081` | green (JIT + AOT, curl `--http2-prior-knowledge`) |
     | HTTPS/TLS + HTTP/2 (ALPN) | `hello-web` self-signed listener `:5443` | green (JIT + AOT, curl `-k --http2`) |
     | HTTP/3 | `hello-web` HTTPS `:5443`, `curl --http3-only`, OHOS `libmsquic` | green (JIT + AOT, `http_version=3`) |
     | NativeAOT ASP.NET Core | `hello-web --mode aot` + static OpenSSL | green on device |

   - Start with `hello-web` on the device, then add a minimal MVC/Razor app,
     SignalR WebSocket/SSE, and a Blazor Server smoke. Do not use the MAUI/Blazor
     device suite as the only evidence for a web-server release.

7. **NativeAOT**
   - **2026-12-22:** active `feature/openharmony` has removed the repo-side
     `NativeAotSupported=false` override and the vendored Arcade OpenHarmony deny
     entry; `NativeAotSupported=true` for OpenHarmony and the gate-guard workflow
     passes. Frozen `release/ohos-11.0.2` still keeps the old override and waits
     for the 11.0.2 backport after official packs (expected 2027-01-12). User
     `PublishAot` uses the runtime ILCompiler pack.
   - `hello-web` has an AOT publish mode (`run-device.sh --mode aot`) and
     accepts `AOT_PACKS_FEED`. Fetch the packs first:
     `sh sdk-ohos/eng/ohos-install/fetch-nativeaot-packs.sh /tmp/ohos-aot-feed`
     then `AOT_PACKS_FEED=/tmp/ohos-aot-feed sh run-device.sh --mode aot ...`.
   - The AOT HAP passes on device with a **static OpenSSL** link: build the
     direct crypto archive with
     `runtime-ohos/scripts/build-ohos-aot-static-openssl.sh`, then pass
     `AOT_STATIC_OPENSSL_DIR=<out-dir>` to `run-device.sh`. Without it the
     pack's crypto shim tries to `dlopen("libssl.so.3")` (absent on OpenHarmony)
     and the WebSocket/SHA1 handshake aborts the process.

8. **HTTP/3 / QUIC**
   - `msquic-ohos` builds MsQuic 2.6.4 with static OpenSSL for OpenHarmony
     arm64 (`dist/libmsquic.so.2.6.4`, `NEEDED` = `libc.so`). `hello-web`
     stages it with `-p:MsQuicLibrary=<path>`, and `/diagnostics` reports
     `"quic":true`/`"http3":true` on device.
   - 2026-12-08 device gate: Kestrel listens with
     `Http1AndHttp2AndHttp3` on the self-signed HTTPS port, and
     `curl --http3-only https://127.0.0.1:5443/health` returns `ok` with
     `http_version=3` in both JIT and AOT HAPs. This is an actual QUIC
     request, not only the `QuicListener.IsSupported` probe.
   - The runtime pack still does not ship `libmsquic`, so apps that need
     HTTP/3 must carry it; otherwise HTTP/1.1 + HTTP/2 remain the defaults.

9. **ICU / globalization**
   - **2026-12-22:** runtime ICU loader (`#139493`) + workload ICU asset staging
     (API 11–22 -> ICU 72.1 / `OpenHarmony-v6.0.0.1-Release`; API >=23 -> ICU 74.2 /
     `OpenHarmony-v6.1-Release`) + TZDIR bundle (`OpenHarmonyTzDataDir` -> `tzdata.zip` ->
     `filesDir/tzdata` + `TZDIR`) are implemented and validated on API26 real device and
     API20/23/26 containers (API22 ICU 72.1 `cultures=819` also passed). The old
     invariant-only fallback is historical; `DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1`
     remains an explicit opt-out and the missing-ICU fallback.
   - `hello-web` examples that set `InvariantGlobalization=true` intentionally opt out;
     localized web apps use the workload ICU assets/wrapper. SDK CLI `dotnet-ohos` wrapper
     selects the API band's ICU data automatically.

### P2 — scope and cleanup

10. **x64 / arm**
    - `openharmony-x64` is in the RID lists, but only arm64 packs are shipped
      and tested. `openharmony-arm` (32-bit) is intentionally out (PR #69952).
    - If emulator/2in1 x64 is a target, build/test/publish an x64 pack; otherwise
      document arm64-only. `build-openharmony.sh --arch x64` is available for a
      future run.

11. **Docs**
    - **2026-12-22:** `AGENTS.md` and `docs/ohos-runtime-pack.md` updated to current
      status (native AOT gate removed, ICU/TZDIR, HTTP/3 via app-local `libmsquic`, 11.0.2/12.0
      state); `2026-08-18-ohos-cross-compile.md` marked historical/superseded. Keep the workload
      packaging comments in sync when the workload pack versions move.

12. **Performance / distribution**
    - R2R overlay has no ASP.NET Core PGO mibc (the full-build script says "no
      PGO mibc"); acceptable for now, optional future tuning.
    - Distribution is GitHub Release + workload feed; document how to consume
      `Microsoft.AspNetCore.App.Runtime.openharmony-arm64` outside the workload.

## 4. Build/test runbook

```bash
# 0. prerequisites: an OpenHarmony SDK (global.json band), runtime feed,
#    and the full-build toolchain for the shipping R2R/signing steps.

# 1. runtime feed from the runtime release (verifies RUNTIME-SHA256SUMS)
eng/ohos/prepare-runtime-feed.sh \
  --release-tag v11.0.2-openharmony \
  --rid openharmony-arm64 \
  --out /tmp/ohos-runtime-feed

# 2. build the ASP.NET Core shared framework (no R2R; the release full build
#    applies the crossgen2 overlay and signs). --dry-run validates paths first.
eng/ohos/build-openharmony.sh --dry-run
eng/ohos/build-openharmony.sh \
  --arch arm64 \
  --runtime-feed /tmp/ohos-runtime-feed \
  --runtime-version 11.0.2

# 3. app/device smoke (11.0.1 runtime pack from the workload)
cd ../ohos-workload/test/hello-web
sh run-device.sh --mode jit --device <hdc-target>          # SIGN_MODE=device
SIGN_MODE=huawei sh run-device.sh --mode jit --device <hdc-target>
SIGN_MODE=release sh run-device.sh --mode jit --device <hdc-target>

# 4. SignalR security gate
gh workflow run ohos-signalr-verify.yml --repo springmin/aspnetcore-ohos

# 5. shipping release (existing proven path)
sh ../sdk-ohos/eng/ohos-install/build/build-ohos-all.sh --stage-only 3
```

## 5. Exit criteria for the port

- [x] `hello-web` HAP passes on a device for JIT and AOT with a trusted profile.
- [ ] 11.0.2 (or current servicing) release assets + workload pin updated.
      Blocked on official 11.0.2 packs (expected 2027-01-12); frozen branch untouched.
- [ ] `ohos-aspnetcore-build.yml` produces a pack on a runner with the toolchain.
      Downstream standard build/package evidence exists (`sdk-ohos` run `50494228448` and
      aspnetcore downstream runs), but no successful run of this manual workflow itself was
      recorded as of 2026-12-22 — dispatch on a Linux runner before claiming closure.
- [x] At least Kestrel + one MVC app + SignalR WebSocket run on device; Razor
      views and a Blazor Server component/negotiate smoke also pass.
- [x] HTTP/3 and ICU decisions recorded in user-facing docs.
- [x] Auth/DataProtection device gate: cookie login/authorization and a
      DataProtection key round-trip that survives an app restart.
- [x] `AGENTS.md`, packaging docs, and the old cross-compile plan point to this
      document.

## 6. Device Kestrel root cause and fix (2026-12-07)

The device test was blocked by a CoreCLR startup failure, not by Kestrel or the HAP host:

```text
GC: Reserving 274877906944 bytes (256 GiB) for the regions range failed, do you have a
virtual memory limit set on this process?
GC heap initialization failed with error 0x8007000E
Failed to create CoreCLR, HRESULT: 0x8007000E
```

- The `Microsoft.NET.Sdk.Web` default is `ServerGarbageCollection=true`; server GC reserves
  256 GiB of virtual address space before CoreCLR starts. The HAP app sandbox has an
  address-space limit, so the runtime never reaches managed code.
- The failure is visible in `filesDir/dotnet-status.txt`; the ArkTS shell can read and report it
  even when managed threads never start.
- Fix in the app project:

```xml
<ServerGarbageCollection>false</ServerGarbageCollection>
<ConcurrentGarbageCollection>false</ConcurrentGarbageCollection>
```

  The Web SDK sets its default after the OpenHarmony workload's early property, so the app-level
  override is required. The workload `Sdk.targets` carries the same default for non-Web apps;
  the Web SDK still needs the project override.

Validated on HAD-W32 after the fix:

- signed HAP installs and starts;
- `GET /health` -> `ok`;
- `GET /diagnostics` -> `"rid":"openharmony-arm64"`, `"quic":true`, `"http3":true`
  (with the OHOS-built libmsquic);
- the ArkTS shell reports `continuous-task:started` and the managed DiagClient connects;
- the earlier `fail to verify pkcs7 file` is gone with the DevEco auto-signing material.

The repeated `address already in use` failure was **not** a leaked app thread. The build host and
the device are the same machine in this setup, and `hdc fport tcp:5080 tcp:5080` binds the host's
`127.0.0.1:5080` before Kestrel starts, so the app's own loopback listener fails with
`EADDRINUSE`. `run-device.sh` now detects a `127.0.0.1`/`localhost`/`::1` hdc target and skips
`fport` (the app listens on the host loopback directly); remote targets keep the fport path.
The pre-install uninstall remains as a clean-state measure, not as the socket fix.

## 7. Device closure (2026-12-08)

### JIT and AOT

Both HAP variants pass on HAD-W32 with the DevEco/Huawei profile:

| Case | JIT | AOT |
|---|---|---|
| `/` = `Hello Web!`, `/health` = `ok` | pass | pass |
| `/api/ping` = `pong` | pass | intentionally absent (MVC disabled) |
| `/razor` Razor view | pass | absent |
| `/blazor/render` component through `HtmlRenderer` | pass | absent |
| `/hub` SignalR JSON negotiate + `Echo` invocation | pass | absent |
| `/blazor` Blazor Server negotiate | pass | absent |
| `/login`, `/secure` cookie auth | pass | absent |
| `/dp/protect` → restart → `/dp/unprotect` | pass | absent |
| `/ws` WebSocket echo | pass | pass |
| `/health` over h2c `:5081` | pass | pass |
| `/health` over HTTPS+HTTP/2 `:5443` | pass | pass |
| `/health` over HTTP/3 `:5443` | pass | pass |
| `/diagnostics` `quic:true` / `http3:true` | pass (libmsquic) | pass (libmsquic) |

The AOT variant is the minimal-API build. It is packaged as
`libhello-web.so` + `openharmony_app_main` (`AotEntryPoint.cs`), and the JIT-only
controllers, hub, views and components are removed from the AOT item graph.

### AOT static OpenSSL (WebSocket/SHA1)

The first AOT WebSocket probe aborted the process (`SIGABRT`, `.NET TP Worker`).
`createdump`/hilog showed the crypto shim probing `libssl.so.3`/`libcrypto.so.3`; OpenHarmony
has no system OpenSSL. The Kestrel WebSocket handshake computes SHA-1, so the shim's failed
`dlopen` became an unhandled thread-pool exception.

Fix:

1. `runtime-ohos/scripts/build-ohos-aot-static-openssl.sh` builds the direct crypto archive
   (no `opensslshim.c.o`) against the OHOS OpenSSL 3.5.10 static archives; its output directory
   contains `libSystem.Security.Cryptography.Native.OpenSsl.a`, `libssl.a`, `libcrypto.a`.
2. `run-device.sh` passes `-p:OpenHarmonyStaticOpenSsl=true` and
   `-p:OpenHarmonyStaticOpenSslDir=...` when `AOT_STATIC_OPENSSL_DIR` is set.
3. The SDK `_OpenHarmonyPrepareStaticOpenSsl` target replaces the pack shim archive, adds the
   direct archive to `NativeLibrary` (a `LinkNative` input), and deletes the previous app binary
   so an incremental publish cannot keep a shim-linked `.so`. A marker makes turning the switch
   back off relink the shim variant as well.

`readelf -d libhello-web.so` lists only `libc.so`; `ar t` on the direct archive has no
`opensslshim.c.o`; the WebSocket echo passes after the static link.

### createdump

`createdump` dumps its **parent** process and accepts no target PID; the correct invocation is
`createdump -f <path>`. On device it wrote a 2,044,538,880-byte minidump with heap in 8.1 s and
reported `Dump successfully written`. `run-device.sh --mode jit --dump` starts the host listener
on port 5090 before the app, the app's `DiagClient` streams status + dump, and the gate verifies
the received file. AOT is rejected: NativeAOT has no CoreCLR/DAC and its HAP does not stage
`createdump`. The `DiagClient` JSON is hand-written (the trimmed AOT build has no reflection
serializer) and resolves `appDir` from `OHOS_HOST_APP_CONTEXT` because AOT's
`AppContext.BaseDirectory` is `/system/bin`.

Revalidated on the current API 26 image by CI device workflow run `51343797080` on 2026-12-23:
with `mode=jit`, `dump=true`, `device=127.0.0.1:44041`, and bundle `demo.example.com`, the
workflow passed Kestrel health/HTTP/3/MVC/Razor/Blazor/SignalR checks, then `createdump`
reported `Dump successfully written` and produced 2,049,306,624 bytes with a `DUMP` header;
the downloaded minidump matched the declared length (`2049306624 of 2049306624`) and the run
finished `hello-web jit device round PASS`. This verifies the scoped app-internal JIT path; it
does not enable external attach/SOS/ptrace, crash-time minidumps, or AOT dumps.

Follow-up CI probe run `51351989683` on 2026-12-23 (`probe_diagnostics=true`) and run
`51355806403` (`mode=aot`, `diag_status=true`) recorded the remaining boundaries:
- Host CLI crash-time minidump (`DOTNET_DbgEnableMiniDump=1`, type 4): `Environment.FailFast`
  and SIGSEGV both failed in `createdump` with `open(/proc/<pid>/mem) FAILED Permission denied
  (13)` and produced no dump. HAP-sandbox crash-time dump remains unverified because `aa start`
  cannot inject environment variables.
- External attach and EventPipe via `Microsoft.Diagnostics.NETCore.Client` failed with
  `ServerNotAvailableException` (no reachable `dotnet-diagnostic-*` diagnostics IPC socket)
  with both a custom writable `TMPDIR` and default `/tmp`; `dotnet-dump`/`dotnet-stack`/
  `dotnet-sos` are not installed on the host.
- AOT negative control (run `51355806403`): **PASS.** The fresh AOT HAP payload contains `libs/arm64-v8a/libhello-web.so` (plus host/`libmsquic`/`libc++_shared` and payload metadata) and no `createdump`/`libcoreclr`/`libmscordaccore`; it was built invariant (`-p:InvariantGlobalization=true`) to isolate the negative control from the 11.0.1 runner workload's ICU setup. With `--diag-status`, health/HTTP3/WebSocket checks passed, `DiagClient` reported `{"type":"dump","status":"createdump missing","exists":false}`, and the device round ended `AOT negative control: createdump unavailable without crash` / `hello-web aot device round PASS`.
- External glibc runner procedure (`docs/ohos-glibc-runner-setup.md`) remains the documented
  fallback for attach/dump workflows.

### Remaining work

- **2026-12-22 updated list (supersedes the 2026-12-08 list above):**
  - 11.0.2 servicing + workload pin, blocked on official 11.0.2 packs (expected 2027-01-12);
  - official 12.0 runtime/SDK/workload assets, shipping R2R overlay/ELF signing/publication,
    final 12.0 `hello-web` JIT+AOT and SignalR device gates, and the 12.0 platform TFM/KFR
    decision/docs switch when 12.0 becomes the product line;
  - `ohos-aspnetcore-build.yml` manual workflow run evidence (downstream standard pipeline is
    green, workflow itself has no recorded successful run);
  - createdump reconciliation is complete for the scoped JIT app-internal path (2026-12-23 CI
    run `51343797080`); host CLI probes (run `51351989683`) recorded crash-time minidump
    permission failure and diagnostics-IPC/EventPipe `ServerNotAvailableException`, with AOT
    negative control passed in run `51355806403` (AOT HAP contains no `createdump`/`libcoreclr`/`libmscordaccore`; `DiagClient` reported `createdump missing` without crash); external attach/SOS/ptrace, HAP crash-time minidump and
    EventPipe remain unsupported/unverified per the runtime diagnostics support matrix;
  - optional x64 pack, HTTP/3 runtime-pack distribution decision (currently app-local
    `libmsquic`), optional ASP.NET Core PGO mibc.
  - Auth/DataProtection device coverage was completed in the 2026-12-08 round per the status
    table above; not remaining.
