# Off-Center Layout + Global Rotation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a manual "off-center layout" display option (better use of screen space on rectangular/phone screens) and a new "global rotation" drag gesture (spin all rings together via the center hub) to the circular slide rule.

**Architecture:** `CircularRuler` (`src/ruler.coffee`) gains two new pieces of state — `@offCenter` (bool) and `@globalRotation` (degrees) — that feed into the existing `resize()`/render()/`readAtCursor()` math without duplicating any drawing logic. `App` (`src/app.coffee`) wires a new checkbox in the Display panel and persists both values in `localStorage` alongside `minTickAngle`.

**Tech Stack:** CoffeeScript, Pug, Canvas 2D. No test framework — this project has no automated test suite (see `AGENTS.md`); verification is manual, in a browser, after `bash build.sh`.

## Global Constraints

- No automated tests exist in this repo. Every task's "verify" step is a manual browser check via `bash build.sh` + `python3 -m http.server 3000 --directory dist`.
- Edit only files under `src/`; never edit `dist/` directly (`AGENTS.md`).
- Bump `?v=N` in `src/index.pug` script tags **and** `CACHE_NAME` in `src/sw.coffee` once, at the end of this feature (not per task), since the service worker will otherwise serve a stale cached bundle during manual testing.
- Ring 0 is innermost (`AGENTS.md` "Key Concepts").

---

### Task 1: Off-center layout — ruler-side geometry

**Files:**
- Modify: `src/ruler.coffee:22-46` (`resize` method)

**Interfaces:**
- Consumes: nothing new.
- Produces: `@offCenter` (bool, default `false`) as a property on `CircularRuler` instances, read by `resize()`. No new public methods.

- [ ] **Step 1: Add the `@offCenter` property and branch the geometry in `resize()`**

Open `src/ruler.coffee`. In the `constructor` (around line 9-13), add the new property next to the existing ones:

```coffee
    @width = 0
    @height = 0
    @cx = 0
    @cy = 0
    @offCenter = false        # display option: shift center left for phone screens
```

Then replace the geometry block in `resize()` (currently lines 30-32):

```coffee
    @cx = @width / 2
    @cy = @height / 2
    @outerRadius = Math.min(@width, @height) / 2 - 8
```

with:

```coffee
    @cy = @height / 2
    if @offCenter
      @cx = @width / 4
      @outerRadius = Math.min(@width * 0.75, @height / 2 - 8)
    else
      @cx = @width / 2
      @outerRadius = Math.min(@width, @height) / 2 - 8
```

- [ ] **Step 2: Build and verify manually**

Run:
```sh
bash build.sh
python3 -m http.server 3000 --directory dist
```
Open `http://localhost:3000` in a browser. The rule should render exactly as before (default `@offCenter` is `false`). Open the browser console and run:
```js
window.app.ruler.offCenter = true
window.app.ruler.resize()
```
Expected: the circle re-renders shifted left, larger, still fully visible top-to-bottom (no vertical clipping), right edge near/at the screen's right edge. Resize the browser window narrower/wider and re-run `resize()` to confirm the radius cap holds (no vertical overflow at any width).

- [ ] **Step 3: Commit**

```bash
git add src/ruler.coffee
git commit -m "Add off-center layout geometry to CircularRuler"
```

---

### Task 2: Off-center layout — panel toggle + persistence

**Files:**
- Modify: `src/index.pug` (Display panel section, around lines 28-33)
- Modify: `src/app.coffee` (`_loadState`, `_saveState`, `_setupUI`)

**Interfaces:**
- Consumes: `@ruler.offCenter` and `@ruler.resize()` from Task 1.
- Produces: checkbox `#off-center` in the DOM; `data.offCenter` key in the persisted JSON blob.

- [ ] **Step 1: Add the checkbox markup**

In `src/index.pug`, inside the `.panel-section` titled "Display" (currently lines 29-33), add the checkbox after the existing `min-tick-angle` controls:

```pug
        .panel-section
          h3 Display
          .display-controls
            label(for="min-tick-angle") Min tick angle (°)
            input#min-tick-angle(type="range" min="0.5" max="5" step="0.1" value="1.5")
            span#min-tick-angle-val 1.5
            label(for="off-center") Off-center layout (phone screens)
            input#off-center(type="checkbox")
```

