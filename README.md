# Voxl for macOS

Open `Voxl.app` in Finder or Spotlight. The app includes the server and opens remote desktops in a WebKit window. It needs no runtime installs. The local build targets Apple silicon on macOS 14 or newer and is signed locally, not notarized.

Voxl starts without opening a window. Once it’s running, click its Dock icon to open **Settings**. To launch Voxl at login, turn on **Start at login** under **General**. If prompted, approve Voxl in **System Settings → General → Login Items & Extensions**.

In **Settings → Screen Sharing**, turn on **Start sharing when Voxl opens** to share on every launch, whether you open Voxl yourself or macOS starts it at login. If you previously used **Start sharing at login**, enable the new option to resume automatic sharing. Start a session manually first to grant the required permissions. Sharing can start before Tailscale or another VPN connects. Viewers can use the saved link as soon as its address is reachable.

Turn on **Screen Sharing** in the Voxl menu to share with your saved settings. The menu bar icon is dim when idle. Its lower blocks light up when sharing, a right-pointing chevron lights up when connected to another Mac, and the whole icon lights up when doing both. Turn off **Screen Sharing** to stop. Right-click **Screen Sharing** to disconnect a client by IP address. That client can reconnect while sharing is on.

Click **+** beside **Connections**, paste a private link or enter a host and port, then click **Connect**. For an address, enter the sharing password when prompted. Leave **Remember in Keychain** checked to sign in automatically next time. Switch a saved computer on to connect or off to disconnect.

Click the Voxl menu bar icon to see **Connections**, even when only one viewer is open. Viewers switch to full screen once connected. Click a connected computer to show its viewer, or right-click it for quality, keyboard and full-screen controls.

Right-click a connected computer and choose **Quality → Standard** or **High Quality Retina**. Only that viewer reconnects. Voxl remembers the choice on this Mac for that host and port. Choose **Host Default** to follow the host’s setting again. The saved link stays the same. The host must run a version of Voxl that supports per-viewer quality.

Closing Settings leaves sessions running. Turn off **Screen Sharing** to disconnect all incoming clients and prevent new connections.

## Share this Mac

**High Quality Retina** is the default. It captures at native resolution up to 4K and targets 60 fps. The encoder starts with a 24 Mbps budget and can raise it to 80 Mbps. It can spend more bits on sudden changes, such as a fast scroll. Actual traffic varies with the screen and can briefly exceed the target. Choose **Standard** for slower connections or lower CPU use. Stop sharing to change **Default Quality**. Voxl remembers the default, including for automatic sharing on launch. Viewers can override it, even in view-only mode. Two viewers can use different presets at the same time. The host runs one capture and encoder per active preset, so using both increases CPU and bandwidth use. On smaller displays both presets can have the same resolution but different compression.

1. Open **Settings → Screen Sharing** or right-click **Screen Sharing** in the Voxl menu and choose **Sharing Settings…**. Choose a **Link Address** the other computer can reach, such as your Wi-Fi or VPN address. Voxl listens on TCP port 6901 on all IPv4 interfaces and accepts any hostname. Choosing a VPN address or `127.0.0.1` does not restrict access to that network or to this Mac.
2. Turn off **Allow remote control** for view-only sessions. To allow sign-in by address as well as by link, choose **Set Password…** and enter at least 12 characters. Turn on **Screen Sharing** in the Voxl menu. Allow Screen & System Audio Recording, and Accessibility for remote control, in System Settings → Privacy & Security. Reopen Voxl if macOS asks. Allow local network access and incoming connections if prompted.
3. Right-click **Screen Sharing** and choose **Copy Link**, or choose **Copy** in sharing settings. Send the same link privately to each viewer. If both machines use Tailscale MagicDNS, you can copy the hostname link in settings instead.

Anyone with the link or the sharing password who can reach this Mac can see the screen, hear system audio and, if enabled, control the Mac while sharing is on. Keep the link out of public posts, browser history on shared devices and request logs. Viewers with control can paste text and images into this Mac, replacing its clipboard contents. Voxl does not send this Mac’s clipboard to viewers. File transfers are disabled.

Voxl stores a random token for each address and access mode in an owner-only file under `~/Library/Application Support/Voxl/Links/`. Links survive restarts without a Keychain prompt. A view-only link never grants control. Switching back to a previous address and mode reactivates its link. To invalidate it for everyone, stop sharing, select that address and mode, then choose **Revoke Link…**. Start sharing again to copy a new link. This also replaces the MagicDNS link.

Password access is off by default. Voxl stores each sharing password in Keychain for the selected address and access mode. Stop sharing to change or remove it. This does not affect links, and revoking a link does not change the password. Voxl never reuses passwords from older versions. After five failed password attempts from one IP in a minute, Voxl blocks password attempts from that IP for the rest of the minute. Private links still work.

With sharing on, Voxl listens for connections while the display sleeps. The first authenticated viewer wakes the display and starts capture. Voxl keeps the display awake until the last viewer disconnects, then stops capture and lets the display sleep normally. The Mac itself must stay reachable. Waking a locked Mac does not unlock it.

If Apple Screen Sharing removes a temporary display during a session, disconnect and reconnect to Voxl to use the current display. Choose **Standard** instead of **High Performance** in Apple Screen Sharing to avoid the display change.

Use a trusted network or VPN, not a public port forward. Voxl doesn't provide a relay.

## Connect

