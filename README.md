# Coulisse

Kit SwiftUI de Projecteur et Platine pour iOS, iPadOS, Mac Catalyst et tvOS 26+.
Il fournit les styles, la police Space Grotesk, les comportements par plateforme et les compositions de page.
Chaque app choisit sa palette, charge ses données et gère ses actions, ses destinations et ses préférences.

## Développement

Placer les trois dépôts côte à côte et ouvrir `projecteur/Coulisse.xcworkspace`. Chaque projet Xcode
utilise le paquet local `../coulisse`, y compris quand il est ouvert seul. La recompilation applique
les modifications du kit aux deux apps. Une machine de compilation doit aussi disposer du dépôt voisin.
Les anciennes résolutions distantes dans les projets ne déterminent plus la version du kit.

## Où modifier l’interface

| Dans Coulisse | Projecteur | Platine |
|---|---|---|
| [rootPageHeader](Sources/Coulisse/PageHeader.swift) et [NavigationAvatar.menu](Sources/Coulisse/NavigationAvatar.swift) | Accueil, Découvrir, Bibliothèque | Accueil, Découvrir, Discothèque |
| [ServerUnavailable](Sources/Coulisse/Refresh.swift) et [SavedProfileButton](Sources/Coulisse/LoginForm.swift) | Panne Jellyfin, changement de serveur | Panne DroppedNeedle, changement de serveur |
| [CollectionPage, CollectionStatus, CollectionRowLayout](Sources/Coulisse/CollectionPage.swift) | Demandes, Téléchargements | Demandes, Téléchargements |
| [collectionHeader, FilterBar, SortMenu, CollectionModeButton](Sources/Coulisse/Controls.swift) | Collections, Films, Séries | Collections, Albums, Artistes, Morceaux |
| [MediaGrid, MediaSections, MediaRow, MediaSkeleton](Sources/Coulisse/Media.swift) | Affiches, résultats, téléchargements | Pochettes, plages, résultats |
| [Rail, LetterGrid, LetterList](Sources/Coulisse/Collections.swift) | Rayons, bibliothèque A–Z | Rayons, albums, artistes, morceaux |
| [SearchPage et SearchHistory](Sources/Coulisse/SearchPage.swift) | Jellyfin et Seerr | Bibliothèque et catalogue musical |
| [LibraryCategory et FollowingPage](Sources/Coulisse/Library.swift) | Bibliothèque, Suivis | Bibliothèque, Suivis |
| [SettingsPage, ProfileStrip, AccountRow](Sources/Coulisse/AccountSettings.swift), [LoginForm](Sources/Coulisse/LoginForm.swift), [styles](Sources/Coulisse/Settings.swift) | Comptes, connexion, administration | Comptes, connexion, réglages |
| [ProfilePage](Sources/Coulisse/ProfilePage.swift) et [ProfilePicker](Sources/Coulisse/Profiles.swift) | Qui regarde, Regarder ensemble | Qui écoute, Écouter ensemble |
| [NavigationAvatar](Sources/Coulisse/NavigationAvatar.swift) et [SidebarFooter](Sources/Coulisse/Sidebar.swift) | Photo du profil et groupe actif | Photo du profil et groupe actif |
| [TVFilterPage](Sources/Coulisse/TVGrid.swift) et [focus](Sources/Coulisse/Focus.swift) | Bibliothèque, découverte et demandes | Bibliothèques sur Apple TV |
| [MiniPlayerBar et RoutePicker](Sources/Coulisse/Playback.swift) | Vidéo, AirPlay | Audio, AirPlay |

Sur iOS, poser `rootPageHeader` sur la racine de l’onglet pour que les commandes restent dans
la barre native pendant le chargement, le défilement et les erreurs. Réserver `underEmptyBar`
aux titres sans commande. Depuis `ServerUnavailable`, la déconnexion revient à l’adresse du
serveur sans attendre le réseau ni activer un autre profil.

## Identité Échos

