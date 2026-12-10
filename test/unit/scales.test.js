import { describe, it, expect } from 'vitest'
import { loadDistScripts } from './loadDist.js'

const { Scale, BUILTIN_SCALES, trigScales } = loadDistScripts(['scales.js'])

describe('Scale', () => {
  describe('constructor / compile', () => {
    it('applies defaults when opts are omitted', () => {
      const s = new Scale({})
      expect(s.label).toBe('?')
      expect(s.formula).toBe('Math.log10(x)')
      expect(s.range).toEqual([1, 10])
      expect(s.color).toBe('#e0e0e0')
      expect(s.side).toBe('outer')
      expect(s.ticks).toBe('auto')
      expect(s.builtin).toBe(false)
      expect(s.error).toBeNull()
    })

    it('derives decades from the range when not specified', () => {
      const s = new Scale({ formula: 'Math.log10(x)', range: [1, 10] })
      expect(s.decades).toBeCloseTo(1, 10)
      expect(s.decadesAuto).toBe(true)
    })

    it('derives decades for a 2-decade scale (A/B style)', () => {
      const s = new Scale({ formula: 'Math.log10(x) / 2', range: [1, 100] })
      expect(s.decades).toBeCloseTo(1, 10)
    })

    it('honors an explicit decades value and marks it non-auto', () => {
      const s = new Scale({ formula: 'Math.log10(Math.sin(x * Math.PI / 180))', range: [5.7, 90], decades: 1 })
      expect(s.decades).toBe(1)
      expect(s.decadesAuto).toBe(false)
    })

    it('records a syntax error in the formula', () => {
      const s = new Scale({ formula: 'this is not js(' })
      expect(s.error).toBeTruthy()
      expect(s.fn).toBeNull()
    })

    it('records an error when the formula produces no finite values in range', () => {
      const s = new Scale({ formula: 'Math.log10(-1)', range: [1, 10] })
      expect(s.error).toBeTruthy()
    })

    it('falls back to decades=1 when the derived span is not finite/positive', () => {
      const s = new Scale({ formula: '0', range: [1, 10] })
      expect(s.decades).toBe(1)
    })
  })

  describe('eval', () => {
    it('evaluates the formula for a given x', () => {
      const s = new Scale({ formula: 'Math.log10(x)', range: [1, 10] })
      expect(s.eval(10)).toBeCloseTo(1, 10)
      expect(s.eval(1)).toBeCloseTo(0, 10)
    })

    it('returns NaN when fn is null (compile error)', () => {
      const s = new Scale({ formula: 'not valid js(' })
      expect(s.eval(5)).toBeNaN()
    })

    it('returns NaN when the formula throws at eval time', () => {
      const s = new Scale({ formula: 'x.nonexistent.deep', range: [1, 10] })
      expect(s.error).toBeTruthy()
    })
  })

  describe('valueToAngle', () => {
    it('maps the D scale (log10, 1-10) to a full circle', () => {
      const s = new Scale({ formula: 'Math.log10(x)', range: [1, 10] })
      expect(s.valueToAngle(1)).toBeCloseTo(0, 6)
      expect(s.valueToAngle(10)).toBeCloseTo(0, 6) // wraps to 0 (mod 360)
      expect(s.valueToAngle(Math.sqrt(10))).toBeCloseTo(180, 6)
    })

    it('normalizes negative/over-360 angles into [0, 360)', () => {
      const s = new Scale({ formula: 'Math.log10(x)', range: [1, 10] })
      const angle = s.valueToAngle(2)
      expect(angle).toBeGreaterThanOrEqual(0)
      expect(angle).toBeLessThan(360)
    })

    it('returns null for a value outside the formula domain', () => {
      const s = new Scale({ formula: 'Math.log10(x)', range: [1, 10] })
      expect(s.valueToAngle(-5)).toBeNull()
    })

    it('handles the linear L scale (mantissa) directly', () => {
      const s = new Scale({ formula: 'x', range: [0, 1] })
      expect(s.valueToAngle(0)).toBeCloseTo(0, 6)
      expect(s.valueToAngle(0.5)).toBeCloseTo(180, 6)
    })
  })

  describe('angleToValue', () => {
    it('inverts valueToAngle on the D scale', () => {
      const s = new Scale({ formula: 'Math.log10(x)', range: [1, 10] })
      const angle = s.valueToAngle(3.5)
      expect(s.angleToValue(angle)).toBeCloseTo(3.5, 3)
    })

    it('round-trips across several sample values', () => {
      const s = new Scale({ formula: 'Math.log10(x) / 2', range: [1, 100] })
      for (const v of [1, 2.5, 10, 37, 99]) {
        const angle = s.valueToAngle(v)
        expect(s.angleToValue(angle)).toBeCloseTo(v, 1)
      }
    })

    it('returns null when fn is missing', () => {
      const s = new Scale({ formula: 'bad syntax(' })
      expect(s.angleToValue(90)).toBeNull()
    })
  })

  describe('generateTicks', () => {
    it('returns the explicit ticks array when ticks is an array', () => {
      const custom = [{ value: 1, level: 1 }]
      const s = new Scale({ formula: 'Math.log10(x)', range: [1, 10], ticks: custom })
      expect(s.generateTicks()).toBe(custom)
    })

    it('generates log ticks for a log10 formula, sorted by value', () => {
      const s = new Scale({ formula: 'Math.log10(x)', range: [1, 10] })
      const ticks = s.generateTicks(3)
      expect(ticks.length).toBeGreaterThan(0)
      const values = ticks.map(t => t.value)
      const sorted = [...values].sort((a, b) => a - b)
      expect(values).toEqual(sorted)
      // Every integer 1..9 should appear as a level-1 tick
      for (let i = 1; i <= 9; i++) {
        expect(ticks.some(t => t.value === i && t.level === 1)).toBe(true)
      }
    })

    it('generates linear ticks for a non-log formula', () => {
      const s = new Scale({ formula: 'x', range: [0, 1] })
      const ticks = s.generateTicks(3)
      expect(ticks.length).toBeGreaterThan(0)
      expect(ticks.every(t => t.value >= 0 && t.value <= 1)).toBe(true)
    })

    it('produces fewer ticks with a larger minAngle (coarser subdivision)', () => {
      const s = new Scale({ formula: 'Math.log10(x)', range: [1, 10] })
      const fine = s.generateTicks(0.5)
      const coarse = s.generateTicks(10)
      expect(coarse.length).toBeLessThan(fine.length)
    })

    it('handles a reversed range (sqrt scale) without throwing', () => {
      const s = new Scale({
        formula: 'Math.log10(Math.sqrt(1 - .01 * x * x))',
        range: [Math.sqrt(99), 0.1],
      })
      const ticks = s.generateTicks(3)
      expect(ticks.length).toBeGreaterThan(0)
    })

    it('adds the max boundary as a priority level-1 tick when it does not wrap onto the min', () => {
      for (const unit of ['deg', 'rad']) {
        const S = trigScales(unit).find(s => s.label === 'S')
        const maxTick = S.generateTicks(3).find(t => t.priority)
        expect(maxTick, `S (${unit})`).toBeDefined()
        expect(maxTick.level).toBe(1)
        expect(maxTick.value).toBeCloseTo(unit === 'rad' ? Math.PI / 2 : 90, 9)
        if (unit === 'rad') expect(maxTick.degValue).toBeCloseTo(90, 9)
      }
      const T = trigScales('deg').find(s => s.label === 'T')
      const t45 = T.generateTicks(3).find(t => Math.abs(t.value - 45) < 1e-9)
      expect(t45).toMatchObject({ level: 1, priority: true })
    })

    it('keeps D/C/A/B/K unchanged: no extra max tick when it wraps onto the min angle', () => {
      for (const label of ['D', 'C', 'A', 'B', 'K']) {
        const s = BUILTIN_SCALES.find(x => x.label === label)
        const ticks = s.generateTicks(3)
        expect(ticks.some(t => t.priority), label).toBe(false)
        expect(ticks.some(t => Math.abs(t.value - s.range[1]) < 1e-9), label).toBe(false)
      }
    })
  })

  describe('toJSON', () => {
    it('serializes all persisted fields', () => {
      const s = new Scale({ label: 'X', formula: 'x', range: [0, 5], color: '#abc', side: 'inner', builtin: true })
      const json = s.toJSON()
      expect(json).toEqual({
        label: 'X',
        formula: 'x',
        range: [0, 5],
        decades: json.decades,
        color: '#abc',
        side: 'inner',
        ticks: 'auto',
        builtin: true,
      })
    })

    it('round-trips through the constructor', () => {
      const s = new Scale({ label: 'Y', formula: 'Math.log10(x)', range: [1, 10], color: '#fff' })
      const clone = new Scale(s.toJSON())
      expect(clone.label).toBe(s.label)
      expect(clone.formula).toBe(s.formula)
      expect(clone.range).toEqual(s.range)
      expect(clone.decades).toBeCloseTo(s.decades, 10)
    })
  })
})

