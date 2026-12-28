# Voxl for macOS

Open `Voxl.app` in Finder or Spotlight. The app includes the server and opens remote desktops in a WebKit window. It needs no runtime installs. The local build targets Apple silicon on macOS 14 or newer and is signed locally, not notarized.

Voxl starts without opening a window. Once it’s running, click its Dock icon to open **Settings**. To launch Voxl at login, turn on **Start at login** under **General**. If prompted, approve Voxl in **System Settings → General → Login Items & Extensions**.

In **Settings → Screen Sharing**, turn on **Start sharing when Voxl opens** to share on every launch, whether you open Voxl yourself or macOS starts it at login. If you previously used **Start sharing at login**, enable the new option to resume automatic sharing. Start a session manually first to grant the required permissions. It won’t switch to a different address if the saved one is unavailable. Use a stable LAN or VPN address so viewers can reconnect after a reboot.

Turn on **Screen Sharing** in the Voxl menu to share with your saved settings. Broadcast waves appear on the menu bar icon in your Mac’s accent color. Turn off **Screen Sharing** to stop. Right-click **Screen Sharing** to disconnect a client by IP address. That client can reconnect while sharing is on.

Click **+** beside **Connections**, paste the private link and click **Connect**. Voxl saves the link after a successful connection. Switch a saved computer on to connect or off to disconnect.

Click the Voxl menu bar icon to see **Connections**, even when only one viewer is open. Click a connected computer to show its viewer, or right-click it for keyboard and full-screen controls.

Closing Settings leaves sessions running. Turn off **Screen Sharing** to disconnect all incoming clients and prevent new connections.

## Share this Mac

**High Quality Retina** is the default. It captures at native resolution up to 4K and targets 60 fps. The encoder starts with a 24 Mbps budget and can raise it to 80 Mbps. It can spend more bits on sudden changes, such as a fast scroll. Actual traffic varies with the screen and can briefly exceed the target. Choose **Standard** for slower connections or lower CPU use. Stop sharing to change quality. Voxl remembers your choice, including for automatic sharing on launch. Switching quality doesn't change the link.

1. Open **Settings → Screen Sharing** or right-click **Screen Sharing** in the Voxl menu and choose **Sharing Settings…**. Pick an address reachable from the other computer, such as your Wi-Fi or VPN address. **This Mac only** limits access to localhost. Voxl listens on TCP port 6901 on the chosen address only.
2. Turn off **Allow remote control** for view-only sessions. Turn on **Screen Sharing** in the Voxl menu. Allow Screen & System Audio Recording, and Accessibility for remote control, in System Settings → Privacy & Security. Reopen Voxl if macOS asks. Allow local network access and incoming connections if prompted.
3. Right-click **Screen Sharing** and choose **Copy Link**, or choose **Copy** in sharing settings. Send the same link privately to each viewer. If both machines use Tailscale MagicDNS, you can copy the hostname link in settings instead.

Anyone with the link who can reach this Mac can see the screen, hear system audio and, if enabled, control the Mac while sharing is on. Keep the link out of public posts, browser history on shared devices and request logs. Viewers with control can paste text and images into this Mac, replacing its clipboard contents. Voxl does not send this Mac’s clipboard to viewers. File transfers are disabled.

Voxl stores a random token for each address and access mode in an owner-only file under `~/Library/Application Support/Voxl/Links/`. Links survive restarts without a Keychain prompt. A view-only link never grants control. Switching back to a previous address and mode reactivates its link. To invalidate it for everyone, stop sharing, select that address and mode, then choose **Revoke Link…**. Start sharing again to copy a new link. This also replaces the MagicDNS link.

After upgrading from Keychain-based sharing, password access or open access, send viewers the new link once. Voxl leaves old host tokens in Keychain but no longer reads them. Voxl no longer accepts the old password or allows access with just the address.

With sharing on, Voxl listens for connections while the display sleeps. The first authenticated viewer wakes the display and starts capture. Voxl keeps the display awake until the last viewer disconnects, then stops capture and lets the display sleep normally. The Mac itself must stay reachable. Waking a locked Mac does not unlock it.

