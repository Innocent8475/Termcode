<p align="center">
  <img src="docs/screenshot-1.jpg" width="180" alt="TermCode screenshot" />
  <img src="docs/screenshot-2.jpg" width="180" alt="TermCode screenshot" />
  <img src="docs/screenshot-3.jpg" width="180" alt="TermCode screenshot" />
  <img src="docs/screenshot-4.jpg" width="180" alt="TermCode screenshot" />
  <img src="docs/screenshot-5.jpg" width="180" alt="TermCode screenshot" />
</p>

# TermCode

A code editor and Linux terminal for Android. Open a folder from device
storage or FTP/FTPS/SFTP, edit with a real code editor, commit with real
Git, run it all inside a built-in Ubuntu container — no root needed.

One app, everything on your phone:

| | |
| --- | --- |
| **Editor** | 25+ languages, autocomplete, code folding, find/replace, multi-tab, comment toggle, duplicate line, sort lines, case ops, opt-in pinch-to-zoom |
| **Files** | Full file manager: internal storage, FTP/FTPS, SFTP and the Ubuntu container — copy, cut, paste and delete *across* storages in any direction |
| **Git** | Pure Dart: init/clone, stage, diff, commit, branches, history, push/pull over smart HTTP and SSH |
| **Terminal** | bash as root in a real Ubuntu 22.04 userland (proot), multiple sessions, plain `apt install`, Termux-style storage links |
| **Preview** | HTML/Markdown/SVG in a WebView: live reload, desktop/mobile layout, eruda console, open in browser |

TermCode is for working on real projects on a phone: pick a folder, get a
sidebar tree, a tab strip, a status row and a command palette — the whole
workflow, not a toy.

## Get it

Prebuilt APKs are on the [releases](../../releases) page. The app is
Android-only by design: the terminal (PTY), the Ubuntu container and the
preview server need dart:io, FFI and background processes a web build cannot
offer.

## Build from source

Requirements: the [Flutter SDK](https://docs.flutter.dev/get-started/install)
(stable channel) and an Android device or emulator.

```sh
flutter pub get
flutter run              # debug, on a connected device
flutter build apk        # release APK (unsigned debug key by default)
```

Everything needed ships in the repo: Android manifest, MainActivity and the
proot binaries under `android/app/src/main/jniLibs` (arm64, arm, x86_64), the
UI font, nine bundled code fonts and the two vendored packages
(`packages/re_editor`, `packages/xterm`). No extra setup step.

```sh
flutter test             # unit tests
flutter analyze          # lint (CI runs both)
```

## Highlights

### Editor that behaves like an editor
re_editor under the hood: autocomplete with language keywords, folding from
the gutter, find and replace, per-language comment tokens, smart bracket
closing. Opt-in pinch-to-zoom for the code font (Settings → Editor). Long-press
a selection for the mobile toolbar. Slim scrollbars that fade in only while
scrolling, like mobile editors should. Files and unsaved text survive an app
restart.

### File manager across every storage
Browse internal storage, any number of FTP/FTPS/SFTP servers and the Ubuntu
container home in one file manager — with files *and* folders, multi-select,
new file/folder, rename, delete, and copy/cut/paste between storages in any
direction (storage → FTP, SFTP → Ubuntu, anything → anywhere). Symlinks get
an arrow badge; `~/storage/downloads` in the container opens the real phone
folders through them.

### Real Git, pure Dart
The Git panel works on the folder you have open — no external app, no
server. Stage, unstage, discard, diff, commit, switch branches, browse
history, clone, push and pull (smart HTTP or SSH, password or key).
Commits are byte-perfect against real `git` — the object model, index and
pack handling are implemented in `lib/git/`.

### A terminal that is actually a terminal
bash inside a genuine Ubuntu 22.04 userland via proot (binaries bundled in
the APK; ~26 MB rootfs downloaded on first open, checksum-verified and
resumable). Your phone storage is mounted inside the container at the paths
Termux users expect — `/sdcard`, `/storage/emulated/0`, `~/storage/*` — so
`cd ~/storage/downloads && git clone …` just works. `apt update && apt
install nodejs git` gives you a real toolchain.

Multiple sessions, each one a tab in the editor area next to your files —
the terminal keeps running while you edit. The shell logs in as root: PRoot
cannot host a real privilege-separated sudo, so v15 dropped that experiment
and let `apt install …` work directly, like on any root shell.

"Terminal" in the ⋮ menu opens a new bash every time. Minimizing never kills
the shells: a quiet foreground service keeps the process alive in the
background while you work elsewhere on the phone. Long-press a folder →
"Open in Terminal" starts a shell right in it.

### Preview like a small browser
A local HTTP server serves the open file (also from FTP) in a WebView:
progress bar, back/forward stack, reload-on-save, a browser-style error page
for real failures (subresource noise is ignored), phone/desktop layout, the
[eruda](https://github.com/liriliri/eruda) web console with one tap, and
"open in the system browser".

### JSON-driven design
Radii, sizes, spacing and motion live in `assets/config/app_config.json`;
every colour in `assets/themes/*.json` (five themes ship). Editable copies
land in the app's private folder on first run — Settings → About → "Reload"
applies changes without a rebuild.

## Project layout

```
lib/config     app_config (JSON-driven UI), paths, config service
lib/theme      colours, text styles, theme builder, editor fonts
lib/storage    FileService seam: Local, FTP(S) client + service, SFTP, models
lib/git        pure-Dart git: objects, index, refs, pack, repo, transport
lib/preview    local HTTP server, markdown page, eruda hook
lib/terminal   pty session, Ubuntu container service, keep-alive channel
lib/state      AppState (one ChangeNotifier), Settings
lib/screens    workspace, sidebar, editor, git panel, preview, palette,
               file manager, terminal, settings/*
packages/      vendored forks: re_editor, xterm (see forks/README notes)
android/       manifest, MainActivity (env + keep-alive channels),
               TermKeepAliveService, jniLibs (proot, loader, libtalloc,
               libandroid-shmem for arm64/arm/x86_64)
```

The two vendored forks exist because upstream lacked a `fontWeight` field
in `CodeEditorStyle` and word-boundary wrapping in the terminal — both are
small, commented patches; upstreaming is a long-term goal.

## FAQ

**Why targetSdk 28?** The Ubuntu rootfs must be *executed* from the app's
internal storage (`/data/data`), and Android 10+ SELinux blocks that for apps
targeting API 29+ (the W^X rule). Termux ships for the same reason with
targetSdk 28. TermCode is distributed as a direct APK, not through Google
Play, so the Play targetSdk requirement does not apply.

**Where do my FTP/Git passwords live?** In the app's private storage
(`shared_preferences`), never uploaded anywhere. On Android no other app can
read them; on a rooted device, treat them as readable.

**How is the Ubuntu container removed?** Settings → Terminal →
"Remove Ubuntu" deletes the rootfs; nothing else is touched.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). `flutter analyze` and `flutter test`
must pass — both are quick.

## Licence

MIT — see [LICENSE](LICENSE). The bundled code fonts keep their own
licences (SIL OFL / MIT / public domain, listed in
`assets/fonts/README.txt`); the UI font Cabinet Grotesk is free for use.
eruda is loaded from a CDN at runtime and is not bundled (MIT, Liriliri).
