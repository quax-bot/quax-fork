# Spec technique : rafraîchissement des fils en arrière-plan

Version 4. Elle traduit la spec fonctionnelle v5.1 (`spec-fonctionnelle.md`, règles F1 à F72) en pièces de code, PR par PR, et intègre les trois relectures (5 agents chacune). Les relectures sont terminées : le reste se tranche pendant l'implémentation. Base : `Teskann/QuaX` `master` (`7799b1a`, version 4.24.5). Les règles de `CLAUDE.md` s'appliquent : Store de flutter_triple, fonctions de moins de 30 lignes, style fonctionnel, chaînes traduites (skill `/translate`), tests Should avec `reason`, un seul commit par PR, et l'avis du mainteneur avant toute duplication de code.

## Principes

- **Décisions sans E/S.** Les choix (délais, compte, paquet, liste affichée, pastille) sont faits par du code sans réseau, base ni écran, qui reçoit l'heure et le hasard en paramètre. Certaines de ces pièces gardent un état en mémoire (statut des comptes, régulateur).
- **Heure.** Toute lecture de l'heure passe par `clock.now()` (paquet `clock`, à ajouter en dépendance directe), y compris dans le client, où `DateTime.now()` est remplacé. Les attentes passent par des `Timer`. `fakeAsync` contrôle les deux.
- **Horloge déréglée.** Une attente calculée ne dépasse jamais le plafond de sa règle, même si l'horloge du téléphone recule : `départ = min(dernier + écart, maintenant + écart)`. L'heure de remise à zéro de X est convertie en durée avec l'en-tête `date` de la même réponse (`reset − date`), puis ajoutée à `clock.now()`. Une heure de rafraîchissement enregistrée dans le futur compte comme en retard.
- **Hasard.** Un `Random` injecté. Graine fixe dans les tests. Chaque écart est tiré **une seule fois**, à la réservation de la requête qui le précède, et gardé : replanifier relit l'écart, il ne le retire jamais (sinon les tirages répétés le rapprocheraient du plancher).
- **Identité d'un compte.** L'id d'un compte est son jeton CSRF, qui change à chaque connexion. Le régulateur, le statut, les requêtes en vol et le rattrapage sont rangés sous une clé stable : le nom du compte en minuscules (`screenName`), l'id seulement s'il manque.
- **Défilement.** La liste ne bouge que par `CustomScrollView.center`. La seule correction de position permise est un `jumpTo` dans le même appel synchrone que le déplacement de l'épingle, avant le dessin suivant (validé au pixel près par le POC). Jamais de correction après coup.
- **La boucle n'écrit que dans le cache et dans son état** (F14).

## Noms

Un seul terme pour la boucle dans le code : *background refresh*. Le nom `FeedRefreshController` existe déjà pour le bouton d'actualisation de la barre.

| Pièce | Fichier | Rôle | Sans E/S |
|---|---|---|---|
| `RandomDelay` | `lib/utils/random_delay.dart` | plancher + supplément log-normal (médiane, sigma), plafond par écrêtage | oui |
| `AccountEndpointStatus` | `lib/client/account_endpoint_status.dart` (remplace `rate_limit_tracker.dart`) | par `AccountEndpoint` (compte + `uri.path`, la clé actuelle) : quota, fenêtre, exclusion sur 403, numéro de la dernière requête en échec ; par compte : exclusion sur 401. Instance, état en mémoire | oui |
| `RequestRegulator` | `lib/client/request_regulator.dart` | dernières requêtes par compte, endpoint et origine, et écarts déjà tirés ; `earliestStart()` (lecture seule) et `reserve()` (lecture + enregistrement, synchrone). État en mémoire | oui |
| `AccountSelector` | `lib/client/account_selector.dart` (existe) | utilisateur : comptes non écartés d'abord (F63) ; boucle : comptes non écartés, prêt le plus tôt, plus de crédits, hasard (F33). `pick()` reste utilisable par `pickAuthHeader` | oui |
| `RegulatedFetch` | `lib/client/regulated_fetch.dart` | extrait de `_QuackerTwitterClient.fetch()` : compte, attente, envoi, statut. Dépendances injectées | non |
| `BackgroundRefreshPacer` | `lib/group/refresh/background_refresh_pacer.dart` | fonctions pures : écart du rythme normal (F28 à F30) à partir de la fenêtre de `AccountEndpointStatus`, budget de rattrapage (F25) à partir du compteur que garde la boucle | oui |
| `BackgroundRefreshScheduler` | `lib/group/refresh/background_refresh_scheduler.dart` | prochain (paquet, compte, heure, mode) (F15 à F26, F33) | oui |
| `ShownFeedId` | `lib/group/refresh/shown_feed_id.dart` | `Store<String?>` : id du fil affiché, pile de jetons (F22) | état seul |
| `BackgroundRefreshModel` | `lib/group/refresh/background_refresh_model.dart` | la boucle : cycle de vie, minuterie, appels, écritures, erreurs | non |
| `FeedCache` | `lib/group/feed_cache.dart` (existe, devient une classe) | lectures en une requête, écritures en transaction, flux `ChunkStored` | non |
| `ShownFeed` | `lib/group/shown_feed.dart` | état pur d'une liste affichée : reconstruction, réserve de posts retenus, pastille, frontière, page suivante (F36 à F53) | oui |
| `ShownFeedModel` | `lib/group/shown_feed_model.dart` | `Store<ShownFeed>` d'un fil, gardé pour la session par `ShownFeedRegistry` | non |
| `FeedTweetList` | `lib/group/feed_tweet_list.dart` | widget de liste des fils : épingle, pastille, cartes, remontée | widget |
| `NewPostsPill` | `lib/group/new_posts_pill.dart` | widget de la pastille | widget |
| `BackgroundRefreshErrorCards` | `lib/group/refresh/background_refresh_error_cards.dart` | cartes d'erreur de la boucle (F55 à F58) | widget |

