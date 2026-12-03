# TermCode

A VS Code style editor for Android: internal storage, FTP/FTPS/SFTP, real Git
(built in, no external app needed), HTML/Markdown preview and a real Ubuntu
terminal via proot.

## Setup
```
flutter pub get
flutter run          # android device / emulator
```
The `android/` folder ships complete: manifest permissions, the MainActivity
env channel and the proot binaries (jniLibs) are all included. The UI font
(Cabinet Grotesk, free) and nine code fonts are bundled.
`sh tool/android_setup.sh` only re-applies everything if you ever regenerate
`android/` with `flutter create`.

Android only: the terminal (flutter_pty), the Ubuntu container and the preview
server need dart:io / FFI, so there is no web build.

## What is in
- Editor (re_editor): 25+ languages, autocomplete, folding, find/replace,
  comment toggle, scrollable key bar.
- Storage: internal (All files access), FTP/FTPS (own client, passive mode,
  explicit + implicit TLS, MLSD/LIST) and SFTP (SSH, password or private key).
- Git, built in: works on the folder you have open. No `.git` there yet? The
  Git panel offers Initialize / Clone. Then: stage, unstage, discard, diff,
  commit, branches, history, push and pull — clone/fetch/push speak smart HTTP
  and SSH (git@… or ssh:// URLs, password or key). Everything is pure Dart;
  commits made here are byte-perfect and verified with real git.
- Terminal: bash inside an Ubuntu 22.04 container (proot + loader bundled in
  the APK, rootfs downloaded on first open, ~26 MB). Your storage is mounted
  at /shared and also at /storage/emulated/0 (what Termux users expect), and
  the Ubuntu home itself is browsable in the app:
  Open from → Ubuntu (app-private, other apps can't see it; symlinks show —
  including the shared → internal storage link). Terminal processes start
  only while the terminal drawer is open and end when it closes; while a
  session runs, a quiet foreground-service notification keeps the app (and
  every shell in it) alive in the background, and reopening after an
  accidental close restores the tabs with their scrollback. Multiple
  concurrent sessions run in tabs; long-press a folder → "Open in Terminal"
  starts a shell right in it, and selected text gets copy/paste/select-all
  actions.
  The rootfs unpacker understands PAX/GNU tar records (no "PaxHeaders" junk
  is ever extracted), validates key files and modes before the container is
  marked ready, and unpacks in a background isolate with live progress.
  proot runs with --link2symlink because Android SELinux denies apps the
  link(2) syscall dpkg uses for its status database backup — with it, apt,
  dpkg and the toolchain behave exactly like on a real system. Until Ubuntu
  is installed the terminal shows the installer. The rootfs
  lives in the app's internal storage (/data/data/<package>/files) — the
  shared Android/data folder is noexec and case-insensitive, so proot can't
  run from there. To keep executing binaries from internal storage the app
  targets API 28 (Android 10+ blocks that for API 29+ targets — the same
  reason Termux targets 28); compileSdk stays current. Storage access uses
  "All files access" (the classic one-tap permission is the fallback on
  Android 10-). Long terminal lines wrap whole words by default (word wrap
  can be turned off in Settings → Terminal → Long lines).
- Images and videos open in viewer tabs in the editor area (zoom/pan for
  images, play/seek for videos); the editor's tab strip scrolls to keep the
  last opened file visible.
- The terminal font (family, weight, size), the editor font weight and the
  code font are configurable in Settings; the terminal can follow the app's
  monospace font or use any bundled code font.
- Preview: local HTTP server + WebView for HTML/SVG/Markdown, reload on save,
  console, device widths.
- JSON driven UI: `assets/config/app_config.json` (radii, sizes, spacing,
  motion), `assets/themes/*.json`. Editable copies live in the app's private
  folder (`/data/data/<package>/files/config` and `/themes`, reached via
  Open from → Ubuntu → up, or `adb shell run-as`); About > Reload applies
  them.

## Layout
```
lib/config     app_config (JSON), app_paths, config_service, native_env
lib/theme      colours, text, theme builder, editor_fonts
lib/storage    FileService, Local, Memory, FTP(S) client + service, SFTP, models
lib/git        pure-Dart git: objects, index, refs, pack, repo, transport
lib/preview    local HTTP server, markdown page
lib/terminal   TermSession (pty + xterm), UbuntuService (proot container),
               TermKeepAlive (foreground service channel)
lib/state      AppState, Settings
lib/widgets    shared UI parts
lib/screens    workspace, sidebar, editor, git panel, preview, onboarding,
               palette, browser, settings/*, terminal drawer
android/       manifest, MainActivity (env + keep-alive channels),
               TermKeepAliveService, jniLibs (proot + loader
               + libtalloc + libandroid-shmem for arm64/arm/x86_64)
```

## Git details
- The Git panel is the third tab in the sidebar; the status bar shows the
  branch. Identity and remote login live in Settings > Git.
- `http://` remotes need no login for public repos; private ones want
  username + token (Settings > Git). `git@github.com:owner/repo.git` URLs
  use the SSH key pasted there.
- Tested against real git: init/add/commit (git fsck clean, git status parity
  for all XY codes), branch/checkout, clone/pull/push over a real smart HTTP
  server, pack round-trips that real git unpacks.

## Notes
- FTP/Git passwords are stored in plain shared_preferences (device-local).
- The Ubuntu container is removed via Settings > Terminal > Remove Ubuntu.
