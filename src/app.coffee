# app.coffee — Entry point, UI controls, circle config, custom scale editor

STORAGE_KEY = 'slide-rule-settings'
PRESET_KEY = 'slide-rule-presets'

# D/C and A/B are conventionally paired across the inner/outer (circular) —
# equivalently top/bottom-facing (flat) — divide: D and A face outward, C
# and B face inward. Picking one for the wrong side means the user actually
# wants its counterpart there.
SIDE_COUNTERPART = {D: 'C', C: 'D', A: 'B', B: 'A'}

class @App
  constructor: ->
    @canvas = document.getElementById('ruler')
    @allScales = BUILTIN_SCALES.slice()
    @config = @_defaultConfig()
    @editingScale = null
    @angleUnit = 'deg'
    @_loadState()
    RulerClass = if @flatMode then FlatRuler else CircularRuler
    @ruler = new RulerClass(@canvas, @config)
    @_attachRuler(@ruler)
    @_setupUI()
    @_renderPanel()
    @ruler.resize()
    @_updateReadout()

    # A backgrounded/frozen tab can come back to the foreground (task
    # switcher resume, WebAPK task reuse) with its canvas left stale or
    # blank, since the canvas only gets redrawn on a 'resize' event or at
    # initial load. Force a fresh layout + redraw whenever the page becomes
    # visible again to guard against that.
    document.addEventListener('visibilitychange', =>
      @ruler.resize() if document.visibilityState is 'visible'
    )
    window.addEventListener('pageshow', => @ruler.resize())

  # Wire a (re)created ruler instance's callbacks. Shared by the initial
  # construction and by flat/circular mode switching, so both paths stay
  # in sync instead of duplicating this wiring.
  _attachRuler: (ruler) ->
    ruler.onCursorMove = => @_updateReadout()
    ruler.onCircleRotate = =>
      @_updateReadout()
      @_saveState()
    ruler.onGlobalRotate = =>
      @_updateReadout()
      @_saveState()

  _loadState: ->
    try
      raw = localStorage.getItem(STORAGE_KEY)
      return unless raw
      data = JSON.parse(raw)
    catch e
      console.warn('Failed to load settings:', e)
      return
    @_applySnapshot(data)

  # Apply a saved snapshot (persisted settings or a named preset). Shared by
  # startup restoration and preset loading so both paths behave identically.
  _applySnapshot: (data) ->
    return unless data?

    # Restore custom scales (replace the current custom set)
    if data.customScales
      @allScales = (s for s in @allScales when s.builtin)
      for def in data.customScales
        scale = new Scale(def)
        @allScales.push(scale) unless scale.error

    # Restore ring config
    if data.rings
      byLabel = {}
      for s in @allScales
        byLabel[s.label] = s
      newConfig = []
      for ring in data.rings
        newConfig.push
          inner: if ring.inner then byLabel[ring.inner] or null else null
          outer: if ring.outer then byLabel[ring.outer] or null else null
          rotatable: ring.rotatable or false
          rotation: ring.rotation or 0
          group: ring.group or null
      @config = newConfig if newConfig.length > 0

    # Keep the scalar settings on the app too: _setupUI applies them on startup.
    @minTickAngle = data.minTickAngle if data.minTickAngle?
    @offCenter = data.offCenter if data.offCenter?
    @globalRotation = data.globalRotation if data.globalRotation?
    @darkMode = data.darkMode if data.darkMode?
    # Angle unit swaps the built-in S/T/ST scales
    @_applyAngleUnit(data.angleUnit) if data.angleUnit?

    # Flat/circular mode swaps the whole renderer, exactly like the toggle.
    flatChanged = data.flatMode? and (data.flatMode or false) isnt (@flatMode or false)
    @flatMode = data.flatMode if data.flatMode?

    # Before the ruler exists (startup), the constructor finishes the job.
    return unless @ruler?

    if flatChanged
      oldRuler = @ruler
      RulerClass = if @flatMode then FlatRuler else CircularRuler
      @ruler = new RulerClass(@canvas, @config)
      @ruler.cursorAngle = oldRuler.cursorAngle
      @ruler.globalRotation = oldRuler.globalRotation
      @ruler.darkMode = oldRuler.darkMode
      @ruler.minTickAngle = oldRuler.minTickAngle
      @ruler.precise = oldRuler.precise
      @ruler.offCenter = oldRuler.offCenter if oldRuler.offCenter?
      @_attachRuler(@ruler)
    else
      @ruler.config = @config

    @ruler.minTickAngle = @minTickAngle if @minTickAngle?
    @ruler.offCenter = @offCenter if @offCenter?
    @ruler.globalRotation = @globalRotation if @globalRotation?
    @ruler.darkMode = @darkMode if @darkMode?

    @ruler.resize()
    @_renderPanel()
    @_updateReadout()
    @_syncControls()

  # Mirror app state onto the panel controls that _renderPanel does not
  # rebuild (angle unit select and display toggles).
  _syncControls: ->
    angleUnitSelect = document.getElementById('angle-unit')
    angleUnitSelect.value = @angleUnit or 'deg' if angleUnitSelect

    flatModeInput = document.getElementById('flat-mode')
    flatModeInput.classList.toggle('active', @flatMode or false) if flatModeInput

    darkModeInput = document.getElementById('dark-mode')
    if darkModeInput
      darkModeInput.classList.toggle('active', @ruler.darkMode)
      document.body.classList.toggle('dark', @ruler.darkMode)

    offCenterInput = document.getElementById('off-center')
    offCenterInput.classList.toggle('active', @ruler.offCenter) if offCenterInput

    minAngleInput = document.getElementById('min-tick-angle')
    if minAngleInput
      minAngleInput.value = @ruler.minTickAngle
      document.getElementById('min-tick-angle-val').textContent = @ruler.minTickAngle

  # Swap the built-in S/T/ST scales for the given unit's versions and
  # repoint every ring that referenced the old instances.
  _applyAngleUnit: (unit) ->
    unit = 'deg' unless unit in ['deg', 'grad', 'mil', 'rad']
    existing = (s for s in @allScales when s.label in ['S', 'T', 'ST'])
    return if existing.length is 3 and existing.every((s) -> s.angleUnit is unit)
    byLabel = {}
    byLabel[s.label] = s for s in trigScales(unit)
    for s, i in @allScales
      replacement = byLabel[s.label]
      continue unless replacement?
      old = s
      @allScales[i] = replacement
      for ring in @config
        ring.inner = replacement if ring.inner is old
        ring.outer = replacement if ring.outer is old
    @angleUnit = unit

  _setAngleUnit: (unit) ->
    @_applyAngleUnit(unit)
    @_refresh()

  # Default ring configuration
  # Each ring: {inner: Scale|null, outer: Scale|null, rotatable: bool, rotation: 0, group: null|'A'..'D'}
  _defaultConfig: ->
    [
      { inner: @_scaleByLabel('C'), outer: null, rotatable: true, rotation: 0, group: null }
      { inner: null, outer: @_scaleByLabel('D'), rotatable: false, rotation: 0, group: null }
    ]

  # Re-render canvas, panel and readout, then persist state
  _refresh: (relayout = false) ->
    if relayout then @ruler.resize() else @ruler.render()
    @_renderPanel()
    @_updateReadout()
    @_saveState()

  # Current state as a plain, JSON-serialisable object.
  _snapshot: ->
    rings: @config.map (ring) ->
      inner: if ring.inner then ring.inner.label else null
      outer: if ring.outer then ring.outer.label else null
      rotatable: ring.rotatable
      rotation: ring.rotation
      group: ring.group or null
    customScales: (s.toJSON() for s in @allScales when not s.builtin)
    minTickAngle: @ruler.minTickAngle or 3
    offCenter: @ruler.offCenter or false
    globalRotation: @ruler.globalRotation or 0
    darkMode: @ruler.darkMode or false
    flatMode: @flatMode or false
    angleUnit: @angleUnit or 'deg'

  _saveState: ->
    try
      localStorage.setItem(STORAGE_KEY, JSON.stringify(@_snapshot()))
    catch e
      console.warn('Failed to save settings:', e)

  # Named presets live under their own key as {name: snapshot}.
  _readPresets: ->
    try
      raw = localStorage.getItem(PRESET_KEY)
      return {} unless raw
      data = JSON.parse(raw)
      if data and typeof data is 'object' and not Array.isArray(data)
        return data
    catch e
      console.warn('Failed to load presets:', e)
    {}

  _writePresets: (presets) ->
    try
      localStorage.setItem(PRESET_KEY, JSON.stringify(presets))
    catch e
      console.warn('Failed to save presets:', e)

  _savePreset: (name) ->
    name = (name or '').trim()
    return if name is ''
    presets = @_readPresets()
    if presets[name]? and not confirm("Overwrite preset \"#{name}\"?")
      return
    presets[name] = @_snapshot()
    @_writePresets(presets)
    @_renderPresetList()

  _loadPreset: (name) ->
    presets = @_readPresets()
    return unless presets[name]?
    @_applySnapshot(presets[name])
    @_saveState()

  _deletePreset: (name) ->
    return unless confirm("Delete preset \"#{name}\"?")
    presets = @_readPresets()
    delete presets[name]
    @_writePresets(presets)
    @_renderPresetList()

  _setupUI: ->
    # Toggle panel
    toggleBtn = document.getElementById('toggle-panel')
    panel = document.getElementById('panel')
    closeBtn = document.getElementById('close-panel')
    toggleBtn.addEventListener('click', => panel.classList.toggle('hidden'))
    closeBtn.addEventListener('click', => panel.classList.add('hidden'))

    # Reset
    resetBtn = document.getElementById('reset')
    resetBtn.addEventListener('click', => @_reset())

    # Precise mode toggle: slows ring/cursor rotation to 1/10 speed for
    # finer control, especially useful on touchscreens.
    preciseToggle = document.getElementById('precise-toggle')
    @ruler.precise = false
    preciseToggle.addEventListener('click', =>
      @ruler.precise = not @ruler.precise
      preciseToggle.classList.toggle('active', @ruler.precise)
    )

    # Add custom scale
    addBtn = document.getElementById('add-scale')
    addBtn.addEventListener('click', => @_addCustomScale())

    # Add ring
    addRingBtn = document.getElementById('add-ring')
    addRingBtn.addEventListener('click', => @_addRing())

    # Min tick angle slider
    minAngleInput = document.getElementById('min-tick-angle')
    minAngleVal = document.getElementById('min-tick-angle-val')
    # Restore minTickAngle from saved state
    if @minTickAngle?
      @ruler.minTickAngle = @minTickAngle
      minAngleInput.value = @minTickAngle
      minAngleVal.textContent = @minTickAngle
    minAngleInput.addEventListener('input', (e) =>
      @ruler.minTickAngle = parseFloat(e.target.value)
      minAngleVal.textContent = e.target.value
      @ruler.render()
      @_saveState()
    )

    # Off-center layout toggle
    offCenterInput = document.getElementById('off-center')
    if @offCenter?
      @ruler.offCenter = @offCenter
    offCenterInput.classList.toggle('active', @ruler.offCenter)
    offCenterInput.addEventListener('click', =>
      @ruler.offCenter = not @ruler.offCenter
      offCenterInput.classList.toggle('active', @ruler.offCenter)
      @ruler.resize()
      @_saveState()
    )
    if @globalRotation?
      @ruler.globalRotation = @globalRotation

    # Dark mode toggle
    darkModeInput = document.getElementById('dark-mode')
    if @darkMode?
      @ruler.darkMode = @darkMode
    darkModeInput.classList.toggle('active', @ruler.darkMode)
    document.body.classList.toggle('dark', @ruler.darkMode)
    darkModeInput.addEventListener('click', =>
      @ruler.darkMode = not @ruler.darkMode
      darkModeInput.classList.toggle('active', @ruler.darkMode)
      document.body.classList.toggle('dark', @ruler.darkMode)
      @ruler.render()
      @_saveState()
    )

    # Flat ruled mode toggle: swaps the whole renderer (CircularRuler <->
    # FlatRuler) rather than a rendering flag, since the two share only the
    # data model (config/cursorAngle/globalRotation), not the drawing or
    # pointer-interaction math.
    flatModeInput = document.getElementById('flat-mode')
    flatModeInput.classList.toggle('active', @flatMode or false)
    flatModeInput.addEventListener('click', =>
      @flatMode = not @flatMode
      flatModeInput.classList.toggle('active', @flatMode)
      oldRuler = @ruler
      RulerClass = if @flatMode then FlatRuler else CircularRuler
      @ruler = new RulerClass(@canvas, @config)
      @ruler.cursorAngle = oldRuler.cursorAngle
      @ruler.globalRotation = oldRuler.globalRotation
      @ruler.darkMode = oldRuler.darkMode
      @ruler.minTickAngle = oldRuler.minTickAngle
      @ruler.precise = oldRuler.precise
      @ruler.offCenter = oldRuler.offCenter if oldRuler.offCenter?
      @_attachRuler(@ruler)
      @ruler.resize()
      @_updateReadout()
      @_saveState()
    )

    # Angle unit for the built-in trig scales (S/T/ST)
    angleUnitSelect = document.getElementById('angle-unit')
    angleUnitSelect.value = @angleUnit or 'deg'
    angleUnitSelect.addEventListener('change', (e) => @_setAngleUnit(e.target.value))

    # Named presets
    presetNameInput = document.getElementById('preset-name')
    savePresetBtn = document.getElementById('save-preset')
    savePresetBtn.addEventListener('click', => @_savePreset(presetNameInput.value))

    # Export
    exportBtn = document.getElementById('export-scales')
    exportBtn.addEventListener('click', => @_exportScales())

    # Import
    importBtn = document.getElementById('import-scales')
    importBtn.addEventListener('click', => @_importScales())

    # Resize
    window.addEventListener('resize', => @ruler.resize())

  _reset: ->
    @config = @_defaultConfig()
    @ruler.config = @config
    @ruler.cursorAngle = 0
    @ruler.globalRotation = 0
    @_refresh()

  _addCustomScale: ->
    label = document.getElementById('scale-label').value.trim()
    formula = document.getElementById('scale-formula').value.trim()
    minVal = parseFloat(document.getElementById('scale-min').value)
    maxVal = parseFloat(document.getElementById('scale-max').value)
    decadesVal = parseFloat(document.getElementById('scale-decades').value)
    color = document.getElementById('scale-color').value

    unless label and formula
      alert('Label and formula are required')
      return

    unless isFinite(minVal) and isFinite(maxVal)
      alert('Valid min and max values are required')
      return

    unless maxVal > minVal
      alert('Max must be greater than min')
      return

    candidate = new Scale
      label: label
      formula: formula
      range: [minVal, maxVal]
      decades: if isFinite(decadesVal) then decadesVal else null
      color: color
      builtin: false

    if candidate.error
      alert('Scale error: ' + candidate.error)
      return

    if @editingScale?
      # Mutate the existing object so ring references stay valid
      @editingScale.label = candidate.label
      @editingScale.formula = candidate.formula
      @editingScale.range = candidate.range
      @editingScale.decades = candidate.decades
      @editingScale.decadesAuto = candidate.decadesAuto
      @editingScale.color = candidate.color
      @editingScale.fn = candidate.fn
      @editingScale.error = null
    else
      @allScales.push(candidate)

    @_clearScaleForm()
    @_refresh()

  _editScale: (index) ->
    scale = @allScales[index]
    return if scale.builtin
    @editingScale = scale
    document.getElementById('scale-label').value = scale.label
    document.getElementById('scale-formula').value = scale.formula
    document.getElementById('scale-min').value = scale.range[0]
    document.getElementById('scale-max').value = scale.range[1]
    document.getElementById('scale-decades').value = if scale.decadesAuto then '' else scale.decades
    document.getElementById('scale-color').value = scale.color
    document.getElementById('add-scale').textContent = 'Save Scale'

  _clearScaleForm: ->
    @editingScale = null
    document.getElementById('scale-label').value = ''
    document.getElementById('scale-formula').value = ''
    document.getElementById('scale-min').value = ''
    document.getElementById('scale-max').value = ''
    document.getElementById('scale-decades').value = ''
    document.getElementById('add-scale').textContent = '+ Add Scale'

  _deleteScale: (index) ->
    scale = @allScales[index]
    return if scale.builtin
    @_clearScaleForm() if @editingScale is scale
    @allScales.splice(index, 1)
    # Remove from all rings
    for ring in @config
      ring.inner = null if ring.inner is scale
      ring.outer = null if ring.outer is scale
    @_refresh()

  _addRing: ->
    @config.unshift({inner: null, outer: null, rotatable: false, rotation: 0, group: null})
    @_refresh(true)

  _removeRing: (index) ->
    @config.splice(index, 1)
    @_refresh(true)

  _setRingScale: (ringIndex, side, label) ->
    scale = @_scaleByLabel(label)
    if scale? and scale.side and scale.side isnt side
      swapLabel = SIDE_COUNTERPART[scale.label]
      swapScale = if swapLabel then @_scaleByLabel(swapLabel) else null
      scale = swapScale if swapScale?
    @config[ringIndex][side] = scale or null
    @_refresh()

  _scaleByLabel: (label) ->
    for s in @allScales
      return s if s.label is label
    null

  _toggleRingRotatable: (index) ->
    ring = @config[index]
    value = not ring.rotatable
    ring.rotatable = value
    # Grouped rings are fixed/mobile together: the whole group follows.
    if ring.group?
      for other in @config when other.group is ring.group
        other.rotatable = value
    @ruler.render()
    @_renderPanel()
    @_saveState()

  _setRingGroup: (index, group) ->
    ring = @config[index]
    ring.group = group or null
    # Joining a non-empty group adopts its members' fixed/mobile state.
    if ring.group?
      for other, j in @config when j isnt index and other.group is ring.group
        ring.rotatable = other.rotatable
        break
    @ruler.render()
    @_renderPanel()
    @_saveState()

  _exportScales: ->
    textarea = document.getElementById('io-textarea')
    data = JSON.stringify(@allScales.map((s) -> s.toJSON()), null, 2)
    textarea.value = data

  _importScales: ->
    textarea = document.getElementById('io-textarea')
    try
      data = JSON.parse(textarea.value)
    catch e
      alert('Invalid JSON: ' + e.message)
      return

    unless Array.isArray(data)
      alert('Expected an array of scale definitions')
      return

    imported = []
    for def in data
      scale = new Scale(def)
      if scale.error
        alert('Scale "' + (def.label or '?') + '" error: ' + scale.error)
        continue
      imported.push(scale)

    if imported.length is 0
      alert('No valid scales to import')
      return

    # Keep built-ins and replace custom scales with the imported set
    builtins = (s for s in @allScales when s.builtin)
    @allScales = builtins.concat(imported)

    @_refresh()

  _renderPanel: ->
    @_renderRingList()
    @_renderScaleList()
    @_renderPresetList()

  _renderPresetList: ->
    container = document.getElementById('preset-list')
    return unless container
    container.innerHTML = ''

    presets = @_readPresets()
    for name in Object.keys(presets).sort()
      item = document.createElement('div')
      item.className = 'preset-item'

      nameSpan = document.createElement('span')
      nameSpan.className = 'name'
      nameSpan.textContent = name
      item.appendChild(nameSpan)

      loadBtn = document.createElement('button')
      loadBtn.textContent = 'Load'
      loadBtn.title = 'Load preset'
      loadBtn.dataset.presetName = name
      loadBtn.addEventListener('click', (e) => @_loadPreset(e.currentTarget.dataset.presetName))
      item.appendChild(loadBtn)

      delBtn = document.createElement('button')
      delBtn.textContent = '✕'
      delBtn.title = 'Delete preset'
      delBtn.dataset.presetName = name
      delBtn.addEventListener('click', (e) => @_deletePreset(e.currentTarget.dataset.presetName))
      item.appendChild(delBtn)

      container.appendChild(item)

  _renderRingList: ->
    container = document.getElementById('circle-list')
    container.innerHTML = ''

    for ring, i in @config
      item = document.createElement('div')
      item.className = 'circle-item'

      header = document.createElement('div')
      header.className = 'circle-item-header'

      title = document.createElement('span')
      title.textContent = 'Ring ' + (@config.length - i) + (if ring.rotatable then ' (rotatable)' else ' (fixed)')

      controls = document.createElement('div')
      controls.className = 'circle-item-controls'

      groupSelect = document.createElement('select')
      groupSelect.className = 'ring-group-select'
      groupSelect.dataset.ringIndex = i.toString()
      groupSelect.title = 'Link this ring to a group'
      for group in [{value: '', label: '—'}, {value: 'A', label: 'Group A'}, {value: 'B', label: 'Group B'}, {value: 'C', label: 'Group C'}, {value: 'D', label: 'Group D'}]
        opt = document.createElement('option')
        opt.value = group.value
        opt.textContent = group.label
        opt.selected = true if (ring.group or '') is group.value
        groupSelect.appendChild(opt)
      groupSelect.addEventListener('change', (e) => @_setRingGroup(parseInt(e.target.dataset.ringIndex), e.target.value))

      toggle = document.createElement('div')
      toggle.className = 'toggle-switch' + (if ring.rotatable then ' active' else '')
      toggle.dataset.ringIndex = i.toString()
      toggle.addEventListener('click', (e) => @_toggleRingRotatable(parseInt(e.currentTarget.dataset.ringIndex)))

      removeBtn = document.createElement('button')
      removeBtn.className = 'circle-item-remove'
      removeBtn.textContent = '✕'
      removeBtn.title = 'Remove ring'
      removeBtn.dataset.ringIndex = i.toString()
      removeBtn.addEventListener('click', (e) => @_removeRing(parseInt(e.currentTarget.dataset.ringIndex)))

      controls.appendChild(groupSelect)
      controls.appendChild(toggle)
      controls.appendChild(removeBtn)
      header.appendChild(title)
      header.appendChild(controls)
      item.appendChild(header)

      slotsDiv = document.createElement('div')
      slotsDiv.className = 'ring-slots'

      for side in ['outer', 'inner']
        slot = document.createElement('div')
        slot.className = 'ring-slot'

        slotLabel = document.createElement('span')
        slotLabel.className = 'ring-slot-label'
        slotLabel.textContent = if side is 'outer' then 'Outer' else 'Inner'
        slot.appendChild(slotLabel)

        dot = document.createElement('span')
        dot.className = 'dot'
        current = ring[side]
        dot.style.background = if current then current.color else 'transparent'
        slot.appendChild(dot)

        select = document.createElement('select')
        select.className = 'ring-slot-select'
        select.dataset.ring = i.toString()
        select.dataset.side = side
        noneOpt = document.createElement('option')
        noneOpt.value = ''
        noneOpt.textContent = '— none —'
        select.appendChild(noneOpt)
        for scale in @allScales
          opt = document.createElement('option')
          opt.value = scale.label
          opt.textContent = scale.label
          if current is scale
            opt.selected = true
          select.appendChild(opt)
        select.addEventListener('change', (e) => @_setRingScale(parseInt(e.target.dataset.ring), e.target.dataset.side, e.target.value))
        slot.appendChild(select)

        slotsDiv.appendChild(slot)
      item.appendChild(slotsDiv)
      container.appendChild(item)

  _renderScaleList: ->
    container = document.getElementById('scale-list')
    container.innerHTML = ''

    for scale, i in @allScales
      item = document.createElement('div')
      item.className = 'scale-item'
      if scale.error
        item.classList.add('error')

      dot = document.createElement('span')
      dot.className = 'dot'
      dot.style.background = scale.color
      item.appendChild(dot)

      name = document.createElement('span')
      name.className = 'name'
      name.textContent = scale.label
      item.appendChild(name)

      formula = document.createElement('span')
      formula.className = 'formula'
      formula.textContent = scale.formula
      item.appendChild(formula)

      # Edit and delete buttons (only for custom scales)
      unless scale.builtin
        editBtn = document.createElement('button')
        editBtn.textContent = '✎'
        editBtn.title = 'Edit scale'
        editBtn.dataset.scaleIndex = i.toString()
        editBtn.addEventListener('click', (e) => @_editScale(parseInt(e.currentTarget.dataset.scaleIndex)))
        item.appendChild(editBtn)

        delBtn = document.createElement('button')
        delBtn.textContent = '✕'
        delBtn.title = 'Delete scale'
        delBtn.dataset.scaleIndex = i.toString()
        delBtn.addEventListener('click', (e) => @_deleteScale(parseInt(e.currentTarget.dataset.scaleIndex)))
        item.appendChild(delBtn)

      container.appendChild(item)

  _updateReadout: ->
    container = document.getElementById('readout-values')
    results = @ruler.readAtCursor()
    container.innerHTML = ''
    if results.length is 0
      container.innerHTML = '<span style="color:#666">No scales at cursor</span>'
      return
    for r in results
      row = document.createElement('div')
      row.className = 'readout-row'

      labelSpan = document.createElement('span')
      labelSpan.className = 'readout-label'
      labelSpan.style.color = r.scale.color
      labelSpan.textContent = r.scale.label
      row.appendChild(labelSpan)

      valSpan = document.createElement('span')
      valSpan.className = 'readout-value'
      valSpan.textContent = @_formatValue(r.value, r.scale)
      row.appendChild(valSpan)

      container.appendChild(row)

  _formatValue: (value, scale) ->
    if scale.formula.indexOf('sin') >= 0 or scale.formula.indexOf('tan') >= 0
      text = value.toFixed(2)
      if (scale.angleUnit or 'deg') is 'deg' then text + '°' else text
    else if value >= 1000
      value.toExponential(3)
    else if value >= 100
      value.toFixed(1)
    else if value >= 10
      value.toFixed(2)
    else if value >= 1
      value.toFixed(3)
    else
      value.toFixed(4)