For password access, click **+** or press **⌘N**, enter an address like `192.168.1.10:6901` or a MagicDNS name, then click **Connect**. A bare host defaults to HTTPS on port 6901. Compare the SHA-256 fingerprint with the host before choosing **Trust and Connect**. Enter the sharing password, not your Mac login password. Voxl saves the address and verified fingerprint after connecting. With **Remember in Keychain** checked, it also saves the password in this Mac’s Keychain for that connection and access mode. Use the saved computer’s switch under **Connections** to sign in automatically. If the password changes, Voxl asks for the new one. Clearing the checkbox keeps the password out of Keychain. In a browser, open `https://host:6901` and use any username if prompted.

For link access, paste the full HTTPS link into a browser or another viewer that supports Voxl’s web client. If the browser warns about the self-signed certificate, compare its SHA-256 fingerprint with the one in the host’s **Screen Sharing** settings before proceeding. Browsers don’t verify the fingerprint in the link automatically. To choose a preset in a browser, insert `&quality=standard` or `&quality=retina` after the token and before `#sha256=`.

In Voxl, click **+** or press **⌘N**, paste the link and click **Connect**. Voxl checks the certificate against the fingerprint in the link and saves the link in `~/Library/Application Support/Voxl/Connections/links.json` after connecting. Only your account can read the file, but the links are not encrypted. If you saved links in Keychain with an older version, add them again once. Voxl no longer reads or deletes those old links. Next time, switch the computer on under **Connections**. If the host revokes the link, use **+** to connect with its replacement. Right-click a disconnected computer and choose **Forget Connection…** to remove the saved connection and its viewer password from this Mac. Close the viewer window to disconnect.

By default, the viewer keeps the remote desktop’s proportions. If black bars appear, right-click the active computer under **Connections** and choose **Stretch in Full Screen**. This fills the viewer without cropping, but text and images may look wider or taller.

While a controllable desktop has focus, Voxl routes keyboard shortcuts like **⌘Space** to the host. Trackpad swipes between Spaces and full-screen apps stay on the local Mac. Press **Control+Option+Esc** to release the keyboard, then click the desktop to resume. Switching away, disconnecting, or closing the viewer restores local shortcuts. View-only sessions don't capture shortcuts. Accessibility shortcuts and some macOS-reserved combinations stay local.

## Keep permissions across rebuilds

By default, ad hoc signing ties macOS permissions to the exact build. To keep Screen Recording and Accessibility approvals across code changes, sign every build with the same Keychain identity.

1. In Keychain Access, choose **Keychain Access → Certificate Assistant → Create a Certificate**. Name it **Voxl Local**, choose **Self Signed Root** and **Code Signing**, and save it in your login keychain. If you already have an Apple Development identity, use its name instead.
2. Quit Voxl. In this checkout, run the following to save the identity and sign the existing app and helper without rebuilding:

   ```sh
   git config --local voxl.signingIdentity "Voxl Local"
   make sign
   ```

3. Reopen Voxl and grant the requested permissions again. Future builds use the saved identity. Keep the certificate and private key. Changing identities can trigger another prompt.

## Download Voxl

Download the versioned disk image, for example `Voxl-0.1.0.dmg`, from [GitHub Releases](https://github.com/maksimr/voxl-macos/releases). Open the disk image and drag `Voxl.app` to **Applications**.

The GitHub build is ad hoc signed and not notarized. If macOS blocks the first launch, go to **System Settings → Privacy & Security** and choose **Open Anyway** only if you trust the build.

To update, click the Voxl menu bar icon and choose **Check for Updates…**. Voxl checks GitHub for a newer stable release only when you ask. **Update and Restart** ends active sessions and replaces the running copy, including locally signed builds. You may need to grant macOS permissions again.

Voxl checks the disk image against the SHA-256 digest GitHub publishes and verifies the app’s bundle identifier, version and code signature. The digest and download both come from GitHub. The ad hoc signature doesn’t identify the publisher. If Voxl can’t replace the app, quit it and install the new disk image manually.

## Publish a release

Start with a clean `main` that matches `origin/main`. Run one of these commands to create and push an annotated tag:

```sh
make release:patch  # v1.2.3 → v1.2.4
make release:minor  # v1.2.3 → v1.3.0
make release:major  # v1.2.3 → v2.0.0
```

For the first release, `make release:minor` starts at `v0.1.0`. The command fetches tags and refuses to release the same commit twice. It pushes only the new tag. GitHub Actions tests the tagged commit and publishes the versioned DMG with release notes. The app version comes from the tag without the `v`, and its build number is the workflow run number. Local builds use the nearest stable tag on the first-parent history, or `0.0.0` before the first release, with build number `1`.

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

The build copies the pinned revision to `.build/voxl-src/` and applies five patches there from `HostHelper/Patches/`: `scrolling.patch` for the Retina bitrate settings, `clients.patch` for client tracking and disconnects, `on-demand.patch` for the macOS capture lifecycle, `login.patch` for separate link and password access, and `quality.patch` for independent viewer presets. It links x264 and Opus statically and signs the app locally. Upstream Voxl is MIT licensed. The bundled x264 makes distribution subject to the GPL. See `Voxl.app/Contents/Resources` for licenses.

Run the Swift tests with Xcode Command Line Tools:

```sh
make test
```

After `make build`, run the helper login tests with:

```sh
X264_STATIC=1 OPUS_STATIC=1 cargo test --locked --release --lib login::tests --manifest-path .build/voxl-src/Cargo.toml --target-dir .build/target
```
