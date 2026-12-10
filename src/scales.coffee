# scales.coffee — Generic Scale class + built-in scale definitions

class @Scale
  constructor: (opts) ->
    @label   = opts.label   or '?'
    @formula = opts.formula or 'Math.log10(x)'
    @range   = opts.range   or [1, 10]
    @decades = opts.decades or null
    @color   = opts.color   or '#e0e0e0'
    @side    = opts.side    or 'outer'
    @ticks   = opts.ticks   or 'auto'
    @builtin = opts.builtin or false
    @angleUnit = opts.angleUnit or null
    @error   = null
    @fn      = null
    @compile()
    # Default: the range spans exactly one full circle. Specify decades only
    # when the angular scale must differ (e.g. S/T/ST stay aligned with D).
    @decadesAuto = not opts.decades?
    if @decadesAuto
      derived = Math.abs(@eval(@range[1]) - @eval(@range[0]))
      @decades = if isFinite(derived) and derived > 0 then derived else 1

  compile: ->
    @error = null
    try
      @fn = new Function('x', 'Math', 'return ' + @formula + ';')
      # quick sanity check
      testVal = @eval(@range[0])
      unless isFinite(testVal)
        # try mid-range
        mid = (@range[0] + @range[1]) / 2
        testVal = @eval(mid)
      unless isFinite(testVal)
        @error = 'Formula produces no finite values in range'
    catch e
      @error = e.message
      @fn = null

  eval: (x) ->
    return NaN unless @fn
    try
      val = @fn(x, Math)
      if typeof val is 'number' then val else NaN
    catch e
      NaN

  # Convert a value to an angle in degrees [0, 360)
  valueToAngle: (x) ->
    pos = @eval(x)
    return null unless isFinite(pos)
    basePos = @eval(@range[0])
    return null unless isFinite(basePos)
    angle = 360 * (pos - basePos) / @decades
    # normalize to [0, 360)
    angle = ((angle % 360) + 360) % 360
    angle

  # Convert an angle back to a value (inverse via bisection)
  angleToValue: (angle) ->
    return null unless @fn
    basePos = @eval(@range[0])
    return null unless isFinite(basePos)
    targetPos = basePos + angle * @decades / 360
    # bisection: find x such that eval(x) = targetPos
    lo = @range[0]
    hi = @range[1]
    for i in [0..60]
      mid = (lo + hi) / 2
      val = @eval(mid)
      return null unless isFinite(val)
      if val < targetPos
        lo = mid
      else
        hi = mid
    (lo + hi) / 2

  # Generate tick marks; minAngle (degrees) filters ticks too close together
  generateTicks: (minAngle = 1.5) ->
    return @ticks if Array.isArray(@ticks)
    unless @angleUnit is 'rad'
      return @autoTicks(minAngle)
    # Radian trig scales: generate the ticks on the equivalent degree scale
    # (same formula and range expressed in degrees) so the angular positions
    # are identical, then convert each value to radians while keeping the
    # degree value for the π-fraction labels.
    degFormula = @formula.replace(/\bx\b/g, '(x * Math.PI / 180)')
    degScale = new Scale
      label: @label
      formula: degFormula
      range: [@range[0] * 180 / Math.PI, @range[1] * 180 / Math.PI]
      decades: @decades
    ticks = degScale.generateTicks(minAngle)
    for tick in ticks
      tick.degValue = tick.value
      tick.value = tick.value * Math.PI / 180
    ticks

  autoTicks: (minAngle = 1.5) ->
    [min, max] = @range
    # Determine tick density based on scale type
    if @formula.indexOf('log10') >= 0 or @formula.indexOf('log(') >= 0
      @_logTicks(min, max, minAngle)
    else
      @_linearTicks(min, max, minAngle)

  # Largest subdivision count in [10, 5, 2] whose ticks stay >= minAngle apart.
  # 10% tolerance: minAngle is a readability target, not a hard limit —
  # without it, a 2.99° segment loses its midpoint tick for 0.01°.
  _subdivCount: (angle, minAngle) ->
    for n in [10, 5, 2]
      return n if angle / n >= minAngle * 0.9
    0

  _logTicks: (min, max, minAngle = 1.5) ->
    # Support reversed ranges (e.g. sqrt scale where values decrease as angle increases)
    if min > max
      [min, max] = [max, min]
    ticks = []
    # 3-level hierarchy for log scales with adaptive subdivision:
    # Level 1 (major): integers x 10^d — long, labeled
    # Level 2 (medium): 1/10, 1/5, or 1/2 subdivisions — medium, no label
    # Level 3 (minor): further subdivisions — short
    # Subdivision density adapts to available angular space (minAngle).
    startDec = Math.floor(Math.log10(min))
    endDec = Math.ceil(Math.log10(max)) - 1
    for d in [startDec..endDec]
      base = Math.pow(10, d)
      for i in [1..9]
        val = base * i
        nextVal = if i is 9 then base * 10 else base * (i + 1)
        continue if val >= max
        ticks.push {value: val, level: 1} if val >= min
        # Angular span of this integer segment (use actual formula, not assumed log10)
        a1 = @valueToAngle(val)
        a2 = @valueToAngle(nextVal)
        segAngle = Math.abs(a2 - a1)
        if segAngle > 180 then segAngle = 360 - segAngle
        # Choose level 2 subdivision count (prefer 10, fall back to 5, then 2)
        l2Count = @_subdivCount(segAngle, minAngle)
        continue unless l2Count > 0
        # Build level 2 tick positions (including segment boundaries for level 3)
        l2Positions = [val]
        for j in [1...l2Count]
          l2val = base * (i + j / l2Count)
          l2Positions.push l2val
          if l2val >= min and l2val < max
            ticks.push {value: l2val, level: 2}
        l2Positions.push nextVal
        # Level 3: sub-subdivisions within each level-2 sub-segment
        subAngle = segAngle / l2Count
        l3Count = @_subdivCount(subAngle, minAngle)
        if l3Count > 0
          for seg in [0...l2Count]
            segStart = l2Positions[seg]
            segEnd = l2Positions[seg + 1]
            for k in [1...l3Count]
              l3val = segStart + (segEnd - segStart) * k / l3Count
              if l3val >= min and l3val < max
                ticks.push {value: l3val, level: 3}
    # The max boundary closes the range: include it unless it wraps onto the
    # min boundary (D/A/K: 10/100/1000 land on the same angle as 1) or is
    # already a tick. Flagged priority so its label is never filtered out
    # (e.g. 90° on S, 45° on T).
    aMax = @valueToAngle(max)
    aMin = @valueToAngle(min)
    if aMax? and aMin? and not ticks.some((t) -> Math.abs(t.value - max) < 1e-9)
      diff = Math.abs(aMax - aMin) % 360
      diff = 360 - diff if diff > 180
      ticks.push {value: max, level: 1, priority: true} if diff > 0.01
    ticks.sort (a, b) -> a.value - b.value
    ticks

  _linearTicks: (min, max, minAngle = 1.5) ->
    if min > max
      [min, max] = [max, min]
    ticks = []
    span = max - min
    if span <= 1
      step = 0.1
    else if span <= 10
      step = 1
    else if span <= 100
      step = 10
    else
      step = Math.pow(10, Math.floor(Math.log10(span)))
    # Angular span per step
    stepAngle = 360 * step / (span * @decades)
    # Choose subdivision based on minAngle
    l2Count = @_subdivCount(stepAngle, minAngle)
    l3Count = if l2Count > 0 then @_subdivCount(stepAngle / l2Count, minAngle) else 0
    val = Math.ceil(min / step) * step
    # Epsilon guards against float accumulation (0.1 * 10 < 1)
    while val < max - 1e-9
      ticks.push {value: val, level: 1}
      if l2Count > 0
        for j in [1...l2Count]
          l2val = val + step * j / l2Count
          if l2val < max
            ticks.push {value: l2val, level: 2}
          if l3Count > 0
            segStart = val + step * (j - 1) / l2Count
            segEnd = l2val
            for k in [1...l3Count]
              l3val = segStart + (segEnd - segStart) * k / l3Count
              if l3val < max
                ticks.push {value: l3val, level: 3}
      val += step
    ticks

  toJSON: ->
    {
      label: @label
      formula: @formula
      range: @range
      decades: @decades
      color: @color
      side: @side
      ticks: @ticks
      builtin: @builtin
    }

