# Voxl for macOS

Voxl is a Swift menu bar app with a WebKit viewer and a bundled Rust screen-sharing host. It targets Apple silicon on macOS 14 or newer.

## Build and test

Run commands from the repository root with Xcode Command Line Tools installed.

- `make test` compiles and runs each `Tests/*Tests.swift` as a separate executable. Follow the existing `@main` and `assert` pattern. The tests compile only `MenuBarIcon.swift` from `Sources/App/`, so run `make build` to check other app code.
- For a full build, install dependencies with `brew install rust x264 opus pkgconf esbuild`. Run `make init` after cloning or changing the pinned submodule revision.
- `make build` builds and signs `Voxl.app`. `make run` also opens it. See `docs/development.md` for signing instructions to keep macOS permissions across rebuilds.

For helper login changes, run `make build` first, then:

```sh
X264_STATIC=1 OPUS_STATIC=1 cargo test --locked --release --lib login::tests \
  --manifest-path .build/voxl-src/Cargo.toml --target-dir .build/target
```

## Commit messages and releases

Use Conventional Commits: `type(scope): Short imperative summary`. Name the affected area, keep the subject within 72 characters and explain the change and its reason in the body after a blank line. For example:

```text
fix(keyboard): Preserve Shift in remote shortcuts

AppKit can report a lowercase key even with Shift held. Send the shifted
character so the remote Mac can distinguish Command-S from Command-Shift-S.
```

Release notes use the subjects of `feat`, `fix` and `perf` commits, without the prefix. Write them for users. Mark incompatible changes with `!` before the colon and a one-line `BREAKING CHANGE: ...` footer explaining how to upgrade. Use `build`, `ci`, `docs`, `refactor`, `style`, `test` or `chore` for internal work.

Run `python3 scripts/release-notes.py` to preview the notes for HEAD. Only stable `vMAJOR.MINOR.PATCH` tags publish releases. Use `make release:patch`, `make release:minor` or `make release:major` to push a tag from a clean, synced `main`. `scripts/version.py` finds the preceding stable tag on the first-parent history for the notes, or includes all changes for the first release. The build sets the app version from Git before signing. Do not bump versions in `Resources/Info.plist`.

## Changing the host

`HostHelper/voxl` is a pinned upstream submodule. Each build recreates `.build/voxl-src/` from the pinned commit, so edits in either directory won't reach the next build. Put upstream changes in `HostHelper/Patches/` and register new patches in `scripts/build.sh`. Edit the helper entry point in `HostHelper/host.rs`.

Keep `Sources/Hosting/Host.swift` and the helper in sync. The first stdin line is a JSON array containing the link token and password. Later lines carry client IDs to disconnect. EOF must stop sharing even if the app crashes. Keep secrets out of process arguments, environment variables and logs.

`Host.swift` parses helper output for startup, permission errors and `voxl-client` events. Check those strings when changing patches or updating the submodule.