- [ ] **Step 2: Restore `offCenter` in `_loadState`**

In `src/app.coffee`, in `_loadState` (currently lines 22-54), after the `minTickAngle` restore block:

```coffee
    # Restore minTickAngle
    if data.minTickAngle?
      @minTickAngle = data.minTickAngle

    # Restore offCenter
    if data.offCenter?
      @offCenter = data.offCenter
```

- [ ] **Step 3: Persist `offCenter` in `_saveState`**

In `_saveState` (currently lines 71-83), add the key to `data`:

```coffee
      data =
        rings: @config.map (ring) ->
          inner: if ring.inner then ring.inner.label else null
          outer: if ring.outer then ring.outer.label else null
          rotatable: ring.rotatable
          rotation: ring.rotation
        customScales: (s.toJSON() for s in @allScales when not s.builtin)
        minTickAngle: @ruler.minTickAngle or 1.5
        offCenter: @ruler.offCenter or false
```

- [ ] **Step 4: Wire the checkbox in `_setupUI`**

In `_setupUI` (currently lines 85-129), after the `minAngleInput` block, add:

```coffee
    # Off-center layout toggle
    offCenterInput = document.getElementById('off-center')
    if @offCenter?
      @ruler.offCenter = @offCenter
      offCenterInput.checked = @offCenter
    offCenterInput.addEventListener('change', (e) =>
      @ruler.offCenter = e.target.checked
      @ruler.resize()
      @_saveState()
    )
```

- [ ] **Step 5: Build and verify manually**

```sh
bash build.sh
python3 -m http.server 3000 --directory dist
```
Open `http://localhost:3000`, open the panel (⚙ Scales button), tick the "Off-center layout" checkbox. Expected: the rule re-renders shifted/enlarged immediately. Reload the page: the checkbox should stay checked and the layout should stay off-center (persisted). Untick it: layout returns to centered and stays that way after reload.

- [ ] **Step 6: Commit**

```bash
git add src/index.pug src/app.coffee
git commit -m "Add off-center layout toggle to Display panel, with persistence"
```

---

### Task 3: Global rotation — ruler-side state, rendering, and reading

**Files:**
- Modify: `src/ruler.coffee` (`constructor`, `_drawCircle`, `readAtCursor`)

**Interfaces:**
- Consumes: nothing new.
- Produces: `@globalRotation` (number, degrees, default `0`) property on `CircularRuler`. `_drawCircle` and `readAtCursor` both add/subtract it. No new public methods yet (drag wiring is Task 4).

- [ ] **Step 1: Add the `@globalRotation` property**

In the `constructor` (near `@cursorAngle = 0`, line 8), add:

```coffee
    @cursorAngle = 0          # degrees, 0 = top (12 o'clock)
    @globalRotation = 0       # degrees, applied on top of every ring's own rotation
```

- [ ] **Step 2: Apply it in `_drawCircle`**

In `_drawCircle` (currently lines 73-104), the line:

```coffee
    rotation = circle.rotation or 0  # degrees
```

becomes:

```coffee
    rotation = (circle.rotation or 0) + (@globalRotation or 0)  # degrees
```

- [ ] **Step 3: Apply it in `readAtCursor`**

In `readAtCursor` (currently lines 384-397), the line:

```coffee
        relAngle = ((@cursorAngle - circleRotation) % 360 + 360) % 360
```

becomes:

```coffee
        relAngle = ((@cursorAngle - circleRotation - (@globalRotation or 0)) % 360 + 360) % 360
```

- [ ] **Step 4: Build and verify manually**

```sh
bash build.sh
python3 -m http.server 3000 --directory dist
```
Open `http://localhost:3000`, open the browser console:
```js
window.app.ruler.globalRotation = 45
window.app.ruler.render()
```
Expected: every ring (rotatable and fixed alike) visually rotates by 45°, all together, keeping their relative offsets. Readout values (drag the cursor) should still make sense (no NaN, no discontinuity) — the C/D ratio read at the cursor should be unaffected by this global offset, since both rings moved together.

- [ ] **Step 5: Commit**

```bash
git add src/ruler.coffee
git commit -m "Add globalRotation state to CircularRuler render and read paths"
```

---

### Task 4: Global rotation — center-hub drag gesture

**Files:**
- Modify: `src/ruler.coffee` (`_onDown`, `_onMove`, class doc comment for `@dragging`)

