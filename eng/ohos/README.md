# OpenHarmony build helpers

These scripts make the OpenHarmony shared-framework build reproducible from
this repo. The shipping R2R overlay and ELF signing remain in
`sdk-ohos/eng/ohos-install/build/build-ohos-all.sh`; use the full build for a
release.

## 1. Prepare the runtime feed

```bash
eng/ohos/prepare-runtime-feed.sh \
  --release-tag v11.0.2-openharmony \
  --runtime-version 11.0.2 \
  --rid openharmony-arm64 \
  --out artifacts/ohos-runtime-feed
```

It downloads the runtime tarball, `Microsoft.NETCore.App.Ref/Runtime/Host`
packs and the product metadata from `springmin/runtime-ohos`, then verifies the
release `RUNTIME-SHA256SUMS`. On networks that cannot reach GitHub release
assets, the script prefixes `https://ghfast.top/` by default; set
`GITHUB_PROXY=` to use github.com directly or another mirror.

## 2. Build

```bash
eng/ohos/build-openharmony.sh \
  --runtime-feed artifacts/ohos-runtime-feed \
  --runtime-version 11.0.2 \
  --arch arm64
```

Prerequisites:

- a **Linux** build host. Arcade's `eng/common/tools.sh` rejects the
  OpenHarmony host (`Unsupported OS harmonyos detected!`); this is a managed
  cross-build, like `sdk-ohos/.../build-ohos-all.sh` on ubuntu.
- an SDK matching the checkout's `global.json` (the OpenHarmony bootstrap SDK
  from `sdk-ohos/eng/ohos-install/versions.env`), and
- the SDK portable RID graph containing `openharmony` (the script checks it).

The script pre-places the runtime tarball under
`artifacts/obj/aspnetcore-runtime/` to keep the build offline, passes the SDK
`PortableRuntimeIdentifierGraph.json` as a global property (so
`Sfx.Common.targets` cannot replace it with the NuGet graph), and builds
`src/Framework/App.Runtime/src/aspnetcore-runtime.proj` for
`openharmony-<arch>` with `PublishReadyToRun=false`. NativeAOT support follows the
vendored `NativeAotSupported.props` and the runtime feed packs. The output is under
`artifacts/packages/<config>/Shipping/`.

Use `--dry-run` to verify the SDK/feed/command resolution without building.

## 3. Test

The device E2E lives in the workload repo:

```bash
sh ../ohos-workload/test/hello-web/run-device.sh --mode jit --device <hdc-target>
```

It publishes, signs, installs and starts a Kestrel HAP, then checks `/health`,
`/diagnostics` and a WebSocket echo. Use `SIGN_MODE=huawei|release` when the
device does not trust the SDK test certificate; see the app README.

## 4. Release

For a shipping pack run the proven full-stack build:

```bash
sh ../sdk-ohos/eng/ohos-install/build/build-ohos-all.sh --stage-only 3
```

That stage applies the crossgen2 R2R overlay, signs the ELF payload, and stages
the pack into the feed used by the workload. Then update the workload manifest
and `OpenHarmony.PlatformItems.targets` pins, publish the GitHub release assets
with `SHA256SUMS`, and run `ohos-signalr-verify` plus the hello-web device test.

## CI

`.github/workflows/ohos-aspnetcore-build.yml` runs this build on a Linux
runner with the pinned SDK; `.github/workflows/ohos-aspnetcore-device.yml`
runs `hello-web` on the self-hosted OpenHarmony host. Both are manual because
they need the SDK/toolchain or a connected device. The full-stack gate remains
`sdk-ohos/ohos-full-build.yml`.