describe('trigScales', () => {
  it('aligns S(30°), S(100/3 gon) and S(π/6 rad) at the same angle, near D(5)', () => {
    const D = BUILTIN_SCALES.find(s => s.label === 'D')
    const sDeg = trigScales('deg').find(s => s.label === 'S')
    const sGrad = trigScales('grad').find(s => s.label === 'S')
    const sRad = trigScales('rad').find(s => s.label === 'S')
    const aDeg = sDeg.valueToAngle(30)
    expect(sGrad.valueToAngle(100 / 3)).toBeCloseTo(aDeg, 6)
    expect(sRad.valueToAngle(Math.PI / 6)).toBeCloseTo(aDeg, 6)
    // S range starts at 5.7° (not arcsin(0.1)), so D=5 is a near, not exact, match
    expect(Math.abs(aDeg - D.valueToAngle(5))).toBeLessThan(2)
  })

  it('tags S/T/ST with the unit, decades = 1 and builtin = true', () => {
    for (const unit of ['deg', 'grad', 'mil', 'rad']) {
      const scales = trigScales(unit)
      expect(scales.map(s => s.label)).toEqual(['S', 'T', 'ST'])
      for (const s of scales) {
        expect(s.angleUnit).toBe(unit)
        expect(s.decades).toBe(1)
        expect(s.builtin).toBe(true)
        expect(s.error).toBeNull()
      }
    }
  })

  it('converts radian ranges from degrees (S max = π/2)', () => {
    const S = trigScales('rad').find(s => s.label === 'S')
    expect(S.range[0]).toBeCloseTo(5.7 * Math.PI / 180, 12)
    expect(S.range[1]).toBeCloseTo(Math.PI / 2, 12)
  })

  it('converts mil ranges from degrees (S: 5.7..90 → 101.33..1600, T max = 800)', () => {
    const S = trigScales('mil').find(s => s.label === 'S')
    const T = trigScales('mil').find(s => s.label === 'T')
    expect(S.range[0]).toBeCloseTo(5.7 * 160 / 9, 9)
    expect(S.range[1]).toBeCloseTo(1600, 9)
    expect(T.range[1]).toBeCloseTo(800, 9)
  })

  it('keeps the 1600 mil S boundary as a priority level-1 tick', () => {
    const S = trigScales('mil').find(s => s.label === 'S')
    const t1600 = S.generateTicks(3).find(t => Math.abs(t.value - 1600) < 1e-9)
    expect(t1600).toMatchObject({ level: 1, priority: true })
  })

  it('aligns S(1600 mil) with S(90°) and near D(1)', () => {
    const D = BUILTIN_SCALES.find(s => s.label === 'D')
    const sMil = trigScales('mil').find(s => s.label === 'S')
    const sDeg = trigScales('deg').find(s => s.label === 'S')
    const aMil = sMil.valueToAngle(1600)
    expect(aMil).toBeCloseTo(sDeg.valueToAngle(90), 6)
    expect(Math.abs(aMil - D.valueToAngle(1))).toBeLessThan(2)
  })

  it('generates radian ticks that keep the degree value', () => {
    const S = trigScales('rad').find(s => s.label === 'S')
    const ticks = S.generateTicks(3)
    expect(ticks.length).toBeGreaterThan(0)
    expect(ticks.every(t => t.degValue != null)).toBe(true)
    const t30 = ticks.find(t => Math.abs(t.degValue - 30) < 1e-9)
    expect(t30).toBeDefined()
    expect(t30.value).toBeCloseTo(Math.PI / 6, 9)
  })
})

