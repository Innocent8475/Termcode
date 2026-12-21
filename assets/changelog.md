# TermCode — Changelog

Everything done on top of the v6 project, newest first — each entry carries
its app version: **v22 / 0.9.6** (storage back, terminal restore, stability),
**v21 / 0.9.5** (terminal polish, Nord default), **v20 / 0.9.4** (file
operations, clipboard), **v19 / 0.9.3** (languages), **v18 / 0.9.1** (native
Android text selection, project cleanup), **v13 / 0.9.0** (terminal UX, notification, VS Code-style
editor features), **v12 / 0.8.0** (Ubuntu 24.04.5 Noble, /home/dev,
fresh-install architecture), **v11.2 / 0.7.2** (root login, plain apt),
**v11.1 / 0.7.1** (groups, SFTP, terminal close, themes & fonts),
**v11 / 0.7.0** (normal user, file manager from /), **v10 / 0.6.0**
(terminal placement, ⋮ menu), **v9 / 0.5.0** (open-source release build),
**v8.1 / 0.4.1** (file manager, eruda), **v8 / 0.4.0** (review pass),
**v7.1 / 0.3.1**, **v7.0 / 0.3.0** (Ubuntu terminal container).

---

## v22 — Storage, sessions, stability (0.9.6)

### Storage
- **Internal storage is back** in the places list (and the folder picker):
  the phone's shared storage at `/storage/emulated/0`, browsable
  alongside the Ubuntu container and every FTP/SFTP connection, with
  copy/cut/paste between them in any direction. The first entry asks
  for the storage permission (All-files-access screen on Android 11+,
  the legacy runtime dialog on Android 10 and older) and a denied grant
  shows a clear message instead of a silent empty folder.
- The manifest carries `WRITE/READ_EXTERNAL_STORAGE` (bounded by
  maxSdkVersion) and `MANAGE_EXTERNAL_STORAGE` again — nothing about
  file access was supposed to be removed.

### Terminal
- **Terminal tabs survive the app being killed.** When the app goes to
  the background (or is swiped away) the scrollback of every live
  session is snapshotted; the next launch restores one fresh shell per
  saved tab with that content replayed, in the folder it was started in.
  The keep-alive service still keeps the real processes running while
  it can — the snapshot covers the case it cannot (a real process kill).
- Session restore also brings back the terminal view state: when the
  terminal was on screen at exit, it is on screen again after relaunch.
- "New terminal session" is the only terminal entry in the palette, the
  editor menu and the welcome screen: it opens a new shell, or brings
  the running ones back in front. The separate "Terminal" entry that
  only toggled the view was removed.

### Files
- The file manager remembers its place again: `fmLastSource` and
  `fmLastPath` are real persisted settings (they were written through
  `setSetting` but had no default entry, so a restart always forgot
  them).
- Terminal scrollback option list now includes 10 000 lines.

### Fixes
- About page reports the real version (0.9.6, not the stale 0.9.0).
- Terminal sessions auto-start guard simplified (the restore path no
  longer races the view mount).

---

## v21 — Terminal polish (0.9.5)

### Terminal
- Line-wrap behaviour: long lines wrap at word boundaries, the wrapping
  branch handles the frozen-cursor-at-wrap case, and resizing the view
  re-syncs the pty (no more disappearing lines after a font change or
  drawer drag).
- The welcome banner prints only on explicitly requested shells; a
  plain open starts at a bare prompt.
- Nord is the default dark theme (light default unchanged); the splash
  screen follows the theme. Cascadia Code and IBM Plex Mono are the
  default editor/terminal fonts.
- "Import files" picker lands in the Ubuntu home folder by default.

### Files
- SFTP/FTP symlink entries show their link indicator and resolve when
  opened; broken links show as files with a clear error on open.

### Editor
- Dirty buffers survive app kills, workspace switches and container
  reinstalls: text is stashed per workspace and restored with cursor
  position, the tab staying dirty.
- Go-to-line from search results places the cursor on the exact column
  and centers it.
- Settings search now finds every settings row; text size is a slider
  (Settings → Appearance). `config.json` can be opened in the editor and
  edited/reset from Settings → About.

### Project
- README rewritten with honest feature list; screenshots show the real
  app; app icon refreshed; welcome screen for the empty editor.

---

