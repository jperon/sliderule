# ruler.coffee — Canvas rendering + pointer interaction for circular and flat slide rules

# Canvas color palette for the current display mode. True black background
# in dark mode (not dark gray) since this is meant for OLED screens, where
# black pixels are actually off. Shared by CircularRuler and FlatRuler.
themeFor = (darkMode) ->
  if darkMode
    {bg: '#000', bgBorder: '#555', ringBorder: '#444', ringShade: 'rgba(255,255,255,0.04)'}
  else
    {bg: '#fff', bgBorder: '#999', ringBorder: '#bbb', ringShade: 'rgba(0,0,0,0.02)'}

# FlatRuler shows a bit more than one full decade at zero rotation (e.g.
# ~0.9-11 for a 1-10 scale) rather than cutting the pattern off flush with
# the screen edges, since a tick landing exactly on the edge is hard to
# read. Expressed as a fraction of one decade's width, padded on each side.
FLAT_MARGIN_FRACTION = 0.045

# Minimum pixel gap between adjacent minor ticks in FlatRuler. Below this,
# thin out subdivisions (same mechanism the circular ruler already uses —
# generateTicks(minAngle) — just with minAngle raised so it stays
# meaningful when a decade's pixel width is small) rather than keep drawing
# ticks too close together to tell apart. Less precise on narrow screens,
# but legible, instead of stretching the band past the viewport.
FLAT_MIN_TICK_PX = 3

# Indices of the rings/bands that move together with `index`: itself plus
# every other member of the same non-null group. An ungrouped ring only
# ever moves alone.
linkedIndices = (config, index) ->
  group = config[index]?.group
  return [index] unless group?
  (i for ring, i in config when ring.group is group)

gcd = (a, b) ->
  a = Math.abs(a)
  b = Math.abs(b)
  while b isnt 0
    [a, b] = [b, a % b]
  a

# Reduced fraction of π for a degree value: d/180 = k/n, shown as "π/n",
# "kπ/n", or "π" when k = n = 1.
formatPiFraction = (degValue) ->
  d = degValue
  p = 0
  while p < 3 and Math.abs(d - Math.round(d)) > 1e-9
    d *= 10
    p += 1
  k = Math.round(d)
  return '0' if k is 0
  n = 180 * Math.pow(10, p)
  g = gcd(k, n)
  k = k / g
  n = n / g
  if k is n
    'π'
  else if k is 1
    "π/#{n}"
  else
    "#{k}π/#{n}"

formatTickLabel = (value, scale, degValue) ->
  if scale.formula.indexOf('sin') >= 0 or scale.formula.indexOf('tan') >= 0
    if scale.angleUnit is 'rad' and degValue?
      formatPiFraction(degValue)
    else if value < 1
      value.toFixed(2)
    else if value < 10
      value.toFixed(1)
    else
      Math.round(value).toString()
  else if scale.formula.indexOf('log10') >= 0 or scale.formula.indexOf('log(') >= 0
    # Log scales: integers without trailing zeros
    if value >= 1
      Math.round(value).toString()
    else
      # Sub-1 values (e.g. sqrt scale): show with one decimal
      value.toFixed(1)
  else
    # Linear and other scales: no non-significant trailing zeros
    if value >= 100
      Math.round(value).toString()
    else if value >= 10
      value.toFixed(0)
    else if value >= 1
      parseFloat(value.toFixed(1)).toString()
    else
      parseFloat(value.toFixed(2)).toString()

