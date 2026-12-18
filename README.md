<h1 align="center">
  <img src="https://raw.githubusercontent.com/ArticleNeuf/.github/main/profile/banners/coulisse.png" width="100%" alt="Coulisse">
</h1>

<p align="center">
  <a href="https://github.com/ArticleNeuf">ArticleNeuf</a> &nbsp;·&nbsp; <strong>SwiftUI toolkit</strong>
  <br><sub><a href="https://github.com/ArticleNeuf/.github#readme">Manifeste</a> &nbsp;·&nbsp; <a href="LICENSE">AGPL v3</a></sub>
</p>

**Coulisse** is the shared SwiftUI toolkit for [Projecteur](https://github.com/ArticleNeuf/projecteur)
and [Platine](https://github.com/ArticleNeuf/platine) on iOS, iPadOS, Mac Catalyst and tvOS 26+.
It provides page layouts, styles, the Space Grotesk typeface and platform-specific interactions.
Each app chooses its palette, loads its data and manages actions, navigation and preferences.

## Development

Clone all three repositories side by side and open `projecteur/Coulisse.xcworkspace`.
Each Xcode project uses the local package at `../coulisse`, even when opened on its own.
Rebuild both apps to pick up changes to the toolkit. Build machines need the same directory layout.
Older remote package pins in the projects no longer determine which version of Coulisse gets built.

## Where to make UI changes

| Coulisse components | Projecteur | Platine |
|---|---|---|
| [rootPageHeader](Sources/Coulisse/PageHeader.swift) and [NavigationAvatar.menu](Sources/Coulisse/NavigationAvatar.swift) | Home, Discover, Library | Home, Discover, Music Library |
| [ServerUnavailable](Sources/Coulisse/Refresh.swift) and [SavedProfileButton](Sources/Coulisse/LoginForm.swift) | Jellyfin outages, switching servers | DroppedNeedle outages, switching servers |
| [CollectionPage, CollectionStatus, CollectionRowLayout](Sources/Coulisse/CollectionPage.swift) | Requests, Downloads | Requests, Downloads |
| [collectionHeader, FilterBar, SortMenu, CollectionModeButton](Sources/Coulisse/Controls.swift) | Collections, Movies, TV Shows | Collections, Albums, Artists, Tracks |
| [MediaGrid, MediaSections, MediaRow, MediaSkeleton](Sources/Coulisse/Media.swift) | Posters, results, downloads | Cover art, tracks, results |
| [Rail, LetterGrid, LetterList](Sources/Coulisse/Collections.swift) | Shelves, A–Z library | Shelves, albums, artists, tracks |
| [SearchPage and SearchHistory](Sources/Coulisse/SearchPage.swift) | Jellyfin and Seerr | Library and music catalog |
| [LibraryCategory and FollowingPage](Sources/Coulisse/Library.swift) | Library, Following | Library, Following |
| [SettingsPage, ProfileStrip, AccountRow](Sources/Coulisse/AccountSettings.swift), [LoginForm](Sources/Coulisse/LoginForm.swift), [styles](Sources/Coulisse/Settings.swift) | Accounts, sign-in, administration | Accounts, sign-in, settings |
| [ProfilePage](Sources/Coulisse/ProfilePage.swift) and [ProfilePicker](Sources/Coulisse/Profiles.swift) | Who’s Watching? · Watch Together | Who’s Listening? · Listen Together |
| [NavigationAvatar](Sources/Coulisse/NavigationAvatar.swift) and [SidebarFooter](Sources/Coulisse/Sidebar.swift) | Profile photo and active group | Profile photo and active group |
| [TVFilterPage](Sources/Coulisse/TVGrid.swift) and [focus](Sources/Coulisse/Focus.swift) | Library, discovery and requests | Apple TV libraries |
| [MiniPlayerBar and RoutePicker](Sources/Coulisse/Playback.swift) | Video, AirPlay | Audio, AirPlay |

On iOS, apply `rootPageHeader` to the root of each tab to keep controls in the native navigation bar
while content loads, as the user scrolls and when an error occurs. Use `underEmptyBar` for titles
without controls. Signing out from `ServerUnavailable` returns the user to the server address screen
without waiting for a network response or activating another profile.

## Echoes visual identity

Coulisse’s three overlapping panels echo the layers of a SwiftUI interface. The
[full-size logo](https://raw.githubusercontent.com/ArticleNeuf/.github/main/artwork/coulisse/logo.png),
[transparent mark](https://raw.githubusercontent.com/ArticleNeuf/.github/main/artwork/coulisse/signe.png)
and [SwiftUI drawing](https://github.com/ArticleNeuf/.github/blob/main/artwork/coulisse/SigneCoulisse.swift)
are available in the ArticleNeuf profile repository.

[EchoArtwork.swift](Sources/Coulisse/EchoArtwork.swift) draws Projecteur’s three triangles and
Platine’s three discs. The same artwork appears in the app icons, the sign-in title, Settings
and the small logo in the Home navigation bar after scrolling.

`EchoBrand` defines the launch and accent colors in the Xcode asset catalogs.
In [Coulisse.swift](Sources/Coulisse/Coulisse.swift), `Palette.projecteur` and `Palette.platine`
pair those colors with the backgrounds and the two other colors in `Color.echoGradient`.
Primary controls use `Color.brandContent` on a solid `Color.echoButton` background.
The button color doubles as `AccentColor` and is pink in Projecteur and pastel green in Platine.
Progress indicators use the logo gradient.

Apply [`echoLaunch`](Sources/Coulisse/EchoLaunch.swift) to the main window, outside the view that
changes when the user switches profiles. Content loads during the animation. When the sign-in form
is visible, `EchoLoginTitle` reports its position so the animated app name settles into the title.
With Reduce Motion enabled, the content appears immediately.

After changing the artwork, run these commands on a Mac from the `coulisse` directory.
The exporter updates colors and PNGs in both neighboring repositories, including launch assets,
all three app icon variants, Platine’s default record and the Apple TV icon layers and banners.

```sh
swiftc -parse-as-library Sources/Coulisse/EchoArtwork.swift Outils/ExporterEchos.swift -o /tmp/exporter-echos
/tmp/exporter-echos
```

## Adding a collection

1. Start with [video requests](https://github.com/ArticleNeuf/projecteur/blob/main/Shared/Views/RequestsView.swift)
   or [audio downloads](https://github.com/ArticleNeuf/platine/blob/main/iOS/Views/DownloadsView.swift).
   Keep sorting, search and display mode in the app. Attach tasks to the page that stays in place
   when the display mode changes.
2. Pass identifiable items and a status to `CollectionPage`. Keep existing results visible during
   a refresh. Handle `.loading`, `.empty`, `.failed`, `.disconnected` and `.filtered` separately.
   Offer a way to reset filters in the filtered state. Size loading placeholders to match the content.
3. Supply the filters, row, card and any toolbar actions. Use the same `CollectionRowLayout` for
   the thumbnail and `MediaRow` spacing. Coulisse draws the separators. Enable `swipeActions` on
   iPhone and iPad lists that support swiping. On Mac, the scrolling stack keeps the app’s context
   menus. Screens that already scroll, such as `LetterList`, only need `collectionHeader`.
   On Apple TV, use `TVFilterPage` or a native list that supports focus navigation.
4. Apply `cardButton()` to card buttons for pointer support on Mac and focus on Apple TV.
   Use `railScroll()` for embedded horizontal scrolling and `skeletonPulse()` for loading placeholders.
   Keep the native containers for forms, the sidebar and editable lists.

## Verification

The Xcode preview in `CollectionPage.swift` includes sample data, search,
both display modes, loading, disconnection and error states. Test narrow and wide windows, long titles,
scrolling, back navigation, swipe actions, right-clicks and large text sizes. On Apple TV, check that
focus moves from the filters to the grid and that you can navigate back from an empty screen.

Run the toolkit tests from the Coulisse repository.

```sh
xcodebuild -scheme Coulisse -destination 'platform=macOS,variant=Mac Catalyst' test
```

From Projecteur, run `python3 outils/verifier_coulisse.py` to check both apps for common layout
regressions. Add `--build` to run the toolkit tests and all six app builds as well.

## License and credits

Coulisse is licensed under the [GNU Affero General Public License, version 3 only](LICENSE) (`AGPL-3.0-only`).

The bundled Space Grotesk typeface is distributed under the
[SIL Open Font License 1.1](Sources/Coulisse/Resources/SpaceGrotesk-OFL.txt).
