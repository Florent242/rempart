# Rempart

Application **Flutter (iOS, Android, Linux et web/PWA)** du jeu de stratégie
Rempart (ex-nom de code Blocade) : course au centre, pose de murs, pions et
grilles carrée & hexagonale. Multijoueur en ligne via **Supabase**
(Realtime + Postgres), bots, tournois et Battle Royale.

## Fonctionnalités

### Modes de jeu
| Mode | Joueurs | Figure | Objectif |
|------|---------|--------|----------|
| **Classique** | 2–5 | 2–3 : carré 9×9 · 4–5 : carré 11×11 | À 2 : bord opposé ; à 3–5 : départ commun en bas, ligne du haut à atteindre ; 10 murs |
| **Bullseye** | 2–6 | 2 : carré 9×9 (coins opposés) · 3 : hexagone R6 · 4 : carré 9×9 (4 coins) · 5 : pentagone compact (distance 8) · 6 : hexagone R6 | Course au centre doré (6 à 8 pas selon la figure) |
| **Bascule / Phare** | 2–6 | selon le nombre de joueurs | Activer sa balise ; quand toutes les balises sont actives (manche ≥ 2), la destination bascule **une seule fois** vers le point libre le plus éloigné et le plus équidistant de tous, atteignable par chacun |
| **Arène Battle Royale** | 2–6 | 2/4 : carré 13×13 · 3/5/6 : hexagone R6 | Ramasser **2 Couronnes dorées** parmi les 3 placées loin des départs ; la zone sûre se referme toutes les 30 s avec zoom sur la zone et élimine les pions dehors ; les Couronnes emportées sont relancées dans la zone ; dernier survivant gagnant |
| **Parcours** | 2–6 | 9 cartes biscornues : Bouteille, Croissant, Serpent, Clef, Botte, Avion, Poisson, Banane, Escargot | Départ commun sur la ligne du bas, ligne d'arrivée en haut ; premier arrivé gagnant |

