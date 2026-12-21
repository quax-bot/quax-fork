# Spec fonctionnelle : rafraîchissement des fils en arrière-plan

Version 5.1. Elle intègre les trois relectures. Depuis la v4, les nouveaux posts ne sont plus insérés en continu dans la liste affichée, ce qui supprime les lignes de trou.

## Contexte

X suspend les comptes dont l'activité lui semble suspecte, y compris ceux des utilisateurs de clients open source. Aujourd'hui, un fil découpé en N paquets envoie N recherches d'un coup à l'ouverture, puis N à chaque page suivante. Une solution temporaire limite chaque fil à son premier paquet.

Cette spec remplace cette limite. Les fils redeviennent complets, et les recherches partent une par une, à un rythme irrégulier et humain. Une boucle tient le cache à jour en arrière-plan. La liste affichée ne change que sur un geste de l'utilisateur : une pastille annonce les nouveaux posts, et la toucher ou tirer pour actualiser les affiche.

Chaque règle porte un numéro (F1, F2…), que la spec technique associe à ses tests.

## Vocabulaire

- **Fil** : le fil « Abonnements » de l'accueil ou un groupe d'abonnements. L'onglet « Pour vous » n'est pas un fil au sens de cette spec.
- **Paquet** : une partie d'un fil, chargée par une seule requête sur X (environ 24 abonnements, une recherche étant limitée à 512 caractères). Une liste suivie forme son propre paquet (une recherche). Une communauté suivie forme son propre paquet, chargé par une requête de communauté. Un paquet est identifié par sa requête : changer ses abonnements ou les filtres du fil (réponses, reposts) en fait un nouveau paquet.
- **Type de requête** : l'opération appelée sur X (recherche, communauté, profil, post…).
- **Fil en onglet** : un fil affiché comme onglet de l'écran d'accueil.
- **Fil affiché** : l'onglet sélectionné de l'accueil, ou le groupe hors onglet ouvert par-dessus.
- **La boucle** : le mécanisme qui rafraîchit les paquets un par un, en arrière-plan.
- **Requête de l'utilisateur** : toute requête déclenchée par un geste (ouvrir un profil, un post, chercher, arriver en bas du fil, toucher « Réessayer »…). Toute requête qui ne vient pas de la boucle.
- **Le cache** : les posts déjà récupérés pour chaque paquet, gardés sur le téléphone.
- **La liste** : les posts affichés dans un fil. Elle est construite depuis le cache, puis ne change que dans les cas prévus par cette spec.
- **Reconstruire la liste** : remplacer la liste par tous les posts du cache des paquets du fil, triés du plus récent au plus ancien.
- **Paquet jamais chargé** : un paquet pour lequel X n'a encore jamais répondu (posts, réponse vide ou erreur).
- **Paquet en retard** : un paquet jamais chargé, ou dont le dernier rafraîchissement réussi (avec ou sans post) date de plus de 10 minutes. Ce seuil est le même partout. Un paquet dont la dernière tentative a reçu une erreur de X n'est pas en retard pendant les 10 minutes qui suivent : il n'est pas redemandé à chaque tour.
- **Fenêtre de quota** : la période au bout de laquelle X remet à zéro le quota d'un compte pour un type de requête. Son heure de fin est annoncée dans chaque réponse de X.
- **Échec** : une requête sans réponse exploitable. Un 429 n'est pas un échec. Une réponse sans erreur et sans post n'en est pas un. On distingue :
  - **l'erreur de X** : X a répondu avec une erreur (code HTTP d'erreur, ou réponse qui liste une erreur sans aucun post), ou la requête est partie mais la réponse a dépassé le délai ;
  - **l'absence de réseau** : la requête n'a pas pu partir (pas de connexion). Rien n'est parvenu à X.

## Délais

- **F1.** Aucun délai n'est fixe : chacun est un plancher auquel s'ajoute un supplément tiré au hasard selon une loi log-normale (beaucoup de valeurs courtes, de temps en temps une plus longue).

| Délai | Plancher | Supplément typique | Plafond |
|---|---|---|---|
| Écart minimal entre deux requêtes de même type d'un compte | 2 s | environ 1 s (moins de 3 s neuf fois sur dix) | 10 s au total |
| Rythme normal de la boucle, par compte | 29 s | environ 1 s | aucun |
| Écart entre une requête de la boucle et une requête de l'utilisateur | 0,5 s | environ 0,5 s | 2 s au total |

