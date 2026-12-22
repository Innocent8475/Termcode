# TermCode — Changelog

Release history, newest first. Versions here are the application versions
(the same numbers shown in Settings → About and used for the delivered
builds).

## 0.9.8 — Themes, workspace memory, settings structure

### Themes
- **Graphite theme added** — a soft graphite dark palette with muted blue
  accents.
- **Import themes directly:** Settings → Appearance → Import theme picks a
  theme JSON from any storage (internal, Ubuntu, FTP/SFTP), validates it,
  copies it into the app's themes folder and reloads the list — the
  imported theme appears immediately and is ready to use.

### Settings
- **New App section** for application-wide settings: the config file
  tools (edit / reload / reset), app text size, and reset all settings —
  moved together from About and Appearance instead of staying scattered.
- **Confirm before closing app** setting (App section, on by default):
  the Android back button at the root shows the exit confirmation while
  on; off means an immediate exit.
- **Fixed:** opening Edit config.json used to leave the settings page on
  screen behind the config editor. The editor now opens in front, with
  the settings page closed.

### Sidebar
- **Symbols is the last icon** in the editor sidebar rail, after More.
- **Fixed the swapped icons:** Git now shows the git icon and Symbols
  the symbols icon.

### Editor
- **Per-workspace tab state:** every folder remembers its own open tabs.
  Switching to another folder and back restores that folder's tabs
  exactly as they were left — workspaces never overwrite each other's tab
  state, and it survives app restarts.
- **Persistent cursor and scroll positions:** switching files and
  returning puts you back at the exact line, column and scroll position
  you left — per file, independent of the active tab, including after
  reopening the app.

## 0.9.7 — Licenses, AMOLED default, paste polish

### Licenses
- **Open-source licenses page** (Settings → About): every package
  TermCode is built from — direct pub dependencies, the vendored forks
  (xterm, re_editor, dev_icons) and the Flutter SDK — with its real
  license text, generated from the actual LICENSE files.

### Look
- **AMOLED is the default dark theme** (previously Nord): pure #000000
  for OLED screens. The launch splash sits on the AMOLED black background.

### Storage
- The Ubuntu source opens at the container home (/home/dev) instead of
  ~/storage.

### Terminal
- The first shell after the Ubuntu install greets with the welcome text.
- **Session restore renders cleanly:** the replay no longer stair-cases
  restored lines (bare line feeds are replayed as CRLF), and the fresh
  prompt is erased first.

### Onboarding
- The storage permission grant is an explicit step again, with the granted
  state shown in place.

### Files
- The sidebar tree's folder icon opens the file manager (clipboard-aware,
  paste bar included), not the folder picker.
- **Pasting consumes a copy:** the clipboard clears and the paste buttons
  disappear once the paste finishes.
- **Copy progress notification:** cross-storage copies show an Android
  notification with a real progress bar (total measured first, counted as
  files land), removed when the transfer finishes or fails.
- FTP/SFTP listings are always live, and restoring a session whose folder
  was on a connection checks the connection first — dead means the
  empty state, never a stale half-open project.

## 0.9.6 — Internal storage, session restore, stability

### Storage
- **Internal storage is back** in the places list and the folder picker:
  the phone's shared storage at /storage/emulated/0, browsable alongside
  the Ubuntu container and every FTP/SFTP connection, with copy/cut/
  paste between them in any direction.
- The first entry asks for the storage permission (All-files-access on
  Android 11+, legacy dialog on older), and a denied grant shows a clear
  message instead of a silent empty folder.

### Session restore
- Terminal sessions, their scrollback and the open folder/tabs come
  back after the app is killed; dirty buffers are stashed per workspace.

## 0.9.5 — Terminal polish, themes

- Long lines wrap at word boundaries in the terminal; resizing re-syncs
  the pty (no more disappearing lines).
- SFTP/FTP symlink entries show their link indicator and resolve when
  opened.
- Dirty buffers survive app kills and workspace switches; go-to-line
  centers the cursor.
- Settings search finds every row; text size is a slider; config.json
  opens in the editor.

## 0.9.4 — File operations & clipboard

- The clipboard is immutable; paste prunes dead entries first.
- A cut into the same folder is a no-op instead of "name copy".
- Failed items keep the clipboard; pasted ones drop off it.

## 0.9.3 — Languages & highlighting

- Vue uses the real Vue grammar; JSX/TSX map to the JS/TS grammars; HTML
  and XML are distinct; framework files get their framework's logo in the
  tree; every supported language has a devicon in the title bar.

## 0.9.2 — White terminal fix

- Fixed the terminal tab rendering blank right after opening: the
  selection overlay now resolves its render object lazily after mount.

## 0.9.1 — Native Android text selection

- Real Android-style text selection in the terminal: long-press selects
  a word, the drag extends it, two handles refine either end, a floating
  Copy/Paste/Select-all toolbar follows the selection; a plain touch
  drag scrolls.
- Delivery cleanup: the snapshot no longer includes .git, build/ or
  .dart_tool.

## 0.9.0 — Terminal & editor polish

- Terminal: extra keys row, scrollback setting, session pills in the
  editor tab strip, VS Code-style preview tabs (untouched opened files
  make room for the next; editing pins them), find & replace as a popup
  dialog with live highlighting, indentation guides, per-language devicon
  in the title bar.
- Editor: folding, autocomplete, auto-close brackets, format-on-save,
  trim-trailing-whitespace, final-newline options.

## 0.8.0 — Ubuntu 24.04.5 LTS, /home/dev

- The container is the official ubuntu-base 24.04.5 image per ABI, its
  SHA-256 shipped in the app and checked on every install.
- The shell logs in as root (proot -0) — plain `apt update && apt install`
  works with no wrapper.
- /home/dev is created on every fresh install and is the default working
  directory; Termux-style ~/storage links in both homes.
- Fresh-install architecture: no migration code for preview containers.

## 0.7.2 — Root login, plain apt

- Retired the "user + fake sudo" experiment (PRoot has no setuid): the
  shell logs in as root, plain apt works, and old /home/user contents
  move into /root on upgrade.

## 0.7.1 — sudo, groups, SFTP, close & looks

- SFTP support, terminal close confirmation, themes and bundled fonts,
  Android group assignment (sdcard, inet).

## 0.7.0 — Real user, whole filesystem, real tabs

- The file manager browses the whole container from /, with a real
  selection bar (Cancel/Open/Cut/Copy, Paste only while it holds
  something).
- The terminal is a tab for real: one entry point, sessions as pills,
  long-press session actions.
- Preview tabs and the find & replace popup.

## 0.6.2 — Terminal placement & installer fixes

- Terminal always a tab in the editor area; the installer shows its own
  surface ("Set up Ubuntu" button, Retry after failure) instead of
  running invisible.
- Explorer "Open in Terminal" menu; pinch-zoom opt-in.

## 0.6.0 — Open-source release build

- First open-source release build: Android 5+ (API 28 target), arm64 /
  arm / x86_64, license and screenshots.

## 0.5.x / 0.4.x — Foundations

- 0.4.x: the file manager, terminal as a tab, the in-app preview server
  (HTML/Markdown/SVG), a review pass over the editor.
- 0.3.x: the Ubuntu terminal container itself — proot, the hardened pure-
  Dart tar extractor, storage linking, and the editor/terminal rendering
  forks (re_editor weight, xterm word wrap).