## v20 — File operations & clipboard (0.9.4)

### Files
- The clipboard is immutable: copying a path list takes its own copy, so
  a caller mutating its list afterwards cannot corrupt an active paste.
- Paste prunes clipboard entries whose source is gone before resolving
  names (one stale path cannot abort the whole paste).
- A cut into the same folder is a no-op instead of "name copy"
  duplicates; a folder cannot be moved into itself (skipped with the
  rest still pasting).
- Failed items keep the clipboard; pasted ones drop off it.

---

## v19 — Languages & highlighting (0.9.3)

### Editor
- Vue uses the real Vue grammar (with sublanguage registration), JSX/
  TSX resolve to the JS/TS grammars, HTML and XML are distinct
  languages, and framework files (package.json, Dockerfile, …) get
  their framework's logo in the tree.
- Every supported language has a devicon logo in the editor title bar.

---

## v18.1 — White terminal fix (0.9.2)

### Bug fix
- **The terminal tab rendered blank/white** right after v18: the selection
  overlay resolved the viewport's render object during the first build,
  before the viewport was mounted, tripping the null assertion in
  `TerminalViewState.renderTerminal` — the exception killed the whole
  terminal subtree. The overlay now resolves the render object lazily,
  only once a selection exists (long after mount). Guarded by a new
  widget test that pumps the real TerminalView and fails on the old code.

## v18 — Native Android text selection (0.9.1)

### Terminal
- **Real Android-style text selection:** long-press (or double-tap)
  selects the word under the finger; the still-pressed drag extends the
  selection word by word. Two drag handles refine either end across
  lines and scrollback, and a floating Copy / Paste / Select all toolbar
  follows the selection. A plain touch drag now scrolls (native
  behavior) instead of starting a selection; mouse drag-select keeps the
  classic terminal convention.
- Removed the custom top selection bar with its "Select" / "Clear"
  buttons — the toolbar now appears attached to the selection itself.

### Project
- **Cleanup:** the delivered snapshot no longer includes `.git`
  history, `build/`, `.dart_tool/` or `.flutter-plugins-dependencies`
  (1118 files / 17 MB → 304 files / 8.4 MB). The Kotlin tombstone at
  `com/example/termcode/MainActivity.kt` from v17 is kept.

---

## v13 — Terminal & editor polish (0.9.0)

### Terminal
- **Plain prompt:** `root@ubuntu:~$` — the red coloring and the `1, 2, 3…`
  command counter are gone. The prompt now reads exactly like a stock
  Ubuntu root shell.
- **New welcome message** with the full get-started guide (apt update,
  tools, languages, search, remove, ~/storage/downloads).
- **Fixed text selection:** dragging now selects characters precisely
  where the finger goes — the same behavior as the editor tabs (long-press
  still selects a word). A new Select action clears the old selection to
  start a fresh one.
- **The extra-keys row (Ctrl / Tab / arrows…) has a solid background** —
  terminal content no longer scrolls visibly behind it.

### Terminal notification & background service
- **Actions on the running notification: Exit** (closes every session and
  the service) and **Acquire wakelock** — a real `PARTIAL_WAKE_LOCK`, so
  apt upgrades, builds and git clones keep running with the screen off.
  The label toggles to Release wakelock while held.
- **The notification icon is the app's own terminal glyph** — the old
  Android "download" system icon is gone.
- **The notification cannot be dismissed** while terminals run (`ongoing`
  + foreground service), and the service survives task removals — an
  accidental swipe of the notification or the app does not kill the
  shells; reopening the app brings back the sessions.

### Editor, VS Code style
- **Color decorators:** every color value in code — `#FF5733`,
  `rgb(255, 87, 51)`, `hsl(11, 100%, 60%)` and the 147 CSS named colors —
  gets a colored swatch rendered directly beside it.
- **JavaScript ecosystem support:** React/JSX and Vue keywords and members
  in autocomplete (hooks, `ref`/`computed`/`defineProps`, express `req`/
  `res`, `fs`/`path`/`http`), snippets for React components, Vue 3
  `<script setup>`, Node HTTP/express/file APIs, and `.vue` / `.astro` /
  `.svelte` file recognition.

### Files & navigation
- **The file manager remembers the last browsed folder** — reopening it
  returns to that directory (per source: internal, Ubuntu, FTP).