`PaginatedTweetList` reste pour Pour vous, la recherche, les communautés et les listes. Le code propre aux fils (`refreshOnOpen`, `initialTopItem`, `onTopItemChanged`, l'ancre, l'enregistrement de `FeedScrollController`) passe dans `FeedTweetList`. Les morceaux communs (rendu d'un fil de posts, notes de version, carte d'erreur du haut) sont extraits en petits widgets partagés, sans copie.

## Client et régulateur (PR 1 et 2)

### Envoi typé

- Pas d'en-tête interne. `RegulatedFetch.get(uri, {headers, RequestOrigin origin = user, String? account})`.
- `Twitter.searchTweets` et `Twitter.getCommunityTweets` gagnent un paramètre `send`, sur le modèle de `_getProfile(uri, {send})` (`client.dart:290`). La boucle passe `(uri) => RegulatedFetch.instance.get(uri, origin: background, account: id)`.
- `_loadPage` (`feed_chunk_page.dart:59`) devient public sous le nom `fetchChunkPage(chunk, cursor, {send})`, sans stockage. L'ancien `loadChunkPage` reste jusqu'à la PR 5b, qui le supprime.
- `_QuackerTwitterClient.get` délègue à `RegulatedFetch.instance`. L'instance est remplaçable en test (`@visibleForTesting`, comme `Twitter.client`). Les tests existants remplacent `Twitter.client` par `FixtureTwitterClient` et n'atteignent jamais le régulateur. Les tests du régulateur, de la boucle et de « Réessayer » installent l'envoi scripté dans `setUp` et le retirent dans `tearDown`. Un test qui vérifie « aucune requête » regarde à la fois `FixtureTwitterClient.requested` et le journal de l'envoi scripté.
- Les tests injectent la fonction d'envoi elle-même, pas `http.runWithClient` : l'envoi réel passe par `ClientTransaction`, qui télécharge la page d'accueil de X et deux scripts.

### Déroulé d'une requête de l'utilisateur

1. Choisir le compte (`AccountSelector`, mode utilisateur) parmi ceux qui ont un crédit.
2. `reserve()` : heure de départ calculée et enregistrée dans le même appel synchrone.
3. Attendre, puis revérifier que le compte existe encore, son crédit et son exclusion. S'ils ne permettent plus l'envoi, revenir à 1 sans ce compte.
4. Consommer un crédit, envoyer. **Le délai de 30 s ne commence qu'ici** : `get()` n'enveloppe plus l'attente dans `timeout`.
5. Enregistrer dans `AccountEndpointStatus` : quota (une `resetAt` plus ancienne que celle connue est ignorée ; une nouvelle fenêtre ne commence qu'une fois l'ancienne passée ; dans une même fenêtre, on garde le plus petit `remaining`), 401, 403, succès.
6. Chaque envoi reçoit un numéro croissant (compteur de `RegulatedFetch`, insensible à l'horloge). Un succès lève l'exclusion de l'endpoint (F62) ou efface une carte (F57) **seulement si son numéro est plus grand que celui de l'échec**. Une réponse d'un compte supprimé entre-temps n'est pas enregistrée.
7. Garder le comportement actuel des erreurs (`SessionRejectedException`, `NotFoundException`, `HttpException`, `RateLimitedException`, autre compte après un 429).

### Requête de la boucle

La boucle n'attend jamais dans `RegulatedFetch`. Elle arme sa minuterie sur `earliestStart()`. Au réveil, si la boucle tourne encore, si le compte existe et peut envoyer, et si `earliestStart() <= maintenant`, elle appelle `reserve()` et envoie dans le même bloc synchrone. `get(origin: background, account: compte)` ne choisit pas de compte, ne réserve pas et n'attend pas : il consomme le crédit de façon synchrone avant son premier `await`, avec l'objet `Account` que lui passe la boucle (pas de `getAccounts()`). Sinon elle replanifie. Une requête de l'utilisateur réservée entre-temps passe donc avant (F8), et un passage en arrière-plan pendant l'attente n'envoie rien (F11). Compte imposé inconnu : `AccountGoneException`, que la boucle ignore sans rien écrire.

### Règles du régulateur

Les clés sont des `AccountEndpoint` (compte + `uri.path`), comme aujourd'hui. Pas de classe `RequestType` à part.

| Règle | Délai | Sigma |
|---|---|---|
| F3 : même compte, même endpoint, toutes origines | `RandomDelay(floor: 2 s, median: 1 s, cap: 10 s)` | 0,86 (90 % des suppléments sous 3 s) |
| F4 : deux requêtes de la boucle d'un compte, tous endpoints | idem | 0,86 |
| F5 : requête de l'utilisateur après une requête de la boucle | `RandomDelay(floor: 0,5 s, median: 0,5 s, cap: 2 s)`, tiré **une fois** à la réservation de la requête de la boucle : « l'utilisateur peut partir à partir de T » vaut pour toutes ses requêtes, qui partent donc ensemble (F6) | 0,86 |
| F7 : une requête de l'utilisateur repousse la boucle | un écart F3 | 0,86 |
| F28 : rythme normal | `RandomDelay(floor: 29 s, median: 1 s)`, tiré à la réservation de la requête précédente de la boucle sur ce compte | 0,86 |

Sans compte, les requêtes invitées passent par le régulateur sous la clé de compte `guest`.

### Recherche : onglet « Personnes »

À l'ouverture, `initState` (`search.dart:126-129`) lance `searchUsers` tout de suite, puis `_dispatchQuery` (`search.dart:171`) à chaque nouvelle recherche, quel que soit l'onglet : chaque recherche envoie deux `SearchTimeline`. L'onglet Personnes se charge désormais à son ouverture, et son « Réessayer » le recharge lui-même (aujourd'hui, `onRetry: _dispatchQuery` ne fait rien pour une recherche inchangée). C'est une petite PR à part (PR 1b), avec un test de widget dans `test/search/` qui compte les requêtes de `FixtureTwitterClient`. Une capture d'une recherche sur x.com avec le recorder confirme d'abord que le site n'envoie qu'une requête.

