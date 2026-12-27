# Voxl for macOS

Open `Voxl.app` in Finder or Spotlight. The app includes the server and opens remote desktops in a WebKit window. It needs no runtime installs. The local build targets Apple silicon on macOS 14 or newer and is signed locally, not notarized.

Voxl starts without opening a window. Once it’s running, click its Dock icon to open **Settings**. To launch Voxl at login, turn on **Start at login** under **General**. If prompted, approve Voxl in **System Settings → General → Login Items & Extensions**.

In **Settings → Screen Sharing**, turn on **Start sharing when Voxl opens** to share on every launch, whether you open Voxl yourself or macOS starts it at login. If you previously used **Start sharing at login**, enable the new option to resume automatic sharing. Start a session manually first to grant the required permissions. It won’t switch to a different address if the saved one is unavailable. Use a stable LAN or VPN address so viewers can reconnect after a reboot.

Turn on **Screen Sharing** in the Voxl menu to share with your saved settings. Broadcast waves appear on the menu bar icon in your Mac’s accent color. Turn off **Screen Sharing** to stop. Right-click **Screen Sharing** to disconnect a client by IP address. That client can reconnect while sharing is on.

Click **+** beside **Connections**, enter a hostname or IP address, and click **Connect**. Voxl saves the computer after a successful connection. Switch a saved computer on to connect or off to disconnect.

Click the Voxl menu bar icon to see **Connections**, even when only one viewer is open. Click a connected computer to show its viewer, or right-click it for keyboard and full-screen controls.

Closing Settings leaves sessions running. Turn off **Screen Sharing** to disconnect all incoming clients and prevent new connections.

## Share this Mac

**High Quality Retina** is the default. It captures at native resolution up to 4K and targets 60 fps. The encoder starts with a 24 Mbps budget and can raise it to 80 Mbps. It can spend more bits on sudden changes, such as a fast scroll. Actual traffic varies with the screen and can briefly exceed the target. Choose **Standard** for slower connections or lower CPU use. Stop sharing to change quality. Voxl remembers your choice, including for automatic sharing on launch. Switching quality doesn't change the password.

1. Open **Settings → Screen Sharing** or click the gear next to **Screen Sharing** in the Voxl menu. Pick an address reachable from the other computer, such as your Wi-Fi or VPN address. **This Mac only** limits access to localhost. Voxl listens on TCP port 6901 on the chosen address only.
2. Turn off **Allow remote control** for view-only sessions. Click **Set Password…** and enter a password. Voxl keeps it in Keychain for this address and access mode. Stop sharing to change it. If you previously used private links, set a password before sharing again, including at login.
3. To share without a password, turn off **Require password** and confirm. Anyone who can reach the address can see your screen, hear system audio and, if enabled, control your Mac. This setting persists across restarts and applies to automatic sharing. Changing the address or control mode turns password protection back on. Turning protection back on reuses any saved password.
4. Turn on **Screen Sharing** in the Voxl menu. Allow Screen & System Audio Recording, and Accessibility for remote control, in System Settings → Privacy & Security. Reopen Voxl if macOS asks. Allow local network access and incoming connections if prompted.
5. In **Settings → Screen Sharing**, give the viewer the **Connect to** address and, if required, send the password privately. Compare the SHA-256 fingerprint with the viewer before they trust the connection. Turning off **Screen Sharing** disconnects viewers. Clipboard sync and file transfers are disabled on this host.

On a headless Mac mini, **High Quality Retina** creates a **Voxl Retina** display when macOS has only its default headless screen, including after Apple Screen Sharing disconnects. It uses 3840 × 2160 pixels at 1920 × 1080 points. Voxl leaves attached monitors and Apple’s active virtual display alone. It releases its display when sharing stops. If the screen is asleep, macOS may finish removing it on wake.

This uses the private macOS CGVirtualDisplay API. If it’s unavailable, or you choose **Standard**, Voxl uses the macOS display instead. macOS may still lock the screen and require sign-in when Apple Screen Sharing disconnects.

Keep the display awake. Use a trusted network or VPN, not a public port forward. Voxl doesn't provide a relay.

## Connect

Click **+** or press **⌘N**, enter the host address and click **Connect**. If the host shares on its Tailscale IP and both Macs use MagicDNS, you can enter the name shown under **Tailscale MagicDNS**, such as `mac-mini`, instead of the IP. A bare host defaults to HTTPS on port 6901. Plain HTTP is only accepted on localhost. If asked, verify the certificate fingerprint with the host before choosing **Trust and Connect**. Paste the sharing password when prompted. If the host doesn't require a password, the desktop opens without that prompt.

After connecting, Voxl saves the address and verified fingerprint in this Mac’s Keychain. Next time, turn on the computer’s switch under **Connections**. Voxl asks for the password again for each new viewer window. Right-click a disconnected computer and choose **Forget Connection…** to remove it. Close the viewer window to disconnect. You can host and view at the same time.

While a controllable desktop has focus, Voxl routes keyboard shortcuts like **⌘Space** to the host. The viewer title shows **Remote keyboard**. Trackpad swipes between Spaces and full-screen apps stay on the local Mac. Press **Control+Option+Esc** to release the keyboard, then click the desktop to resume. Switching away, disconnecting, or closing the viewer restores local shortcuts. View-only sessions don't capture shortcuts. Accessibility shortcuts and some macOS-reserved combinations stay local.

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

With Xcode Command Line Tools installed:

```sh
brew install rust x264 opus pkgconf esbuild
./build.sh
open Voxl.app
```

The script pins [tembo/voxl](https://github.com/tembo/voxl) in `.build/voxl`. It applies `scrolling.patch` for the Retina bitrate settings, `display-recovery.patch` for virtual display changes and `clients.patch` for client tracking and disconnects. It links x264 and Opus statically and signs the app locally. Upstream Voxl is MIT licensed. The bundled x264 makes distribution subject to the GPL. See `Voxl.app/Contents/Resources` for licenses.

Run the checks after building:

```sh
swiftc -parse-as-library Connection.swift Tests/ConnectionTests.swift -o .build/tests && .build/tests
swiftc -parse-as-library Host.swift HostPassword.swift Connection.swift Tests/LoginTests.swift -o .build/login-tests && .build/login-tests
swiftc -parse-as-library HostPassword.swift Tests/HostPasswordTests.swift -o .build/password-tests && .build/password-tests
swiftc -parse-as-library Connection.swift SavedLinks.swift Tests/SavedLinksTests.swift -o .build/saved-tests && .build/saved-tests
swiftc -parse-as-library Connection.swift DesktopView.swift Viewer.swift Tests/ViewerTests.swift -o .build/viewer-tests && .build/viewer-tests
swiftc -parse-as-library DesktopView.swift Tests/KeyboardTests.swift -o .build/keyboard-tests && .build/keyboard-tests
```
