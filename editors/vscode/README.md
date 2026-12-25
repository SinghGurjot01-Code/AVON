# AVON Language Support for VS Code

Official syntax highlighting, bracket/comment configuration, and snippets for the **AVON** programming language (`.av`).

## Features

- Full TextMate grammar for AVON `v0.3.0`: keywords (`fn`, `let`, `mut`, `struct`, `enum`, `impl`, `match`, `import`, `pub`), `self`/`Self`, primitive and generic types (`i8`..`u64`, `f32`/`f64`, `str`, `Option`, `Result`, `Box`, `Vec`, `Stack`), numeric literals (decimal, `0x`, `0b`, floats), escapes, operators (`::`, `..=`, `->`, `=>`, `?`), and comments (`//`, `/* */`).
- Auto-closing brackets, quotes, indentation rules, and comment toggling.
- Snippets: `main`, `fn`, `struct`, `enum`, `impl`, `implg`, `match`, `for`.

## Local Installation (Sideload)

Copy this folder into your VS Code extensions directory and reload VS Code:

```powershell
Copy-Item -Recurse .\editors\vscode "$env:USERPROFILE\.vscode\extensions\laroft.avon-lang-0.3.0"
```

Or package as a `.vsix` using `vsce package` inside `editors/vscode/`.
