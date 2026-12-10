import { describe, it, expect, beforeEach } from 'vitest'
import { loadDistScripts } from './loadDist.js'
import { makeStubCanvas, makeStubContext, makeStubWindow } from './stubs.js'

function setup(windowOpts) {
  const win = makeStubWindow(windowOpts)
  const sandbox = loadDistScripts(['scales.js', 'ruler.js'], {
    window: win,
    requestAnimationFrame: win.requestAnimationFrame,
  })
  return sandbox
}

function makeConfig(sandbox) {
  const { Scale } = sandbox
  const d = new Scale({ label: 'D', formula: 'Math.log10(x)', range: [1, 10], side: 'outer' })
  const c = new Scale({ label: 'C', formula: 'Math.log10(x)', range: [1, 10], side: 'inner' })
  return [
    { inner: c, outer: null, rotatable: true, rotation: 0 },
    { inner: null, outer: d, rotatable: false, rotation: 0 },
  ]
}

describe('CircularRuler', () => {
  let sandbox
  beforeEach(() => { sandbox = setup() })

  it('lays out rings within the canvas on construction', () => {
    const canvas = makeStubCanvas()
    const config = makeConfig(sandbox)
    const ruler = new sandbox.CircularRuler(canvas, config)
    expect(ruler.width).toBe(400)
    expect(ruler.height).toBe(400)
    expect(ruler.outerRadius).toBeGreaterThan(0)
    expect(ruler.cx).toBeCloseTo(200)
    expect(ruler.cy).toBeCloseTo(200)
  })

  it('retries resize via requestAnimationFrame when the viewport is 0x0', () => {
    const canvas = makeStubCanvas()
    const win = makeStubWindow({ innerWidth: 0, innerHeight: 0 })
    let rafCalls = 0
    const raf = (fn) => {
      rafCalls++
      win.innerWidth = 400
      win.innerHeight = 400
      fn()
    }
    win.requestAnimationFrame = raf
    const sb = loadDistScripts(['scales.js', 'ruler.js'], { window: win, requestAnimationFrame: raf })
    const config = makeConfig(sb)
    const ruler = new sb.CircularRuler(canvas, config)
    expect(rafCalls).toBeGreaterThan(0)
    expect(ruler.width).toBe(400)
  })

  it('shifts the center when offCenter is enabled in portrait', () => {
    const canvas = makeStubCanvas()
    const win = makeStubWindow({ innerWidth: 300, innerHeight: 600 })
    const sb = loadDistScripts(['scales.js', 'ruler.js'], { window: win, requestAnimationFrame: win.requestAnimationFrame })
    const config = makeConfig(sb)
    const ruler = new sb.CircularRuler(canvas, config)
    ruler.offCenter = true
    ruler.resize()
    expect(ruler.cx).toBeCloseTo(75) // width/4
    expect(ruler.cy).toBeCloseTo(300) // height/2
  })

  it('computes circleRadii shrinking outward-to-inward per ring index', () => {
    const canvas = makeStubCanvas()
    const config = makeConfig(sandbox)
    const ruler = new sandbox.CircularRuler(canvas, config)
    const r0 = ruler.circleRadii(0)
    const r1 = ruler.circleRadii(1)
    expect(r0.outer).toBeCloseTo(ruler.outerRadius)
    expect(r0.inner).toBeLessThan(r0.outer)
    expect(r1.outer).toBeCloseTo(r0.inner) // ring 1 sits just inside ring 0
  })

  it('render() does not throw with the stub context', () => {
    const canvas = makeStubCanvas()
    const config = makeConfig(sandbox)
    const ruler = new sandbox.CircularRuler(canvas, config)
    expect(() => ruler.render()).not.toThrow()
  })

  describe('pointer interaction', () => {
    it('dragging inside a rotatable ring rotates that ring and fires onCircleRotate', () => {
      const canvas = makeStubCanvas()
      const config = makeConfig(sandbox)
      const ruler = new sandbox.CircularRuler(canvas, config)
      let rotatedIndex = null, rotatedAngle = null
      ruler.onCircleRotate = (i, a) => { rotatedIndex = i; rotatedAngle = a }

      const { inner: innerR, outer: outerR } = ruler.circleRadii(0)
      const midR = (innerR + outerR) / 2
      // Pointer straight above center (angle 0deg = 12 o'clock), inside ring 0
      canvas.dispatch('pointerdown', { pointerId: 1, clientX: ruler.cx, clientY: ruler.cy - midR })
      expect(ruler.dragging.type).toBe('circle')
      expect(ruler.dragging.index).toBe(0)

      // Move to 3 o'clock (90deg)
      canvas.dispatch('pointermove', { pointerId: 1, clientX: ruler.cx + midR, clientY: ruler.cy })
      expect(rotatedIndex).toBe(0)
      expect(rotatedAngle).toBeGreaterThan(0)

      canvas.dispatch('pointerup', { pointerId: 1 })
      expect(ruler.dragging).toBeNull()
    })

    it('dragging the empty center hub rotates every ring together (global rotation)', () => {
      const canvas = makeStubCanvas()
      const config = makeConfig(sandbox)
      const ruler = new sandbox.CircularRuler(canvas, config)
      let globalAngle = null
      ruler.onGlobalRotate = (a) => { globalAngle = a }

      canvas.dispatch('pointerdown', { pointerId: 2, clientX: ruler.cx, clientY: ruler.cy - 1 })
      expect(ruler.dragging.type).toBe('global')
      canvas.dispatch('pointermove', { pointerId: 2, clientX: ruler.cx + 1, clientY: ruler.cy - 1 })
      expect(globalAngle).not.toBeNull()
    })

    it('dragging outside any ring moves the cursor and fires onCursorMove', () => {
      const canvas = makeStubCanvas()
      const config = makeConfig(sandbox)
      const ruler = new sandbox.CircularRuler(canvas, config)
      let cursorAngle = null
      ruler.onCursorMove = (a) => { cursorAngle = a }

      canvas.dispatch('pointerdown', { pointerId: 3, clientX: ruler.cx, clientY: ruler.cy - ruler.outerRadius - 5 })
      expect(ruler.dragging.type).toBe('cursor')
      expect(cursorAngle).toBeCloseTo(0, 3)
    })

    it('a second simultaneous pointer is ignored while already dragging', () => {
      const canvas = makeStubCanvas()
      const config = makeConfig(sandbox)
      const ruler = new sandbox.CircularRuler(canvas, config)
      canvas.dispatch('pointerdown', { pointerId: 1, clientX: ruler.cx, clientY: ruler.cy - 1 })
      const firstDragging = ruler.dragging
      canvas.dispatch('pointerdown', { pointerId: 2, clientX: ruler.cx, clientY: ruler.cy + 1 })
      expect(ruler.dragging).toBe(firstDragging)
    })

    it('precise mode slows rotation to a tenth of pointer movement', () => {
      const canvas = makeStubCanvas()
      const config = makeConfig(sandbox)
      const ruler = new sandbox.CircularRuler(canvas, config)
      ruler.precise = true
      let globalAngle = null
      ruler.onGlobalRotate = (a) => { globalAngle = a }
      canvas.dispatch('pointerdown', { pointerId: 4, clientX: ruler.cx, clientY: ruler.cy - 1 })
      canvas.dispatch('pointermove', { pointerId: 4, clientX: ruler.cx + 100, clientY: ruler.cy - 1 })
      // With precise mode, a large finger move should still yield a small angle change.
      expect(Math.abs(globalAngle)).toBeLessThan(20)
    })
  })

  describe('readAtCursor', () => {
    it('reads the value under the cursor for every visible scale', () => {
      const canvas = makeStubCanvas()
      const config = makeConfig(sandbox)
      const ruler = new sandbox.CircularRuler(canvas, config)
      ruler.cursorAngle = 0 // aligned with value 1 on both C and D
      const results = ruler.readAtCursor()
      expect(results.length).toBe(2)
      for (const r of results) {
        expect(r.value).toBeCloseTo(1, 3)
      }
    })

    it('accounts for ring rotation and global rotation', () => {
      const canvas = makeStubCanvas()
      const config = makeConfig(sandbox)
      const ruler = new sandbox.CircularRuler(canvas, config)
      config[0].rotation = 180 // rotate the C ring by half the scale (factor of sqrt(10))
      ruler.cursorAngle = 0
      const results = ruler.readAtCursor()
      const cResult = results.find(r => r.scale.label === 'C')
      expect(cResult.value).toBeCloseTo(Math.sqrt(10), 3)
    })

    it('skips scales with an error and scales marked not visible', () => {
      const canvas = makeStubCanvas()
      const config = makeConfig(sandbox)
      config[1].outer.visible = false
      const ruler = new sandbox.CircularRuler(canvas, config)
      const results = ruler.readAtCursor()
      expect(results.find(r => r.scale.label === 'D')).toBeUndefined()
    })
  })
})

