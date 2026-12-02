# Twine

Twine is a non-custodial peer-to-peer desk for Nervos CKB. Traders pay each other in fiat outside the protocol. CKB stays in each trader's own Fiber wallet. The coordinator never holds fiat and never holds a key that can spend locked CKB.

This repository is the Flutter client. It talks to one [Twine daemon](https://github.com/chukwuma619/twine) over Nostr. It does not hold a Fiber key, does not pay an invoice, and does not settle a hold. You pay and receive on your own Fiber node. The daemon coordinates the trade and publishes the book.

Related repos: the [coordinator](https://github.com/chukwuma619/twine), [twine-push](https://github.com/chukwuma619/twine-push) (content-free FCM doorbell), and the early [twine-web](https://github.com/chukwuma619/twine-web) download site.

Licensed under the [MIT License](LICENSE). Contributions follow [CONTRIBUTING.md](CONTRIBUTING.md).

## What you can do

- Create a Nostr key, or import an `nsec`. That key is the account. It stays in the platform keystore.
- Connect to a daemon and browse sell posts.
- Post CKB for sale, take a slice with a Fiber invoice, and cancel before the hold locks.
- Follow the trade. The seller locks CKB in their own Fiber wallet, writes how to pay, and releases after the fiat arrives. The buyer sends fiat outside Twine, attaches a receipt, and marks it sent.
- Chat with the other trader. Messages and receipt photos are encrypted to that person.
- Open a dispute. This app does not resolve one. The solver does that from their own key.

A new install offers one public daemon. Replace the public key and relays if you run your own. The daemon logs the `npub` to paste here.

| | |
| --- | --- |
| Public key | `npub1avxxz0xj3pgxugrr9s9e56xsfhw0f3slgrusw3960s4ak8ys0lsqhs05j6` |
| Relays | `wss://relay.backr.site` |

How a trade moves, the phases, and the Nostr kinds are documented in the [daemon README](https://github.com/chukwuma619/twine). This app sends the actions and shows the replies. It does not decide them.

## Develop

Install Flutter 3.41.6 and a current stable Rust toolchain. `flutter run` compiles the Nostr client in `rust/`.

```bash
flutter pub get
flutter test
flutter run
```

`flutter run` picks a connected phone, simulator, or desktop. Pass `-d` to choose one.

`flutter test` uses an in-process relay stand-in. It does not need a relay, a daemon, or a secret.

```bash
make test
make analyze
```

## Releases

From a clean checkout of the commit testers should get:

```bash
tool/release.sh 1.0.2
```

That sets `version:` in `pubspec.yaml`, commits it, tags `v1.0.2`, and pushes. GitHub Actions attaches these files to the release:

| File | Testers |
| --- | --- |
| `Twine-1.0.2-macos.dmg` | macOS 12 or newer |
| `Twine-1.0.2-windows-x64.zip` | Windows 10 or 11, 64-bit |
| `Twine-1.0.2-linux-x64.tar.gz` | Linux desktop, 64-bit |
| `Twine-1.0.2-android.apk` | Android |

To sign the APK with a release key, add repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, and `ANDROID_KEY_ALIAS`. Without those secrets the APK is signed with the debug key.

## Layout

| Path | What it is |
| --- | --- |
| `lib/main.dart` | Reads the saved account and starts the app. |
| `lib/constant.dart` | Kind numbers and action names shared with the daemon. |
| `lib/session/` | The signed-in session, and sending actions. |
| `lib/pages/` | One file per screen. |
| `lib/pages/trade/` | The trade screen, split into details, receipt, thread, invoice, and chrome. |
| `lib/market/` | The book, trade phases, and the thread. |
| `lib/nostr/` | Keys, NIP-44, and the relay client. |
| `lib/push/` | The content-free FCM wake. |
| `lib/store/` | Keystore for the secret, the daemon, and the book. |
| `lib/ui/` | Colors, type, the logo, and the notice bar. |
| `rust/` | The Nostr client compiled into the app. |
| `lib/src/rust/` | Generated bridge. Do not edit it by hand. |
| `test/` | One file per subject. Screen tests are under `test/pages/`. No live relay. |

## Not in this repo

The daemon, the Fiber node, and the download site live in the repos linked above. This app does not appoint solvers or send `resolve`. Solver work is a separate app.