**Interfaces:**
- Consumes: `@globalRotation` from Task 3.
- Produces: new `@dragging.type` value `'global'`; new callback property `@onGlobalRotate` (signature `(angle) ->`), mirroring `@onCircleRotate`.

- [ ] **Step 1: Declare the new callback property**

In the `constructor` (near `@onCircleRotate = null`, line 18), add:

```coffee
    @onCircleRotate = null     # callback(index, angle)
    @onGlobalRotate = null     # callback(angle)
```

Update the `@dragging` doc comment (line 16):

```coffee
    @dragging = null           # {type: 'circle'|'cursor'|'global', index, startAngle, startRotation}
```

- [ ] **Step 2: Detect the center-hub zone in `_onDown`**

In `_onDown` (currently lines 324-356), the ring-hit-test loop currently falls through to the cursor-drag case for any radius that isn't inside a rotatable ring's band — including the center hole. Insert a hub check right after that loop (after the `for circle, i in @config` block, before the "Otherwise, drag the cursor" comment):

```coffee
    # Otherwise, drag the cursor
```

becomes:

```coffee
    # A drag inside the empty hub at the center rotates every ring together
    {inner: hubR} = @circleRadii(@config.length - 1)
    if @config.length > 0 and radius < hubR
      @dragging = {
        type: 'global'
        pointerId: e.pointerId
        startAngle: angle
        startRotation: @globalRotation or 0
      }
      return

    # Otherwise, drag the cursor
```

- [ ] **Step 3: Handle the drag in `_onMove`**

In `_onMove` (currently lines 358-377), add an `else if` branch for the new type, mirroring the `'circle'` branch:

```coffee
    else if @dragging.type is 'circle'
      delta = angle - @dragging.startAngle
      # normalize delta to [-180, 180]
      while delta > 180
        delta -= 360
      while delta < -180
        delta += 360
      circle = @config[@dragging.index]
      circle.rotation = (@dragging.startRotation + delta + 360) % 360
      @render()
      @onCircleRotate?(@dragging.index, circle.rotation)
    else if @dragging.type is 'global'
      delta = angle - @dragging.startAngle
      while delta > 180
        delta -= 360
      while delta < -180
        delta += 360
      @globalRotation = (@dragging.startRotation + delta + 360) % 360
      @render()
      @onGlobalRotate?(@globalRotation)
```

- [ ] **Step 4: Build and verify manually**

```sh
bash build.sh
python3 -m http.server 3000 --directory dist
```
Open `http://localhost:3000`. With the mouse, drag starting from the very center of the dial (the small empty hub) — expect all rings to rotate together as you drag, tracking the pointer angle. Drag starting from within a rotatable ring's band — expect only that ring to rotate (unchanged behavior). Drag starting from outside all rings, or from a non-rotatable ring's band — expect the cursor (red hairline) to move (unchanged behavior).

- [ ] **Step 5: Commit**

```bash
git add src/ruler.coffee
git commit -m "Add center-hub drag gesture for global rotation"
```

---

### Task 5: Global rotation — app-side wiring, persistence, and reset

**Files:**
- Modify: `src/app.coffee` (`constructor`, `_loadState`, `_saveState`, `_reset`)

**Interfaces:**
- Consumes: `@ruler.onGlobalRotate`, `@ruler.globalRotation` from Task 4.
- Produces: `globalRotation` key in the persisted JSON blob.

- [ ] **Step 1: Wire the callback in the constructor**

In the `constructor` (currently lines 6-20), next to `@ruler.onCircleRotate`:

```coffee
    @ruler.onCircleRotate = =>
      @_updateReadout()
      @_saveState()
```

add:

```coffee
    @ruler.onGlobalRotate = =>
      @_updateReadout()
      @_saveState()
```

- [ ] **Step 2: Restore `globalRotation` in `_loadState`**

After the `offCenter` restore block added in Task 2 Step 2:

```coffee
    # Restore offCenter
    if data.offCenter?
      @offCenter = data.offCenter

    # Restore globalRotation
    if data.globalRotation?
      @globalRotation = data.globalRotation
```

- [ ] **Step 3: Apply the restored value before first render**