class @CircularRuler
  constructor: (canvas, config) ->
    @canvas = canvas
    @ctx = canvas.getContext('2d')
    @config = config          # array of circle objects
    @cursorAngle = 0          # degrees, 0 = top (12 o'clock)
    @globalRotation = 0       # degrees, applied on top of every ring's own rotation
    @dpr = window.devicePixelRatio or 1
    @width = 0
    @height = 0
    @cx = 0
    @cy = 0
    @offCenter = false        # display option: shift center left for phone screens
    @outerRadius = 0
    @ringWidth = 0
    @dragging = null           # {type: 'circle'|'cursor'|'global', index, startAngle, startRotation}
    @darkMode = false          # display option: true black background for OLED
    @onCursorMove = null       # callback(angle)
    @onCircleRotate = null     # callback(index, angle)
    @onGlobalRotate = null     # callback(angle)
    @_bindEvents()
    @resize()

  resize: ->
    @width = window.innerWidth
    @height = window.innerHeight
    # On some WebView launches (notably WebAPK cold starts) the viewport
    # briefly reports 0x0 before layout settles. Rendering with that would
    # throw (negative radius) and, since no further real resize event
    # follows, leave the canvas permanently blank. Retry on the next frame
    # instead until real dimensions are available.
    if @width <= 0 or @height <= 0
      requestAnimationFrame(=> @resize())
      return
    @canvas.style.width = @width + 'px'
    @canvas.style.height = @height + 'px'
    @canvas.width = @width * @dpr
    @canvas.height = @height * @dpr
    @ctx.setTransform(@dpr, 0, 0, @dpr, 0, 0)
    if @offCenter
      if @width >= @height
        # Landscape: the controls/readout sit at the side, so shift the
        # ruler toward the bottom quarter instead of the left quarter
        # (which would be portrait's off-center direction).
        @cx = @width / 2
        @cy = @height * 3 / 4
        @outerRadius = Math.max(0, Math.min(@height * 0.75, @width / 2 - 8))
      else
        @cx = @width / 4
        @cy = @height / 2
        @outerRadius = Math.max(0, Math.min(@width * 0.75, @height / 2 - 8))
    else
      @cx = @width / 2
      @cy = @height / 2
      @outerRadius = Math.max(0, Math.min(@width, @height) / 2 - 8)
    nCircles = @config.length
    @ringWidth = @outerRadius / (nCircles * 1.5 + 1)
    # The innermost ring's inner edge borders the empty center (not another
    # ring), so unlike every other ring it can grow into that space if it
    # needs the extra room — e.g. it carries two scales — without disturbing
    # any other ring's layout. Only borrow from the center when necessary,
    # and never past a small minimum so a pivot area always remains.
    lastRing = @config[nCircles - 1]
    lastHasBoth = lastRing? and lastRing.outer? and lastRing.outer.visible isnt false and \
                  lastRing.inner? and lastRing.inner.visible isnt false
    holeR = @outerRadius - nCircles * @ringWidth
    minHoleR = @ringWidth * 0.6
    @lastRingExtra = if lastHasBoth then Math.max(0, Math.min(@ringWidth * 0.6, holeR - minHoleR)) else 0
    @render()

  # Get radius range for a circle index
  circleRadii: (index) ->
    outerR = @outerRadius - index * @ringWidth
    extra = if index is @config.length - 1 then @lastRingExtra or 0 else 0
    innerR = outerR - @ringWidth - extra
    {outer: outerR, inner: innerR}

  _theme: -> themeFor(@darkMode)

  render: ->
    ctx = @ctx
    theme = @_theme()
    ctx.clearRect(0, 0, @width, @height)

    # Draw background circle
    ctx.beginPath()
    ctx.arc(@cx, @cy, @outerRadius + 4, 0, 2 * Math.PI)
    ctx.fillStyle = theme.bg
    ctx.fill()
    ctx.strokeStyle = theme.bgBorder
    ctx.lineWidth = 1
    ctx.stroke()

    for circle, i in @config
      @_drawCircle(i, circle)

    @_drawCursor()

  _drawCircle: (index, circle) ->
    ctx = @ctx
    theme = @_theme()
    {outer: outerR, inner: innerR} = @circleRadii(index)
    rotation = (circle.rotation or 0) + (@globalRotation or 0)  # degrees

    # Draw ring background (subtle shading for rotatable circles)
    if circle.rotatable
      ctx.beginPath()
      ctx.arc(@cx, @cy, outerR, 0, 2 * Math.PI)
      ctx.arc(@cx, @cy, innerR, 0, 2 * Math.PI, true)
      ctx.fillStyle = theme.ringShade
      ctx.fill()

    # Draw ring borders
    ctx.beginPath()
    ctx.arc(@cx, @cy, outerR, 0, 2 * Math.PI)
    ctx.strokeStyle = theme.ringBorder
    ctx.lineWidth = 1
    ctx.stroke()
    ctx.beginPath()
    ctx.arc(@cx, @cy, innerR, 0, 2 * Math.PI)
    ctx.stroke()

    # Draw scales on this ring. When a ring carries scales on both edges,
    # each one only gets half the ring's width to grow into, so their ticks
    # and numerals (which extend inward from their own edge) don't meet and
    # overlap in the middle.
    hasBoth = circle.outer? and circle.outer.visible isnt false and circle.inner? and circle.inner.visible isnt false
    for side in ['outer', 'inner']
      scale = circle[side]
      continue unless scale? and scale.visible isnt false
      @_drawScale(scale, outerR, innerR, rotation, side, index, hasBoth)

  _drawScale: (scale, outerR, innerR, rotation, side, ringIndex = 0, hasBoth = false) ->
    return if scale.error
    ctx = @ctx
    ticks = scale.generateTicks(@minTickAngle or 3)
    isOuter = (side is 'outer')
    tickRadius = if isOuter then outerR else innerR
    # Inner-edge scales (on the inner boundary of a ring) point outward.
    # Outer-edge scales (on the outer boundary of a ring) point inward.
    # Thus adjacent rings face each other across a shared circle.
    tickDir = if isOuter then -1 else +1
    ringWidth = outerR - innerR
    budget = if hasBoth then ringWidth / 2 else ringWidth

    # Labels must never collide: skip one that is too close to the previously
    # drawn label. The threshold is the angular width of a ~2-digit label.
    # Font size scales with the space available to this scale (itself derived
    # from viewport size), so text stays legible on small screens, shrinks
    # to fit when a ring hosts two scales, and stays proportionate on large
    # screens without any one label's extent exceeding its half of the ring.
    # The numeral sits beside its tick (angular offset) rather than beyond
    # its tip, so it costs almost no extra radial depth; it can afford to be
    # noticeably larger than when it had to fit within tickLen + full height.
    # A single-scale ring has twice the budget of a two-scale ring; use a
    # smaller factor for it so its numerals aren't disproportionately huge
    # compared to neighboring rings.
    sizeFactor = if hasBoth then 0.55 else 0.32
    labelFontSize = Math.max(9, Math.min(24, budget * sizeFactor))
    letterFontSize = labelFontSize * (17 / 22)
    # Reserve room for the label past the tick tip so tick + label together
    # stay within this scale's half of the ring; otherwise, on a ring with
    # both an inner and an outer scale, the two sets of numerals meet and
    # overlap at the ring's midline. The label is vertically centered on its
    # anchor (textBaseline 'middle'), so roughly half its height reaches
    # further toward the ring's midline than the anchor point itself —
    # that half-height must be reserved too.
    labelGap = labelFontSize * 0.3 + 5
    labelHalfHeight = labelFontSize * 0.4
    maxTickLen = Math.max(6, Math.min(20, budget - labelGap - labelHalfHeight - 2))
    approxLabelR = tickRadius + tickDir * (maxTickLen + labelGap)
    minLabelAngle = (labelFontSize * 2 / approxLabelR) * 180 / Math.PI
    lastLabelAngle = null
    # Priority labels (e.g. the S scale's π/2 endpoint) are always drawn;
    # ordinary labels that would collide with one are dropped instead.
    priorityAngles = []
    for tick in ticks when tick.priority
      angle = scale.valueToAngle(tick.value)
      continue unless angle?
      priorityAngles.push(angle)
    # The scale letter is drawn at the numeral radius, past the index tick;
    # reserve that angular slot so no numeral overlaps it. The offset is set
    # so the reserved slot's near edge clears the index tick (angle 0) by a
    # small margin, regardless of the letter's width.
    letterMinAngle = ((letterFontSize * 0.75 * scale.label.length + labelFontSize * 2) / 2 / approxLabelR) * 180 / Math.PI
    # Stagger each ring/side's fixed label to a distinct angle. Without this,
    # every ring's letter (and adjacent numerals) would sit at the same
    # screen angle near the index tick and stack up radially into a jumble
    # whenever several rings share the same rotation (e.g. the default state).
    labelSlot = 2 * ringIndex + (if isOuter then 0 else 1)
    scaleLabelOffset = letterMinAngle + 2 + labelSlot * 12
    # Built-in scale colors are dark grays meant for a white background —
    # invisible against dark mode's true black. Use white for ticks and
    # numerals there instead.
    tickColor = if @darkMode then '#fff' else scale.color

    # Numerals must never be hidden by the letter: find the nearest angle to
    # the preferred slot where the letter doesn't overlap any numeral that
    # will actually be drawn (rather than skip numerals near the letter).
    occupiedAngles = []
    prevOccupied = null
    for tick in ticks
      continue unless (tick.level or 1) is 1
      angle = scale.valueToAngle(tick.value)
      continue unless angle?
      if prevOccupied?
        diff = Math.abs(angle - prevOccupied) % 360
        diff = 360 - diff if diff > 180
        continue if diff < minLabelAngle
      prevOccupied = angle
      occupiedAngles.push(((angle + rotation) % 360 + 360) % 360)
    labelOffset = scaleLabelOffset
    step = 3
    spread = 0
    while spread <= 60
      candidates = if spread is 0 then [scaleLabelOffset] else [scaleLabelOffset + spread, scaleLabelOffset - spread]
      clearCandidate = null
      for candidate in candidates
        norm = ((candidate % 360) + 360) % 360
        clear = true
        for occupied in occupiedAngles
          d = Math.abs(norm - occupied) % 360
          d = 360 - d if d > 180
          if d < letterMinAngle
            clear = false
            break
        if clear
          clearCandidate = norm
          break
      if clearCandidate?
        labelOffset = clearCandidate
        break
      spread += step

    for tick in ticks
      angle = scale.valueToAngle(tick.value)
      continue unless angle?

      totalAngle = (angle + rotation - 90) * Math.PI / 180
      level = tick.level or 1
      # Highlight half-integer marks (e.g. 1.5, 2.5, ...) in red for readability
      isHalf = Math.abs((tick.value % 1) - 0.5) < 0.01

      # Tick dimensions by level, scaled to fill the inter-ring gap
      if level is 1
        tickLen = maxTickLen
        lineWidth = 2.5
        fontSize = labelFontSize
        showLabel = true
      else if level is 2
        tickLen = if isHalf then maxTickLen * 0.88 else maxTickLen * 0.65
        lineWidth = if isHalf then 2.0 else 1.2
        fontSize = 0
        showLabel = false
      else
        tickLen = maxTickLen * 0.4
        lineWidth = 0.8
        fontSize = 0
        showLabel = false

      if showLabel and not tick.priority
        for pAngle in priorityAngles
          diff = Math.abs(angle - pAngle) % 360
          diff = 360 - diff if diff > 180
          if diff < minLabelAngle
            showLabel = false
            break
      if showLabel
        # Priority labels are never hidden by a neighbour; they still
        # become the reference the following labels must avoid.
        if lastLabelAngle? and not tick.priority
          diff = Math.abs(angle - lastLabelAngle) % 360
          if diff > 180 then diff = 360 - diff
          showLabel = diff >= minLabelAngle
        if showLabel
          lastLabelAngle = angle

      ctx.strokeStyle = if isHalf then '#d00' else tickColor
      ctx.lineWidth = lineWidth

      # Draw the tick into its own ring, then place the label at the tip
      r1 = tickRadius
      r2 = tickRadius + tickDir * tickLen
      x1 = @cx + r1 * Math.cos(totalAngle)
      y1 = @cy + r1 * Math.sin(totalAngle)
      x2 = @cx + r2 * Math.cos(totalAngle)
      y2 = @cy + r2 * Math.sin(totalAngle)
      ctx.beginPath()
      ctx.moveTo(x1, y1)
      ctx.lineTo(x2, y2)
      ctx.stroke()

      if showLabel
        # Place the label just past the tick's tip, with a clear radial gap,
        # and anchor it on its FIRST character (not its center) so multi-
        # character labels like "0.5" don't have their leading digit swing
        # back over the tick line.
        labelR = tickRadius + tickDir * (tickLen + labelGap)
        angularOffset = ((lineWidth / 2 + 2) / labelR) * (180 / Math.PI)
        labelTotalAngle = totalAngle + angularOffset * Math.PI / 180
        lx = @cx + labelR * Math.cos(labelTotalAngle)
        ly = @cy + labelR * Math.sin(labelTotalAngle)
        ctx.save()
        ctx.translate(lx, ly)
        ctx.rotate(labelTotalAngle + Math.PI / 2)
        ctx.fillStyle = tickColor
        ctx.font = 'bold ' + fontSize + 'px sans-serif'
        ctx.textAlign = 'left'
        ctx.textBaseline = 'middle'
        label = @_formatTickLabel(tick.value, scale, tick.degValue)
        ctx.fillText(label, 0, 0)
        ctx.restore()

    # Draw the scale label at the numeral radius, past the index tick.
    # Each scale's letter sits at its own numeral radius, so outer and inner
    # scale letters on the same ring never overlap. The letter stays fixed
    # on screen (independent of rotation) so it doesn't wander as the user
    # turns a rotatable ring.
    labelAngle = (labelOffset - 90) * Math.PI / 180
    lr = approxLabelR
    lx = @cx + lr * Math.cos(labelAngle)
    ly = @cy + lr * Math.sin(labelAngle)
    ctx.save()
    ctx.translate(lx, ly)
    ctx.rotate(labelAngle + Math.PI / 2)
    ctx.fillStyle = 'rgba(40, 160, 40, 0.35)'
    ctx.font = 'bold ' + letterFontSize + 'px sans-serif'
    ctx.textAlign = 'center'
    ctx.textBaseline = 'middle'
    ctx.fillText(scale.label, 0, 0)
    ctx.restore()

  _formatTickLabel: (value, scale, degValue) -> formatTickLabel(value, scale, degValue)

  _drawCursor: ->
    ctx = @ctx
    angle = (@cursorAngle - 90) * Math.PI / 180
    r1 = 0
    r2 = @outerRadius + 8

    ctx.beginPath()
    ctx.moveTo(@cx + r1 * Math.cos(angle), @cy + r1 * Math.sin(angle))
    ctx.lineTo(@cx + r2 * Math.cos(angle), @cy + r2 * Math.sin(angle))
    ctx.strokeStyle = '#ff4444'
    ctx.lineWidth = 2
    ctx.stroke()

    # Cursor arrow at outer end
    ctx.beginPath()
    ctx.arc(@cx + r2 * Math.cos(angle), @cy + r2 * Math.sin(angle), 4, 0, 2 * Math.PI)
    ctx.fillStyle = '#ff4444'
    ctx.fill()

  # --- Pointer interaction ---

  _bindEvents: ->
    @canvas.addEventListener('pointerdown', (e) => @_onDown(e))
    @canvas.addEventListener('pointermove', (e) => @_onMove(e))
    @canvas.addEventListener('pointerup', (e) => @_onUp(e))
    @canvas.addEventListener('pointercancel', (e) => @_onUp(e))

  _pointerPos: (e) ->
    rect = @canvas.getBoundingClientRect()
    dx = e.clientX - rect.left - @cx
    dy = e.clientY - rect.top - @cy
    {dx, dy}

  _pointerAngle: (e) ->
    {dx, dy} = @_pointerPos(e)
    angle = Math.atan2(dy, dx) * 180 / Math.PI + 90
    ((angle % 360) + 360) % 360

  _pointerRadius: (e) ->
    {dx, dy} = @_pointerPos(e)
    Math.sqrt(dx * dx + dy * dy)

  _onDown: (e) ->
    # Ignore a second simultaneous touch (already dragging with another
    # pointer): leave it unclaimed and don't prevent its default behavior,
    # so a two-finger pinch is left for the browser to zoom natively.
    return if @dragging?
    e.preventDefault()
    @canvas.setPointerCapture(e.pointerId)
    angle = @_pointerAngle(e)
    radius = @_pointerRadius(e)

    # Determine which ring the pointer is in
    for circle, i in @config
      {outer, inner} = @circleRadii(i)
      if radius >= inner and radius <= outer and circle.rotatable
        startRotations = {}
        for j in linkedIndices(@config, i)
          startRotations[j] = @config[j].rotation or 0
        @dragging = {
          type: 'circle'
          pointerId: e.pointerId
          index: i
          startAngle: angle
          startRotations: startRotations
        }
        return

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
    @dragging = {
      type: 'cursor'
      pointerId: e.pointerId
      startAngle: angle
      startRotation: @cursorAngle
    }
    @cursorAngle = angle
    @render()
    @onCursorMove?(angle)

  _onMove: (e) ->
    return unless @dragging?.pointerId is e.pointerId
    e.preventDefault()
    angle = @_pointerAngle(e)
    # In precise mode, the ring/cursor rotates at a tenth of the finger's
    # angular movement, for finer control on touchscreens.
    speed = if @precise then 0.1 else 1

    if @dragging.type is 'cursor'
      delta = angle - @dragging.startAngle
      while delta > 180
        delta -= 360
      while delta < -180
        delta += 360
      @cursorAngle = ((@dragging.startAngle + delta * speed) % 360 + 360) % 360
      @render()
      @onCursorMove?(@cursorAngle)
    else if @dragging.type is 'circle'
      delta = angle - @dragging.startAngle
      # normalize delta to [-180, 180]
      while delta > 180
        delta -= 360
      while delta < -180
        delta += 360
      for own key, startRotation of @dragging.startRotations
        i = parseInt(key)
        @config[i].rotation = (startRotation + delta * speed + 360) % 360
      @render()
      for own key of @dragging.startRotations
        i = parseInt(key)
        @onCircleRotate?(i, @config[i].rotation)
    else if @dragging.type is 'global'
      delta = angle - @dragging.startAngle
      while delta > 180
        delta -= 360
      while delta < -180
        delta += 360
      @globalRotation = (@dragging.startRotation + delta * speed + 360) % 360
      @render()
      @onGlobalRotate?(@globalRotation)

  _onUp: (e) ->
    return unless @dragging?.pointerId is e.pointerId
    @dragging = null

  # Read values at cursor position for all visible scales
  readAtCursor: ->
    results = []
    for circle, i in @config
      circleRotation = circle.rotation or 0
      for side in ['outer', 'inner']
        scale = circle[side]
        continue unless scale? and scale.visible isnt false
        continue if scale.error
        # The cursor angle in the scale's reference frame
        relAngle = ((@cursorAngle - circleRotation - (@globalRotation or 0)) % 360 + 360) % 360
        value = scale.angleToValue(relAngle)
        if value? and isFinite(value)
          results.push {scale: scale, value: value}
    results


