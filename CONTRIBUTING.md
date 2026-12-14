# Contributing to TermCode

Thanks for wanting to help! This file is the short version of everything
you need to get a change in.

## Setup

1. Install the [Flutter SDK](https://docs.flutter.dev/get-started/install)
   (stable channel).
2. Clone the repo and run:

```sh
flutter pub get
flutter run        # on a connected Android device or emulator
```

The repo is self-contained: Android config, proot binaries (`jniLibs`),
fonts and the two vendored packages (`packages/re_editor`, `packages/xterm`)
are all committed. If you ever regenerate `android/` with `flutter create`,
run `sh tool/android_setup.sh` once to re-apply the manifest and jniLibs
setup.

## Before you open a PR

`flutter analyze` and `flutter test` must both pass — CI runs exactly these
two. Also run `dart format lib test` on the files you touched; keep the
existing comment style (explain *why*, not *what*).

- **Bug fix**: add a test that fails without the fix where practical.
- **New feature**: open an issue first with a short plan — the app has an
  opinionated, minimal UI (one ChangeNotifier state, JSON-driven design
  tokens), and large features are easier to land when shaped early.
- **Keep the app Android-first.** The terminal, Git and preview are real
  dart:io implementations; web/desktop shims are not a goal.

## Code map

New to the codebase? Start here:

| Path | What it is |
| --- | --- |
| `lib/state/app_state.dart` | All app state in one ChangeNotifier |
| `lib/storage/file_service.dart` | The seam every storage backend implements |
| `lib/git/repo.dart` | The pure-Dart Git implementation |
| `lib/terminal/ubuntu_service.dart` | Ubuntu container: download, unpack, proot launch |
| `lib/screens/editor_view.dart` | Editor, tab strip, terminal-as-tab |

## Commit style

Short subject line in the imperative ("Add sort to the file manager", not
"sorting added"). One topic per PR.

## Licence

By contributing you agree that your contributions are licensed under the
project's [MIT licence](LICENSE).