If Apple Screen Sharing removes a temporary display during a session, disconnect and reconnect to Voxl to use the current display. Choose **Standard** instead of **High Performance** in Apple Screen Sharing to avoid the display change.

Use a trusted network or VPN, not a public port forward. Voxl doesn't provide a relay.

## Connect

Paste the full HTTPS link into a browser or another viewer that supports Voxl’s web client. If the browser warns about the self-signed certificate, compare its SHA-256 fingerprint with the one in the host’s **Screen Sharing** settings before proceeding. Browsers don’t verify the fingerprint in the link automatically.

In Voxl, click **+** or press **⌘N**, paste the link and click **Connect**. Voxl checks the certificate against the fingerprint in the link and saves the link in `~/Library/Application Support/Voxl/Connections/links.json` after connecting. Only your account can read the file, but the links are not encrypted. If you previously saved connections in Keychain, add them again once. Voxl no longer reads or deletes those Keychain entries. Next time, switch the computer on under **Connections**. If the host revokes the link, use **+** to connect with its replacement. Right-click a disconnected computer and choose **Forget Connection…** to remove the saved copy. Close the viewer window to disconnect.

While a controllable desktop has focus, Voxl routes keyboard shortcuts like **⌘Space** to the host. Trackpad swipes between Spaces and full-screen apps stay on the local Mac. Press **Control+Option+Esc** to release the keyboard, then click the desktop to resume. Switching away, disconnecting, or closing the viewer restores local shortcuts. View-only sessions don't capture shortcuts. Accessibility shortcuts and some macOS-reserved combinations stay local.

## Keep permissions across rebuilds

By default, ad hoc signing ties macOS permissions to the exact build. To keep Screen Recording and Accessibility approvals across code changes, sign every build with the same Keychain identity.

1. In Keychain Access, choose **Keychain Access → Certificate Assistant → Create a Certificate**. Name it **Voxl Local**, choose **Self Signed Root** and **Code Signing**, and save it in your login keychain. If you already have an Apple Development identity, use its name instead.
2. Quit Voxl. In this checkout, run the following to save the identity and sign the existing app and helper without rebuilding:

   ```sh
   git config --local voxl.signingIdentity "Voxl Local"
   ./sign.sh
   ```

3. Reopen Voxl and grant the requested permissions again. Future `./build.sh` runs use the saved identity. Keep the certificate and private key. Changing identities can trigger another prompt.

## Build locally

If you previously built Voxl with virtual display support, move `.build/voxl` aside before rebuilding. The build reuses that checkout, including any old patches.

With Xcode Command Line Tools installed:

```sh
brew install rust x264 opus pkgconf esbuild
./build.sh
open Voxl.app
```

The script pins [tembo/voxl](https://github.com/tembo/voxl) in `.build/voxl`. It applies `scrolling.patch` for the Retina bitrate settings, `clients.patch` for client tracking and disconnects, and `on-demand.patch` for the macOS capture lifecycle. It links x264 and Opus statically and signs the app locally. Upstream Voxl is MIT licensed. The bundled x264 makes distribution subject to the GPL. See `Voxl.app/Contents/Resources` for licenses.

Run the checks after building:

```sh
swiftc -parse-as-library Connection.swift Tests/ConnectionTests.swift -o .build/tests && .build/tests
swiftc -parse-as-library Host.swift HostToken.swift Connection.swift Tests/LoginTests.swift -o .build/login-tests && .build/login-tests
swiftc -parse-as-library HostToken.swift Tests/HostTokenTests.swift -o .build/token-tests && .build/token-tests
swiftc -parse-as-library Connection.swift SavedLinks.swift Tests/SavedLinksTests.swift -o .build/saved-tests && .build/saved-tests
swiftc -parse-as-library Connection.swift DesktopView.swift Viewer.swift Tests/ViewerTests.swift -o .build/viewer-tests && .build/viewer-tests
swiftc -parse-as-library DesktopView.swift Tests/KeyboardTests.swift -o .build/keyboard-tests && .build/keyboard-tests
```