## Ordre des requêtes

- **F2.** Toutes les requêtes de l'app vers X passent par un même régulateur.
- **F3.** Deux requêtes de même type d'un même compte sont toujours séparées par l'écart minimal (F1), quelle que soit leur origine.
- **F4.** Deux requêtes de la boucle sur un même compte, quel que soit leur type, sont toujours séparées par l'écart minimal.
- **F5.** Une requête de l'utilisateur part tout de suite, sauf :
  - si la boucle vient d'envoyer une requête : elle attend alors l'écart boucle-utilisateur (F1) ;
  - si elle est du même type qu'une requête récente du même compte (recherche manuelle, page suivante…) : elle attend l'écart minimal (F3).
- **F6.** Les requêtes d'un même geste (par exemple un profil et ses posts) partent ensemble, comme sur le site de X. Une recherche ne charge que l'onglet affiché, comme sur X : l'onglet « Personnes », qui se chargeait tout de suite, ne se charge plus qu'à son ouverture.
- **F7.** Chaque requête de l'utilisateur repousse la prochaine requête de la boucle d'un écart minimal : la boucle attend que l'utilisateur ait fini de naviguer.
- **F8.** Une requête de l'utilisateur liée aux fils (page suivante, « Réessayer ») passe devant les requêtes de la boucle.
- **F9.** Un compte n'a jamais deux requêtes de la boucle en cours en même temps.

## La boucle

### Quand elle tourne

- **F10.** Elle tourne quand l'app est au premier plan, y compris quand elle est visible sans avoir la main (volet des notifications tiré, écran partagé, appel affiché par-dessus).
- **F11.** Elle s'arrête dès que l'app passe en arrière-plan, y compris pendant la lecture d'une vidéo en arrière-plan.
- **F12.** Elle repart quand l'utilisateur revient dans l'app, que l'app ait été fermée par Android ou non.
- **F13.** Elle ne tourne pas tant qu'aucun compte n'est enregistré (F35).
- **F14.** Elle ne touche jamais la liste affichée : elle remplit le cache, et la pastille en rend compte (F44).

### Quel paquet elle rafraîchit

- **F15.** À tout moment, en rattrapage comme au rythme normal, les paquets en retard du fil affiché passent en premier, les jamais chargés d'abord. Viennent ensuite les paquets en retard des autres fils en onglet.
- **F16.** Sinon, elle prend le paquet dont le dernier rafraîchissement est le plus ancien, tous fils confondus, un paquet jamais chargé comptant comme le plus ancien. Si le fil affiché a plus de paquets que la boucle n'en rafraîchit en 10 minutes, elle passe tout son temps sur lui, et les autres fils attendent qu'il ne soit plus affiché.
- **F17.** Elle ne charge que la première page de chaque paquet (environ 20 posts), jamais les suivantes.
- **F18.** Si cette première page rejoint l'ancien cache du paquet, elle s'y ajoute en haut. Sinon, elle le remplace. Après cet ajout, le cache du paquet est ramené à environ 100 posts (5 pages) : les pages les plus anciennes sont supprimées, en gardant toujours de quoi charger la suite. Les pages suivantes chargées en descendant s'ajoutent en bas sans limite, jusqu'au prochain ajout de la boucle. La liste affichée garde ses posts et ses curseurs.
- **F19.** Une réponse sans post compte comme un rafraîchissement : le paquet passe derrière les autres, et son cache est gardé tel quel.
- **F20.** Un échec ne touche pas au cache. Une erreur de X fait passer le paquet derrière les autres, pour ne pas bloquer la boucle sur lui, sans changer son heure de dernier rafraîchissement réussi. Une absence de réseau ne change rien : le paquet garde sa place, et la tentative ne compte pas dans le budget de rattrapage (F25). Après une absence de réseau, la boucle passe au rythme normal jusqu'à la prochaine réponse de X, pour ne pas réessayer toutes les 3 secondes.
- **F21.** Deux fils qui contiennent exactement le même paquet (mêmes abonnements, mêmes filtres) ne le font rafraîchir qu'une fois.
- **F22.** Le fil affiché ne change qu'avec la barre d'onglets et l'ouverture ou la fermeture d'un groupe hors onglet. Un profil, un post ou tout autre écran ouvert par-dessus ne le change pas.