- **"Open in Terminal" now closes the file browser page** — the terminal
  replaces it instead of lingering underneath.
- **Preview browser: the URL is editable** — tapping the title opens the
  sheet, where the current URL can be edited and navigated to.
- **Find & replace popup: 2×2 button grid** — Find | Next on the first
  row, Replace | Replace all on the second.

### About page
- **Settings → About → Changelog:** a dedicated page now renders this
  changelog (shipped as an asset) with proper Markdown formatting.

---

## v12 — Ubuntu 24.04.5 LTS, /home/dev, fresh-install rebuild (0.8.0)

This is a fresh release: the preview build is uninstalled first, and this
version installs from scratch. No migration code for old preview
containers is included or needed.

### Ubuntu 24.04.5 LTS (Noble Numbat)
- **The container is now the official `ubuntu-base-24.04.5-base-<abi>.tar.gz`**
  from cdimage.ubuntu.com (arm64 default, armhf and amd64 selected by the
  device ABI). The published SHA-256 of every image is shipped in the app
  and checked on every install — on top of the live SHA256SUMS fetch — so
  verification works even when the checksum list cannot be fetched.
- **The extract acceptance test now pins the release itself:** the image
  must contain `VERSION="24.04.5 LTS (Noble Numbat)"` with
  `VERSION_CODENAME=noble` in `/etc/os-release`, and the Noble deb822
  sources file `etc/apt/sources.list.d/ubuntu.sources` — a renamed older
  image or a jammy/noble mix cannot pass as ready. `cat /etc/os-release`
  in the terminal reports Noble 24.04.5.
- **Verified against the real image end-to-end:** checksum, system-tar
  extraction, the pure-Dart fallback extractor (2562 files, 194
  symlinks, 0 errors, no PAX junk), Noble-only apt suites, and the
  interrupted-install behaviour.

### The sudo failure, and the architecture that replaces it
- **Root cause of `/usr/local/bin/sudo: exec: /opt/termcode/proot: not found`:**
  the wrapper re-launched a *host* proot binary from *inside* the outer
  proot session, bound in via `-b hostlibs:/opt/termcode`. PRoot does not
  support running nested like that (it refuses a second translation
  layer), so the shim's exec failed at the loader. The whole "normal
  user + fake sudo" stack (v11–v15) was fighting the platform: PRoot has
  no setuid binaries, so no real sudo can exist inside the container.
- **Final architecture: the shell logs in as root** (proot `-0`), exactly
  like proot-distro's default. Plain `apt update && apt install git`
  works with no wrapper, no nested proot, no shim. The prompt is the
  classic red root prompt.

### The terminal starts in /home/dev
- **`/home/dev` is created on every fresh install** and is the default
  working directory of every terminal session (`-w /home/dev`,
  `HOME=/home/dev`), like a desktop user's project home. The editor and
  the file manager keep their own folders — the terminal location is
  independent. `~/bin` stays on PATH, Termux-style `~/storage/*` links
  are created in both `/home/dev` and `/root`.

### Removed obsolete components
- Ubuntu 22.04 download URL, build name and every "22.04" UI string.
- The sudo shim generator, the shim-deletion check and `hasSudoShim`.
- The v11–v15 migration machinery: `.user-setup` marker,
  `ensureUserSetup`, the `/home/user` → `/root` file migration, and the
  `user` account concept with its `uidFromPasswd` helper.
- The hostlibs copies of proot/loader/loader32 that existed only to be
  exec'd by the shim (only the libtalloc SONAME copy remains, which the
  outer proot itself needs), and the `_chmodExecutable` helper that
  served them.
- `~/storage` links for the obsolete `/home/user`.

---

## v11.2 — Root login, plain apt, honest screenshots (0.7.2)

### Root, not "user + sudo"
- **The v11 experiment is retired.** PRoot runs everything with the app's
  single uid, so a normal user could never run a *real* sudo — v14's shim
  re-launched proot to fake root, and the first broken bind killed every
  `apt`/`dpkg` run ("superuser privilege required", then git/node/npm
  "command not found"). The shell now logs in as root (`-0`,
  `HOME=/root`): **plain `apt update && apt install …` works**, no
  second proot layer, no failure mode to hide.
- **The sudo shim is deleted** from existing containers on the next
  session (marker bumped to '3'), so it stops shadowing anything.