### Comptes

- PR 4b : `accounts.dart` gagne un signal de changement (`ValueNotifier<int>` ou `Stream<void>`), émis par `saveAccount`, `deleteAccount` et l'import, et une liste des comptes en mémoire lisible de façon synchrone.
- Comme tout est rangé sous le nom du compte, une reconnexion garde le rythme, le quota et les requêtes en vol du compte. `saveAccount` lève seulement ses exclusions et efface ses cartes. Un compte supprimé perd son statut et ses cartes ; une réponse qui arrive ensuite pour lui est ignorée.

### Hors régulateur

Ces requêtes ne passent pas par `fetch()` : activation du jeton invité, page d'accueil, script d'entrée et module de signature lus pour `x-client-transaction-id`, connexion (`getProfileByIdWithAuthHeader`), traduction (`pickAuthHeader`), résolution des liens t.co (`_resolveShortUrl`). Aucune n'est une recherche. F2 vaut pour toutes les requêtes de `fetch()`.

### Faux X

En mode faux X (`mockXServer`), `RegulatedFetch.get` renvoie vers le faux serveur dès sa première ligne, avant toute résolution de compte, comme `fetch()` aujourd'hui. La boucle tourne avec un compte fictif `mock` fourni par sa source de comptes injectée, et un régulateur sans délai. Le faux X n'envoie pas d'en-têtes de quota : la boucle reste au rythme normal. Les parcours Maestro existants (`subscriptions_feed.yaml`…) doivent continuer de passer.

## La boucle (PR 4a et 4b)

### `BackgroundRefreshModel`

