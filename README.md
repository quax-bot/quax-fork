# Rafraîchissement des fils en arrière-plan : specs et POC

Branche de travail, jamais fusionnée. Elle remplace la limite temporaire des fils (`lib/group/feed_limit.dart`) par une boucle qui rafraîchit les paquets un par un, à un rythme humain.

- `spec-fonctionnelle.md` : le comportement, en 72 règles numérotées (F1 à F72). Les décisions produit y sont définitives.
- `spec-technique.md` : les pièces de code, le découpage en PR, l'ordre de fusion et la correspondance règle → test. Chaque test porte le nom de sa règle.
- `scroll_poc/` : projet Flutter autonome qui valide l'épingle (`CustomScrollView.center`) : insertion au-dessus sans mouvement, remontée animée exacte, déplacement de l'épingle au pixel près.
  - `flutter test test/feed_poc_test.dart test/zz_reanchor_test.dart`
  - Les tests `zz_*` lisent la police Roboto depuis `/opt/sdk/flutter/...` : remplacer `_fonts` par le chemin du SDK local (`fvm flutter sdk-path`). Les tests `zz_*video*` écrivent des images sur le disque et ne servent qu'à faire des vidéos.
  - À étendre avant la PR 5c à un `NestedScrollView` avec `SliverAppBar` flottante, comme le vrai écran des fils.

Base de code : `Teskann/QuaX` `master` à `7799b1a` (4.24.5). Les numéros de ligne cités dans la spec technique s'y rapportent.
