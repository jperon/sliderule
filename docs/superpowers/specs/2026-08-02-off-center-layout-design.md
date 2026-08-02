# Layout décentré + rotation globale

## Contexte

Sur un écran de liseuse (proche du carré), le rendu actuel — cercle centré, rayon
`min(width,height)/2` — est satisfaisant. Sur un écran de téléphone (portrait,
ratio 2:1 ou plus), ce calcul laisse beaucoup d'espace vertical inutilisé et
réduit la lisibilité des anneaux (rayon contraint par la largeur, plus petite
dimension).

## 1. Layout décentré (option de config)

- Nouveau booléen persistant `offCenter` (défaut `false`), réglable via une case
  à cocher dans la section **Display** du panneau de config (`src/index.pug`),
  aux côtés du slider `min-tick-angle`.
- Quand `offCenter` est actif, dans `CircularRuler#resize` :
  - `cx = width / 4`
  - `cy = height / 2` (centrage vertical inchangé)
  - `outerRadius` visé = `width * 0.75`, plafonné pour ne jamais dépasser ce qui
    tient verticalement : `outerRadius = Math.min(width * 0.75, height / 2 - 8)`
    (même marge `- 8` que le calcul existant).
- Quand `offCenter` est inactif, comportement identique à aujourd'hui :
  `cx = width/2`, `cy = height/2`, `outerRadius = Math.min(width,height)/2 - 8`.
- Aucune autre logique de dessin (anneaux, ticks, curseur) n'a besoin d'être
  dupliquée : tout se dessine déjà relativement à `@cx`, `@cy`, `@outerRadius`.

## 2. Rotation globale (nouvelle interaction)

- Nouvel état `@globalRotation` sur `CircularRuler` (degrés, défaut `0`),
  persisté comme les rotations d'anneaux.
- Angle effectif d'un anneau lors du rendu = `(circle.rotation or 0) + (@globalRotation or 0)`
  (utilisé dans `_drawCircle`/`_drawScale` à la place de `circle.rotation` seul).
- `readAtCursor()` doit soustraire `@globalRotation` en plus de `circleRotation`
  lors du calcul de `relAngle`, pour que la lecture reste cohérente.
- Zone de déclenchement : le disque vide au centre, défini par
  `radius < circleRadii(config.length - 1).inner`. Aujourd'hui cette zone tombe
  par défaut dans le cas "déplacer le curseur" (`_onDown`, cas par défaut) ;
  elle devient un 3ᵉ type de drag, `'global'`, testé **avant** le fallback
  curseur et **après** le test des anneaux rotatables.
- Pendant un drag de type `'global'` : même logique de delta normalisé que pour
  un anneau (`_onMove`, cas `'circle'`), appliquée à `@globalRotation` au lieu
  de `circle.rotation`. Tous les anneaux tournent donc ensemble, en conservant
  leurs rotations relatives — le rapport de valeurs lu entre deux anneaux ne
  change pas, seule la portion du cadran visible/confortable à lire change.
- Nouveau callback `@onGlobalRotate` (signature `(angle) ->`), déclenché comme
  `@onCircleRotate`, pour que `app.coffee` mette à jour le readout et persiste
  l'état.
- Actif dans les deux modes de layout (centré et décentré) : ce n'est pas
  conditionné par `offCenter`.
- `_reset()` (dans `app.coffee`) remet `@globalRotation` à `0`, comme il remet
  les rotations d'anneaux à `0` via `_defaultConfig`.

## Persistance (`app.coffee`)

Dans `_saveState`/`_loadState`, ajouter à côté de `minTickAngle` :
- `offCenter: @ruler.offCenter` (booléen)
- `globalRotation: @ruler.globalRotation` (nombre, degrés)

Restaurés de la même manière que `minTickAngle` (assignés sur `@ruler` avant le
premier `resize()`/`render()`).

## UI (`index.pug` + `app.coffee`)

Dans `.panel-section` **Display**, sous le slider `min-tick-angle` :
```pug
label(for="off-center") Off-center layout (phone screens)
input#off-center(type="checkbox")
```
`app.coffee#_setupUI` ajoute un listener `change` qui fixe `@ruler.offCenter`,
appelle `@ruler.resize()` (recalcul du layout) et `@_saveState()`.

## Hors périmètre

- Pas de détection automatique du ratio d'écran : bascule 100% manuelle.
- Pas de mode dédié pour la rotation globale (pas de bouton séparé) : c'est la
  zone centrale qui la déclenche, dans les deux layouts.
- Pas de changement du comportement de `_reset()` vis-à-vis de `offCenter`
  (préférence d'affichage, non réinitialisée par Reset — cohérent avec
  `minTickAngle`, jamais réinitialisé par Reset non plus).