# Trigonometric scales S, T and ST for an angle unit ('deg', 'grad', 'mil'
# or 'rad'). Values are expressed in that unit; the formula converts them to
# radians. Ranges are the degree ranges converted to the unit.
@trigScales = (unit) ->
  unit = 'deg' unless unit in ['deg', 'grad', 'mil', 'rad']
  rangeFactor = switch unit
    when 'grad' then 10 / 9
    when 'mil' then 160 / 9   # 6400 mils per turn: 6400 / 360
    when 'rad' then Math.PI / 180
    else 1
  toRad = switch unit
    when 'grad' then 'x * Math.PI / 200'
    when 'mil' then 'x * Math.PI / 3200'   # 1 mil = 2π / 6400 rad
    when 'rad' then 'x'
    else 'x * Math.PI / 180'
  scales = [
    new Scale
      label: 'S'
      formula: "Math.log10(Math.sin(#{toRad}))"
      range: [5.7 * rangeFactor, 90 * rangeFactor]
      decades: 1
      color: '#888'
      side: 'outer'
      builtin: true
    new Scale
      label: 'T'
      formula: "Math.log10(Math.tan(#{toRad}))"
      range: [5.7 * rangeFactor, 45 * rangeFactor]
      decades: 1
      color: '#888'
      side: 'inner'
      builtin: true
    new Scale
      label: 'ST'
      formula: "Math.log10(Math.sin(#{toRad}))"
      range: [0.57 * rangeFactor, 5.7 * rangeFactor]
      decades: 1
      color: '#888'
      side: 'inner'
      builtin: true
  ]
  s.angleUnit = unit for s in scales
  scales

# Built-in scale definitions
@BUILTIN_SCALES = [
  new Scale
    label: 'D'
    formula: 'Math.log10(x)'
    range: [1, 10]
    color: '#111'
    side: 'outer'
    builtin: true
  new Scale
    label: 'C'
    formula: 'Math.log10(x)'
    range: [1, 10]
    color: '#111'
    side: 'inner'
    builtin: true
  new Scale
    label: 'A'
    formula: 'Math.log10(x) / 2'
    range: [1, 100]
    color: '#444'
    side: 'inner'
    builtin: true
  new Scale
    label: 'B'
    formula: 'Math.log10(x) / 2'
    range: [1, 100]
    color: '#444'
    side: 'outer'
    builtin: true
  new Scale
    label: 'K'
    formula: 'Math.log10(x) / 3'
    range: [1, 1000]
    color: '#666'
    side: 'inner'
    builtin: true
  new Scale
    label: 'L'
    formula: 'x'
    range: [0, 1]
    color: '#666'
    side: 'outer'
    builtin: true
  trigScales('deg')...
  new Scale
    label: 'sqrt'
    formula: 'Math.log10(Math.sqrt(1 - .01 * x * x))'
    range: [Math.sqrt(99), 0.1]
    color: '#c44'
    side: 'outer'
    builtin: true
]