### Rattrapage

- **F23.** Le rattrapage concerne :
  - les paquets en retard des fils en onglet, à l'ouverture de l'app ou au retour dans l'app ;
  - les paquets en retard d'un fil en onglet, quand l'utilisateur passe sur cet onglet ;
  - les paquets en retard d'un groupe hors onglet, quand l'utilisateur l'ouvre ;
  - les nouveaux paquets d'un groupe qui vient d'être modifié (F41).
- **F24.** Pendant un rattrapage, la boucle va au rythme de l'écart minimal (F1).
- **F25.** Le rattrapage est limité à 15 requêtes par compte et par type de requête, sur la fenêtre de quota de X. Avant la première réponse de X, qui donne l'heure de fin de cette fenêtre, la fenêtre court 15 minutes à partir de la première requête. Au-delà de 15, les paquets encore en retard passent au rythme normal.
- **F26.** Il s'arrête quand plus aucun paquet visé n'est en retard.

### Rythme normal et quota

- **F27.** X autorise un quota par compte, par type de requête et par fenêtre de quota (50 pour la recherche, sur 15 minutes).
- **F28.** Le rythme normal (F1) vaut pour chaque compte : avec deux comptes, la boucle envoie deux fois plus de requêtes, et chaque compte garde la même activité que s'il était seul.
- **F29.** La boucle garde une réserve de 10 crédits par compte et par type de requête, qu'elle n'utilise jamais, en rattrapage comme au rythme normal. Les requêtes de l'utilisateur peuvent y puiser.
- **F30.** Au rythme normal, la boucle étale les crédits restants d'un compte, réserve déduite, sur le temps restant avant la fin de la fenêtre de quota. Par exemple, avec 6 crédits utilisables et 6 minutes restantes, l'écart passe à 1 minute. Il ne descend jamais sous le rythme normal de F1, et un supplément log-normal s'y ajoute.
- **F31.** Le quota est appris des réponses de X. Il n'est pas gardé d'un lancement à l'autre.
- **F32.** Un 429 ne s'affiche pas : la boucle attend la fin de la fenêtre de quota.

### Choix du compte

- **F33.** Les requêtes de la boucle sont réparties entre tous les comptes enregistrés : la boucle prend le compte qui peut envoyer le plus tôt, puis celui qui a le plus de crédits, puis au hasard.
- **F34.** Un compte ajouté entre dans la rotation tout de suite. Un compte supprimé en sort.

### Sans compte

- **F35.** À l'ouverture de l'app ou au retour dans l'app, une seule recherche est tentée en invité, par le régulateur. Si elle échoue, la carte « Ajoutez un compte » s'affiche. La boucle démarre dès qu'un compte est ajouté.

## Affichage d'un fil

### Ouverture et pull-to-refresh

- **F36.** Ouvrir un fil affiche tout de suite la liste construite depuis le cache, même ancien, sans requête.
- **F37.** Le fil s'ouvre en haut, ou à la position enregistrée si l'option « Garder la position dans le fil » est active. Si le post enregistré n'est plus dans la liste construite (sorti du cache, F18, ou plus ancien que la frontière, F49), le fil s'ouvre en haut.
- **F38.** Tirer pour actualiser reconstruit la liste et affiche le post le plus récent en haut de l'écran. Aucune requête ne part.
- **F39.** Le bouton d'actualisation de la barre fait la même chose que le pull-to-refresh.
- **F40.** Quitter un onglet puis y revenir garde la liste et la position telles quelles, comme aujourd'hui. Seule la pastille a pu changer.

### Modification d'un groupe

- **F41.** Quand les paquets d'un fil changent (abonnements d'un groupe, abonnement ou désabonnement pour le fil « Abonnements », filtres réponses et reposts, suppression d'un groupe) :
  - la liste affichée ne change pas, même si elle montre encore des posts d'un abonnement retiré ;
  - le cache des paquets qui ne font plus partie d'aucun fil est supprimé tout de suite, et la boucle ne les rafraîchit plus ;
  - les nouveaux paquets passent en rattrapage (F23) ;
  - le prochain pull-to-refresh ou toucher de la pastille reconstruit la liste avec les paquets actuels. Les posts d'un paquet qui n'a pas encore répondu y manquent jusqu'à sa réponse, puis la pastille les annonce.
  - Comportement connu et accepté : les paquets sont recalculés à partir de la liste des abonnements, rangés du plus ancien au plus récent. Retirer un abonnement décale tous les paquets qui suivent le sien, qui deviennent de nouveaux paquets. Une partie du fil manque alors le temps que la boucle les recharge. Un nouvel abonnement ne change que le dernier paquet.
