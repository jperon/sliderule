# Circular Slide Rule

A circular slide rule you can install as an app on your phone, tablet, or desktop. It works offline once installed.

## Installation

Open the app in your browser (Chrome, Edge, Safari, or Firefox). You'll be prompted to **"Add to Home Screen"** or **"Install"**. After that, it launches as a standalone app and works without internet.

## Using the Slide Rule

### Moving the cursor

**Drag anywhere on the canvas** (except on a rotatable ring) to move the red cursor line. The panel in the top-left corner shows the values under the cursor for every visible scale.

### Rotating a circle

Some circles are **rotatable** (they have a subtle gray tint). **Drag directly on a rotatable ring** to turn it, aligning its scales with the fixed circles — just like a real slide rule.

### Reset

Click **↺ Reset** to return all circles and the cursor to their starting position.

## Scales

The slide rule comes with these built-in scales:

| Scale | What it does |
|-------|-------------|
| **C, D** | Multiplication and division (log, single decade) |
| **A, B** | Squares and square roots (log, two decades) |
| **K** | Cubes and cube roots (log, three decades) |
| **L** | Linear scale (for reading log values directly) |
| **S** | Sine (angles 5.7°–90°) |
| **T** | Tangent (angles 5.7°–45°) |
| **ST** | Sine/tangent for small angles (0.57°–5.7°) |
| **sqrt** | √(1−x²) — reads the cosine given the sine, aligned with D |

### How to multiply

1. Find value **a** on the fixed **D** scale.
2. Rotate the **C** circle so that **1** on C aligns with **a** on D.
3. Move the cursor to value **b** on **C**.
4. Read the product **a × b** on **D** under the cursor.

Division works the same way in reverse: align **b** on C over **a** on D, then read **1** on C → **a ÷ b** on D.

## Custom Scales

Click **⚙ Scales** to open the configuration panel.

### Adding a custom scale

Fill in the form:

- **Label** — a short name (e.g. `LL1`)
- **Formula** — a JavaScript expression using `x` and `Math.*` functions (e.g. `Math.log10(-Math.log(x))`)
- **Min / Max** — the range of input values
- **Decades** — how many decades span the full circle (1 for a single-decade scale like C/D, 2 for A/B, etc.)
- **Color** — pick a color for the scale's ticks and labels

Click **+ Add Scale**. The scale appears immediately on the canvas. If the formula has an error, you'll see a message — fix it and try again.

### Managing scales

- **Toggle visibility** — click the ●/◐ button next to a scale to show or hide it
- **Delete** — click ✕ on any custom scale (built-in scales can be hidden but not deleted)
- **Toggle rotatable** — each circle has a switch to make it fixed or rotatable

### Import / Export

- **Export JSON** — generates a text dump of all scale definitions
- **Import JSON** — paste scale definitions and click the button to load them

This lets you save your custom scales, share them, or restore them later.

## Building from Source

You'll need [Node.js](https://nodejs.org/) installed.

```sh
npm install        # install build tools (pug, coffeescript)
bash build.sh      # compile source → dist/
```

The compiled app is output in `dist/`. To preview locally:

```sh
python3 -m http.server 3000 --directory dist
```

Then open `http://localhost:3000` in your browser.

## Deploying

The `dist/` folder contains everything needed — it's just static files. Copy it to any web server:

- **Any static host** (Apache, Nginx, Caddy, etc.): copy the contents of `dist/` to your web root.
- **Netlify / Vercel / Cloudflare Pages**: point the deploy directory to `dist/`.
- **GitHub Pages**: push the contents of `dist/` to a `gh-pages` branch.

The app requires HTTPS for the service worker to function (required by browsers for PWA installation). Most hosting platforms provide this automatically.
