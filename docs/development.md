# Development

## Build locally

With Xcode Command Line Tools installed:

```sh
brew install rust x264 opus pkgconf esbuild
make init
make run
```

Run `make init` after cloning and whenever the pinned [tembo/voxl](https://github.com/tembo/voxl) revision changes. It checks out the submodule at `HostHelper/voxl`.

`make run` builds, signs and opens Voxl. Use `make` or `make build` to build and sign without opening it.

`make clean` deletes `Voxl.app` and all of `.build/`. It leaves the submodule intact.

The build copies the pinned revision to `.build/voxl-src/` and applies five patches there from `HostHelper/Patches/`: `scrolling.patch` for the Retina bitrate settings, `clients.patch` for client tracking and disconnects, `on-demand.patch` for the macOS capture lifecycle, `login.patch` for separate link and password access, and `quality.patch` for independent viewer presets. It links x264 and Opus statically and signs the app locally.

## Test

Run the Swift tests with Xcode Command Line Tools:

```sh
make test
```

After `make build`, run the helper login tests with:

```sh
X264_STATIC=1 OPUS_STATIC=1 cargo test --locked --release --lib login::tests --manifest-path .build/voxl-src/Cargo.toml --target-dir .build/target
```

## Keep permissions across rebuilds

By default, ad hoc signing ties macOS permissions to the exact build. To keep Screen Recording and Accessibility approvals across code changes, sign every build with the same Keychain identity.

1. In Keychain Access, choose **Keychain Access → Certificate Assistant → Create a Certificate**. Name it **Voxl Local**, choose **Self Signed Root** and **Code Signing**, and save it in your login keychain. If you already have an Apple Development identity, use its name instead.
2. Quit Voxl. In this checkout, run the following to save the identity and sign the existing app and helper without rebuilding:

   ```sh
   git config --local voxl.signingIdentity "Voxl Local"
   make sign
   ```

3. Reopen Voxl and grant the requested permissions again. Future builds use the saved identity. Keep the certificate and private key. Changing identities can trigger another prompt.

## Publish a release

Start with a clean `main` that matches `origin/main`. Run one of these commands to create and push an annotated tag:

```sh
make release:patch  # v1.2.3 → v1.2.4
make release:minor  # v1.2.3 → v1.3.0
make release:major  # v1.2.3 → v2.0.0
```

For the first release, `make release:minor` starts at `v0.1.0`. The command fetches tags and refuses to release the same commit twice. It pushes only the new tag. GitHub Actions tests the tagged commit and publishes the versioned DMG with release notes. The app version comes from the tag without the `v`, and its build number is the workflow run number. Local builds use the nearest stable tag on the first-parent history, or `0.0.0` before the first release, with build number `1`.

## Implementation notes

- Link tokens are in `~/Library/Application Support/Voxl/Links/`, one owner-only file per address and access mode. Revoking a link deletes its file.
- Saved connections are in `~/Library/Application Support/Voxl/Connections/links.json`. Only the account owner can read the file, but the links are not encrypted.
- Sharing and viewer passwords are in Keychain. After five failed attempts from one IP in a minute, the host blocks password attempts from that IP for the rest of the minute. Links still work.
- The Retina encoder starts with a 24 Mbps budget and can raise it to 80 Mbps. The host runs one capture and encoder per active preset, so viewers on different presets cost more CPU and bandwidth.
- The first authenticated viewer wakes the display and starts capture. Capture stops when the last viewer disconnects.
- To choose a preset in a browser, insert `&quality=standard` or `&quality=retina` after the token and before `#sha256=`.
- The updater checks the disk image against GitHub's SHA-256 digest and verifies the bundle identifier, version and code signature. The ad hoc signature doesn't identify the publisher.