- **Nothing is lost:** old `/home/user` contents move into `/root` on
  upgrade (the old `.bashrc`/`.profile` are replaced — they pointed at
  sudo aliases). The red root prompt stays, `update` is now `apt update
  && apt upgrade -y`, and `~/bin` stays on `PATH`.
- **Storage links** are created for both homes — `/root` (the login
  home) and the legacy `/home/user` path if it still holds files.
- The welcome banner and the Settings terminal preview show the root
  prompt and plain apt commands.

### Screenshots
- **README screenshots replaced** with current ones: the editor
  (syntax-highlighted HTML with the Dracula theme), the terminal
  showing the container, the file tree, the "Open from" sheet and
  Settings — the two hero shots (editor, terminal) first.

### Stability
- Marker-versioned setup re-runs the idempotent `/root` migration when
  an older container (v11–v14) opens a session — no reinstall.
- Tests updated to pin the root launch (`-0`, `HOME=/root`, work dir
  `/root`), the plain-apt bashrc, and that no sudo shim survives.

---

## v11.1 — sudo, groups, SFTP, close & looks (0.7.1)

### The sudo fix
- **`sudo apt …` printed "exec: /opt/termcode/proot: not found".** Two
  kinds of paths meet in the shim: the exec'd proot path is translated
  by the outer proot (guest paths are right), but **env vars are never
  translated** — the inner proot is a host process whose linker reads
  `PROOT_LOADER` / `LD_LIBRARY_PATH` / `PROOT_TMP_DIR` against the HOST
  filesystem. The shim now carries the real host paths, and the setup
  marker is versioned so existing installs get the fixed shim without a
  reinstall. `sudo -i` and `sudo su` open the root shell as before.

### The groups fix
- **`groups: cannot find name for group ID 3003/9997/…`** on every
  login. The gid enumeration now reads `/proc/self/status` (a plain
  file — the shell-based `id -G` failed on some devices, and the old
  one-shot latch then suppressed every retry), the well-known Android
  gids are always merged in, and the sync only counts as done when the
  group file really carries every gid.

