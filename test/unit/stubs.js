// Minimal stand-ins for the DOM/canvas APIs CircularRuler/FlatRuler touch,
// just enough to exercise layout/geometry/interaction logic without a real
// browser or a canvas rendering backend.

export function makeStubContext() {
  const noop = () => {}
  return {
    clearRect: noop, fillRect: noop, strokeRect: noop,
    beginPath: noop, arc: noop, moveTo: noop, lineTo: noop,
    stroke: noop, fill: noop, save: noop, restore: noop,
    translate: noop, rotate: noop, fillText: noop,
    setTransform: noop,
    measureText: (text) => ({ width: String(text).length * 6 }),
    fillStyle: '', strokeStyle: '', lineWidth: 1, font: '',
    textAlign: '', textBaseline: '',
  }
}

export function makeStubCanvas() {
  const listeners = {}
  return {
    getContext: () => makeStubContext(),
    addEventListener: (type, fn) => {
      (listeners[type] = listeners[type] || []).push(fn)
    },
    removeEventListener: (type, fn) => {
      if (!listeners[type]) return
      listeners[type] = listeners[type].filter(f => f !== fn)
    },
    dispatch(type, event) {
      const evt = { preventDefault: () => {}, ...event }
      for (const fn of (listeners[type] || [])) fn(evt)
    },
    setPointerCapture: () => {},
    getBoundingClientRect: () => ({ left: 0, top: 0, width: 400, height: 400 }),
    style: {},
    width: 0,
    height: 0,
  }
}

export function makeStubWindow({ innerWidth = 400, innerHeight = 400, devicePixelRatio = 1 } = {}) {
  return {
    innerWidth,
    innerHeight,
    devicePixelRatio,
    requestAnimationFrame: (fn) => fn(),
  }
}