# FlatRuler — same data model and public interface as CircularRuler (config,
# cursorAngle, globalRotation, darkMode, precise, minTickAngle, callbacks,
# readAtCursor), but rendered as horizontal bands that slide left/right
# instead of rings that rotate. A ring's `rotation` (degrees) becomes a
# horizontal offset: 360° == one full pass across `bandWidth` pixels, so the
# tick pattern tiles/repeats as a band is dragged, like a real slide rule
# opened flat.
class @FlatRuler
  constructor: (canvas, config) ->
    @canvas = canvas
    @ctx = canvas.getContext('2d')
    @config = config
    @cursorAngle = 0
    @globalRotation = 0
    @dpr = window.devicePixelRatio or 1
    @width = 0
    @height = 0
    @bandWidth = 0
    @bandHeight = 0
    @startY = 0
    @dragging = null
    @darkMode = false
    @precise = false
    @minTickAngle = 3
    @onCursorMove = null
    @onCircleRotate = null
    @onGlobalRotate = null
    @_bindEvents()
    @resize()

  resize: ->
    @width = window.innerWidth
    @height = window.innerHeight
    if @width <= 0 or @height <= 0
      requestAnimationFrame(=> @resize())
      return
    @canvas.style.width = @width + 'px'
    @canvas.style.height = @height + 'px'
    @canvas.width = @width * @dpr
    @canvas.height = @height * @dpr
    @ctx.setTransform(@dpr, 0, 0, @dpr, 0, 0)
    # Zoom out slightly so one decade doesn't exactly fill the screen width
    # (which would put a tick flush against each edge); see FLAT_MARGIN_FRACTION.
    @bandWidth = @width / (1 + 2 * FLAT_MARGIN_FRACTION)
    @marginPx = FLAT_MARGIN_FRACTION * @bandWidth
    # On a narrow screen, one decade's pixel width can be too tight for its
    # minor ticks; raise the angle threshold passed to generateTicks so it
    # thins out subdivisions accordingly (see FLAT_MIN_TICK_PX).
    @effectiveMinTickAngle = Math.max(@minTickAngle or 3, FLAT_MIN_TICK_PX * 360 / @bandWidth)
    nBands = @config.length
    # Cap band height: unlike the circular layout (naturally bounded by
    # outerRadius), a tall/narrow viewport would otherwise stretch bands
    # across the whole screen, leaving mostly empty space around ticks
    # that are deliberately kept short and legible.
    @bandHeight = Math.min(@height / (nBands * 1.5 + 1), 110)
    @startY = (@height - nBands * @bandHeight) / 2
    @render()

  bandYRange: (index) ->
    top = @startY + index * @bandHeight
    {top: top, bottom: top + @bandHeight}

  _theme: -> themeFor(@darkMode)

  render: ->
    ctx = @ctx
    theme = @_theme()
    ctx.clearRect(0, 0, @width, @height)
    ctx.fillStyle = theme.bg
    ctx.fillRect(0, 0, @width, @height)
    for band, i in @config
      @_drawBand(i, band)
    @_drawCursor()

  _drawBand: (index, band) ->
    ctx = @ctx
    theme = @_theme()
    {top, bottom} = @bandYRange(index)
    rotation = (band.rotation or 0) + (@globalRotation or 0)

    if band.rotatable
      ctx.fillStyle = theme.ringShade
      ctx.fillRect(0, top, @width, bottom - top)
    else
      # Fixed band: draw a small grip at the left edge as a hint that
      # dragging anywhere on it moves every band together (global offset),
      # mirroring the circular ruler's empty center-hub drag.
      ctx.fillStyle = theme.ringBorder
      gripY = (top + bottom) / 2
      for gx in [6, 12, 18]
        ctx.beginPath()
        ctx.arc(gx, gripY, 1.5, 0, 2 * Math.PI)
        ctx.fill()

    ctx.strokeStyle = theme.ringBorder
    ctx.lineWidth = 1
    ctx.beginPath()
    ctx.moveTo(0, top)
    ctx.lineTo(@width, top)
    ctx.stroke()
    ctx.beginPath()
    ctx.moveTo(0, bottom)
    ctx.lineTo(@width, bottom)
    ctx.stroke()

    hasBoth = band.outer? and band.outer.visible isnt false and band.inner? and band.inner.visible isnt false
    for side in ['outer', 'inner']
      scale = band[side]
      continue unless scale? and scale.visible isnt false
      @_drawScaleBand(scale, top, bottom, rotation, side, hasBoth)

  _drawScaleBand: (scale, top, bottom, rotation, side, hasBoth) ->
    return if scale.error
    ctx = @ctx
    ticks = scale.generateTicks(@effectiveMinTickAngle or @minTickAngle or 3)
    isOuter = (side is 'outer')
    # Outer-edge scales sit on the band's top border and point down into it;
    # inner-edge scales sit on the bottom border and point up — so, like the
    # circular ruler, two adjacent bands' scales face each other.
    baseline = if isOuter then top else bottom
    tickDir = if isOuter then 1 else -1
    bandHeight = bottom - top
    budget = if hasBoth then bandHeight / 2 else bandHeight
    fontSize = Math.max(9, Math.min(20, budget * (if hasBoth then 0.5 else 0.3)))
    maxTickLen = Math.max(6, Math.min(18, budget - fontSize - 4))
    tickColor = if @darkMode then '#fff' else scale.color

    # Tile the tick pattern across the visible width so it reads as an
    # "infinite" ruler as the band is dragged past either edge.
    repeats = Math.ceil(@width / @bandWidth) + 2

    # Collect every (tick, tile) instance first instead of drawing inline,
    # so labels can be filtered for collisions in actual left-to-right
    # screen order afterward — the tick/tile loop order doesn't produce
    # monotonic x positions on its own.
    instances = []
    for tick in ticks
      angle = scale.valueToAngle(tick.value)
      continue unless angle?
      phase = ((angle + rotation) % 360 + 360) % 360 / 360 * @bandWidth
      level = tick.level or 1
      isHalf = Math.abs((tick.value % 1) - 0.5) < 0.01
      if level is 1
        tickLen = maxTickLen
        lineWidth = 2.5
        showLabel = true
      else if level is 2
        tickLen = if isHalf then maxTickLen * 0.88 else maxTickLen * 0.65
        lineWidth = if isHalf then 2.0 else 1.2
        showLabel = false
      else
        tickLen = maxTickLen * 0.4
        lineWidth = 0.8
        showLabel = false

      for k in [-1..repeats]
        x = phase + k * @bandWidth + @marginPx
        continue if x < -maxTickLen or x > @width + maxTickLen
        instances.push {x, tickLen, lineWidth, isHalf, showLabel, priority: tick.priority, value: tick.value, degValue: tick.degValue}

    instances.sort (a, b) -> a.x - b.x

    ctx.font = 'bold ' + fontSize + 'px sans-serif'
    ctx.textAlign = 'center'
    ctx.textBaseline = if isOuter then 'top' else 'bottom'

    # Priority labels (e.g. the S scale's π/2 endpoint) are always drawn;
    # ordinary labels that would collide with one are dropped instead.
    # Their ticks are still drawn either way.
    priorityRanges = []
    for inst in instances when inst.priority and inst.showLabel
      width = ctx.measureText(formatTickLabel(inst.value, scale, inst.degValue)).width
      priorityRanges.push [inst.x - width / 2, inst.x + width / 2]

    # Labels must never collide: skip one that is too close to the last
    # label actually drawn (its tick is still drawn either way), mirroring
    # the circular ruler's own label-collision handling.
    lastLabelRight = -Infinity
    for inst in instances
      ctx.strokeStyle = if inst.isHalf then '#d00' else tickColor
      ctx.lineWidth = inst.lineWidth
      ctx.beginPath()
      ctx.moveTo(inst.x, baseline)
      ctx.lineTo(inst.x, baseline + tickDir * inst.tickLen)
      ctx.stroke()
      continue unless inst.showLabel
      label = formatTickLabel(inst.value, scale, inst.degValue)
      labelWidth = ctx.measureText(label).width
      labelLeft = inst.x - labelWidth / 2
      labelRight = inst.x + labelWidth / 2
      unless inst.priority
        collides = false
        for pRange in priorityRanges
          if labelLeft < pRange[1] + 2 and labelRight > pRange[0] - 2
            collides = true
            break
        continue if collides
        continue if labelLeft < lastLabelRight + 2
      ctx.fillStyle = tickColor
      ctx.fillText(label, inst.x, baseline + tickDir * (inst.tickLen + 2))
      lastLabelRight = labelRight

    # Scale letter badge: fixed on screen near the left edge, independent of
    # rotation (mirrors the circular ruler's screen-fixed scale label).
    ctx.save()
    ctx.fillStyle = 'rgba(40, 160, 40, 0.5)'
    ctx.font = 'bold ' + fontSize + 'px sans-serif'
    ctx.textAlign = 'left'
    ctx.textBaseline = if isOuter then 'top' else 'bottom'
    ctx.fillText(scale.label, 24, baseline + tickDir * 2)
    ctx.restore()

  _drawCursor: ->
    ctx = @ctx
    x = ((@cursorAngle % 360) + 360) % 360 / 360 * @bandWidth + @marginPx
    ctx.beginPath()
    ctx.moveTo(x, 0)
    ctx.lineTo(x, @height)
    ctx.strokeStyle = '#ff4444'
    ctx.lineWidth = 2
    ctx.stroke()
    ctx.beginPath()
    ctx.arc(x, @height - 6, 4, 0, 2 * Math.PI)
    ctx.fillStyle = '#ff4444'
    ctx.fill()

  # --- Pointer interaction ---

  _bindEvents: ->
    @canvas.addEventListener('pointerdown', (e) => @_onDown(e))
    @canvas.addEventListener('pointermove', (e) => @_onMove(e))
    @canvas.addEventListener('pointerup', (e) => @_onUp(e))
    @canvas.addEventListener('pointercancel', (e) => @_onUp(e))

  _pointerPos: (e) ->
    rect = @canvas.getBoundingClientRect()
    {x: e.clientX - rect.left, y: e.clientY - rect.top}

  _onDown: (e) ->
    # Ignore a second simultaneous touch, same as the circular ruler.
    return if @dragging?
    e.preventDefault()
    @canvas.setPointerCapture(e.pointerId)
    {x, y} = @_pointerPos(e)

    for band, i in @config
      {top, bottom} = @bandYRange(i)
      continue unless y >= top and y <= bottom
      if band.rotatable
        startRotations = {}
        for j in linkedIndices(@config, i)
          startRotations[j] = @config[j].rotation or 0
        @dragging = {
          type: 'circle'
          pointerId: e.pointerId
          index: i
          startX: x
          startRotations: startRotations
        }
      else
        # Fixed band: drag it to move every band together.
        @dragging = {
          type: 'global'
          pointerId: e.pointerId
          startX: x
          startRotation: @globalRotation or 0
        }
      return

    # Outside any band (e.g. above/below the stack): drag the cursor.
    @dragging = {type: 'cursor', pointerId: e.pointerId, startX: x, startRotation: @cursorAngle}
    @cursorAngle = ((x - @marginPx) / @bandWidth * 360 % 360 + 360) % 360
    @render()
    @onCursorMove?(@cursorAngle)

  _onMove: (e) ->
    return unless @dragging?.pointerId is e.pointerId
    e.preventDefault()
    {x} = @_pointerPos(e)
    # In precise mode, move at a tenth of the finger's actual movement, same
    # as the circular ruler.
    speed = if @precise then 0.1 else 1
    degDelta = (x - @dragging.startX) / @bandWidth * 360 * speed

    if @dragging.type is 'cursor'
      @cursorAngle = ((@dragging.startRotation + degDelta) % 360 + 360) % 360
      @render()
      @onCursorMove?(@cursorAngle)
    else if @dragging.type is 'circle'
      for own key, startRotation of @dragging.startRotations
        i = parseInt(key)
        @config[i].rotation = ((startRotation + degDelta) % 360 + 360) % 360
      @render()
      for own key of @dragging.startRotations
        i = parseInt(key)
        @onCircleRotate?(i, @config[i].rotation)
    else if @dragging.type is 'global'
      @globalRotation = ((@dragging.startRotation + degDelta) % 360 + 360) % 360
      @render()
      @onGlobalRotate?(@globalRotation)

  _onUp: (e) ->
    return unless @dragging?.pointerId is e.pointerId
    @dragging = null

  # Read values at cursor position for all visible scales — identical logic
  # to CircularRuler.readAtCursor, since both share the same degrees-based
  # data model.
  readAtCursor: ->
    results = []
    for circle, i in @config
      circleRotation = circle.rotation or 0
      for side in ['outer', 'inner']
        scale = circle[side]
        continue unless scale? and scale.visible isnt false
        continue if scale.error
        relAngle = ((@cursorAngle - circleRotation - (@globalRotation or 0)) % 360 + 360) % 360
        value = scale.angleToValue(relAngle)
        if value? and isFinite(value)
          results.push {scale: scale, value: value}
    results
