# AVON Language Support for Visual Studio Code (`v2.0.0`)

Official extension for the **AVON** programming language (`.av`) by **LaRoft** — one-click native Run & Build, Explorer file icons, live `av lsp` intelligence, full `v2.0.0` syntax highlighting, and snippets.

## Features

### One-Click Run & Build Runner
- **Play Button (`▶ Run File`)** in the top-right editor bar for every `.av` file (`Ctrl+Alt+R` / `Cmd+Alt+R`).
- **Build Release Executable** (`Ctrl+Alt+B` / `Cmd+Alt+B`) compiles standalone native binaries via `av build --release`.
- **Right-click menus** in both the Editor and Explorer sidebar: **Run File**, **Build Release Executable**, **Check File**, **Format File**.
- **Project commands** via Command Palette: **Run Project (`av.toml`)**, **Run Tests**, **Package App** (`av package --installer` on Windows).
- Runs cleanly inside a reused **`AVON`** integrated terminal (`av run main.av` → output) across PowerShell, CMD, Git Bash, Linux, and macOS.

### Official AVON File Icons
- Bundled **`AVON File Icons`** theme displays the AVON logo for `.av`, `av.toml`, and `av.lock` in the Explorer sidebar (dark and light variants) while keeping Seti UI icons for other languages.
- Activate anytime via Command Palette: **`AVON: Enable AVON File Icons`** (or via Settings: `Workbench > Icon Theme`).

### Live Language Server (`av lsp`)
Powered directly by AVON's pure-AVON compiler (zero external npm dependencies):
- Real-time errors & warnings (`W001`–`W003`, severity 2) on open, edit, and save
- Hover type signatures for functions, structs, enums, traits, and variables
- Go-to-definition (`F12`), Find References, Rename Symbol, and Document Formatting
- Context-aware completion (fields, methods, all 24 `std.*` modules incl. `std.hal` & `std.json`, locals, types, keywords)

### Full `v2.0.0` Syntax Highlighting & Snippets
- Complete AVON `v2.0.0` TextMate grammar: `fn`, `let`, `mut`, `struct`, `enum`, `trait`, `impl`, `match`, `const`, `type`, `unsafe`, `extern`, `import`, `pub`, `f"..."` interpolated strings, raw strings `r"..."`, multi-line strings `"""..."""`, `\xHH` / `\u{...}` escapes, nested block comments `/* /* */ */`, compound assignments (`+=`–`>>=`), numeric suffixes & scientific notation, `TARGET_*` compile-time constants, and core/stdlib types (`Option`, `Result`, `Box`, `Vec`, `Map`, `Set`, `Arena`, `Rc`, `BumpBuffer`, `FixedPool`, `JsonValue`, `JsonDoc`).
- Snippets: `main`, `fn`, `struct`, `enum`, `impl`, `implg`, `match`, `for`, `trait`, `extern`, `json`.

## Requirements

Install the **AVON compiler (`av.exe` / `av`)** v2.0.0 from [GitHub Releases](https://github.com/SinghGurjot01-Code/AVON/releases/latest) (Windows GUI Setup Wizard, portable ZIP, Linux x64/ARM64 tarballs, WinGet `LaRoft.AVON`, or `npm install -g avon-lang`). Verify with `av doctor` and `av target list`.

AVON ships with **7 built-in native targets**: `windows-x64`, `linux-x64`, `linux-arm64`, `macos-arm64`, `android-arm64` (`.so`), `thumbv7m-none-eabi` (ARM Cortex-M3 ELF32/raw `.bin`), and `wasm32` (WebAssembly 1.0 MVP).

## Extension Settings

| Setting | Default | Description |
| --- | --- | --- |
| `avon.serverPath` | `""` | Custom path to `av` / `av.exe` (empty = auto-detect on `PATH`). |
| `avon.saveBeforeRun` | `true` | Auto-save modified `.av` files before running, building, checking, or formatting. |
| `avon.promptForIcons` | `true` | Offer once to enable the bundled **AVON File Icons** theme. |

## Keyboard Shortcuts (`.av` files)

| Shortcut | Action |
| --- | --- |
| `Ctrl+Alt+R` (`Cmd+Alt+R`) | Run current `.av` file (`av run`) |
| `Ctrl+Alt+B` (`Cmd+Alt+B`) | Build release executable (`av build --release`) |

## License

MIT License — see [LICENSE](LICENSE). File icons for non-AVON languages derive from Seti UI (MIT) — see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