[EchoArtwork.swift](Sources/Coulisse/EchoArtwork.swift) dessine les trois triangles de Projecteur et
les trois disques de Platine. Le même dessin sert aux icônes, au titre de connexion, aux réglages
et au petit signe de la barre d’accueil après défilement.

Les couleurs de lancement et d’accent des catalogues Xcode viennent de `EchoBrand`.
Dans [Coulisse.swift](Sources/Coulisse/Coulisse.swift), `Palette.projecteur` et `Palette.platine`
les associent aux fonds et aux deux autres couleurs du dégradé `Color.echoGradient`.
Les commandes principales utilisent `Color.brandContent` sur un fond uni `Color.echoButton`,
rose pour Projecteur et vert pastel pour Platine. Cette teinte sert aussi à `AccentColor`.
Les indicateurs de progression conservent le dégradé du logo.

Placer [`echoLaunch`](Sources/Coulisse/EchoLaunch.swift) sur la fenêtre principale, en dehors du
changement de profil. Le contenu se charge pendant l’animation. Si le formulaire est visible,
`EchoLoginTitle` donne sa position pour que le nom animé rejoigne le titre. Avec « Réduire les
animations », le contenu apparaît directement.

Après une modification du dessin, exécuter ces commandes sur Mac depuis le dossier `coulisse`.
L’export actualise les couleurs et les PNG des deux dépôts voisins pour le lancement, les trois
variantes d’icônes, le disque par défaut de Platine et les calques et bannières Apple TV.

```sh
swiftc -parse-as-library Sources/Coulisse/EchoArtwork.swift Outils/ExporterEchos.swift -o /tmp/exporter-echos
/tmp/exporter-echos
```

## Ajouter une collection

1. Partir de [Demandes vidéo](../projecteur/Shared/Views/RequestsView.swift) ou des
   [téléchargements audio](../platine/iOS/Views/DownloadsView.swift). Conserver le tri, la recherche
   et le mode de présentation dans l’app. Poser les tâches sur la page qui reste en place au changement de mode.
2. Passer des éléments identifiables et un état à `CollectionPage`. Pendant une actualisation, conserver
   les résultats disponibles. Distinguer `.loading`, `.empty`, `.failed`, `.disconnected` et `.filtered`
   avec remise à zéro des filtres. Les vues de chargement utilisent les mesures du contenu.
3. Fournir les filtres, la ligne, la carte et les éventuelles actions de la barre. Réutiliser la même
   `CollectionRowLayout` pour la vignette et l’espacement de `MediaRow`. Le kit dessine les séparateurs.
   Activer `swipeActions` pour les listes avec balayage sur iPhone et iPad. Sur Mac, la pile défilante
   garde les menus contextuels de l’app. Les écrans déjà défilants comme `LetterList` utilisent seulement
   `collectionHeader`. Sur Apple TV, choisir `TVFilterPage` ou la liste native adaptée au focus.
4. Utiliser `cardButton()` sur les boutons de carte. Il gère le pointeur sur Mac et le focus sur Apple TV.
   Utiliser `railScroll()` pour les défilements horizontaux intégrés et `skeletonPulse()` pour les formes
   de chargement. Les formulaires, la barre latérale et les listes éditables gardent leurs conteneurs natifs.

## Vérification

L’aperçu Xcode **Collections et états** dans `CollectionPage.swift` propose des données fixes, une recherche,
les deux modes, le chargement, la déconnexion et les erreurs. Contrôler une fenêtre étroite et large,
un titre long, le défilement, le retour arrière, le balayage, le clic droit et les grandes tailles de texte.
Sur Apple TV, vérifier le passage des filtres à la grille et le retour depuis un écran vide.

Depuis le dépôt Coulisse, lancer les tests avec la commande suivante.

```sh
xcodebuild -scheme Coulisse -destination 'platform=macOS,variant=Mac Catalyst' test
```

Depuis Projecteur, `python3 outils/verifier_coulisse.py` recherche les régressions de composition les plus
courantes dans les deux apps. Ajouter `--build` pour exécuter aussi les tests du kit et les six compilations.