In `_setupUI`, right after the `offCenter` restore block added in Task 2 Step 4, so it lands on `@ruler` before the first `resize()` call in the constructor — but `_setupUI` runs *after* `@ruler.resize()` in the constructor (see `constructor`, line 19: `@_setupUI()` is called before `@ruler.resize()`... actually check order). Re-check the constructor:

```coffee
    @_loadState()
    @ruler = new CircularRuler(@canvas, @config)
    @ruler.onCursorMove = => @_updateReadout()
    @ruler.onCircleRotate = =>
      @_updateReadout()
      @_saveState()
    @ruler.onGlobalRotate = =>
      @_updateReadout()
      @_saveState()
    @_setupUI()
    @_renderPanel()
    @ruler.resize()
    @_updateReadout()
```

`@_setupUI()` runs before the first `@ruler.resize()`/`render()`, so setting `@ruler.globalRotation` inside `_setupUI` (alongside the `offCenter` assignment from Task 2 Step 4) is early enough. Add it there:

```coffee
    # Off-center layout toggle
    offCenterInput = document.getElementById('off-center')
    if @offCenter?
      @ruler.offCenter = @offCenter
      offCenterInput.checked = @offCenter
    offCenterInput.addEventListener('change', (e) =>
      @ruler.offCenter = e.target.checked
      @ruler.resize()
      @_saveState()
    )
    if @globalRotation?
      @ruler.globalRotation = @globalRotation
```

- [ ] **Step 4: Persist `globalRotation` in `_saveState`**

```coffee
        minTickAngle: @ruler.minTickAngle or 1.5
        offCenter: @ruler.offCenter or false
        globalRotation: @ruler.globalRotation or 0
```

- [ ] **Step 5: Reset `globalRotation` in `_reset`**

`_reset` currently reads:

```coffee
  _reset: ->
    @config = @_defaultConfig()
    @ruler.config = @config
    @ruler.cursorAngle = 0
    @_refresh()
```

becomes:

```coffee
  _reset: ->
    @config = @_defaultConfig()
    @ruler.config = @config
    @ruler.cursorAngle = 0
    @ruler.globalRotation = 0
    @_refresh()
```

- [ ] **Step 6: Build and verify manually**

```sh
bash build.sh
python3 -m http.server 3000 --directory dist
```
Drag the center hub to rotate the whole dial, reload the page — the rotation should persist. Click "↺ Reset" — the whole dial should snap back to `globalRotation = 0` (and rings/cursor reset as before).

- [ ] **Step 7: Commit**

```bash
git add src/app.coffee
git commit -m "Persist and reset globalRotation in App"
```

---

### Task 6: Cache-busting bump and final end-to-end check

**Files:**
- Modify: `src/index.pug` (script tag `?v=` query strings)
- Modify: `src/sw.coffee` (`CACHE_NAME`)

**Interfaces:**
- Consumes: nothing.
- Produces: nothing (housekeeping only).

- [ ] **Step 1: Bump the version query strings**

In `src/index.pug`, the three script tags currently read `?v=44`:

```pug
    script(src="scales.js?v=44")
    script(src="ruler.js?v=44")
    script(src="app.js?v=44")
```

Bump to `?v=45`:

```pug
    script(src="scales.js?v=45")
    script(src="ruler.js?v=45")
    script(src="app.js?v=45")
```

- [ ] **Step 2: Bump `CACHE_NAME` in the service worker**

Open `src/sw.coffee` and find the `CACHE_NAME` constant near the top of the file. Increment its version suffix by one (e.g. if it currently ends `-v12`, change it to `-v13` — match whatever numbering scheme is already there).

- [ ] **Step 3: Full rebuild and end-to-end manual check**

```sh
bash build.sh
python3 -m http.server 3000 --directory dist
```
Hard-refresh the browser (to bypass any stale service worker cache). Walk through the full feature:
1. Toggle "Off-center layout" on — dial shifts left and enlarges, no clipping.
2. Drag a rotatable ring — only that ring turns.
3. Drag the center hub — all rings turn together, relative offsets preserved.
4. Drag elsewhere (outside rings) — the red cursor hairline moves.
5. Reload the page — off-center toggle state and global rotation both survive.
6. Click Reset — rings, cursor, and global rotation all return to defaults; off-center toggle is untouched (display preference, not part of ring config).

- [ ] **Step 4: Commit**

```bash
git add src/index.pug src/sw.coffee
git commit -m "Bump cache-busting version for off-center layout + global rotation feature"
```
