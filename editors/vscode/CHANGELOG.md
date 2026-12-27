# Changelog

## 2.0.0
- Aligned extension version with **AVON `v2.0.0` (AVON Platform)** (jumped directly from `1.1.2`).
- Updated TextMate grammar (`syntaxes/avon.tmLanguage.json`) for AVON `v2.0.0`:
  - Added `extern`, nested block comments (`/* /* */ */`), and `///` doc comments.
  - Added raw strings (`r"..."`), multi-line strings (`"""..."""`), and `\xHH` / `\u{...}` escapes.
  - Added compound assignment operators (`+=`, `-=`, `*=`, `/=`, `%=`, `&=`, `|=`, `^=`, `<<=`, `>>=`).
  - Added `TARGET_*` compile-time constants, scientific/suffixed numeric literals, and stdlib types (`Map`, `Set`, `Arena`, `Rc`, `BumpBuffer`, `FixedPool`, `JsonValue`, `JsonDoc`, `AtomicI64`, `Mutex`, `Channel`, `Lm3sUart0`, `SysTick`).
- Added snippets: `trait`, `extern`, and `json`.
- Updated `README.md` to cover all 7 native targets, 24 `std.*` modules, `av doctor`, `av target list`, warnings, references, rename, and formatting in `av lsp`.

## 1.1.2
- Switched the Run/Build/Check/Format runner from VS Code Tasks to a clean reused `"AVON"` integrated terminal (just like Python!), printing `av run main.av` and your output directly without `* Executing task: ...` or `press any key to close it` banners.

## 1.1.1
- Fixed top-right **Run File (`▶`)** and **Build Release Executable** buttons by moving them from `editor/title/run` to `editor/title` (`navigation`) so they are always directly visible on `.av` tabs across all VS Code layouts.

## 1.1.0
- Added one-click **Run File** (`▶`, `Ctrl+Alt+R` / `Cmd+Alt+R`) and **Build Release Executable** (`Ctrl+Alt+B` / `Cmd+Alt+B`) buttons in the editor title bar, Editor context menu, and Explorer context menu.
- Added **Check File**, **Format File**, **Run Project (`av.toml`)**, **Run Tests**, **Package App**, **Enable AVON File Icons**, and **Restart Language Server** commands.
- Added bundled **AVON File Icons** theme (`avon-icons`) showing the AVON logo for `.av`, `av.toml`, and `av.lock` in the Explorer sidebar (dark & light variants) while keeping Seti UI icons for other languages.
- Added Microsoft Visual Studio Marketplace metadata (`galleryBanner`, `homepage`, `bugs`, `qna`, `LICENSE`, `THIRD_PARTY_NOTICES.md`, `.vscodeignore`).
- Switched task execution to `vscode.ProcessExecution` for reliable path handling across PowerShell, CMD, Git Bash, Linux, and macOS.
- Fixed clean LSP shutdown handling and added helpful missing-compiler prompt with release download link.

## 1.0.0
- Initial AVON language support: TextMate syntax highlighting, snippets, language configuration, and pure-AVON `av lsp` integration (diagnostics, hover, go-to-definition, completion).
