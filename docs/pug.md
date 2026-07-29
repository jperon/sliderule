---
description: Pug syntax reference for editing src/index.pug
---

# Pug Quick Reference

## Key rules

- Indentation defines nesting (no closing tags).
- Tag: `div`, `span`, `p` — or `div.className` / `div#id` shorthand.
- Attributes in parentheses: `a(href="/foo" target="_blank")`.
- Text on same line as tag: `h1 Title` or `p Some text`.
- Multi-line text: pipe `|` prefix for each line.
- Class shorthand: `.panel-section` = `<div class="panel-section">`.
- ID shorthand: `#readout-values` = `<div id="readout-values">`.
- Attributes with JS: `input(type="range" min="0.5" max="5" step="0.1" value="1.5")`.
- Boolean attributes: `input(checked=true)` renders `checked`.
- Comments: `//` visible in HTML, `//-` hidden.

## Inline JS

- Unescaped output: `!= rawHtml`.
- Interpolation: `p Hello #{name}`.
- Code block: `- x = 5` (runs, no output).
- Output code: `= expression` or `p= expression`.
- Conditionals: `if cond`, `else if`, `else`.
- Each: `each item in items` / `each item, i in items`.

## Doctype & structure

```pug
doctype html
html
  head
    meta(charset="utf-8")
    title Title
  body
    // content
```

## Gotchas

- No trailing whitespace — indentation is structural.
- Mix tabs or spaces, never both.
- Self-closing tags (img, input, meta) don't need `/`.
- Script tags: `script(src="app.js?v=1")` — no closing tag needed.
