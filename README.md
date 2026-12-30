# Voxl for macOS

Voxl shares your Mac's screen and connects to other computers running Voxl, all from the menu bar. The server and viewer are both in the app. It needs an Apple silicon Mac on macOS 14 or newer.

<img src="docs/images/menu.png" width="408" alt="Voxl menu with screen sharing on, one connected Mac and two saved computers">

## Install

1. Download the disk image from [GitHub Releases](https://github.com/maksimr/voxl-macos/releases) and drag `Voxl.app` to **Applications**.
2. Open Voxl. The build is ad hoc signed and not notarized, so macOS may block the first launch. If you trust the build, choose **Open Anyway** in **System Settings → Privacy & Security**.

Voxl opens in the menu bar without a window. Click its Dock icon for **Settings**, where you can also turn on **Start at login**.

To update, choose **Check for Updates…** in the Voxl menu. Updating ends active sessions, and macOS may ask for permissions again.

## Share this Mac

<img src="docs/images/sharing.png" width="632" alt="Screen Sharing settings with link address, quality, remote control and password options">

1. In **Settings → Screen Sharing**, pick a **Link Address** the other computer can reach, such as your Wi-Fi or VPN address. Turn off **Allow remote control** for view-only access.
2. Turn on **Screen Sharing** in the Voxl menu. Allow Screen & System Audio Recording when macOS asks, plus Accessibility for remote control. Reopen Voxl if prompted.
3. Right-click **Screen Sharing**, choose **Copy Link** and send the link privately.

The link stays the same across restarts. To replace it, stop sharing and choose **Revoke Link…**. To let people sign in by address instead, stop sharing and choose **Set Password…**.

Turn on **Start sharing when Voxl opens** to share on every launch. Right-click **Screen Sharing** to disconnect a viewer. They can reconnect until you turn sharing off.

**High Quality Retina** captures at up to 4K and targets 60 fps. Choose **Standard** for slow connections or lower CPU use.

### Before you share

- Anyone with the link or password who can reach this Mac can see the screen and hear system audio. With remote control on, they can also control the Mac and replace its clipboard.
- Voxl listens on TCP port 6901 on every IPv4 interface, whichever link address you choose. Use a trusted network or VPN, not a public port forward.
- Viewers can connect while the display sleeps. Voxl wakes the display but doesn't unlock the Mac. The Mac itself must stay awake.

## Connect to another computer

Click **+** beside **Connections** or press **⌘N**, then paste a private link or enter an address such as `192.168.1.10:6901`. For an address, compare the certificate fingerprint with the one in the host's sharing settings before you choose **Trust and Connect**. Then enter the sharing password, not the Mac login password.

Voxl saves the computer under **Connections**. Use its switch to connect or disconnect. Right-click a connected computer for quality, keyboard and full-screen options, or a disconnected one to forget it.

You can also open the link in a browser. Browsers don't check the fingerprint in the link, so compare it yourself if you see a certificate warning.

The viewer sends shortcuts such as **⌘Space** to the other Mac. Press **Control+Option+Esc** to release the keyboard, then click the desktop to resume.

### Troubleshooting

- **Black bars in full screen.** Right-click the computer and choose **Stretch in Full Screen**. The picture may look wider or taller.
- **The picture stops after an Apple Screen Sharing session.** Apple's **High Performance** mode can remove a temporary display. Reconnect to Voxl, and choose **Standard** in Apple Screen Sharing to avoid it.

## Development

See [docs/development.md](docs/development.md) to build, test, sign and release Voxl.

## License

Voxl uses [tembo/voxl](https://github.com/tembo/voxl), which is MIT licensed. The bundled x264 makes distribution subject to the GPL. See `Voxl.app/Contents/Resources` for licenses.
