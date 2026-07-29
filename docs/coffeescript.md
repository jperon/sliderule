---
description: CoffeeScript syntax reference for editing src/*.coffee files
---

# CoffeeScript Quick Reference

## Key differences from JavaScript

- No `var`/`let`/`const` — variables are assigned directly.
- Indentation defines blocks (no braces, no `then` needed for multi-line).
- Functions: `(args) -> body` or `=>` (binds `this`).
- `@` is shorthand for `this.` — `@foo` = `this.foo`.
- `==` is strict equality (like JS `===`).
- `unless` = `if not`. `until` = `while not`.
- `is` = `===`, `isnt` = `!==`, `and` = `&&`, `or` = `||`, `not` = `!`.
- `null` and `undefined` both fail `?` check: `x?` = x is not null/undefined.
- `for x in arr` iterates values; `for x, i in arr` iterates index+value.
- `for key, val of obj` iterates object properties.
- Ranges: `[1..9]` inclusive, `[1...9]` exclusive.
- Splats: `fn(args...)` spreads array as arguments.
- String interpolation: `"#{expr}"`.
- Comments: `#` single line, `###` block.
- `class X extends Y`, `constructor: ->`, `super`.
- Conditional assignment: `x ?= y` sets x only if x is null/undefined.
- Existential: `a?.b?.c` short-circuits on null/undefined.

## Common gotchas

- `=>` binds `this`, `->` does not. Use `=>` for event callbacks.
- Parentheses are optional for function calls with args, but required for zero-arg calls: `fn()` not `fn`.
- `@` in class body defines instance properties.
- `return` is implicit — last expression is returned.
- Watch for implicit returns in callbacks — the last expression leaks as return value.
