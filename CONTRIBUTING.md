# Contributing

This repository is the Twine app: the Flutter client traders use to post, take, and follow a CKB trade. The coordinator, the download site, and the push doorbell are separate repositories. A change here should not require a commit in those repos unless the Nostr wire format changed, and that change should say so.

By contributing, you agree that your changes are licensed under the [MIT License](LICENSE) that covers this repository.

## Ways to help

- Report a bug or a confusing part of a screen.
- Fix a bug, with a test that fails before the fix.
- Improve a comment that explains a deadline, a kind number, or why a screen refuses an action.

Open an issue before a large change: a new screen, a new action, a new kind, or a different way of storing the Nostr key. A pull request that rewrites the trade screen without that discussion will be closed.

## Reporting a bug

Search the open issues first. A useful report includes:

- What you did, and what you expected.
- The trade phase when it stopped (`waiting-hold`, `awaiting-route`, `fiat-sent`, and the rest the daemon lists).
- Phone, desktop, or simulator, and the app version from the release or the commit.
- Whether the public daemon was selected, or a daemon you run yourself.

Do not paste secrets. That includes an `nsec`, a hex secret, a Fiber biscuit, a preimage, a payment method account number, or a chat key. A payment hash and a trade id are fine. If you already posted a secret, move the funds that key can reach and treat the old key as public.

## Suggesting a change

Protocol changes need extra care. These are protocol changes:

- A Nostr kind, a `d` tag, or the content of kinds `31420`, `31421`, `31422`, or `31423`.
- An action name (`take`, `fiat-sent`, `release`, and the others in `lib/constant.dart`).
- A phase name, or the bytes of a trade chat or a solver thread.

Say that in the pull request. The shipping app and an older hub have no version check yet, so a quiet wire change will strand a client. Kinds and action names in `lib/constant.dart` have to match the [daemon](https://github.com/chukwuma619/twine).

## Set up

Install Flutter 3.41.6. That is the version the release workflow uses. The Dart SDK constraint is in `pubspec.yaml`. Install a current stable Rust toolchain as well. `flutter run` compiles the Nostr client in `rust/`.

```bash
flutter pub get
flutter test
flutter analyze
```

`flutter test` is the default suite. It uses an in-process relay stand-in. It does not need a relay, a daemon, a Fiber node, or a secret.

To run the app:

```bash
flutter run
```

`flutter run` picks a connected phone, simulator, or desktop. Pass `-d` to choose one. A new install offers one public daemon. Replace the public key and relays on the daemon screen if you run your own. The daemon logs the `npub` to paste there.

The Rust tests are separate:

```bash
cargo test --manifest-path rust/Cargo.toml
```

If you change a function under `rust/src/api/`, regenerate the bridge. This needs `flutter_rust_bridge_codegen` 2.11.1.

```bash
scripts/frb-generate.sh
```

Do not hand-edit `lib/src/rust/` or `rust/src/frb_generated.rs`. Commit the generated files with the Rust change.

## Tests

Add or adjust a test when you change a parse, a phase label, an action the app sends, or a screen a trader uses to move a trade forward. Name the file after that subject. A screen's tests go in `test/pages/`. Run `flutter analyze` and `flutter test` before you open the pull request. The release workflow runs the same test suite before it builds a tester download.

Do not point a test at a live relay. `FakeRelayBackend` is the stand-in.

## Where code goes

| Path | Put it here |
| --- | --- |
| `lib/main.dart` | Process startup only. Trade behavior does not go here. |
| `lib/constant.dart` | Kind numbers and action names shared with the daemon. |
| `lib/session/market.dart` | Sending an action and applying the daemon's reply. |
| `lib/session/session.dart` | The signed-in session: the key, the chosen daemon, connecting. |
| `lib/session/twine_app.dart` | Which screen is showing. |
| `lib/pages/` | One file per screen. |
| `lib/pages/trade_page.dart` | The trade screen's state. |
| `lib/pages/trade/` | Pieces of that screen: details, receipt, thread, invoice, chrome. |
| `lib/market/` | The book, phases, amounts, and the thread model. |
| `lib/nostr/` | Keys, parsing, and the relay client the session talks to. |
| `lib/push/` | The content-free FCM wake. |
| `lib/store/` | The platform keystore. |
| `lib/ui/` | Tokens, the logo, and the notice bar. |
| `rust/src/api/` | Functions the Dart app calls. |
| `rust/src/pool.rs` | The relay connection, gift wrap, and subscriptions. |
| `rust/src/live_subs.rs` | Subscriptions that survive a relay being down. |
| `rust/src/outbox.rs` | Events waiting for a relay to accept them. |
| `rust/src/blossom.rs` | Receipt blobs. |
| `rust/src/chat_key.rs` | The key for one trade's chat. |
| `rust/src/push.rs` | Registering the FCM token with the doorbell. |
| `rust/src/kinds.rs` | Kind numbers on the Rust side. |
| `test/` | One file per subject. Screen tests are under `test/pages/`. |

`lib/src/rust/` is generated. A review comment on those files should be about the Rust you changed, not the bridge.

## Rules a change has to keep

The app never holds a Fiber key, never pays an invoice, and never settles a hold. The buyer pastes a payout invoice from their own node. The seller pays the hold in their own Fiber wallet. A change that puts a Fiber secret in this app, or that asks the hub to pay before the buyer has been paid, will not be merged.

A few more:

- The Nostr secret stays in the platform keystore. Do not log it, write it to a file, or send it to the daemon.
- Trade chat is sealed to the other party. The solver thread is sealed to that solver. The daemon is not a reader of either.
- This app does not send `resolve` and does not appoint solvers.
- The push message stays content-free. Do not put trade text, an amount, an invoice, or a key in it. Waking the app is [twine-push](https://github.com/chukwuma619/twine-push).
- Match every phase. Do not add a wildcard to silence a new case.

## Style

Format Dart with `dart format`. Format Rust with `cargo fmt --manifest-path rust/Cargo.toml`. Imports go at the top of the file. A comment says why, in a sentence or two, or it does not get written. Do not add a docstring that repeats the function name.

Prefer the packages already in `pubspec.yaml` and `rust/Cargo.toml`. A new dependency needs a reason.

Do not log a secret, a preimage, an invoice payment secret, or a chat key.

## Pull requests

One change per pull request. The description should say why the change exists and how you tested it. Link the issue if there is one.

Before you open it:

```bash
dart format lib test
flutter analyze
flutter test
```

If you touched `rust/`, also run `cargo fmt --manifest-path rust/Cargo.toml` and `cargo test --manifest-path rust/Cargo.toml`.

Keep the diff to the files the change needs. Do not reformat unrelated code, and do not commit `google-services.json`, `GoogleService-Info.plist`, a keystore, an `nsec`, or anything under `rust/target/`.

`tool/release.sh` tags a tester build. Leave that to a maintainer.

## Security

Do not open a public issue for a vulnerability that could leak a key, reveal a preimage, or show a trade's chat to someone who is not a party to it. Use [GitHub private vulnerability reporting](https://docs.github.com/en/code-security/security-advisories/guidance-on-reporting-and-writing-information-about-vulnerabilities/privately-reporting-a-security-vulnerability) for this repository. Include the screen, the call, and the result. Leave out live secrets.