### Règles
- **Murs** : sur grille carrée, un mur couvre **2 cases** le long d'une ligne de la grille (comme un mur de Quoridor) ; sur grille hexagonale, il bloque un côté. Deux murs ne peuvent ni se chevaucher ni se croiser.
- **Murs colorés par joueur** : sur grille carrée, on choisit d'abord le mur **horizontal (—)** ou **vertical (|)** dans la barre d'actions, puis on le glisse sur la grille (depuis le bouton ou directement sur le plateau) ; un aperçu fantôme se cale sur le créneau valide de la bonne orientation le plus proche et le relâchement pose le mur. Pendant le glisser-déposer, l'aperçu du mur flotte **au-dessus du doigt** et reste peint devant les pions. Sur hexagone, on choisit Mur puis on glisse sur un côté. Chaque mur porte la couleur de son joueur. Le toucher simple reste disponible.
- **Cadre de grille (plateau entier visible)** : en jeu, la grille est contenue **entièrement dans son cadre** (toutes ses dimensions visibles d'un coup, sans zoom global ni découpe des cases), pour toutes les cartes et tous les modes (Classique, Bullseye, Bascule, Arène, Parcours, carrée ou hexagonale). Seule l'Arène zoome sur la zone sûre lorsqu'elle se referme ; un glissement du doigt sur le plateau (hors outil mur) déplace alors la vue pour atteindre les bords. Les touches tiennent compte du déplacement et la zone de toucher est élargie autour des cases.
- **Interface de jeu épurée** : plus de bandeau d'annonce (« La partie commence ») ni de compteur `TOUR n` ; les chronos (tour et réflexion) sont placés **en bas à gauche, juste avant le groupe des murs** ; les cartes des joueurs sont compactes (bandeau en portrait, colonne étroite en paysage).
- **Pose des murs au fantôme** : en glissant un mur depuis la barre d'actions, le mur fantôme est affiché **au-dessus du doigt** (décalé de 58 px) et c'est **à cet endroit** qu'il est posé, pas sous le doigt qui masquerait la cible ; le dépôt utilise l'emplacement en surbrillance.
- **Non-blocage total** : impossible de poser un mur si cela empêche un joueur actif d'atteindre son objectif.
- **Chronos** : chaque joueur dispose de **1 min 10 s** par tour (sans jouer = forfait) et de **3 min de réflexion cumulées** par joueur (épuisées = forfait). Les deux règles s'appliquent ; le décompte du tour et la réserve de réflexion s'affichent en bas à gauche, juste avant le groupe des murs.
- **Sauts** : saut par-dessus un pion adjacent si la case d'arrivée est libre.
- **Bots** : difficiles dès le niveau Facile, plus forts aux niveaux Moyen et Difficile ; ils abandonnent s'ils n'ont plus de solution. **Rythme humain** : chaque bot réfléchit un temps irrégulier (coups rapides, petites prises de temps, hésitations marquées et parfois une longue pause avant de trancher), au lieu de jouer à intervalle fixe. À plus de trois joueurs, un bot bloque en priorité toute victoire adverse imminente tout en priorisant sa propre victoire immédiate ; en Arène, il court aux Couronnes et neutralise les adversaires à une Couronne de la victoire.
- **Revanches** : après chaque partie, bouton « Revanche » et compteur de victoires du duel (en local et en ligne).
- **Resigner en cours de partie** : bouton **Resigner** placé sous la barre des murs ; après confirmation, le joueur déclare forfait et la victoire est attribuée aux autres joueurs encore actifs (l’adversaire en duel). En ligne, l’hôte clôt la partie et diffuse le résultat ; en local et dans l’Arène du Vendredi, la partie se termine immédiatement. Le mode spectateur ne propose pas ce bouton.
- Budgets de murs : Classique 10 · Bullseye/Bascule `max(3, 20 ÷ n)` · Arène `max(3, 24 ÷ n)` · Parcours `max(5, 18 ÷ n)`.

### Modes de partie
- **Local** : passé-plat ou contre des bots (3 difficultés).
- **En ligne** (Supabase) :
  - **Salon privé** avec code à 6 caractères.
  - **Matchmaking rapide** par mode, nombre de joueurs et carte du Parcours (file d'attente SQL, migration `0006_run_matchmaking.sql`). Si aucun participant n'est trouvé au bout de quelques secondes, la partie est complétée automatiquement par des adversaires exigeants de niveau variable aux pseudos élégants, sans chiffres ni préfixe « Bot » (ex. `Camille Laurent`, `Lucas Moreau`, `Inès Bernard`), sans aucun message ni libellé qui les distingue ; cette complétion silencieuse vaut pour tous les modes.
  - **Menus par mode** : chaque mode local ou en ligne possède son écran dédié avec ses options (nombre de joueurs, carte du Parcours, difficulté ou sièges des bots en local). **Aperçu réel du plateau** : chaque carte de mode (hubs local et en ligne, hub Battle Royale, Arène du Vendredi) et chaque écran de réglage affiche une miniature du plateau réel (cases, objectifs, balises, couronnes, pions et murs colorés) qui se met à jour avec le nombre de joueurs et la carte du Parcours choisie.
  - **Classements** : **points** par mode (Classique, Bullseye, Bascule, Arène, Parcours), accessibles depuis l'accueil et le hub en ligne (même hors-ligne pour les parties locales). Une victoire rapporte `round(30 × facteur du mode × facteur du nombre de joueurs)` points — soit **+27** en Classique à 2 jusqu'à **+109** en Arène à 6 (ex. Bascule à 4 : +59, Parcours à 4 : +65) — et une défaite 20 % de ce total ; le gain est affiché sur l'écran de fin de partie en ligne. Chaque partie en ligne terminée est enregistrée par l'hôte de façon idempotente par salle et numéro de match (`record_room_result`, table `mode_rankings`, migrations `0005_rankings.sql`, `0007_rankings_bots.sql` et `0009_rankings_points.sql`) ; les revanches et les parties complétées automatiquement comptent aussi, **bots inclus** (identité déterministe dérivée du pseudo : un bot peut être premier du top Classique). **Les parties locales contre des bots** (et le passé-plat) alimentent également le classement local par mode (stockage `SharedPreferences`, visible hors-ligne) et sont synchronisées vers Supabase via `record_local_result` (migration `0010_local_rankings.sql`) : les bots rencontrés cumulent leurs points avec ceux des parties en ligne sous la même identité, et les résultats joués hors-ligne sont rejoués à la prochaine ouverture du classement connecté (idempotence par `client_id`).
  - **Arène en ligne** : la zone se referme toutes les 30 s avec compte à rebours, zoom automatique sur la zone sûre et annonce des éliminations.
  - **L'Arène du Vendredi** : chaque **vendredi de 20h30 à 23h30 heure de Paris**, compte à rebours dans le hub (calcul heure d'été/hiver Europe/Paris). En dehors de ce créneau, **Assister** et **Participer** sont désactivés (aucun événement en cours). Pendant le direct, **Assister** est gratuit (spectateur en lecture seule) ; **Participer** consomme un **Ticket du Vendredi** (2 tickets gratuits par semaine et par compte, migrations `0008_friday_arena.sql` et `0011_friday_two_tickets.sql`) pour 3 manches qualificatives puis la Grande Finale, avec badge de **Champion du Vendredi** et palmarès.
  - **Tournoi à élimination** (2, 4 ou 8 joueurs) : bracket généré automatiquement, salles de match à la demande, vainqueurs reportés par l'hôte.
- **Tournoi local** contre bots (4 joueurs).
- L'hôte est **autoritaire** : il valide les coups, diffuse l'état complet (`state`) par Realtime Broadcast, persiste `rooms.state` et la version.
- **Reprise de partie** : l'accueil liste automatiquement les salons en attente et les parties en cours (moins de 6 h) du joueur connecté. Après un kill de l'app, un appui sur la carte « Reprendre » recharge l'état sauvegardé et se reconnecte au canal Realtime (l'hôte rediffuse l'état, les autres le redemandent). Au retour au premier plan, l'état est resynchronisé.
- **Chat de salle** : messages éphémères diffusés par Realtime Broadcast dans le salon d'attente et pendant la partie (bouton forum avec compteur non lus). Pendant la partie, chaque nouveau message reçu s'affiche **en bas de l'écran pendant 3 s** dans un bandeau non bloquant (`IgnorePointer`) qui ne décale ni ne masque la grille.
- **Premier lancement, onboarding & authentification** : au tout premier démarrage, un onboarding en 3 planches illustrées (trace ton chemin / dresse tes murs / joue à plusieurs) présente les règles clés, avec ses **3 icônes d'étape côte à côte** et cliquables en haut de l'écran ; il n'est vu qu'une fois par appareil (`SharedPreferences`) et peut être passé. Vient ensuite l'écran d'authentification complet **Rempart** : onglets **Se connecter / Créer un compte**, champs pseudo, e-mail, mot de passe et confirmation (validation, afficher/masquer), **Mot de passe oublié ?**, **Continuer avec Google**, **Continuer avec Apple** (bouton désactivé pour le moment), **Continuer en invité** (session anonyme Supabase si configuré, sinon invité local) et **Jouer hors-ligne sans connexion**. Hors-ligne (Supabase non configuré), l'écran reste utilisable : les fournisseurs sont désactivés avec un avis clair et l'invité local donne accès à tout le mode hors-ligne.
- **Compte** : écran « Mon compte » (toucher le pseudo en haut de l'accueil) pour modifier son pseudo, voir son code ami et son fournisseur (E-MAIL / GOOGLE / APPLE / INVITÉ), changer son mot de passe et se déconnecter (retour à l'écran d'authentification). Un invité connecté peut ouvrir le même écran d'auth (sans le bouton invité) pour rattacher un compte e-mail ou Google (Apple est désactivée pour le moment) — l'identifiant change alors et les parties en cours de l'invité ne sont plus listées dans « Reprendre ».
- **Amis** : code ami personnel à 6 caractères, demande par code, acceptation/refus, retrait (table `friendships` + RPC, migration `0002_friends.sql`). **Lien de partage direct** : `https://…/rempart/?ami=CODE` (copie du lien ou d'un message prêt à envoyer depuis l'écran Amis) ; à l'ouverture, le code est détecté et pré-rempli pour ajouter directement l'ami. Indicateur **En ligne / Hors ligne** via Supabase Realtime Presence, et **invitation directe à un salon** : depuis un salon ouvert l'hôte invite un ami (bouton « Inviter un ami »), ou depuis l'écran Amis l'icône d'invitation sur un ami ; l'ami reçoit une carte d'invitation sur l'accueil pour accepter/refuser (table `room_invites`, RPC, migration `0003_room_invites.sql`). **Après chaque partie en ligne**, l'overlay de fin permet d'envoyer directement des invitations d'ami aux adversaires rencontrés (bouton « Inviter » par joueur, sans lien à copier).
- **Sortie de partie en ligne** : quitter une partie en cours demande confirmation (« Quitter la partie ? ») et déclare un abandon propre : l'hôte termine la partie et sacre les survivants, l'invité signale son forfait en Realtime et la RPC `abandon_room` (migration `0004_abandon.sql`) clôt la salle côté serveur si l'hôte est absent — plus de salle bloquée en `playing`.
- **Identité visuelle** : icône applicative, logo d'accueil et écran de démarrage Rempart (Android + iOS) générés dans `assets/branding/` et déclinés dans les mipmaps/AppIcon/LaunchImage. Interface « papier & encre » (fonts Gelasio + Inter embarquées, palette ivoire/encre/terre cuite/laiton).
- **Version web (PWA)** : même code et même thème dans le navigateur, installable depuis `manifest.json` (icônes 192/512 + maskables, splash papier, `lang="fr"`), écran d'auth adapté (redirections OAuth vers l'origine du site, détection du retour Supabase au chargement) et persistance locale via `SharedPreferences`. **Chargement accéléré** : `runApp` immédiat puis initialisation Supabase/profil en arrière-plan, onboarding et session lus en parallèle, préchargement du logo Rempart, de `main.dart.js` et de CanvasKit local (même origine, en parallèle du JS, sans CDN) + `preconnect` Supabase dans `web/index.html` ; rendu du plateau allégé (plus d'animation de pulsation 60 fps, ombres sans flou de masque, `RepaintBoundary`). Le splash affiche le logo Rempart et « by Utopia Software Entertainment » **en bas de l'écran**, sans logo Utopia. À l'ouverture, une bannière propose explicitement d'installer Rempart sur l'écran d'accueil (`beforeinstallprompt` sur Chrome/Android/desktop, instructions Partager → « Sur l'écran d'accueil » sur iOS, masquée si l'app est déjà lancée en mode standalone ou reportée après refus). Build reproductible avec `./tool/build_web.sh` (`--no-web-resources-cdn --pwa-strategy=none`, sans service worker stub, élagage des wasm skwasm/wimp et symboles inutilisés). **Invité local et bouton Retour** : le mode « Jouer hors-ligne sans connexion » est mémorisé (`SharedPreferences`) ; un rechargement ou une réouverture de la PWA ne ramène plus à l'écran de connexion, et le bouton Retour du navigateur / système fait un retour arrière normal dans l'application (jeu → réglages → hub → accueil).
- **Finitions** : mise en page tablette (contenus centrés en largeur limitée, écran de jeu en deux colonnes en paysage), transitions d'écran fondu/glissement respectant « réduire les animations », libellés d'accessibilité et infobulles sur les actions, texte agrandi plafonné à 1,3×, interface localisée en français (`flutter_localizations`, Material/Cupertino en `fr`).

## Architecture

```
lib/
├── engine/                 Moteur de règles en Dart pur (testable, sans Flutter)
│   ├── models.dart         BoardKind, GameMode, Cell, Edge, murs, joueurs, actions, JSON
│   ├── geometry.dart       BoardGeometry (carré + hex axial), BoardFactory, RunMaps (9 parcours)
│   ├── game.dart           BlocadeGame : coups, non-blocage, bascule, arène, revanches
│   └── bot.dart            BotEngine.chooseMove (heuristique 3 niveaux)
├── controllers/
│   └── game_controller.dart  LocalGameController (bots) + OnlineGameController (Realtime)
├── services/
│   ├── session.dart        Init Supabase conditionnelle, auth e-mail / Google / invité (Apple désactivée), OAuth, reset mot de passe, profil
│   ├── onboarding_store.dart  Mémorise l'onboarding vu (SharedPreferences)
│   ├── presence.dart       Canal Realtime Presence global (amis en ligne)
│   ├── room_service.dart   RPC salles/matchmaking/tournois/amis/invitations/classements + requêtes
│   └── local_rankings.dart Classements locaux (bots inclus) + file de synchronisation
├── core/                   app_config.dart (--dart-define), bot_names.dart (pseudos des bots), ranking_points.dart (barème +27 à +109), chat.dart, page_transitions.dart, theme.dart, share_link.dart (lien ami ?ami=CODE), friday_arena.dart (calendrier vendredi 20h30 Paris)
├── widgets/
│   ├── board_layout.dart   Coordonnées plateau → pixels, hit-testing cases/arêtes
│   ├── board_painter.dart  CustomPainter : cases, cible, balises, zone, murs, pions, aides
│   ├── board_preview.dart  Aperçu miniature réel du plateau par mode (cartes et réglages)
│   ├── chat_sheet.dart     Panneau de chat Realtime (salon + partie)
│   ├── password_reset_dialog.dart  Définition d'un nouveau mot de passe
│   └── common.dart         Composants UI (fond, cartes, boutons, pills, MaxWidthScroll)
├── screens/
│   ├── onboarding_screen.dart  Onboarding 3 étapes (illustrations peintes + icônes côte à côte)
│   ├── auth_screen.dart    Écran d'auth complet (e-mail, Google, Apple désactivée, invité, mot de passe oublié)
│   ├── home_screen.dart    Accueil
│   ├── setup_screen.dart   Hub local + écrans dédiés par mode
│   ├── game_screen.dart    Écran de jeu (local + en ligne)
│   ├── leaderboard_screen.dart Classements par mode (en ligne + locaux, bots inclus)
│   ├── online_screen.dart  Hub en ligne, écrans par mode, salon, matchmaking, salle d'attente
│   ├── royale_screen.dart  Hub Battle Royale, tournoi local, tournoi en ligne
│   ├── rules_screen.dart   Règles & figures
│   ├── account_screen.dart Pseudo, code ami, fournisseur, changement de mot de passe, déconnexion
│   ├── friends_screen.dart Code ami, lien de partage, demandes, liste d'amis
│   └── friday_arena_screen.dart Hub de L'Arène du Vendredi (compte à rebours, ticket, Assister, Participer, palmarès)
└── main.dart

web/                                PWA : index.html, manifest, icônes, splash
tool/build_web.sh                   Build web avec la configuration Supabase Rempart
assets/branding/                    Icône 1024 px + logo transparent (accueil)
assets/fonts/                       Polices embarquées Gelasio (titres) + Inter (texte), OFL 1.1
android/app/src/main/res/…          Mipmaps, splash (fond papier #F3EEE3 + logo)
ios/Runner/Assets.xcassets/…        AppIcon et LaunchImage Rempart
supabase/migrations/0001_init.sql   Schéma, RPC, RLS, Realtime
supabase/migrations/0002_friends.sql Code ami + amitiés + RPC + Realtime
supabase/migrations/0003_room_invites.sql Invitations de salon entre amis + RPC + Realtime
supabase/migrations/0004_abandon.sql RPC abandon_room (sortie propre de salon/partie)
supabase/migrations/0005_rankings.sql Classements en ligne (mode_rankings, ranked_matches, RPC record_room_result)
supabase/migrations/0006_run_matchmaking.sql Matchmaking du Parcours (p_run_shape, file par carte)
supabase/migrations/0007_rankings_bots.sql Classements bots inclus (identité déterministe, FK levée)
supabase/migrations/0008_friday_arena.sql Arène du Vendredi (tickets hebdo, entrées, champions, RPC)
supabase/migrations/0009_rankings_points.sql Points de classement (+27 à +109 par victoire, conversion des lignes existantes)
supabase/migrations/0010_local_rankings.sql Classements locaux contre bots (RPC record_local_result, idempotence client_id)
supabase/migrations/0011_friday_two_tickets.sql Arène du Vendredi : 2 tickets gratuits par semaine (claim_friday_ticket)
test/engine_test.dart               Tests moteur (plateaux, règles, arène, revanches, bots)
test/bot_timing_test.dart          Rythme humain des bots : délais irréguliers, hésitations, niveaux
test/widget_test.dart               Tests widgets + contrôleur local
test/board_render_test.dart         Rendu de tous les modes + BoardPainter
test/board_scale_test.dart         Plateau entier dans son cadre, déplacement (Arène), toucher et pose au fantôme
test/game_ui_test.dart             Interface de jeu : sans bandeau/TOUR, chrono avant les murs, cartes compactes
test/social_chat_test.dart          Chat, erreurs amis, écrans compte/amis
test/finish_test.dart               Abandon, reset mot de passe, confirmation de sortie
test/auth_onboarding_test.dart      Onboarding, écran d'auth (onglets, validations, invité, fournisseurs), OAuth hors-ligne
test/chrono_test.dart               Chronos 1 min 10 s / 3 min, forfaits, JSON
test/friday_arena_test.dart         Calendrier vendredi 20h30 Paris, lien ami, 2 tickets, direct et hub
test/game_features_test.dart        Toast chat 3 s non bloquant, ajout d'amis après partie
test/wall_drag_test.dart            Glisser-déposer des murs et aperçu au-dessus du doigt
test/resign_test.dart               Bouton Resigner, forfait et victoire adverse (local, plusieurs joueurs, spectateur)
test/ranking_points_test.dart       Pseudos élégants des bots, barème de points et gain affiché en fin de partie
```

## Lancer l'application

### Mode hors-ligne (sans Supabase)
```bash
flutter pub get
flutter run
```
Tous les modes locaux (bots, passé-plat, arène, parcours, tournoi local) fonctionnent sans
backend : l'écran d'authentification propose « Continuer en invité » (ou
« Jouer hors-ligne sans connexion ») et l'onboarding s'affiche au premier lancement.

### Avec Supabase (multijoueur en ligne)
1. Crée un projet sur [supabase.com](https://supabase.com).
2. Dans **SQL Editor**, exécute dans l'ordre `supabase/migrations/0001_init.sql`,
   `0002_friends.sql`, `0003_room_invites.sql`, `0004_abandon.sql`,
   `0005_rankings.sql`, `0006_run_matchmaking.sql`, `0007_rankings_bots.sql`,
   `0008_friday_arena.sql`, `0009_rankings_points.sql`,
   `0010_local_rankings.sql` puis `0011_friday_two_tickets.sql`
   (ou `supabase db push` si tu utilises la CLI).
   > Si tu avais déjà appliqué les migrations précédentes, exécute uniquement les
   > fichiers manquants dans l'ordre.
3. Dans **Authentication > Sign In / Providers**, active **Anonymous sign-ins**.
4. Pour les comptes e-mail : **Authentication > Providers > Email** est actif par
   défaut. Si la confirmation d'e-mail est activée, l'utilisateur reçoit un lien
   avant de pouvoir se connecter (l'app affiche le message correspondant).
5. Pour **Google** (actuellement désactivé, en attente des identifiants) :
   dans **Authentication > Providers > Google**, active le fournisseur et
   renseigne un Client ID / Client Secret OAuth créés dans la console Google
   Cloud (écran de consentement + identifiants). Ajoute l'URL de callback
   Supabase (`https://<projet>.supabase.co/auth/v1/callback`) comme
   « Authorized redirect URI » côté Google.
6. Pour **Apple** (désactivée dans l'application pour le moment) : le bouton
   « Continuer avec Apple » reste inactif et `signInWithOAuth`
   refuse Apple (`AppConfig.appleSignInEnabled = false`). Pour l'activer plus
   tard, renseigne le Service ID, l'ID de l'équipe et la clé privée (`.p8`)
   dans le portail Apple Developer, active le fournisseur dans
   **Authentication > Providers > Apple** avec l'URL de callback Supabase
   comme Return URL, puis repasse le drapeau à `true`. Côté iOS, ajoute aussi
   la capability « Sign in with Apple » si tu passes par un flux natif.
7. Dans **Authentication > URL Configuration**, ajoute les **Redirect URLs** :
   - `rempart://reset-password` pour « Mot de passe oublié ? » (redirection
     modifiable avec `--dart-define=PASSWORD_RESET_REDIRECT=...`) ;
   - `rempart://login-callback` pour le retour OAuth Google / Apple
     (redirection modifiable avec `--dart-define=OAUTH_REDIRECT=...`).
   Le schéma `rempart://` et les hôtes `reset-password` et `login-callback` sont
   déjà déclarés dans `AndroidManifest.xml` et `Info.plist` ; `supabase_flutter`
   écoute les liens entrants (`app_links`) et finalise la session au retour
   dans l'application.
8. Lance l'application :
```bash
flutter run \
  --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=eyJhbGciOi...
```

> La clé `anon`/`publishable` est publique et protégée par les politiques RLS.
> Le schéma SQL a été validé sur un PostgreSQL 16 local (RPC salles,
> matchmaking, tournois 2 et 4 joueurs, report du vainqueur) puis appliqué au
> projet Supabase `rempart` (migrations `0001` à `0004`). Les migrations
> `0005_rankings.sql` (classements), `0006_run_matchmaking.sql` (Parcours),
> `0007_rankings_bots.sql` (bots classés), `0008_friday_arena.sql`
> (Arène du Vendredi), `0009_rankings_points.sql` (points +27 à +109) et
> `0010_local_rankings.sql` (classements locaux bots inclus) et
> `0011_friday_two_tickets.sql` (2 tickets du Vendredi) sont à exécuter
> en plus (sans elles, le jeu continue : le classement local reste visible,
> mais les classements en ligne restent vides/sans bots ou refusent la colonne
> `points`, la file Parcours n'apparie pas encore et l'Arène du Vendredi
> reste en mode local).

### Version web (PWA)

**Version publique : https://florent242.github.io/rempart/** — déployée
automatiquement sur GitHub Pages à chaque push sur `main` par le workflow
`.github/workflows/deploy-pages.yml` (build Flutter web + artifact Pages).

Le projet Supabase **rempart** est déjà configuré pour le web :
`https://uvxxostooucxgmlvcoge.supabase.co` (clé publiable
`sb_publishable_4_o4txNXQjr7G22ETB729A_vun0G8LB`), migrations `0001` à `0004`
appliquées (`0005` à `0011` à appliquer via SQL Editor), **connexions invité anonymes activées**, `site_url` sur
`https://florent242.github.io/rempart/` (production), `http://localhost:8080/`
(développement) et Redirect URLs web + mobiles déclarées.

```bash
# Développement (port fixe pour correspondre aux Redirect URLs)
flutter run -d chrome --web-port=8080 \
  --dart-define=SUPABASE_URL=https://uvxxostooucxgmlvcoge.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=sb_publishable_4_o4txNXQjr7G22ETB729A_vun0G8LB

# Build de production + serveur local
./tool/build_web.sh
python3 -m http.server 8080 --directory build/web
# http://localhost:8080
```

- Le script accepte `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `BASE_HREF` et `OUT`.
- Sur le web, `oauthRedirect` et le lien de réinitialisation utilisent
  automatiquement l'URL de base du site (`Uri.base.resolve('.')`), y compris
  sous un sous-chemin de déploiement ; `OAUTH_REDIRECT` /
  `PASSWORD_RESET_REDIRECT` restent disponibles pour forcer une URL.
- Pour un déploiement (GitHub Pages, Netlify, Vercel, Cloudflare Pages…),
  construis avec `BASE_HREF=/nom-du-site/ ./tool/build_web.sh` si nécessaire,
  puis ajoute l'URL publique **exacte** (origine + chemin, avec et sans `/**`)
  dans **Supabase > Authentication > URL Configuration**. Le build web
  n'embarque plus de service worker Flutter (l'ancien s'auto-désenregistre) ;
  les fichiers sont servis avec le cache HTTP de GitHub Pages et
  `./tool/build_web.sh` élague les artefacts Wasm inutilisés.
- La connexion Apple est désactivée pour le moment (bouton inactif) ; Google
  nécessite encore ses identifiants OAuth décrits ci-dessous. En attendant,
  l'e-mail, le mot de passe et l'invité anonyme fonctionnent.

### Build
```bash
# Android (APK release)
flutter build apk --release \
  --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...

# iOS (nécessite macOS + Xcode)
flutter build ios --release \
  --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
```

## Tests & analyse
```bash
flutter analyze
flutter test
```

## Protocole temps réel

- Topic Realtime par salle : `room:<roomId>`.
- Événements **Broadcast** :
  - `state` `{state}` : état complet sérialisé (`BlocadeGame.toJson()`), diffusé par l'hôte après chaque coup.
  - `move` `{userId, move}` : coup d'un client non-hôte vers l'hôte.
  - `state_request` `{userId}` : demande de resynchronisation (l'hôte répond `state`).
  - `forfeit` `{userId}` : un invité quitte la partie ; l'hôte l'élimine (ou termine la partie s'il ne reste qu'un joueur), puis la RPC `abandon_room` clôt la salle si l'hôte n'a pas répondu.
  - `chat` `{userId, name, text, ts}` : message de chat (diffusé sur `room:<id>` en partie et sur `lobby:<id>` dans le salon).
- **Presence** : canal `presence:blocade-online` (payload `{user_id, online_at}`) pour l'indicateur En ligne / Hors ligne des amis.
- **Postgres Changes** sur `rooms`, `room_players`, `room_invites` et `friendships` pour la salle d'attente, les invitations et les tournois.
- Persistance : `rooms.state` (jsonb), `rooms.status` (`lobby|playing|finished`), `rooms.version`.
- Anti-désynchronisation : les états avec une `version` inférieure sont ignorés ; un non-hôte en attente de validation abandonne au bout de 5 s et redemande l'état ; polling de secours toutes les 2–6 s.

## Limites connues / pistes
- Reprise : si l'hôte quitte une partie en cours via l'UI, elle est clôturée proprement ; s'il disparaît brutalement sans revenir, les autres peuvent quitter (forfait) et la RPC `abandon_room` clôt la salle, mais il n'y a pas encore de migration automatique d'hôte. Une partie jouée sous un compte anonyme n'est pas migrée automatiquement vers un compte e-mail créé après coup (l'identifiant change).
- Chat : messages éphémères non persistés (pas d'historique hors ligne) et pas de modération.
- Amis : ajout par code ami ou par **lien de partage direct** (`?ami=CODE`) et envoi d'invitations d'ami aux adversaires rencontrés après une partie en ligne. Les invitations de salon nécessitent la migration `0003_room_invites.sql` ; la présence en ligne dépend du canal Realtime (optionnelle, retombe sur Hors ligne).
- Les connexions e-mail supposent que la confirmation d'e-mail est gérée par Supabase ; le lien « mot de passe oublié » nécessite l'URL de redirection `rempart://reset-password` déclarée dans Supabase.
- Google et Apple passent par le flux OAuth web de Supabase dans le navigateur système : ils nécessitent les fournisseurs activés dans Supabase (+ identifiants Google Cloud / Apple Developer). Apple est désactivée dans l'application pour le moment (`AppConfig.appleSignInEnabled = false`) et Google n'est pas encore configuré sur le projet `rempart` ; l'e-mail, le mot de passe et l'invité anonyme fonctionnent déjà en ligne. Un compte invité n'est pas fusionné automatiquement lors de la création d'un compte définitif.
- Sur le web, l'ancien service worker Flutter s'auto-désenregistre au profit du cache HTTP ; après un redéploiement, un rechargement de l'onglet récupère la nouvelle version. Un déploiement hors `localhost` doit ajouter son origine/chemin exact aux Redirect URLs Supabase.
- Localisation : interface uniquement en français pour l'instant (locale `fr` forcée) ; les textes ne sont pas encore externalisés dans des fichiers ARB.
