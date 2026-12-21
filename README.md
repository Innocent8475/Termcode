<p align="center">
  <img src="assets/branding/logo.png" width="140" alt="TermCode logo" />
</p>

<h1 align="center">TermCode</h1>

<p align="center">
  A real code editor with a real Ubuntu terminal, in your pocket.<br/>
  Edit, run and preview code on your phone — offline, on a plane, or wherever you are.
</p>

<p align="center">
  <img alt="Platform" src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white"/>
  <img alt="Release" src="https://img.shields.io/badge/Release-v0.9.6-2E3440"/>
  <img alt="Built with" src="https://img.shields.io/badge/Built_with-Dart_%2F_Flutter-0175C2?logo=flutter&logoColor=white"/>
  <img alt="License" src="https://img.shields.io/badge/License-MIT-green"/>
</p>

---

<p align="center">
  <img src="assets/branding/screenshot_1.png" alt="The editor with the file tree and a Dart file open"/>
</p>

<p align="center">
  <img src="assets/branding/screenshot_2.png" alt="The Ubuntu terminal running inside the app"/>
</p>

## What it is

TermCode is a mobile-first code editor for Android with a full Ubuntu 24.04
root filesystem running under proot. One app holds your files, your shell
and your language runtimes: `apt install python3 nodejs git` and they are
just there, in the same container the editor reads and writes. No cloud
accounts, no servers — everything runs on the device.

## Features

- **Editor** — syntax highlighting for 30+ languages, code folding, find and
  replace, autocomplete, word wrap, indent guides, format-on-save for Dart.
  Tabs survive the app being killed: unsaved buffers are stashed and restored
  with their cursor positions.
- **Ubuntu terminal** — a real bash shell with `apt`, `git`, `curl`, python
  and node, one tap away as a tab next to your files. Sessions keep running
  in the background while you read something else.
- **Files everywhere** — the phone's storage (mapped into the container at
  `~/storage`), the Ubuntu filesystem itself, and FTP / FTPS / SFTP
  connections. Copy, cut and paste between them in any direction; symlinks
  resolve; remote transfers retry themselves.
- **Live preview** — HTML, Markdown and SVG run on a local server with a
  built-in browser view, hot reload on save, and the eruda web console when
  you need to debug a page.
- **Git** — commit, branch and push with your identity and SSH key.
- **Themes** — Nord, Dracula, Gruvbox, Catppuccin, Tokyo Night and more,
  all JSON-defined so you can drop your own next to the built-in set.

## Getting started

1. Grab the APK from the [releases page](https://github.com/Innocent8475/Termcode/releases)
   and install it, or build it yourself (`flutter build apk`).
2. Open a folder from your storage — or just open the terminal and install
   what you need:
   ```bash
   apt update && apt upgrade
   apt install python3 git curl
   ```
3. Your downloads, documents and pictures are in the shell at
   `~/storage/downloads`, `~/storage/documents`, … — the editor and the
   terminal are the same files.

## Project layout

```
lib/            the app (editor, terminal, storage, git, preview, settings)
packages/       vendored forks: re_editor, xterm (word wrap)
assets/         themes, fonts, branding
android/        the Android shell
```

## License

MIT — see LICENSE. The vendored packages keep their own
licenses (`re_editor` MIT, `xterm` MIT, Ubuntu rootfs under its own terms).
