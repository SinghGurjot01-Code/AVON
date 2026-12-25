# AVON Modules & Imports Specification

**Status:** Implemented in `v0.0.9`–`v0.1.0` (`import std.*`, relative `import`, `pub` visibility on `fn`/`struct`/`enum`, DAG cycle check `E088`, missing module `E087`, private access `E089`).

---

## 1. Import Keyword (Approved)

AVON uses **`import`** (replacing the earlier reserved `use`/`mod` draft):

```av
import std.io
import math_utils
import game.player
```

---

## 2. Module Resolution Rules

1. Each `.av` file defines one module whose canonical name maps to its dot-separated path relative to the project `src/` root (or entry file directory for standalone scripts).
   - `import math_utils` -> `./math_utils.av` or `./math_utils/mod.av`
   - `import game.player` -> `./game/player.av`
   - `import std.io` -> `<AVON_ROOT>/std/io/...`
2. **Visibility:** Top-level declarations (`fn`, `struct`, `enum`, `const`, `type`) are **private** to their module by default and exported with `pub`.
3. **Circular imports:** Detected during dependency graph traversal and reported as a compile-time error (`E088`) showing the import cycle.
4. **Compilation units & caching:** Parsed modules are tracked in a DAG, type-checked once, lowered to A-IR, and emitted deterministically into the final native executable.