- **F42.** Changer les filtres crée de nouveaux paquets pour tout le groupe. Tant qu'aucun n'a répondu, une reconstruction donne une liste vide, qui se remplit selon F43. Le chargement complet est plus lent qu'aujourd'hui, puisque les paquets partent un par un.

### Liste vide

- **F43.** Tant que la liste affichée est vide (nouvelle installation, nouveau groupe, filtres changés), elle se reconstruit toute seule dès que le cache de ses paquets reçoit des posts. Elle affiche entre-temps l'indicateur de chargement si un paquet du fil n'a jamais été chargé et que la boucle peut encore le charger. Si la boucle ne le peut plus (compte déconnecté, tous les comptes écartés), elle affiche à la place les cartes d'erreur (F55). Sinon, le message habituel indiquant qu'il n'y a aucun post. Dès qu'elle contient des posts, elle ne change plus toute seule.

### Pastille

- **F44.** La pastille compte les posts qu'une première page (de la boucle, ou de « Réessayer ») a ajoutés au cache des paquets du fil depuis la dernière reconstruction de la liste, et qui ne sont pas dans la liste affichée, chacun une seule fois. Les pages chargées en descendant, dans ce fil ou dans un autre qui partage un paquet, ne comptent jamais.
- **F45.** Elle n'est pas affichée du tout quand ce nombre vaut 0.
- **F46.** Elle donne ce nombre, puis « 20+ » au-delà de 20. Elle reste affichée, où que l'utilisateur soit dans le fil, jusqu'à la prochaine reconstruction de la liste.
- **F47.** La toucher reconstruit la liste, puis :
  - si au plus 30 posts environ se trouvent au-dessus du post en haut de l'écran dans la liste reconstruite, ce post reste exactement à sa place à l'écran, et le fil remonte en animation jusqu'au post le plus récent ;
  - sinon (plus de 30 posts, ou ce post n'est plus dans la liste reconstruite), ou si l'option « Désactiver les animations » est active, le fil s'affiche directement en haut, sans animation.
- **F48.** L'appui sur l'onglet déjà sélectionné et la flèche vers le haut de la barre du fil font la même chose que la pastille quand elle est affichée. Sinon, ils ramènent en haut du fil :
  - en animation sur toute la distance ;
  - directement, si la liste a été ouverte sur la position gardée et n'est jamais repassée en haut, ou si l'option « Désactiver les animations » est active (l'appui sur l'onglet l'ignore aujourd'hui).
  Le défaut actuel (contenu qui change d'un coup avant une animation à travers de mauvais posts) disparaît.

### Bas du fil (pages suivantes)

- **F49.** Le fil n'affiche jamais un post plus ancien que la frontière la plus récente parmi les paquets qui ont encore des pages (la frontière d'un paquet est son post le plus ancien chargé). Les paquets jamais chargés n'entrent pas dans ce calcul : pendant les premières minutes d'un nouveau fil, les pages suivantes se chargent normalement, et l'ordre chronologique reste approximatif tant que tous ses paquets n'ont pas répondu une fois.
- **F50.** En bas du fil, une seule requête part : la page suivante du paquet qui fixe cette frontière. Un paquet arrivé au bout ne bloque plus personne.
- **F51.** Si la page suivante est déjà dans le cache, elle s'affiche sans requête.
- **F52.** Les rafraîchissements de la boucle ne changent pas les pages suivantes de la liste affichée : elle garde ses propres curseurs jusqu'à la reconstruction suivante.
- **F53.** Une page suivante qui arrive après une reconstruction de la liste lancée pendant son chargement va dans le cache, sans être ajoutée à la nouvelle liste.
- **F54.** La carte d'erreur actuelle en bas du fil, avec « Réessayer », est conservée.

## Erreurs

### Cartes

- **F55.** Une carte apparaît en haut du fil dès le premier échec d'une requête de la boucle. Elle est placée au-dessus des posts sans les décaler : l'utilisateur la voit en remontant tout en haut. Quand la liste est vide, les cartes s'affichent à la place de la liste (F43). Deux sortes de cartes :
  - **erreur du compte** (absence de réseau, délai dépassé, 401, 403, erreur serveur) : la carte nomme le compte, montre l'erreur avec les cartes habituelles et l'heure de la dernière mise à jour réussie ;
  - **erreur d'un paquet** (par exemple une liste ou une communauté supprimée) : la carte nomme l'abonnement en cause et reste jusqu'à ce que ce paquet réussisse.
  Ce que X renvoie pour une communauté supprimée, une liste supprimée et une liste devenue privée doit être capturé avec le recorder avant la PR des cartes, et chaque réponse classée dans l'une des deux sortes.
- **F56.** Si tous les comptes en erreur ont la même erreur, une seule carte est affichée, sans nom de compte. Dès que leurs erreurs diffèrent, chaque compte a sa carte.
- **F57.** La carte d'un compte (erreur du compte) disparaît toute seule dès qu'une requête de ce compte réussit, de la boucle ou de l'utilisateur, avec le type de requête qui avait échoué.
- **F58.** Son bouton « Réessayer » renvoie la requête qui a échoué, comme requête de l'utilisateur, par le régulateur. Il est inactif tant que cette requête est en cours.
- **F59.** Le pull-to-refresh n'envoie aucune requête, même quand une carte est affichée.

### Comptes écartés de la boucle

- **F60.** Un 401 (session refusée) écarte le compte de la boucle pour tous les types de requêtes. La carte « 𝕏 a déconnecté @compte » propose « Se reconnecter ».
- **F61.** Un 403 écarte le compte de la boucle pour ce type de requête seulement.
- **F62.** Un compte écarté revient dans la boucle à la reconnexion, au prochain lancement de l'app, ou après une requête de l'utilisateur du même type qui réussit avec ce compte. Après un relancement, un compte refusé par un 401 reprend une requête, reprend son 401, et la carte réapparaît.
- **F63.** L'exclusion ne concerne que la boucle. Les requêtes de l'utilisateur prennent d'abord un compte qui n'est pas écarté pour leur type, et ne prennent un compte écarté que s'il n'y en a pas d'autre (petite PR à part).
- **F64.** Si tous les comptes sont écartés pour un type de requête, la boucle ne fait plus de requêtes de ce type, et la carte reste affichée.
- **F65.** Les autres erreurs (404, erreur serveur, réponse qui liste une erreur, réseau coupé) ne changent rien au rythme de la boucle ni à la rotation des comptes.

## Fonctionnalités existantes

- **F66.** L'onglet « Pour vous » est hors de la boucle et ne change pas.
- **F67.** Les notes de version s'affichent et se masquent comme aujourd'hui, y compris par le pull-to-refresh.
- **F68.** L'avertissement « posts sans rapport » est calculé sur ce que la boucle récupère. Il s'affiche avec les posts concernés. L'option qui le désactive est toujours respectée.
- **F69.** Les noms et avatars des abonnements sont toujours mis à jour à partir des réponses de X.

## Fin de la limite temporaire

- **F70.** Les fils chargent de nouveau tous leurs paquets.
- **F71.** Le bandeau « Fil limité pour protéger votre compte », le bouton « Charger tout le fil » et la confirmation « J'accepte le risque » disparaissent.
- **F72.** La carte « Tout le fil n'a pas pu être chargé » (abonnements chargés sur le total) disparaît.

## Hors périmètre, pour plus tard

- **Paquets stables** : fixer les coupures des paquets sur certains comptes, pour qu'un désabonnement ne change que le paquet concerné (environ 25 % de paquets en plus).
- **Intervalle adaptatif** : rafraîchir moins souvent les paquets qui ne publient rien.
- **Pull-to-refresh qui garde la position**, pour les lecteurs qui lisent de bas en haut.
- **Rafraîchissement quand l'app est fermée** (tâche Android au mieux toutes les 15 minutes), par exemple pour des notifications sur quelques comptes choisis.
- **Carte d'un Space** : son cadre de chargement n'a pas la même hauteur que la carte finale. Défaut existant, corrigé à part.
- **404 à la réouverture de l'app** : piste des clés `x-client-transaction-id` périmées après une longue pause, à étudier à part.