# Boot
window.addEventListener('DOMContentLoaded', ->
  window.app = new App()

  # Register service worker (offline-first: the app always loads instantly
  # from cache; updates are fetched in the background and applied only once
  # the user confirms via the "update available" button).
  if 'serviceWorker' of navigator
    # Only auto-reload on a *later* activation, not this page's first install
    hadController = !!navigator.serviceWorker.controller
    updateBtn = document.getElementById('update-available')

    showUpdateButton = (reg) ->
      updateBtn.classList.remove('hidden')
      updateBtn.onclick = ->
        updateBtn.disabled = true
        reg.waiting?.postMessage('skipWaiting')

    navigator.serviceWorker.register('sw.js').then((reg) ->
      # A worker may already be waiting if this page loaded right after an
      # update was fetched elsewhere
      showUpdateButton(reg) if reg.waiting and hadController

      reg.addEventListener('updatefound', ->
        newWorker = reg.installing
        return unless newWorker?
        newWorker.addEventListener('statechange', ->
          if newWorker.state is 'installed' and navigator.serviceWorker.controller
            showUpdateButton(reg)
        )
      )

      # Check for a newer version whenever the app regains focus, since a
      # PWA is often reopened from a home-screen icon after a long time away
      document.addEventListener('visibilitychange', ->
        reg.update() if document.visibilityState is 'visible'
      )
    ).catch((err) ->
      console.warn('Service worker registration failed:', err)
    )

    # Once the user-confirmed update finishes activating, reload once to
    # pick up the new cached assets.
    reloading = false
    navigator.serviceWorker.addEventListener('controllerchange', ->
      return if reloading or not hadController
      reloading = true
      window.location.reload()
    )
)