- Singleton créé dans `main.dart`, fourni par `Provider`. Lu avec `context.read<BackgroundRefreshModel?>()` : absent dans les tests existants, rien ne tourne.
- Dépendances injectées : `FeedCache` (interface ; dans les tests en `fakeAsync`, une fausse qui note les appels et émet le `ChunkStored` que le test lui dicte, car sqflite ffi ne termine pas ses `Future` dans `fakeAsync`), source de comptes, source des fils (la même que celle des écrans, voir PR 7), `RegulatedFetch`, `Random`, et `onAuthors(Iterable<UserWithExtra>)`, branché sur `SubscriptionsModel.refreshSubscriptions` dans `main.dart` et appelé sans être attendu (F69).
- La fusion d'une première page avec le cache est une fonction pure, `mergeFirstPage(rows, page)`, appelée par le vrai cache et testée une fois ; la fausse ne la réimplémente pas.
- **Cycle de vie** : `running = état ∈ {resumed, inactive}`, lu à la création (`WidgetsBinding.instance.lifecycleState`, qui peut être `null` ou `detached` au démarrage) puis à chaque changement. Chaque fois que `running` passe de faux à vrai, quel que soit l'état précédent, la boucle repart avec un rattrapage (F10 à F12). Un test couvre le démarrage à froid depuis `null`.
- **Une seule minuterie et `replan()`** : après chaque envoi, réponse, événement ou changement de cycle de vie, `replan()` demande au scheduler la prochaine requête et réarme la minuterie. Un drapeau `running` ; pas de compteur de générations. Une réponse arrivée après l'arrêt est quand même écrite.
- **En vol** : au plus une requête par compte (F9) et un paquet n'est jamais demandé deux fois en même temps. L'entrée n'est retirée que quand la requête se termine vraiment : un délai dépassé publie l'erreur, mais la requête reste en vol tant que son `Future` n'est pas fini (le délai de Dart n'annule pas la connexion). Une réponse arrivée après le délai met quand même à jour le quota, sans écrire dans le cache.
- **Après une réponse** :
  - posts : `FeedCache.storeFirstPage`, puis `SubscriptionsModel.refreshSubscriptions` avec les auteurs (F69) ;
  - réponse vide : heure de rafraîchissement réussi mise à jour, cache inchangé (F19) ;
  - erreur de X ou délai dépassé : heure de tentative mise à jour (le paquet passe derrière et n'est plus en retard pendant 10 minutes, F20), la tentative compte dans le budget, erreur publiée pour le compte ou le paquet (F55) ;
  - absence de réseau (la requête n'a pas pu partir) : rien n'est noté, la tentative ne compte pas dans le budget, erreur du compte publiée, et la boucle reste au rythme normal jusqu'à la prochaine réponse de X (F20) ;
  - 429 : rien n'est noté (F32).
  - Le cache vérifie lui-même, dans sa transaction, que le paquet fait toujours partie d'un fil (voir Cache).
- **Erreurs de X dans le corps d'une réponse 200** : elles ne sont connues qu'après l'analyse. La boucle les publie elle-même. Pour `AccountEndpointStatus`, seule l'issue HTTP compte (2xx = succès).
- **Sans compte (F35)** : au démarrage et au retour, une seule recherche invitée du premier paquet du fil affiché, clé `guest`. En cas d'échec, `NoAccountAvailableException` est publiée, et le fil affiche la carte « Ajoutez un compte ». La boucle démarre au premier compte ajouté (signal de `accounts.dart`).
- **État publié** : erreurs par compte (et heure du dernier succès) et par paquet, paquets jamais chargés, et si la boucle peut encore les charger (pour F43). Le compteur de rattrapage par `AccountEndpoint` est gardé ici, pas dans le client.

### `BackgroundRefreshScheduler`

- Entrées : paquets (hash, endpoint, fils), heures de `feed_chunk_refresh`, paquets et comptes en vol, `ShownFeedId`, fils en onglet (`optionHomePages`), cible du rattrapage, statut des comptes, `RequestRegulator`, `now`. Des constructeurs de test avec valeurs par défaut (`test/helpers/refresh_builders.dart`) évitent de tout répéter.
- **Ordre** (F15, F16) : paquets en retard du fil affiché (jamais chargés d'abord), puis paquets en retard des autres fils en onglet, puis le plus ancien de tous (jamais chargé = le plus ancien). « En retard » : jamais chargé, ou `refreshed_at` vieux de plus de 10 minutes **et** `attempted_at` aussi, pour qu'un paquet en erreur ne soit pas redemandé à chaque tour.
- **Rattrapage** : déclenché par le démarrage, le retour, le passage sur un onglet, l'ouverture d'un groupe hors onglet, un changement de paquets (F23). Sa cible est un **instantané** des paquets en retard visés au déclenchement. Un paquet en sort après une tentative qui a reçu une réponse. Un fil qui n'est plus ni affiché ni en onglet en sort aussi. Les déclenchements qui se chevauchent fusionnent leurs cibles. Le rattrapage finit quand la cible est vide (F26). Sans cet instantané, un gros fil serait toujours en retard et le rattrapage ne finirait jamais.
- Rattrapage à l'écart minimal tant que le budget du compte pour l'endpoint le permet (F24, F25).
- Réserve de 10 crédits dans tous les modes (F29) : la boucle n'envoie que si le quota connu est supérieur à 10.

### `BackgroundRefreshPacer`

- Écart du rythme normal d'un compte : `max(29 s, temps avant fin de fenêtre / (crédits restants − 10))`, plus **un seul** tirage log-normal. Quota inconnu : 29 s plus le tirage. Plus de crédit hors réserve : attendre la fin de la fenêtre.
- Budget de rattrapage : 15 par `AccountEndpoint`, compté par la boucle sur la fenêtre de X lue dans `AccountEndpointStatus`. Chaque requête partie compte, délais dépassés compris ; seule une absence de réseau ne compte pas. Sans fenêtre connue, fenêtre provisoire de 15 min à partir de la première requête, qui recommence à la première requête après sa fin.
- Tout en mémoire (F31).

### `ShownFeedId`

- Valeurs : `-1` pour « Abonnements », l'id du groupe, `null` quand l'onglet n'est pas un fil ou que le fil principal montre « Pour vous ».
- La barre d'onglets écrit la base : `_showPage` (`home_screen.dart:182`, déjà appelé au démarrage, au glissement `onPageChanged` et à l'appui), en convertissant `group-<id>` en `<id>`, et aussi quand la liste des onglets change (`didUpdateWidget`, `home_screen.dart:200-205`, ne l'appelle pas aujourd'hui). Pour l'onglet `feed`, c'est `FeedScreen` qui écrit : `-1` si son onglet courant est Abonnements, `null` s'il montre Pour vous, au démarrage (préférence `optionHomeDefaultFeedTab`, `lib/home/_feed.dart:50`), à chaque changement du menu, et quand sa page redevient courante.
- Un groupe hors onglet empile son jeton à l'ouverture et retire **son** jeton à la fermeture. Le fil affiché est le sommet de la pile, sinon la base. Une fermeture qui finit après une nouvelle ouverture ne peut donc pas écraser le fil ouvert.

### Changements de paquets

Un seul signal, `FeedChunksChanged`, émis aux points de passage communs, après l'écriture : `GroupsModel.reloadGroups`, `SubscriptionsModel.reloadSubscriptions`, `GroupMembershipsModel.reload`, `deleteGroup`, `ImportDataModel.importData`, et `GroupModel._saveFilter`, dont le `rawUpdate` (`group_model.dart:100-101`) doit d'abord être attendu (`toggleMainFeedIncludeGroupMembers` passe par lui). Ces points couvrent aussi `resubscribe` et `setShownInMainFeed`. Le signal déclenche la purge (`FeedCache.purgeOrphans`), le recalcul des paquets de la boucle, un rattrapage, `ShownFeedModel.withChunks` pour les fils ouverts, et `GroupModel.loadGroup()` sans repasser le groupe en chargement (aujourd'hui fait par le remontage).

## Cache (PR 3)

- **Migration 35** (`databaseVersion` 35) : table `feed_chunk_refresh (hash TEXT PRIMARY KEY, refreshed_at INTEGER, attempted_at INTEGER NOT NULL, unrelated INTEGER NOT NULL DEFAULT 0)`. `refreshed_at` : dernier succès (avec ou sans post). `attempted_at` : dernière tentative partie vers X. `unrelated` : le dernier succès contenait des posts sans rapport (F68). La migration crée une ligne pour chaque paquet déjà en cache, avec l'heure de sa ligne la plus récente (`created_at`) : après la mise à jour, ces paquets sont en retard mais pas « jamais chargés ».
- **Ordre des pages** : l'ordre des lignes `feed_group_chunk` d'un paquet est leur `rowid`, et le curseur du paquet est celui de la dernière ligne (`feed_cache.dart:38-48`). Les écritures respectent cet ordre en réécrivant les lignes du paquet dans une transaction ; pas de colonne de position.
- **`storeFirstPage(hash, page)`**, en transaction (F18), avec la fonction pure `mergeFirstPage(rows, page)` :
  - le paquet ne fait plus partie d'aucun fil (ensemble des hashes vivants, tenu à jour de façon synchrone par `FeedChunksChanged`) : rien n'est écrit ;
  - aucun post de la page n'est dans le cache : les lignes du paquet sont remplacées par la page ;
  - sinon, seuls les posts absents du cache sont gardés. S'il n'y en a aucun, rien ne change. Sinon, ils sont **ajoutés en tête de la première ligne**, qui garde son curseur : jamais de ligne sans curseur, qui voudrait dire « fin du paquet » ;
  - puis, tant que le paquet dépasse 100 posts et a plus d'une ligne, sa dernière ligne est supprimée. La dernière ligne gardée a toujours un curseur.
- **`storeNextPage(hash, cursor, page)`**, en transaction : n'écrit que si le curseur de la dernière ligne est toujours `cursor` ; sinon la page est rendue à l'appelant sans être écrite.
- **Page suivante en cache** (F51) : la ligne qui suit celle dont `cursor_bottom` vaut le curseur de la liste.
- **Lectures** en une seule requête (`hash IN (…)`), triées par paquet puis `rowid`.
- **`ChunkStored(hash, addedIds, kind)`** est publié après chaque écriture validée, avec les seuls ids que cette écriture a ajoutés, et sa sorte : `firstPage` (boucle ou Réessayer) ou `nextPage`.
- **Purge** : au démarrage (comme aujourd'hui) et à chaque `FeedChunksChanged`, aussi pour `feed_chunk_refresh`, lecture et suppression dans une seule transaction. Les transactions passent par la même connexion `writable`, donc elles s'enchaînent.
- Les écritures passent par la connexion `writable`. À vérifier sur Android : pas de `SQLITE_BUSY` avec la connexion `readOnly` ouverte en parallèle pendant un rattrapage.
- La PR 3 ajoute `FeedCache` **à côté** des anciennes fonctions, sans toucher au chargement actuel. La PR 5b supprime `loadChunkPage`, `ChunkPage`, `storeChunkPage`, `feedCursorOf`, `readCachedChainsForHashes` et `purgeOrphanFeedChunks`, avec leurs tests.

## Affichage (PR 5a, 5b et 5c)

### `ShownFeed` (pur)

- État : posts affichés ; posts retenus (chargés mais plus anciens que la frontière) ; par paquet, frontière, curseur propre à la liste (F52), et si le paquet a déjà été chargé ; ids ajoutés par la boucle depuis la reconstruction ; génération.
- `rebuild(cache)` : posts du cache non plus anciens que la frontière (paquets jamais chargés exclus du calcul, F49), le reste en posts retenus. Génération + 1, ids nouveaux remis à zéro. Les `ChunkStored` reçus pendant la lecture du cache sont mis de côté et appliqués après la remise à zéro.
- `onChunkStored(event)` : si la sorte est `firstPage`, ajoute à l'ensemble des ids nouveaux ceux qui ne sont ni affichés ni retenus. `pillCount` = leur nombre (F44), pastille masquée à 0 (F45), « 20+ » au-delà de 20 (F46).
- `nextPageChunk` : le paquet qui fixe la frontière (F50). `applyNextPage(view, hash, page, generation)` : ignoré si la génération a changé (F53), sinon ajoute les posts, en libérant les posts retenus devenus affichables.
- Le chargement en bas continue tant qu'aucun post n'est devenu affichable et qu'un paquet a encore une page : une page qui n'apporte que des posts retenus ne termine pas la liste.
- `withChunks(chunks)` : retire de la liste des paquets ceux qui ont disparu (leurs posts restent affichés, F41) et ajoute les nouveaux comme jamais chargés.
- Liste vide (F43) : reconstruction à chaque `ChunkStored` d'un de ses paquets ; chargement affiché si un paquet n'a jamais été chargé et que la boucle peut encore le charger ; sinon les cartes d'erreur s'il y en a, sinon le message vide.

### `ShownFeedModel` et `ShownFeedRegistry`

- `ShownFeedRegistry` (fourni au niveau de l'app) garde un `ShownFeedModel` par vue de fil pour la session : quitter un onglet et y revenir retrouve la même liste (F40). Un groupe en onglet peut aussi être ouvert par-dessus depuis la liste des groupes (`subscriptions/_groups.dart:90-94`) : cette vue a son propre modèle, pour qu'un pull dans l'une ne reconstruise pas l'autre.
- Aujourd'hui, `GroupFeedShell._onReload` remonte le corps de tous les fils à chaque rechargement des groupes ou des abonnements (`KeyedSubtree(key: ValueKey(_refreshCounter))`, `_feed_shell.dart:69-111`), et un changement de filtre passe le `GroupModel` en chargement, ce qui remplace le fil par un indicateur (`group_screen.dart:66-68`). Les deux détruiraient la liste et la position. Ce remontage est retiré, et l'indicateur de chargement ne s'affiche qu'avant le premier chargement du groupe. Les changements arrivent par `FeedChunksChanged` et `withChunks`.
- Ouverture : abonnement à `ChunkStored` **avant** la lecture du cache, puis application des événements reçus pendant la lecture.
- Page suivante : lit la page en cache si elle existe (F51), sinon `fetchChunkPage` en requête de l'utilisateur, puis `storeNextPage`, puis `onAuthors` avec ses auteurs (F69). Une seule page en cours par vue. Deux vues qui demandent la même page en même temps restent possibles mais rares, et sans danger (`storeNextPage` refuse la seconde écriture, F3 espace les requêtes).
- Après `dispose`, plus aucun `update()` : abonnements annulés, garde après chaque `await`.
- Avertissement « posts sans rapport » (F68) : affiché si un paquet de la liste a `unrelated` vrai à la reconstruction, ou si une page suivante en contient ; l'option qui le désactive est respectée.

### `FeedTweetList`

- Slivers, de haut en bas :
  1. au-dessus de l'épingle : cartes d'erreur de la boucle (F55), puis le bloc des posts au-dessus du post gardé quand il vient d'un toucher de la pastille, construit d'un coup (`SliverToBoxAdapter` + `Column`, hauteurs exactes), ou, avec « Garder la position », les posts plus récents que le post gardé, construits à la demande ;
  2. **épingle** (`center`) ;
  3. en-tête, avertissement, notes de version (F67) quand la liste est construite depuis le haut ; puis les posts, construits à la demande ; puis le bas du fil.
  Les cartes d'erreur sont donc toujours au-dessus de l'épingle : elles apparaissent sans décaler les posts, visibles en remontant.
- Pas de `PagingController` : `FeedTweetList` lit l'état de `ShownFeedModel` (posts, chargement en bas, erreur en bas, fin) et appelle `loadMore()` à l'approche du bas. La carte d'erreur du bas (F54) reste `ErrorCard` avec « Réessayer ».
- Pull-to-refresh et bouton de la barre (`FeedRefreshController`, F39) : `rebuild`, puis `releaseNotes.hide()` sans condition, puisqu'aucune requête ne peut échouer (F38, F59, F67).
- `NewPostsPill` en `Stack` au-dessus de la liste.
- **Contrôleurs** : la liste est dans le `NestedScrollView` de `GroupFeedShell`, sous une `SliverAppBar` flottante (`_feed_shell.dart:95-112`). `FeedScrollController` est le contrôleur extérieur. Le POC a été fait sur un `CustomScrollView` simple : **avant la PR 5c, il est étendu** à un `NestedScrollView` avec barre flottante, pour valider le déplacement de l'épingle et l'animation avec le vrai arbre, et choisir le contrôleur à utiliser.
- **Toucher de la pastille** (F47), dans un seul appel synchrone après la reconstruction :
  1. repérer le post en haut de l'écran et sa position (`topItemIndex` est étendu pour rendre aussi la position, et pour lire le bloc construit d'un coup). S'il n'est plus dans la liste reconstruite (retenu sous la frontière, ou d'un paquet retiré), passer à 3 ;
  2. au plus 30 posts avant lui dans la nouvelle liste, et animations actives : épingle sur ce post, bloc au-dessus construit d'un coup, `jumpTo` pour qu'il reste au même pixel, puis `animateTo` jusqu'en haut ;
  3. sinon : épingle sur le premier post, saut en haut.
  Le seuil de 30 est une constante nommée, à confirmer par une mesure sur téléphone.
- **`scrollToTop()`** (F48) : pastille affichée, même chose que son toucher ; sinon animation sur toute la distance si la liste a été construite depuis le haut, saut si elle a été ouverte sur la position gardée et n'est jamais repassée en haut. L'appui sur l'onglet (`home_screen.dart:273-277`) lit `optionDisableAnimations` et n'agit que si le fil principal montre Abonnements. Le fil principal n'a pas de flèche dans sa barre (`lib/home/_feed.dart:68-74`) : F48 ne la concerne que là où elle existe.

## Erreurs (PR 6)

- `BackgroundRefreshErrorCards` lit l'état de la boucle, au-dessus de l'épingle.
- Erreur du compte : une carte par compte, avec son nom, l'erreur (`ErrorCard`) et l'heure du dernier succès ; une seule carte sans nom si tous les comptes en erreur ont la même erreur (même classe, même code HTTP) (F55, F56).
- Erreur d'un paquet : une carte qui nomme l'abonnement, jusqu'au succès de ce paquet (F55). **Prérequis** : capturer avec le recorder une communauté supprimée, une liste supprimée et une liste devenue privée, classer chaque réponse, et en faire les fixtures des tests.
- Disparition au premier succès postérieur à l'échec (F57). « Réessayer » renvoie (paquet, compte) en requête de l'utilisateur, compte imposé, bouton inactif pendant l'envoi (F58).
- Un compte supprimé emporte ses cartes.
- Liste vide (F43) : les cartes s'affichent à la place de la liste, pas au-dessus de l'épingle.

## Retrait de la limite temporaire (PR 7)

- `lib/group/feed_limit.dart`, `test/group/feed_limit_test.dart`, et l'appel à `limitFeed`, qui à partir de la PR 4b vit dans la source des fils commune aux écrans et à la boucle (une ligne à supprimer ; `group_screen.dart:76` lit cette source), le paramètre `header` de `SubscriptionGroupFeed` (il ne porte que l'avertissement) ;
- `subscriptionCountOf` (`feed_chunk.dart:71`) s'il n'a plus d'usage ;
- les chaînes `feed_limited_*`, `load_the_whole_feed*`, `i_accept_the_risk`, `discuss_on_discord` (la constante `discordInviteUrl` reste, elle sert ailleurs), `feed_rate_limited_title`, `feed_rate_limited_message`, `feed_rate_limited_until_message` des 29 fichiers `.arb`, puis `intl_utils:generate` ;
- la préférence `feeds.unlimited` : elle reste dans les réglages existants et exportés, sans effet ; on l'accepte ;
- `FeedRateLimitedException` (`catcher/exceptions.dart:41`), son rendu (`ui/errors.dart:308-313`), et son cas dans `test/ui/error_card_test.dart:36` ;
- `TweetFeedController.partialError` reste : la recherche s'en sert (`search_model.dart:31`).

## Découpage en PR

Chaque PR : un seul commit, les tests de ses règles, `flutter analyze` propre, toute la suite verte, `CLAUDE.md` mis à jour (section Architecture). **Toutes ces PR sortent dans la même version** : entre elles, `master` reste utilisable, mais une version intermédiaire ralentirait les fils de ceux qui ont levé la limite (PR 1) ou cacherait les erreurs de la boucle (entre 5b et 6).

| PR | Contenu | Règles | Taille estimée |
|---|---|---|---|
| 1 | `clock`, `RandomDelay`, `AccountEndpointStatus`, `RequestRegulator` (requêtes de l'utilisateur), `RegulatedFetch`, `send` typé, `fetchChunkPage`, délai après l'attente, fenêtre de X via `date`, numéros d'envoi | F1 à F3, F5, F7, F27, F31, F60 à F62, F65 | moyenne |
| 1b | onglet Personnes chargé à son ouverture, après capture d'une recherche sur x.com | F6 | petite |
| 2 | préférence des comptes non écartés | F63 | petite |
| 3 | migration 35 (avec les lignes des paquets déjà en cache), `FeedCache` à côté de l'ancien code (`mergeFirstPage`, transactions, 100 posts, `ChunkStored`), `FeedChunksChanged`, purge | F18, F21, F41 (purge) | moyenne |
| 4a | `BackgroundRefreshPacer`, `BackgroundRefreshScheduler`, mode boucle de `AccountSelector` et du régulateur | F4, F8, F15 à F17, F23 à F26, F28 à F30, F33 | moyenne |
| 4b | `BackgroundRefreshModel`, `ShownFeedId`, signal des comptes, source des fils commune (avec `limitFeed`), boucle non démarrée | F9 à F13, F19, F20, F22, F32, F34, F35, F64 | moyenne |
| 5a | `ShownFeed` (pur), `ShownFeedModel`, `ShownFeedRegistry`, non branchés | F36, F41 à F46, F49 à F53 | moyenne |
| 5b | `FeedTweetList`, branchement des fils, pastille qui saute en haut, retrait du remontage, démarrage de la boucle, suppression de l'ancien chargement et réécriture de ses tests | F14, F37 à F40, F43, F54, F66 à F69 | grande |
| 6 | cartes d'erreur de la boucle et « Réessayer », après capture des abonnements supprimés | F55 à F59 | moyenne |
| 5c | toucher de la pastille avec épingle et animation, `scrollToTop`, après l'extension du POC | F47, F48 | moyenne |
| 7 | retrait de la limite temporaire (suppression seule) | F70 à F72 | petite |

Ordre de fusion : 1, 1b, 2, 3, 4a, 4b, 5a, 5b, 6, 5c, 7. La boucle tourne d'abord sur la liste de paquets limitée, puis la PR 7 rend les fils complets.

## Tests

### Outils

- `test/helpers/regulated_fetch.dart` (PR 1) : installe dans `setUp`, et retire dans `tearDown`, un `RegulatedFetch` avec une fonction d'envoi scriptée (statut, en-têtes `x-rate-limit-*` et `date`, corps de fixture), qui note chaque requête, son heure et son compte. Sans délai, sauf dans les tests du régulateur.
- `test/helpers/recording_feed_cache.dart` (PR 4b) : `FeedCache` qui note les appels et émet les `ChunkStored` dictés par le test, pour les tests de la boucle en `fakeAsync`. La fusion reste dans `mergeFirstPage`, testée avec le vrai cache.
- `test/helpers/refresh_builders.dart` (PR 4a) : paquets, heures, statuts de comptes avec valeurs par défaut.
- Positions à l'écran : on compare les positions (`tester.getTopLeft` du post du haut avant et après, `offset == minScrollExtent` à la fin), avec `FakeImageHttpOverrides`. Pas de comparaison d'images dans les tests : les indicateurs de chargement des images les rendent instables. La comparaison au pixel près reste une vérification sur l'émulateur.

### Correspondance règles et tests

Chaque test porte le nom de sa règle dans le style Should. Chaque règle F1 à F72 apparaît dans une ligne.

| Règles | Fichier | Niveau | PR |
|---|---|---|---|
| F1 | `test/utils/random_delay_test.dart` : plancher, plafond par écrêtage, médiane et 90e centile sur un grand tirage à graine fixe | unitaire | 1 |
| F2, F3, F5, F7 | `test/client/request_regulator_test.dart` et `test/client/regulated_fetch_test.dart` : réservations simultanées, écart tiré une seule fois, attente plafonnée si l'horloge recule, délai de 30 s après l'attente, requêtes d'un geste ensemble, compte supprimé pendant l'attente | unitaire + intégration | 1 |
| F27, F31, F60 à F62, F65 | `test/client/account_endpoint_status_test.dart` (remplace `rate_limit_tracker_test.dart`) : fenêtres, `date`, réponses dans le désordre, 401, 403, succès d'un numéro d'envoi postérieur | unitaire | 1 |
| F6 | `test/search/search_requests_test.dart` : une seule `SearchTimeline` à l'ouverture d'une recherche, Personnes chargé à son ouverture et par son « Réessayer » | widget | 1b |
| F63 | `test/client/account_selector_test.dart` (existe, à étendre) | unitaire | 2 |
| F18, F21, F41, F51 | `test/group/feed_cache_store_test.dart` (le nom `feed_cache_test.dart` est déjà pris) : `mergeFirstPage`, page qui rejoint (ajout en tête de la première ligne, curseur gardé), page qui remplace, rien de nouveau, limite de 100 posts avec un curseur gardé, page suivante refusée après un remplacement, paquet purgé pendant l'écriture, `ChunkStored` avec les seuls ids ajoutés, migration des paquets déjà en cache | intégration (sqflite ffi, `runAsync`) | 3 |
| F4, F8, F15 à F17, F23 à F26, F28 à F30, F33 | `test/group/refresh/background_refresh_scheduler_test.dart`, `background_refresh_pacer_test.dart` : dont paquet en erreur pas redemandé avant 10 minutes, délais dépassés comptés dans le budget | unitaire | 4a |
| Nombre de requêtes | `background_refresh_scheduler_test.dart` : simulation pure de 20 minutes, 50 paquets, 1 compte ; nombre de recherches et écarts conformes à F24, F25, F28, F29 | unitaire | 4a |
| F9 à F13, F19, F20, F32, F34, F35, F64 | `test/group/refresh/background_refresh_model_test.dart` (`fakeAsync`, cache qui note les appels) : démarrage à froid depuis `null`, `inactive`, une requête par compte même après un délai dépassé, réponse vide, erreur de X, absence de réseau puis rythme normal, 429, compte ajouté, supprimé ou reconnecté, sans compte, `onAuthors` appelé | intégration | 4b |
| F22 | `test/group/refresh/shown_feed_id_test.dart` ; test de widget de l'accueil (glissement, profil par-dessus, groupe hors onglet fermé pendant qu'un autre s'ouvre, Pour vous comme onglet par défaut, onglets modifiés) | unitaire + widget | 4b |
| F70 | `test/group/feed_source_test.dart` : avec la limite levée, la source des fils rend les 3 paquets d'un groupe de 3 | unitaire | 4b, puis 7 |
| F36, F41 à F46, F49 à F53 | `test/group/shown_feed_test.dart` : un test par règle, dont posts retenus, pastille limitée aux premières pages, événements reçus pendant une reconstruction, page suivante après reconstruction | unitaire | 5a |
| F14, F37 à F40, F43, F54, F66 à F69 | `test/group/feed_tweet_list_test.dart` : ouverture et pull sans requête, bouton de la barre, onglet quitté puis repris, même groupe en onglet et ouvert par-dessus, groupe modifié sans perte de la liste, liste vide qui se remplit, chargement puis cartes ou message vide, carte du bas, Pour vous, notes de version, posts sans rapport, noms des abonnements après une page suivante | widget | 5b |
| F55 à F59 | `test/group/refresh/background_refresh_error_cards_test.dart` : sortes de cartes (fixtures capturées), carte unique, disparition, Réessayer, cartes au-dessus de l'épingle sans décaler les posts, cartes à la place d'une liste vide | widget | 6 |
| F47, F48 | `test/group/new_posts_pill_test.dart` : post du haut à la même position après le toucher, arrivée exacte en haut, saut au-delà de 30 ou si le post n'est plus dans la liste, animations désactivées, position gardée, appui sur l'onglet | widget | 5c |
| F71, F72 | suppression de `feed_limit_test.dart` et du cas de `error_card_test.dart:36` ; le bandeau n'apparaît plus | widget | 7 |

### Tests existants à réécrire ou supprimer

- PR 1 : `test/client/rate_limit_tracker_test.dart` → `account_endpoint_status_test.dart` ; `test/client/account_selector_test.dart` (nouvelle API).
- PR 5b, avec la suppression de l'ancien chargement : `test/group/feed_cache_test.dart:30-37` (`feedCursorOf`), `purge_feed_chunks_test.dart:24` (`purgeOrphanFeedChunks` → `FeedCache.purgeOrphans`), `group_feed_cache_test.dart` (« reload them from X » à l'ouverture, `storeChunkPage`), `group_feed_errors_test.dart` (erreur partielle), `feed_chunk_page_test.dart`, `open_feed.dart:37`, `feed_position_test.dart:27`, `main_feed_position_test.dart:40` (`storeChunkPage`, ancien chargement de `FeedScreen`).

### Émulateur

Pas de nouveau parcours Maestro : le faux X renvoie toujours la même réponse à une même requête, donc la pastille n'y apparaît jamais, et Maestro ne peut pas compter les requêtes. Les parcours existants doivent passer à chaque PR. Vérifications manuelles sur l'émulateur, avec captures ou vidéo pour le mainteneur : PR 5b (pastille, pull, liste vide), PR 5c (animation au pixel près avec de vrais posts), PR 6 (cartes).

## Points à vérifier pendant l'implémentation

- Le seuil de 30 posts de F47 : temps de construction du bloc sur téléphone.
- L'épingle dans le vrai arbre (`NestedScrollView`, barre flottante) : extension du POC avant la PR 5c.
- La carte d'un Space change de hauteur après son chargement (défaut existant, hors périmètre) : elle peut décaler la liste pendant l'animation.
- `SQLITE_BUSY` avec deux connexions pendant un rattrapage.
- Les captures : recherche sur x.com (PR 1b), abonnements supprimés (PR 6).
