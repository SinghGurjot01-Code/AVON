# AVON Language Support for VS Code (`v1.0.0`)

Official language support, syntax highlighting, snippets, and Language Server Protocol (`av lsp`) integration for the **AVON** programming language (`.av`).

## Features

- **Live Language Server (`av lsp`):** Powered directly by AVON's pure-AVON compiler (`compiler/lsp/lsp.av`, zero external npm dependencies):
  - Real-time diagnostics (red squiggles on open, edit, and save)
  - Hover type signatures for functions, structs, enums, traits, and variables
  - Go-to-definition (`F12`)
  - Context-aware code completion (struct fields & methods after `.`, `std.*` modules after `import std.`, built-in methods on `str`/`Vec`/`Option`/`Result`, locals, functions, types & keywords)
- **Full `v1.0.0` TextMate Grammar:** Keywords (`fn`, `let`, `mut`, `struct`, `enum`, `trait`, `impl`, `match`, `const`, `type`, `unsafe`, `import`, `pub`), `f"..."` interpolated strings, primitive & generic types, numeric literals (`0x`, `0b`, floats), escapes, operators (`::`, `..=`, `->`, `=>`, `?`), and comments.
- **Snippets & Auto-Closing:** `main`, `fn`, `struct`, `enum`, `impl`, `implg`, `match`, `for`.

## Configuration

- `avon.serverPath`: Optional custom path to `av.exe` / `av` (defaults to `av` on `PATH`).

## Installation

Automatically installed by the **AVON Windows GUI Setup Wizard** (`avon-v1.0.0-windows-x86_64-setup.exe`), `install.ps1`, or `npm install -g avon-lang`. To sideload manually:

```powershell
Copy-Item -Recurse .\editors\vscode "$env:USERPROFILE\.vscode\extensions\laroft.avon-lang-1.0.0"
```
