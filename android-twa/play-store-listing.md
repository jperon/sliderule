# Fiche Play Store — Sliderule

## Titre
Sliderule

## Description courte (80 caractères max)
A configurable circular slide rule — log, trig, and custom scales.

## Description complète (4000 caractères max)
Sliderule is a fully configurable circular slide rule you can carry in your
pocket. It works completely offline once installed — no ads, no tracking,
no account required.

Built-in scales:
• C, D — multiplication and division (log, single decade)
• A, B — squares and square roots (log, two decades)
• K — cubes and cube roots (log, three decades)
• L — linear scale for reading log values directly
• S, T, ST — sine, tangent, and small-angle sine/tangent
• sqrt — cosine derived from sine, aligned with D

Rotate any ring to align scales just like a real slide rule, drag the cursor
to read values across every visible scale, and reset instantly to start
over.

Advanced users can define their own custom scales with arbitrary formulas
(JavaScript expressions), choose colors, set ranges and decade counts, and
export/import scale sets as JSON to save or share configurations.

Sliderule is free, open, and designed to work identically on phones,
tablets, and desktop — install it once and use it anywhere, online or off.

## Catégorie
Outils (Tools) — ou Éducation (Education)

## Classification du contenu
Tout public (aucun contenu sensible, aucune collecte de données)

## Politique de confidentialité
Aucune donnée n'est collectée. Les réglages (échelles personnalisées) sont
stockés uniquement en local (localStorage) sur l'appareil de l'utilisateur.
Page en ligne : https://apps.prn.ovh/sliderule/privacy.html

## Assets pour la fiche (prêts dans store-assets/)
- [x] Icône Play Store 512×512 → `store-assets/store-icon-512.png`
- [x] Image de couverture (feature graphic) 1024×500 → `store-assets/feature-graphic.png`
- [x] Capture d'écran tablette 10 pouces → `store-assets/screenshot-tablet-10in-01.png` (1920×1080, respecte le minimum Play Console de 1080px sur chaque côté)
- [x] Captures d'écran téléphone (portrait 1080×1710, Waydroid basculé temporairement en résolution téléphone puis restauré) :
      `store-assets/screenshot-phone-01.png` — vue principale de la règle à calcul
      `store-assets/screenshot-phone-02.png` — panneau de configuration des échelles (personnalisation)

## Statut technique (fait)
- [x] PWA déployée sur https://apps.prn.ovh/sliderule/ (à jour)
- [x] Digital Asset Links déployé et vérifié via l'API Google (`digitalassetlinks.googleapis.com`) — le lien app↔domaine est confirmé
- [x] Politique de confidentialité en ligne
- [x] Projet Android TWA généré, build signé avec succès :
      `android-twa/app-release-bundle.aab` (à uploader sur Play Console)
      `android-twa/app-release-signed.apk` (pour tests locaux/adb, ne pas uploader — Play Console veut l'AAB)
- [x] APK testé et installé/lancé avec succès sous Waydroid (le contenu s'affiche correctement ; la barre d'adresse visible dans ce test vient de l'absence de Chrome dans Waydroid — pas de Chrome = repli WebView plutôt que TWA. Sur un vrai appareil avec Chrome, la vérification déjà confirmée fera disparaître la barre d'adresse)
- [x] Keystore de signature généré (`android-twa/keystore/android.keystore`), mots de passe dans `android-twa/secrets/keystore.env` — **fichier local, jamais commité (gitignore), à sauvegarder précieusement** : sa perte empêche toute mise à jour future de l'app sur le Play Store

## TODO restant — actions manuelles côté Google (nécessitent votre compte)
- [ ] Se connecter à Google Play Console (le compte existant que vous vouliez éviter de perdre)
- [ ] Créer une nouvelle fiche d'application, renseigner titre/description/catégorie/classification ci-dessus
- [ ] Uploader `store-assets/store-icon-512.png`, `store-assets/feature-graphic.png`, `store-assets/screenshot-tablet-10in-01.png`, `store-assets/screenshot-phone-01.png`, `store-assets/screenshot-phone-02.png`
- [ ] Renseigner l'URL de politique de confidentialité
- [ ] Uploader `android-twa/app-release-bundle.aab` dans une piste de test interne ou de production
- [ ] Répondre au questionnaire de classification de contenu et de confidentialité des données (aucune donnée collectée)
- [ ] Soumettre pour examen