### SFTP: no more permission denied where others connect
- **Keyboard-interactive auth.** dartssh2 only tries it when a handler
  is set, and many servers (Termux's sshd with PAM among them) accept
  *only* keyboard-interactive — clients that speak it connect, we died
  with "permission denied". The hidden prompts are now answered with
  the saved password, exactly what ssh does.
- **A start-folder that refuses to list** (`/` on some servers) falls
  back to the user's home, like every desktop client.
- **Clearer failures:** no credentials saved says so; a rejected login
  names the account instead of a raw library message.

### Terminal close
- **Closing the last session no longer spawns a new one.** The
  auto-spawn only runs while the terminal view is actually on screen —
  the close notification used to land first and resurrect a shell every
  time.

### Looks
- **7 new themes:** Dracula, Nord, Tokyo Night, One Dark, Gruvbox
  Dark, Solarized Light and Catppuccin Mocha (12 total).
- **5 new code fonts:** DM Mono (with Medium), Cousine (with Bold),
  Share Tech Mono, VT323 and Cutive Mono (14 total, all SIL OFL via
  the Google Fonts repo).

---

## v11 — A normal user, the whole filesystem, real tabs (0.7.0)

### Terminal: `user`, not `root`
- **Why it was root:** PRoot cannot run setuid binaries, so a normal
  account could never elevate with the real sudo package — faking root
  for everything was the shortcut. **Now fixed:** the shell logs in as
  `user` (uid 1000, home `/home/user`), and a `sudo` shim re-runs commands
  through the bundled proot with a fake root id, which is exactly what
  apt/dpkg check. `sudo apt install git` works like on a desktop;
  `sudo -i` gives a root shell (red prompt). No password — the container
  only ever has the app's own privileges anyway.
- **Old installs migrate on the next session**: everything from /root
  moves to /home/user, no file is lost.
- The user's prompt is green, root's is red; the welcome text shows the
  sudo-first commands.

### File manager: the whole system
- **Ubuntu is browsed from `/`** now (bin, etc, home, usr …), not from
  the home folder — no auto-navigation, like any Linux file manager.
- The bar reads **Cancel / Open** (a selection: Cancel / Open / Cut /
  Copy); **Paste appears only while the clipboard actually holds
  something**, never as a dead disabled button.
- **Open behaves like a picker**: one entry opens it (file in the editor,
  folder as the project) and closes the manager; several entries open
  every file as tabs of one project.
- **Cut entries stay dimmed** (tree and file manager) until they are
  pasted; **cut + paste into the same folder is a no-op** instead of
  renaming everything to "name copy".

### Terminal as a tab, for real
- **"Terminal" shows the terminal tab** — it only starts the very first
  session when none exists. Extra shells come from "New terminal session"
  (⋮ menu, palette) or a **long-press on a session pill** (New / Close /
  Close all). No more bash-session pile-up from every menu tap.
- **Tapping the active file tab while the terminal is on screen switches
  back to the file** (the pill used to be a no-op — the view was stuck),
  and while the terminal is shown no file pill is highlighted: exactly
  one active tab at a time.

### Preview tabs
- **An opened-but-untouched file no longer lingers**: it opens as a
  *preview* tab (italic) and is replaced by the next opened file.
  **Editing it, re-opening it or "Keep open" (tab long-press) pins it.**
  The restored session contains only tabs that earned their place.

### Find & replace: a real popup
- The bar that covered the code is gone — **a dialog over the editor**
  with both fields (find pre-filled from the selection), the match
  count, Aa / .* toggles and Previous / Next / Replace / Replace all.
  The editor behind highlights the matches and scrolls to them;
  closing the popup clears them.

---

## v10 — Terminal as the only placement, ⋮ menu (0.6.2)

### Terminal
- **Always a tab.** The bottom drawer placement is gone (Settings →
  Terminal → Placement with it): sessions are pills in the editor tab
  strip, one ⋮-menu entry, one behaviour.
- **"Terminal" now means a NEW session.** The header's terminal button
  became a normal ⋮ more menu (Save, Save all, New file, Run/preview,
  Find in file, Terminal, Command palette, Settings, Exit). Every
  Terminal tap opens a fresh bash tab — that is the design; hide the
  view by tapping a file tab.
- **No more terminal restore.** Sessions are never reloaded from the
  previous run anymore — opening the terminal always starts fresh; the
  stale "termSessions" preference is cleaned up on boot.
- **The pane's toolbar is gone** (New / Paste / Minimize at the top):
  the terminal view is just the terminal now.

### Ubuntu install flow (the big fix)
- **The installer never showed in tab mode**: after agreeing to "Set up
  Ubuntu?" nothing appeared — the terminal surface was only built with
  live sessions, so the download ran invisible and the finished
  container never auto-started a shell. The surface now shows for the
  installer and "Starting the shell…" too.
- The installer has a **"Set up Ubuntu" button** (and Retry after a
  failure) instead of the dead-end "close and reopen it to set up".
- The progress bar resets between phases: "Extracting…"/"Verifying…"
  now show an indeterminate bar instead of a frozen 100% from the
  download.

### Storage layout
- **`~/storage` stays normal; only the duplicate `~/shared` is removed**
  (cleaned up on upgrade). `~/storage/shared|downloads|dcim|…`, the
  container-root `/shared` shortcut and the Termux paths `/sdcard`,
  `/storage/self/primary` all stay. "Open in Terminal" on a shared-storage
  folder now starts in the real `/storage/emulated/0/…` path. The exact
  link set is pinned by `test/storage_links_test.dart`.

### Menus
- **Explorer ⋮ menu: "Open in Terminal"** added (the menu with Close
  folder) — a shell in the project root, like the tree's folder
  long-press.

### Settings
- **Pinch to zoom is opt-in** (Settings → Editor, off by default); the
  pointer listener is not even in the tree while it is off.

### Repo
- README gallery replaced with five current screenshots.

## v9 — Open-source release build (0.6.0)

### Fixes
- **Settings headers: the row keeps the status-bar inset.** The solid
  background now fills the status-bar area while the back button and title
  sit below it, exactly like before — only the fade was replaced by the
  solid colour.
- File manager: cutting/copying a multi-selection no longer leaves the
  bottom bar stuck in "selected" mode (the selection is cleared with the
  flags).
- Command palette: the terminal entry says "Hide terminal (minimize)" in
  the tab placement too (it watched the drawer flag only).
- A generated `GeneratedPluginRegistrant.java` that had leaked into
  `android/app/src/main/java` (a build artifact) is removed from the repo.

### Features
- **Paste button in the terminal** (drawer header and tab toolbar): paste
  from the clipboard without selecting text first — copy stays in the
  selection toolbar, as in real terminals.
- **Pinch to zoom the editor font** (10–24 pt): two fingers, like every
  mobile editor. Implemented as a raw pointer listener, so taps, drags and
  selections are untouched.
- **Case ops and sort lines** in the command palette: uppercase / lowercase
  / title case selection (whole file when nothing is selected), sort
  lines A→Z.
- **File manager sort** — name / date / size / type from the ⋮ menu, the
  same order as the project tree (one shared comparator, folders first).
- **Word count** in the file info sheet (lines / words / characters).
- **File manager in the command palette.**
- Whole codebase run through `dart format` (tall style) — 35/35 tests
  pass, `flutter analyze` clean; the one-line guard style is kept and
  documented in `analysis_options.yaml`.

### Open-source release
- **Package name `com.termcode.beta`** (namespace, applicationId, Kotlin
  package moved with it).
- **New launcher icon** from the supplied artwork: legacy PNGs for every
  density plus an adaptive icon (Android 8+) with the artwork inside the
  safe zone.
- **MIT LICENSE**, **CONTRIBUTING.md** and a rewritten **README**
  (features, build-from-source, project layout, FAQ incl. why
  targetSdk 28), plus a screenshot and a proper `.gitignore`.

## v8.1 — File manager, terminal as a tab, eruda console

### File manager (Files)
- **A real file manager, not a picker**: browse every storage — internal,
  FTP/FTPS/SFTP and the Ubuntu container — with files *and* folders.
  Long-press any entry for the menu: open, open as project, **Open in
  Terminal** (internal/Ubuntu folders), cut, copy, rename, copy path,
  details, delete. Multi-select: tap-select once something is selected,
  or "Select everything here" from the ⋮ menu.
- **Copy / cut / paste across storages in any direction**: storage → FTP,
  FTP → Ubuntu, Ubuntu → storage, anything to anything. The clipboard
  remembers which storage the files came from (the project tree's
  clipboard too — copy on FTP in the manager, paste into the local
  project tree and vice versa).
- **Symlink indicators** everywhere (tree, browser, manager): links like
  `/sdcard` or `~/storage` get an arrow badge, file links are dimmed,
  folder links resolve through. The details sheet says "Symlink to …".
- **New file / new folder / paste** directly in the manager; a paste
  button with the clipboard count sits in the bottom bar.
- **FTP/SFTP connecting shows a spinner** over the list instead of a
  frozen screen.

### Terminal
- **Terminal as a tab (new default)**: terminal sessions appear as pills
  in the editor tab strip, like open files; × closes that session, + New
  starts another. Switch to the old bottom drawer in
  Settings → Terminal → "Open terminal as" — the visible state carries
  over when you switch.
- **Minimize, never kill**: the header terminal button and the Minimize
  button only hide the terminal — the shells keep running (and keep the
  keep-alive notification while the app is backgrounded). Sessions end
  only through their tab's × or a container reinstall. Before, hiding
  the drawer killed every shell.
- **Selection toolbar like the editor's**: the same dark floating
  toolbar (copy / paste / select all / clear) instead of the old bottom
  chip bar.
- **Termux-style storage links, for real**: `/sdcard`,
  `/storage/self/primary`, `/shared` and `~/storage/{shared,downloads,
  dcim,pictures,music,movies}` are real symlinks in the rootfs — visible
  in the file manager and resolvable by git / node / anything apt
  installs. `~/bin` is on PATH for your own scripts.
- **Scrollback setting applied** (it was silently ignored; the buffer
  was always 10 000 lines).

### Preview (the browser)
- **eruda console**: the ⋮ menu has "Console (eruda)" — the full mobile
  web console (log, network, elements, resources), open and close from
  its own button in the page. No more half-console strip.
- **⋮ menu instead of icon clutter**: phone / desktop layout, eruda
  console, forward, open in the system browser, reload.
- **Browser-style error handling**: only main-frame failures show the
  error page (with Retry); missing favicons / blocked subresources no
  longer break the preview with unrelated errors.
- **"Open in browser"** hands the preview URL to the system browser
  (`url_launcher`; manifest queries for Android 11+ visibility).

### Editor & settings
- **Run/preview button is normal again** — same quiet style as the
  terminal button (the blue accent fill is gone).
- **Slim mobile scrollbars**: 3 px rounded thumbs that fade in while
  scrolling (Acode-like), replacing the long always-on desktop bars —
  both axes.
- **Settings search bar**: type "font", "wrap", "ubuntu", "token"…
  results are live switches for toggles and links into the right page.
- **Settings headers are solid** (with a hairline divider) instead of
  the transparent fade, on the settings home and every subpage.
- Remote videos are pulled and written asynchronously — a big clip no
  longer freezes the UI thread.
- Terminal status row / key bar hide while a terminal tab is active;
  `flutter analyze` clean; 31/31 tests pass (7 new for v8.1).

## v8 (review pass)

- **Terminal setup is a confirm popup.** Opening the terminal without Ubuntu now asks first
  ("About 26 MB will be downloaded, checked and unpacked") and only downloads after
  you tap Download. No download button inside the drawer anymore; it shows progress, and Retry only after a failure.
  Every entry point (header button, Tools, command palette, "Open in Terminal") uses the same flow.
- **Ubuntu download is verified and resumable.** The image is checked against Ubuntu's published
  `SHA256SUMS`; a mismatch deletes the file and reports it. An interrupted download continues from where it stopped
  (HTTP Range) instead of starting over.
- **apt works cleanly under PRoot:** `APT::Sandbox::User "root"` is written into the container.
- **Richer terminal welcome:** version, where phone storage is mounted (`/shared`), first-run commands.
- **SFTP bug fixes.** Error messages printed `Closure: ...` instead of the real reason (string
  interpolation). The "accept any host key" switch was ignored by the real connection; it only affected Test.
- **SFTP host keys: trust on first use.** The first connection pins the server key; a changed key is refused with a clear message
  unless "Accept a changed host key" is on. A "Forget" row in the connection form clears the pin.

## v7.1 — Fixes & features (latest build)

> Note: the workspace copy of the project was an older partial snapshot
> (missing `android/`, the Git panel, the vendored packages and the
> terminal wiring). This build starts from the complete v7.0 project with
> everything below on top.

### Fixed
- **Terminal after install**: when the Ubuntu download finished, the
  drawer kept showing the installer until the app was restarted. The
  drawer now listens to the Ubuntu service directly — install completes,
  the session starts, the terminal appears immediately.
- **Files looked "edited" on open**: the editor compared against the raw
  file text while re_editor normalises line endings (CRLF) while parsing,
  so freshly opened files showed as dirty. The dirty baseline is now what
  the editor actually shows. Regression test included.
- **Welcome message** replaced — package cheatsheet only, no "exit"
  hint line. `apt remove` is used because `apt del` is not a real command.

### Terminal
- **Lazy lifecycle**: no session runs until the terminal drawer is opened;
  closing the drawer kills the shells — nothing keeps running hidden.
- New terminals always start at the container's **/root**; the
  "Start in project folder" setting was removed.
- **Open in Terminal**: long-press a folder in the tree → new session
  with its working directory right there.
- **Background keep-alive**: while a session runs, a quiet Android
  foreground service (notification) keeps the app process — and every
  proot shell in it — alive in the background or after an accidental
  swipe-away. Reopening after a kill restores the tabs with their
  scrollback ("— session restored, the shell restarted —"); leftover
  headless shells are cleaned up on restart.
- **Text selection**: drag to select now brings up an action row —
  Copy, Paste, Select all (whole buffer, scrollback included), Clear.
- **Concurrent sessions** made obvious: "+" is a proper "New" tab chip.
- Toolbar buttons (copy / paste / resize / hide) are spaced out instead
  of jammed together.
- Default terminal font size **12** (editor **14**); installs still on
  the old defaults migrate automatically, deliberate choices stay.

### Container storage
- `/storage/emulated/0` is **also bound inside the container** at its
  normal path (what Termux users expect when they `cd` around).
- `/shared` is now a **real symlink in the rootfs** — visible in the
  in-app file browser (bind mounts alone are invisible there), created
  at the container root and in the home the browser opens.

### Editor
- **Images and videos open in viewer tabs** in the editor area: zoom/pan
  for images, play/seek for videos (`video_player` added — the first
  build fetches a new native plugin). Files on FTP/SFTP are pulled
  through the connection first.
- **Tab strip auto-scrolls** so the last opened tab is always visible.
- The **run/preview button** uses the accent blue instead of the black
  fill.

### Files & navigation
- **Folder picker shows files** (dimmed, not selectable) so you can see
  what is inside a folder before choosing it.
- **File-type icons** throughout tree and browser: per-language coloured
  code icons for dart/html/css/js/ts/py/rs/go/c…, plus video, music,
  image, archive, PDF, font and git-file glyphs.
- The sidebar's top icon rail (files / search / git / outline / recent /
  more) **scrolls horizontally** instead of jamming together on narrow
  screens.