describe('trig tick labels', () => {
  let sandbox
  beforeEach(() => { sandbox = setup() })

  it('formats radian labels as reduced fractions of π', () => {
    const ruler = new sandbox.CircularRuler(makeStubCanvas(), makeConfig(sandbox))
    const S = sandbox.trigScales('rad').find(s => s.label === 'S')
    const toRad = d => d * Math.PI / 180
    expect(ruler._formatTickLabel(toRad(30), S, 30)).toBe('π/6')
    expect(ruler._formatTickLabel(toRad(45), S, 45)).toBe('π/4')
    expect(ruler._formatTickLabel(toRad(90), S, 90)).toBe('π/2')
    expect(ruler._formatTickLabel(toRad(60), S, 60)).toBe('π/3')
    expect(ruler._formatTickLabel(toRad(20), S, 20)).toBe('π/9')
    expect(ruler._formatTickLabel(toRad(0.6), S, 0.6)).toBe('π/300')
    expect(ruler._formatTickLabel(toRad(7), S, 7)).toBe('7π/180')
    expect(ruler._formatTickLabel(Math.PI, S, 180)).toBe('π')
  })

  it('shows no degree sign on trig labels in any unit', () => {
    const ruler = new sandbox.CircularRuler(makeStubCanvas(), makeConfig(sandbox))
    for (const unit of ['deg', 'grad']) {
      const S = sandbox.trigScales(unit).find(s => s.label === 'S')
      expect(ruler._formatTickLabel(30, S, 30)).not.toContain('°')
      expect(ruler._formatTickLabel(3, S, 3)).not.toContain('°')
    }
  })

  it('generates radian S ticks whose labels include π/6 and π/4', () => {
    const ruler = new sandbox.CircularRuler(makeStubCanvas(), makeConfig(sandbox))
    const S = sandbox.trigScales('rad').find(s => s.label === 'S')
    const labels = S.generateTicks(3).map(t => ruler._formatTickLabel(t.value, S, t.degValue))
    expect(labels).toContain('π/6')
    expect(labels).toContain('π/4')
  })

  it('FlatRuler renders a radian trig scale without throwing', () => {
    const S = sandbox.trigScales('rad').find(s => s.label === 'S')
    const config = [{ inner: null, outer: S, rotatable: false, rotation: 0 }]
    const ruler = new sandbox.FlatRuler(makeStubCanvas(), config)
    expect(() => ruler.render()).not.toThrow()
  })

  it('never hides a priority label behind a neighbouring one', () => {
    const labels = []
    const ctx = makeStubContext()
    ctx.fillText = (text) => labels.push(text)
    const canvas = { ...makeStubCanvas(), getContext: () => ctx }
    const s = new sandbox.Scale({
      label: 'X', formula: 'Math.log10(x)', range: [1, 10],
      ticks: [
        { value: 1.1, level: 1, priority: true },
        { value: 1.1001, level: 1, priority: true },
      ],
    })
    const ruler = new sandbox.CircularRuler(canvas, [{ inner: null, outer: s, rotatable: false, rotation: 0 }])
    labels.length = 0 // the constructor already rendered once
    ruler.render()
    // Both label as '1' but sit ~0.01° apart: a non-priority label would be dropped.
    expect(labels.filter(l => l === '1')).toHaveLength(2)
  })

  it('always draws a priority label, dropping the ordinary label it collides with', () => {
    for (const Ruler of [sandbox.CircularRuler, sandbox.FlatRuler]) {
      const labels = []
      const ctx = makeStubContext()
      ctx.fillText = (text) => labels.push(text)
      const canvas = { ...makeStubCanvas(), getContext: () => ctx }
      const S = sandbox.trigScales('rad').find(s => s.label === 'S')
      const config = [{ inner: null, outer: S, rotatable: false, rotation: 0 }]
      const ruler = new Ruler(canvas, config)
      ruler.render()
      // 90° (= π/2) sits ~2° from 80° (= 4π/9): only the priority one survives.
      expect(labels, Ruler.name).toContain('π/2')
      expect(labels, Ruler.name).not.toContain('4π/9')
    }
  })
})