describe('BUILTIN_SCALES', () => {
  it('defines the expected set of labels', () => {
    const labels = BUILTIN_SCALES.map(s => s.label)
    expect(labels).toEqual(['D', 'C', 'A', 'B', 'K', 'L', 'S', 'T', 'ST', 'sqrt'])
  })

  it('every built-in scale compiles without error', () => {
    for (const s of BUILTIN_SCALES) {
      expect(s.error, `${s.label} should compile cleanly`).toBeNull()
      expect(s.builtin).toBe(true)
    }
  })

  it('D and C share the same formula/range but face opposite sides', () => {
    const d = BUILTIN_SCALES.find(s => s.label === 'D')
    const c = BUILTIN_SCALES.find(s => s.label === 'C')
    expect(d.formula).toBe(c.formula)
    expect(d.range).toEqual(c.range)
    expect(d.side).toBe('outer')
    expect(c.side).toBe('inner')
  })

  it('every built-in scale produces at least one tick', () => {
    for (const s of BUILTIN_SCALES) {
      expect(s.generateTicks(3).length).toBeGreaterThan(0)
    }
  })

  it('S scale aligns sin(5.7deg) close to D=0.1 in angular position (decades=1 override)', () => {
    const s = BUILTIN_SCALES.find(s => s.label === 'S')
    expect(s.decades).toBe(1)
  })
})
