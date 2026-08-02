# sw.coffee — Service worker for offline PWA

CACHE_NAME = 'slide-rule-v47'
ASSETS = [
  './'
  './index.html'
  './styles.css'
  './scales.js'
  './ruler.js'
  './app.js'
  './manifest.json'
]

self.addEventListener('install', (event) ->
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) ->
      cache.addAll(ASSETS)
    ).then(->
      # Activate immediately on the very first install (nothing to preserve).
      # On a later update, wait for the client to confirm via the "update
      # available" button, which triggers activation through postMessage.
      self.skipWaiting() unless self.registration.active
    )
  )
)

self.addEventListener('message', (event) ->
  self.skipWaiting() if event.data is 'skipWaiting'
)

self.addEventListener('activate', (event) ->
  event.waitUntil(
    caches.keys().then((keys) ->
      Promise.all(
        keys.filter((key) -> key isnt CACHE_NAME)
            .map((key) -> caches.delete(key))
      )
    ).then(->
      self.clients.claim()
    )
  )
)

self.addEventListener('fetch', (event) ->
  event.respondWith(
    caches.match(event.request).then((cached) ->
      if cached
        cached
      else
        fetch(event.request).then((response) ->
          # Cache new responses for same-origin GET
          if event.request.method is 'GET' and response.ok and event.request.url.indexOf(self.location.origin) is 0
            clone = response.clone()
            caches.open(CACHE_NAME).then((cache) ->
              cache.put(event.request, clone)
            )
          response
        ).catch(->
          # Offline fallback
          caches.match('./index.html')
        )
    )
  )
)
