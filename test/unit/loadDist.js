import { readFileSync } from 'fs'
import { fileURLToPath } from 'url'
import path from 'path'
import vm from 'vm'

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const distDir = path.join(__dirname, '../../dist')

// The compiled CoffeeScript assumes browser semantics: top-level `this` is
// the global object, so `this.Foo = ...` also implicitly creates a global
// `Foo` that later same-file code refers to bare (e.g. `new Scale(...)`).
// Node's CJS `this` (module.exports) doesn't behave that way, so we run
// each dist script inside a vm context whose global IS the sandbox object,
// mirroring how <script> tags share `window` in the browser.
export function loadDistScripts(files, extraGlobals = {}) {
  const sandbox = { console, ...extraGlobals }
  vm.createContext(sandbox)
  for (const file of files) {
    const code = readFileSync(path.join(distDir, file), 'utf8')
    vm.runInContext(code, sandbox, { filename: file })
  }
  return sandbox
}
