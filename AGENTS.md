# AGENTS.md

Circular slide rule PWA. CoffeeScript + Pug → static JS/HTML in `dist/`.

## Build & Run

```sh
npm install
bash build.sh                          # compile src/ → dist/
python3 -m http.server 3000 --directory dist   # serve locally
```

```sh
npm run test:unit   # vitest, exercises the compiled dist/scales.js and dist/ruler.js
npm run test:e2e    # playwright, drives the built app in a real browser (needs `nix develop` for browser libs on NixOS)
npm test            # both
```

Also verify changes visually in a browser at `http://localhost:3000`.

## Source Map

| File | Role |
|------|------|
| `src/scales.coffee` | `Scale` class: formula compilation, value→angle mapping, tick generation (`_logTicks`, `_linearTicks`). Built-in scale definitions at bottom. |
| `src/ruler.coffee` | `CircularRuler` class: canvas rendering, ring layout, tick drawing, drag/cursor interaction. |
| `src/app.coffee` | `App` class: UI panel, ring/scale management, localStorage persistence, event wiring. Entry point. |
| `src/index.pug` | HTML structure + panel UI. Script tags carry `?v=N` cache-busting query. |
| `src/styles.css` | All styling. |
| `src/sw.coffee` | Service worker. `CACHE_NAME` must be bumped on changes. |

## Key Concepts

- **Rings** counted inside-out: ring 0 = innermost (D), ring 1 = C, etc.
- Each ring has `inner` and `outer` scale slots, `rotatable` flag, `rotation` in degrees.
- `Scale.valueToAngle(x)`: evaluates `formula(x)`, normalizes to `[0,360)` over `decades`.
- Tick generation: 3 levels (major/medium/minor). `minAngle` (degrees) controls adaptive subdivision density.
- Scale labels: translucent green, offset 5° from 0° to avoid overlapping tick "1".
- User settings persisted in `localStorage` under key `slide-rule-settings`.

## When modifying source

1. Edit files in `src/` only — never edit `dist/` directly.
2. Bump cache-busting: increment `?v=N` in `src/index.pug` script tags **and** `CACHE_NAME` in `src/sw.coffee`.
3. Run `bash build.sh` to compile.
4. Check the browser (hard-refresh if service worker is stale).

## Scale formula conventions

- `x` is the actual scale value (e.g. 1–10 for C/D, 1–100 for A/B, 1–1000 for K).
- Formula returns a log-position; `decades` sets how many log decades span 360°. It is optional: by default it is derived from the range (`|f(range[1]) − f(range[0])|`, i.e. the range fills the circle). Specify it only when the angular scale must differ from the range span.
- A/B: `Math.log10(x) / 2`, range [1,100].
- K: `Math.log10(x) / 3`, range [1,1000].
- L: `x` (linear), range [0,1] — the mantissa scale: L value m aligns with D value 10^m.
- sqrt: `Math.log10(Math.sqrt(1 - .01 * x * x))`, reversed range `[√99, 0.1]` — shows cos(θ) aligned with D's sin(θ).
- S/T/ST: formulas use `Math.sin(x * Math.PI / 180)` etc., range is in degrees, and they keep explicit `decades: 1` (their natural span is ≈1.003) to stay aligned with D.

## Language references

If unfamiliar with the languages used in this project, read these short guides:

- `docs/coffeescript.md` — CoffeeScript syntax reference for editing `src/*.coffee`
- `docs/pug.md` — Pug syntax reference for editing `src/index.pug`
