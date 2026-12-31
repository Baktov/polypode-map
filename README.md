# Polypode Map

*English version: [README.en.md](README.en.md)*

Petite carte de zone **permanente** (redimensionnable, zoomable, estompable) qui montre où sont
les **personnages de votre équipe Polypode**, même hors du groupe, avec les quêtes, les points
d'intérêt, les points TomTom et les notes HandyNotes. Elle remplace **EnhanceBattlefieldMinimap**
et la librairie Scorpio, sans aucune librairie. Addon compagnon de
[Polypode](https://github.com/Baktov/polypode), séparé : chargé ou non depuis la liste des AddOns
de WoW, par personnage.

**Avec ou sans Polypode.** Avec **Polypode 2.5.0** ou plus récent : personnages de l'équipe sur la
carte, ping partagé, bouton **Map** dans la fenêtre Polypode. **Seule** (sans Polypode) : la carte,
les quêtes, le groupe, TomTom, HandyNotes et les autres addons restent là ; on l'ouvre par `/pmap`
ou par son **bouton de la minicarte** (icône de carte).

> **Langues** : français, anglais, allemand, espagnol, italien et portugais du Brésil, selon la
> langue choisie dans Polypode (option « Langue / Language »). Les traductions ont été faites avec
> l'aide de Claude, l'IA d'Anthropic : les retours de joueurs dont c'est la langue maternelle sont
> les bienvenus ([issue GitHub](https://github.com/Baktov/polypode-map/issues)).

---

## Installation

1. *(Facultatif)* Installer **Polypode** pour voir les personnages de votre équipe sur la carte.
2. Placer le dossier `Polypode_Map` dans `World of Warcraft/_retail_/Interface/AddOns/`
   (et, pour **WoW Forever**, dans `World of Warcraft/_forever_/Interface/AddOns/`, par
   exemple par une jonction `mklink /J`).
3. Cocher « Polypode Map » dans la liste des AddOns **sur chaque personnage** : avec Polypode,
   chacun envoie sa position aux autres.
4. Désactiver **EnhanceBattlefieldMinimap** (et Scorpio s'il ne sert plus à rien d'autre) : les
   deux cartes peuvent cohabiter, mais font double emploi.

---

## Utilisation

Le bouton **Map** (barre de titre de la fenêtre Polypode, clic gauche) ou `/poly map`
(`/poly carte`) affiche ou masque la carte ; `/poly map reset` la remet au centre de l'écran, à sa taille et à son plan par défaut (carte introuvable). Clic droit sur le bouton ou sur l'en-tête de la carte :
options. **Maj + clic gauche** sur le bouton (fenêtre Polypode ou colonne des modules de la barre
flottante) : même effet que `/poly map reset`.

`/pmap` (et `/pmap reset`) fait la même chose, avec ou sans Polypode. **Bouton de la minicarte**
(icône de carte, affiché par défaut quand Polypode n'est pas installé, option « Bouton de la
minicarte ») : clic gauche = afficher / masquer, Maj + clic gauche = recentrer, clic droit =
options, glisser = le déplacer autour de la minicarte. Sur Retail, la carte figure aussi dans le
**compartiment d'addons** (bouton des addons de la minicarte), avec les mêmes clics.

| Geste | Effet |
|---|---|
| Survol | En-tête (nom de la zone, coordonnées du curseur), poignée de taille, carte opaque |
| Glisser l'en-tête | Déplacer la carte |
| Clic gauche sur l'en-tête | Ajuster le cadre aux proportions de la carte affichée (largeur gardée, hauteur recalculée ; sans effet si la carte est figée) |
| Double-clic sur l'en-tête | Revenir à la taille par défaut (300 × 220 ; sans effet si la carte est figée) |
| Poignée bas-droite | Redimensionner la carte |
| Cadenas de l'en-tête | Figer / libérer la carte (ni déplacement ni redimensionnement) |
| Molette | Zoom fluide (×1,2 par cran) vers le point sous le curseur, plus profond que la carte de Blizzard, gardé d'une zone à l'autre |
| Glisser sur la carte | Déplacer la vue |
| Clic sur la carte (hors repère) | **Ping** : signal animé de 5 s, montré aussi sur la carte de vos autres personnages |
| Alt + clic droit | Point **TomTom** à cet endroit (si TomTom est installé) |
| Croix de l'en-tête | Masquer la carte |

**Interface manette** de Blizzard (WoW Forever) : Maj et Alt + clic y sont malaisés. Dans ce mode
seulement, un **clic droit sur la carte** pose le point TomTom (sans Alt), et le **clic droit sur
le bouton Map** ouvre un menu : options de la carte, recentrer la carte. Sans molette, deux
boutons **+** et **−** apparaissent en bas à gauche de la carte au survol : zoom avant / arrière
vers le centre de la vue. À la souris, rien ne change.

Quand la souris n'est pas sur la carte, elle **suit le joueur** : carte de sa zone, centrée sur
lui (option). L'en-tête affiche alors vos propres coordonnées.

### Personnages de l'équipe

Chaque personnage de l'**équipe sélectionnée** dans Polypode (ou de tout le roster, option) a un
repère : point en couleur de classe, **nom** au-dessus, **couronne** pour le leader de l'équipe.
Infobulle : nom complet, leader, origine de la position et son âge, zone.

- Personnage **dans votre groupe** : position en direct (la carte de Blizzard l'aurait aussi).
- Personnage **hors du groupe** : sa position est envoyée par son propre client (Polypode Map
  doit y être installé), toutes les 2 s quand il bouge, toutes les 30 s sinon. Une position
  reçue il y a plus de 75 s est estompée, plus de 5 min retirée.
- En **instance**, WoW ne donne aucune position aux addons : le repère disparaît.

Votre propre position reste la flèche de Blizzard ; les membres du groupe gardent aussi leur
point de Blizzard sous le repère.

### Autres données sur la carte

- Blizzard : exploration, points d'intérêt, maîtres de vol, entrées de donjon et de gouffre,
  vignettes (rares, trésors visibles), événements, champs de bataille, tombe du joueur...
- **Zones inexplorées** (option, WoW Forever) : les parties de la zone que le personnage n'a pas
  encore explorées sont dessinées en bleuté au lieu de rester vides (données reprises de l'addon
  **MapUtils** de D4KiR, sous licence GPL-3.0 ; la grande carte reste gérée par MapUtils).
- **Niveau des zones** (option) : dans l'en-tête, tranche de niveaux après le nom de la zone, en
  couleur selon la difficulté pour le personnage (gris ou vert : facile, orange : à votre niveau,
  rouge : trop haut) ; sur WoW Forever, tranches de MapUtils, sinon celles du jeu.
- **Quêtes** (option) : quêtes en cours et disponibles, objectifs bonus, contenu suivi, point de
  navigation, zone bleue des objectifs de la quête suivie (survolée ou mise en avant aussi) ; **expéditions** (option).
- **TomTom** (option) : les points de TomTom et des autres addons qui passent par la librairie
  HereBeDragons. Quand la grande carte (M) est ouverte, ils y sont ; ils reviennent sur la petite
  carte à sa fermeture.
- **HandyNotes** (option) : notes de ses modules, si l'addon est installé.
- **BtWQuests** (option) : quêtes disponibles de ses chaînes de quêtes et objectifs des quêtes
  suivies (ses propres options d'affichage sur la carte restent valables) ; clic sur un repère :
  point de navigation.
- **MidnightRoutine** (option) : point de navigation de la routine en cours.
- **Naowh Forever** (option, WoW Forever) : chemin du trajet en cours de son module Journeys, en
  pointillés de ses couleurs (marche, vol, bateau, portail...) ; le point de l'étape suivante est
  le point de navigation du jeu, déjà affiché.
- Repères posés par d'autres addons via HereBeDragons (affichés avec les points TomTom) :
  **RXPGuides** (étapes, trésors et vendeurs), **APR**, **WaypointUI**, **HomeDecor**...
- **All The Things** : clic droit sur un groupe de sa liste = points TomTom, donc affichés.
- **RareScanner** n'est pas repris : ses repères sont liés à la grande carte. Les rares visibles en
  jeu apparaissent par les vignettes de Blizzard.

---

## Options

Dans **Options → AddOns → Polypode → Map** (sans Polypode : **Options → AddOns → Polypode Map**),
et dans la petite fenêtre du clic droit (réglages propres à chaque personnage). Sans Polypode, les
options des personnages de l'équipe et du ping n'apparaissent pas.

### Disposition (copier, par défaut)

En tête des options (panneau et petite fenêtre du clic droit), trois lignes, avec ou sans Polypode :

- **Copier une disposition** → **Choisir...** : la disposition par défaut puis vos autres personnages
  (couleur de classe, date de leur dernière modification) ; pour chacun, **Tout**, **Position et
  taille** ou **Options d'affichage**. La position suit la taille de l'écran (en pourcentage) : une
  carte en haut à droite d'une grande fenêtre de jeu reste en haut à droite d'une petite.
- **Disposition par défaut** → **Enregistrer celle-ci** : la disposition de ce personnage devient
  celle par défaut, **appliquée d'office** à un personnage qui ouvre la carte pour la première fois
  (message à l'écran). L'infobulle indique quel personnage l'a enregistrée, et quand. Le menu
  « Choisir... » permet aussi de l'effacer.
- **Annuler la dernière copie** → **Annuler** : revient à la disposition d'avant (pendant la session).

Chaque personnage enregistre sa disposition dans une sauvegarde **commune au compte** WoW, à chaque
changement et à la déconnexion. **Avec Polypode**, les dispositions s'échangent aussi entre vos
clients connectés (et donc entre comptes, utile sur WoW Forever où chaque compte a ses propres
sauvegardes) ; chaque client garde celles qu'il a reçues. En interface manette, le menu du bouton
Map propose aussi « Disposition de la carte... ».

| Option | Défaut | Effet |
|---|---|---|
| Afficher la carte | Oui | Comme le bouton **Map**, `/poly map` et `/pmap` |
| Bouton de la minicarte | Oui sans Polypode, Non avec | Bouton rond (icône de carte) au bord de la minicarte |
| Figer la carte | Non | Ni déplacement ni redimensionnement (comme le cadenas) |
| Suivre le joueur | Oui | Hors survol : carte de votre zone, centrée sur vous |
| Ajuster le cadre à chaque carte | Non | À chaque changement de carte, le cadre prend les proportions de la nouvelle carte (comme le clic gauche sur l'en-tête) ; sans effet si la carte est figée |
| En-tête toujours visible | Non | Nom de la zone et coordonnées affichés en permanence |
| Épaisseur du cadre | 1 px | Cadre autour de la carte, de 0 (aucun) à 10 pixels |
| Couleur du cadre | Noir | Noir, gris, blanc, doré, bleu ou couleur de classe du personnage joué |
| Opacité hors survol | 100 % | Carte estompée quand la souris n'est pas dessus |
| Taille de la fenêtre | 100 % | Échelle de toute la fenêtre |
| Taille des icônes | 70 % | Icônes de Blizzard (quêtes, points d'intérêt...) |
| Taille des personnages | 100 % | Votre flèche, les points du groupe et les repères de Polypode |
| Noms des personnages | Oui | Nom au-dessus de chaque repère |
| Tous les personnages | Non | Tout le roster au lieu de l'équipe sélectionnée |
| Quêtes | Oui | Quêtes, objectifs bonus, contenu suivi, zone bleue des objectifs de la quête suivie |
| Expéditions | Oui | Quêtes mondiales de la zone |
| Points TomTom | Oui | Points TomTom / HereBeDragons ; Alt + clic droit pour en créer |
| HandyNotes | Oui | Notes de HandyNotes |
| BtWQuests | Oui | Quêtes disponibles et objectifs de BtWQuests |
| MidnightRoutine | Oui | Point de navigation de MidnightRoutine |
| Naowh Forever | Oui | Chemin du trajet en cours de Naowh Forever (Journeys) |
| Zones inexplorées | Oui | Parties non explorées des zones en bleuté (WoW Forever seulement) |
| Niveau des zones | Oui | Tranche de niveaux après le nom de la zone, dans l'en-tête |
| Ping au clic | Oui | Clic sur la carte : ping chez vous et vos autres personnages |
| Plan de la fenêtre | 5 - Dialogue | Plan d'affichage, du plus haut (7 - Plein écran dialogue) au plus bas (1 - Arrière-plan) ; « Dialogue » passe devant les barres d'action et la plupart des fenêtres, descendre si la carte cache quelque chose |

---

## Fonctionnement

- La carte est une instance du moteur commun aux cartes de Blizzard (celui de la grande carte et
  de la carte de zone Maj + M) créée par l'addon : mêmes images, mêmes repères de Blizzard, sans
  modifier ni accrocher les cartes de Blizzard (c'est ce qui rendait EnhanceBattlefieldMinimap
  fragile à chaque mise à jour).
- Positions et pings passent par la synchronisation de Polypode (token, comptes autorisés), en
  chuchotement addon entre vos clients ; ils ne sont pas sauvegardés.
- Un personnage supprimé dans Polypode (Maj + clic) : sa position est oubliée.
- Pendant que la carte du monde (ou la carte de vol) est ouverte, la petite carte est figée : elle
  garde sa dernière image, sans suivre le joueur ni réagir à la souris, et reprend à sa fermeture.
  Les deux cartes partagent des données du jeu, et la petite carte gênait la carte du monde en
  combat.

---

## Licence

Polypode Map est un logiciel libre, sous licence **GNU GPL version 3** (fichier
[`LICENSE`](LICENSE)) : vous pouvez le reprendre, le modifier et le redistribuer, à condition de
garder cette licence et de citer l'auteur. Copyright (C) 2026 Baktov.

Les calques des zones inexplorées et les niveaux des zones de WoW Forever (`ZoneData.lua`)
viennent de **MapUtils** de D4KiR (GPL-3.0).

## Langues (Languages)

Polypode Map s'affiche dans la langue choisie dans Polypode (option « Langue / Language », `/poly langue`),
par défaut celle du jeu : français, anglais, allemand, espagnol, italien ou portugais du Brésil
(anglais pour une autre langue). Nécessite Polypode 2.9 pour choisir la langue ; avec un Polypode plus
ancien, le module reste en français. La commande `/poly map` garde son nom. Sans Polypode : langue du
jeu.

*Polypode Map follows the language chosen in Polypode ("Langue / Language" option, `/poly language`), by
default the game's: French, English, German, Spanish, Italian or Brazilian Portuguese (English for any
other language).*

---

## Version

`1.17.18` : correction d'une erreur « action bloquée » (`SetPropagateMouseClicks`) qui pouvait apparaître en combat, quand la carte actualisait ses points d'intérêt.
`1.17.17` : sans Polypode, les textes longs des infobulles reviennent de nouveau à la ligne (depuis la 1.17.16, ils restaient sur une seule ligne).
`1.17.16` : infobulles : plus de mots seuls sur leur ligne, les textes longs étaient coupés deux fois. Déclaré pour Retail 12.1.7.
`1.17.15` : plus d'erreur `SetPassThroughButtons` sur les repères de quête de la carte du monde en combat, au changement de quête suivie, carte du monde fermée : notre carte ne vide ni ne remplit plus les caches communs des cartes de Blizzard (quêtes, expéditions, points d'intérêt).
`1.17.14` : diagnostic `/pmap taint` retiré (relevés enregistrés effacés au chargement).
`1.17.13` : diagnostic `/pmap taint` : bouton du journal de quêtes où la teinte apparaît, piles d'appels gardées à part.
`1.17.12` : correctif de l'interface manette (WoW Forever) : les repères de quête de la petite carte ne teintent plus le journal de quêtes de la carte du monde, ce qui bloquait la manette à l'ouverture et à la fermeture de la carte du monde.
`1.17.11` : diagnostic `/pmap taint` : variables globales teintées relevées, écoute à l'intérieur du journal de quêtes.
`1.17.10` : diagnostic `/pmap taint` : pile d'appels notée quand la carte du monde ou son journal de quêtes reçoit un champ teinté.
`1.17.9` : diagnostic `/pmap taint` étendu à la carte du monde et à son journal de quêtes.

`1.17.8` : diagnostic `/pmap taint` : chronologie (relevé toutes les demi-secondes pendant le suivi, enregistré quand il change).

`1.17.7` : diagnostic `/pmap taint` gardé d'une session à l'autre (relevé au chargement, puis à chaque gel et reprise de la carte) jusqu'à `/pmap taint off`.

`1.17.6` : **interface manette** : suite de la 1.17.5, le survol d'un repère de quête de la petite carte (même la souris qui la quitte quand la carte du monde s'ouvre par-dessus) ne touche plus le journal de quêtes de la carte du monde ; l'infobulle de la quête (titre, type, temps restant, objectifs) reste.

`1.17.5` : **interface manette** : plus de « Polypode_Map a tenté d'appeler la fonction protégée SetPreferredGamepadInteractTarget » à l'ouverture et à la fermeture de la **carte du monde** (les repères de quête retirés de la petite carte faisaient redessiner le journal de quêtes de la carte du monde).

`1.17.4` : commande de diagnostic `/pmap taint` (relevé des champs teintés de l'interface manette et du mode Édition, après chaque gel et reprise de la carte), pour trouver la cause de l'erreur SetPreferredGamepadInteractTarget restante.

`1.17.3` : **interface manette** : plus de « Polypode_Map a tenté d'appeler la fonction protégée SetPreferredGamepadInteractTarget » en **fermant la carte du monde** (effet de bord de la 1.17.1).
`1.17.2` : pendant que la carte du monde est ouverte, la petite carte est **figée** sur sa dernière image au lieu d'être vide ; elle reprend à la fermeture.
`1.17.1` : plus d'erreur « Polypode_Map a tenté d'appeler la fonction protégée SetPassThroughButtons » en ouvrant la **carte du monde en combat** : la petite carte est mise en pause (vide) tant que la carte du monde ou la carte de vol est ouverte.
`1.17.0` : avec Polypode 2.36, les textes de ses fenêtres suivent l'option **Police du thème Polypode** (police du jeu, Alegreya Sans, Arial Narrow ou Fira Sans Light), changée tout de suite. Avec un autre thème, ou une version plus ancienne de Polypode, rien ne change.
`1.16.4` : plus d'erreur Lua « attempt to index field 'ScaleAnimation' » au premier **clic sur la petite carte** (ping), quand son repère est créé.
`1.16.3` : **interface manette** de Blizzard : plus de « Polypode_Map a été bloqué à cause d'une action qui n'est utilisable que par l'IU de Blizzard » (`SetPreferredGamepadInteractTarget`) en ouvrant la fiche de personnage ou une autre fenêtre, même sans toucher à la carte. Le curseur de la manette ne survole plus les repères de la petite carte et ne la fait plus défiler.
`1.16.2` : **Maj + clic** sur le point de navigation du jeu (épingle de la carte) : plus d'erreur « CopyToClipboard() » bloquée ; le lien part dans la discussion, la commande /way n'est plus copiée dans le presse-papiers depuis cette carte (fonction réservée au jeu, utilisable depuis la carte du monde).
`1.16.1` : avec Polypode 2.35, ses menus passent par le menu de Polypode dans l'**interface manette** de Blizzard : plus de « Polypode a été bloqué à cause d'une action qui n'est utilisable que par l'IU de Blizzard » à leur fermeture. À la souris, rien ne change.
`1.16.0` : **zones inexplorées** en bleuté (WoW Forever, données reprises de MapUtils) et **niveau des zones** dans l'en-tête, après le nom de la zone (deux options).
`1.15.1` : un clic sur un repère (quête suivie, point TomTom...) ne lance plus de ping en plus, même quand la carte est très zoomée.
`1.15.0` : quêtes : la **zone bleue des objectifs** de la quête suivie (là où trouver les créatures ou les objets) s'affiche sur la carte, comme sur la grande carte du monde.
`1.14.0` : avec Polypode 2.32, la **fusion de deux fiches** d'un même personnage reprend sa position sur la carte pour la fiche gardée.
`1.13.1` : disposition par défaut : le personnage qui l'a enregistrée et la date sont indiqués dans l'infobulle (ligne « Disposition par défaut » des options et entrée du menu « Copier depuis »).
`1.13.0` : **dispositions partagées** : copier la position, la taille et les options de la carte d'un autre personnage (tout, position et taille, ou options), disposition **par défaut** appliquée d'office aux nouveaux personnages, annulation de la dernière copie ; position en pourcentage de l'écran ; avec Polypode, échange entre clients connectés (et comptes). Nécessite Polypode 2.24 pour les boutons de la petite fenêtre d'options (sinon : panneau d'options).
`1.12.0` : Polypode devient **facultatif** : la carte s'installe seule (quêtes, groupe, TomTom, HandyNotes...), commande `/pmap`, **bouton de la minicarte** avec une icône de carte (par défaut sans Polypode) et entrée dans le compartiment d'addons de Retail. Avec Polypode, rien ne change.
`1.11.0` : interface manette de Blizzard : boutons + et − en bas à gauche de la carte (au survol) pour zoomer sans molette. À la souris, rien ne change.
`1.10.0` : interface manette de Blizzard : clic droit sur la carte = point TomTom, clic droit sur le bouton Map = menu (options, recentrer) ; infobulle du bouton adaptée (Polypode 2.19). À la souris, rien ne change.
`1.9.2` : plus de message « Action bloquée par le jeu : SetPassThroughButtons() » en combat quand des repères de quête apparaissent sur la carte.
`1.9.1` : licence libre **GNU GPL version 3** (fichier `LICENSE`).
`1.9.0` : chemin du trajet en cours de Naowh Forever (Journeys) sur la carte, en option (WoW Forever).
`1.8.1` : redimensionnement par la poignée du coin corrigé (plus d'agrandissement d'un coup hors de l'écran ; coin haut-gauche fixe, taille bornée à l'écran).
`1.8.0` : double-clic sur l'en-tête : retour à la taille par défaut (300 × 220 ; sans effet si la carte est figée ; Polypode 2.12).
`1.7.2` : chemins des fichiers de langue compatibles macOS.
`1.7.1` : italien, « Missioni mondiali » pour les expéditions.
`1.7.0` : Polypode Map en anglais, allemand, espagnol, italien et portugais du Brésil, selon la langue choisie dans Polypode (Karte, Mapa, Mappa...). *Translated into English, German, Spanish, Italian and Brazilian Portuguese.*
`1.6.0` : options « Épaisseur du cadre » (0 à 10 px) et « Couleur du cadre ».
`1.5.0` : option « Ajuster le cadre à chaque carte » (décochée par défaut).
`1.4.0` : clic gauche sur l'en-tête = cadre ajusté aux proportions de la carte affichée.
`1.3.1` : zoom à la molette fluide, centré sur le point sous le curseur (plus de recentrage ni de paliers).
`1.3.0` : repères de BtWQuests (quêtes disponibles, objectifs suivis) et de MidnightRoutine (point de navigation).
`1.2.0` : correction de la carte vide (cadre de bordure attendu par le moteur de Blizzard) ; plan par défaut « Dialogue » (le plus haut utilisable, réglage existant repris une fois) et sept plans au choix.
`1.1.0` : Maj + clic gauche sur le bouton **Map** = recentrer la carte (`/poly map reset`).
`1.0.1` : `/poly map reset` (carte recentrée) ; repères des personnages sans erreur « action bloquée » en combat.
`1.0.0` : première version (carte permanente, personnages de l'équipe synchronisés, quêtes,
expéditions, TomTom, HandyNotes, ping).