### Quality
- `flutter analyze`: clean. Tests: **24/24 pass** (3 new:
  media viewer mapping, dirty-baseline regression, font-size migration).

## v7.0 — Ubuntu terminal container

### Terminal: real Ubuntu on Android
- bash runs inside a full Ubuntu 22.04 userland via **proot** (proot +
  loader + libtalloc + libandroid-shmem bundled as jniLibs for arm64,
  armeabi-v7a and x86_64).
- Rootfs (~26 MB) is **downloaded and unpacked on first terminal open**,
  with live progress; the drawer shows the installer until it is ready.
- Android shared storage is mounted at **/shared** inside the container.
- DNS (`resolv.conf`) is derived from the device's DNS with public
  fallbacks; a friendly prompt and aliases (`ll`, `la`, `update`) are
  written to the container's `.bashrc`.
- The app's Android group IDs are synced into the container's
  `/etc/group` so bash stops printing
  `groups: cannot find name for group ID …`.

### Tar extractor (rootfs unpacking) — rewritten and hardened
- Understands **PAX and GNU tar records** — no "PaxHeaders" junk files are
  ever extracted (previously they polluted the rootfs).
- Extracts in a **background isolate** so the UI never freezes, with a live
  progress report.
- Preserves **setuid/setgid bits** in the mode pass.
- A corrupted header aborts with an error instead of scraping junk.
- The container is only marked ready after **key files are validated**
  (missing-file detection, optional full-rootfs junk scan).