describe('FlatRuler', () => {
  let sandbox
  beforeEach(() => { sandbox = setup() })

  it('lays out bands within the canvas on construction', () => {
    const canvas = makeStubCanvas()
    const config = makeConfig(sandbox)
    const ruler = new sandbox.FlatRuler(canvas, config)
    expect(ruler.width).toBe(400)
    expect(ruler.bandWidth).toBeGreaterThan(0)
    expect(ruler.bandHeight).toBeGreaterThan(0)
  })

  it('stacks bands top-to-bottom via bandYRange', () => {
    const canvas = makeStubCanvas()
    const config = makeConfig(sandbox)
    const ruler = new sandbox.FlatRuler(canvas, config)
    const b0 = ruler.bandYRange(0)
    const b1 = ruler.bandYRange(1)
    expect(b0.bottom).toBeCloseTo(b1.top)
  })

  it('render() does not throw with the stub context', () => {
    const canvas = makeStubCanvas()
    const config = makeConfig(sandbox)
    const ruler = new sandbox.FlatRuler(canvas, config)
    expect(() => ruler.render()).not.toThrow()
  })

  describe('pointer interaction', () => {
    it('dragging inside a rotatable band moves that band and fires onCircleRotate', () => {
      const canvas = makeStubCanvas()
      const config = makeConfig(sandbox)
      const ruler = new sandbox.FlatRuler(canvas, config)
      let movedIndex = null, movedRotation = null
      ruler.onCircleRotate = (i, r) => { movedIndex = i; movedRotation = r }

      const { top, bottom } = ruler.bandYRange(0)
      const midY = (top + bottom) / 2
      canvas.dispatch('pointerdown', { pointerId: 1, clientX: 50, clientY: midY })
      expect(ruler.dragging.type).toBe('circle')
      expect(ruler.dragging.index).toBe(0)
      canvas.dispatch('pointermove', { pointerId: 1, clientX: 150, clientY: midY })
      expect(movedIndex).toBe(0)
      expect(movedRotation).toBeGreaterThan(0)
    })

    it('dragging a fixed band moves every band together (global offset)', () => {
      const canvas = makeStubCanvas()
      const config = makeConfig(sandbox)
      const ruler = new sandbox.FlatRuler(canvas, config)
      let globalAngle = null
      ruler.onGlobalRotate = (a) => { globalAngle = a }
      const { top, bottom } = ruler.bandYRange(1) // band 1 is fixed (rotatable: false)
      const midY = (top + bottom) / 2
      canvas.dispatch('pointerdown', { pointerId: 1, clientX: 50, clientY: midY })
      expect(ruler.dragging.type).toBe('global')
      canvas.dispatch('pointermove', { pointerId: 1, clientX: 150, clientY: midY })
      expect(globalAngle).not.toBeNull()
    })

    it('dragging outside any band moves the cursor', () => {
      const canvas = makeStubCanvas()
      const config = makeConfig(sandbox)
      const ruler = new sandbox.FlatRuler(canvas, config)
      let cursorAngle = null
      ruler.onCursorMove = (a) => { cursorAngle = a }
      canvas.dispatch('pointerdown', { pointerId: 1, clientX: ruler.marginPx, clientY: 5 })
      expect(ruler.dragging.type).toBe('cursor')
      expect(cursorAngle).toBeCloseTo(0, 1)
    })
  })

  it('readAtCursor mirrors CircularRuler semantics for the same config/cursor', () => {
    const canvas = makeStubCanvas()
    const config = makeConfig(sandbox)
    const ruler = new sandbox.FlatRuler(canvas, config)
    ruler.cursorAngle = 0
    const results = ruler.readAtCursor()
    expect(results.length).toBe(2)
    for (const r of results) {
      expect(r.value).toBeCloseTo(1, 3)
    }
  })
})
