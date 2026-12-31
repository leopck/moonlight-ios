# Install SecondDesk on iPhone or iPad

SecondDesk does not require a paid Apple Developer Program membership.
You must sign the unsigned IPA with an Apple ID before you install it.
An unsigned IPA cannot run directly on an iPhone or iPad.

The IPA uses bundle ID `io.github.leopck.seconddesk`.
It installs next to the official Moonlight app.

## What you need

- An iPhone or iPad supported by the SecondDesk build.
- An Apple ID. A free Apple ID is enough.
- A Windows PC and a USB cable.
- `SecondDesk-<version>-unsigned.ipa` from the
  [releases page](https://github.com/leopck/moonlight-ios/releases).
- The official Tailscale app when you connect away from home.
- Access to the same home network for AltStore refreshes.

For AltStore on Windows, install iTunes and iCloud directly from Apple.
Do not use the Microsoft Store versions for this setup.

## Option 1: Sideloadly from Windows

1. Install iTunes and iCloud from Apple, then restart Windows.
2. Install Sideloadly from <https://sideloadly.io/>.
3. Connect the iPhone or iPad with USB.
4. Unlock the device and choose **Trust** if iOS asks.
5. Open Sideloadly.
6. Select the device and enter your Apple ID.
7. Drag the IPA file into Sideloadly.
8. Select **Start** and follow Apple’s sign-in prompts.
9. On the device, open **Settings > General > VPN & Device Management**.
10. Select your Apple ID under **Developer App** and trust it.
11. On iOS 16 or newer, enable **Developer Mode** if iOS asks.
    Find it under **Settings > Privacy & Security**, then restart the device.
12. Open SecondDesk.

Sideloadly sends your Apple ID to Apple for signing.
Review its current privacy and account requirements before entering your details.
Do not enter your Apple ID into SecondDesk itself.

## Option 2: AltStore from Windows

1. Install iTunes and iCloud from Apple, then restart Windows.
2. Install AltServer from <https://altstore.io/>.
3. Connect the device and unlock it.
4. In iTunes, enable Wi-Fi sync for the device.
5. Start AltServer. Use its system tray menu to install AltStore on the device.
6. Enter your Apple ID when AltServer asks.
7. On the device, trust your Apple ID under **Settings > General > VPN & Device Management**.
8. Enable **Developer Mode** if iOS asks, then restart the device.
9. Transfer the IPA file to the device.
10. Open AltStore. Choose **My Apps > +** and select the IPA.
11. Keep the Windows PC on the same network if AltStore asks for AltServer.
12. Open SecondDesk after AltStore finishes signing and installing.

## In a session

Tap the three dots to open the menu: monitor, keyboard, paste, mouse mode,
quality and disconnect. The key bar above the keyboard has Esc, Tab, Ctrl, Alt,
Shift, Win, arrows and F keys. Tap **Ctrl** once for the next key only, twice to
keep it down.

When you paste for the first time, iOS asks whether SecondDesk may read the
clipboard. To stop the question, open **Settings > Apps > SecondDesk > Paste from
Other Apps** and choose **Allow**.

## Renew after seven days

A free Personal Team signs the app for seven days.
The app stops opening after that period until you renew it.

- Sideloadly: connect the device and sign the IPA again with the same Apple ID.
- AltStore: use **Refresh** in **My Apps** before the seven days end.
  The Windows PC must normally be on, on the same network, and running AltServer.

Keep the same Apple ID and bundle ID so the install updates in place.
Removing SecondDesk can remove its local pairing records.
Renewal does not renew your home PC’s Sunshine or Tailscale setup.

Free signing also limits the number of apps and app IDs you can register at one time.
It does not provide TestFlight distribution.

## What changes with a paid Apple Developer Program account

A paid membership removes the seven-day development-signing limit.
It also allows TestFlight distribution:

1. Sign and upload a release build through Xcode.
2. Add internal testers in App Store Connect.
3. External testers may require Apple’s beta review.
4. Testers install and renew the build through TestFlight.
5. Each TestFlight build has its own expiration shown in TestFlight.

The current project has no entitlement file and no paid-only capabilities.
Nothing is removed from the existing app for free-account signing.
SecondDesk does not request push notifications, app groups, associated domains,
or an embedded VPN entitlement.
Install the official Tailscale app instead.

## First connection away from home

1. Keep the home PC on.
2. Join the PC, iPhone, or iPad to the same Tailscale network.
3. Turn on Tailscale on the mobile device.
4. In SecondDesk, tap **Add computer** and enter the PC’s Tailscale name or its
   `100.x` address.
5. Tap the PC. On the PC, open **SecondDesk > This PC > Approve a new device** and
   type the 4-digit PIN.
6. Tap **Desktop**.

The full steps are in
[Use SecondDesk away from home](https://github.com/leopck/SecondDesk/blob/main/docs/AWAY-FROM-HOME.md).