### proot reliability fixes
- `--link2symlink`: Android SELinux denies apps the `link(2)` syscall dpkg
  uses for its status-database backup — without the flag `apt`/`dpkg`
  failed with EACCES. With it, package management behaves exactly like on
  a real system.
- `libtalloc.so.2` is copied under its real SONAME into the app's
  hostlibs dir (jniLibs naming rules) so `LD_LIBRARY_PATH` finds it —
  the old `LD_PRELOAD` trick leaked into the container and printed
  errors on every shell.
- **SIGWINCH is sent manually** after every resize (flutter_pty only
  updates the kernel window size) and the pty size is synced after the
  first layout — previously typed lines seemed to disappear because the
  shell kept wrapping at 80 columns.

### Storage location
- The rootfs, home and config live in the app's **internal storage**
  (`/data/data/<package>/files`): the shared `Android/data` folder is
  noexec and case-insensitive, so proot could never run from there.
- One-time migration carries config/themes/home files over from the old
  shared-storage location and deletes the useless legacy container.
- To keep executing binaries from internal storage the app **targets
  API 28** (same reason Termux does); compileSdk stays current.

### Editor / terminal rendering (vendored forks)
- **xterm 4.0.0 fork** (`packages/xterm`): long lines wrap **whole words**
  to the next line instead of splitting them mid-word.
- **re_editor 0.10.0 fork** (`packages/re_editor`): adds a `fontWeight`
  field to `CodeEditorStyle` so the terminal/editor can use Medium fonts.
- `CabinetGrotesk` UI font and additional bundled code fonts.

### App wiring
- `MainActivity` exposes a **native env channel** (native library dir, ABI,
  64-bit) so Dart knows which rootfs to download and where proot runs.
- The Ubuntu home is browsable in the app: **Open from → Ubuntu**
  (app-private; other apps can't see it; symlinks show).
- Terminal settings: font family (or follow the app font), weight, size,
  word wrap, scrollback, extra-keys row.
- Tests added: `tar_extract_test` (14 cases), `word_wrap_test`.

---
