# tests/lexer

Lexer unit test fixtures exercised via `av.exe build --emit-tokens`.
Covers identifiers, keywords (`fn`), strings, escapes, comments (`//`, `/* */`), CRLF/LF line tracking, and errors `E002`, `E003`, `E004`, `E014`.
