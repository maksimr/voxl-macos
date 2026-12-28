# Voxl for macOS

Voxl is a Swift menu bar app with a WebKit viewer and a bundled Rust screen-sharing host. It targets Apple silicon on macOS 14 or newer.

## Build and test

Run commands from the repository root with Xcode Command Line Tools installed.

- `make test` compiles and runs each `Tests/*Tests.swift` as a separate executable. Follow the existing `@main` and `assert` pattern. The tests compile only `MenuBarIcon.swift` from `Sources/App/`, so run `make build` to check other app code.
- For a full build, install dependencies with `brew install rust x264 opus pkgconf esbuild`. Run `make init` after cloning or changing the pinned submodule revision.
- `make build` builds and signs `Voxl.app`. `make run` also opens it. See `README.md` for signing instructions to keep macOS permissions across rebuilds.

For helper login changes, run `make build` first, then:

```sh
X264_STATIC=1 OPUS_STATIC=1 cargo test --locked --release --lib login::tests \
  --manifest-path .build/voxl-src/Cargo.toml --target-dir .build/target
```

## Changing the host

`HostHelper/voxl` is a pinned upstream submodule. Each build recreates `.build/voxl-src/` from the pinned commit, so edits in either directory won't reach the next build. Put upstream changes in `HostHelper/Patches/` and register new patches in `scripts/build.sh`. Edit the helper entry point in `HostHelper/host.rs`.

Keep `Sources/Hosting/Host.swift` and the helper in sync. The first stdin line is a JSON array containing the link token and password. Later lines carry client IDs to disconnect. EOF must stop sharing even if the app crashes. Keep secrets out of process arguments, environment variables and logs.

`Host.swift` parses helper output for startup, permission errors and `voxl-client` events. Check those strings when changing patches or updating the submodule.
