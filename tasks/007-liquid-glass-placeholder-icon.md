# 007: Make a simple Liquid Glass placeholder app icon

- id: 007
- title: Make a simple Liquid Glass placeholder app icon
- status: done
- depends_on: []
- touches: [Highground/AppIcon.icon (new), Highground/Assets.xcassets/AppIcon.appiconset, Highground.xcodeproj/project.xcproj (icon build settings only)]
- created: 2026-12-13

## Goal
The app has a simple, original placeholder icon built as a layered Liquid Glass
icon (Icon Composer `.icon` file) that looks right on iPhone, iPad and macOS 27
in the default, dark and tinted/clear looks. If it is easy, the Debug build
("Highground Dev") gets a visibly different icon (for example a "Dev" badge or a
different tint) so the two installs are easy to tell apart.

## Context
- Eduard (2026-12-13): "add a task to create a simple liquid glass icon as a
  placeholder. maybe with an svg of the dota 2 inner logo? that would be cool"
- **Swapped for trademark reasons:** Eduard floated the Dota 2 logo, but
  PLAN.md's naming/trademark rule says no Valve names or logos in the app name
  or icon. So the icon must use an **original mark** instead: an abstract shape
  that evokes the name "Highground", for example a stylized hill or upward
  chevron/peak, possibly with a small step or ridge line. No Dota logo, hero
  art, Roshan, Aegis or anything traced from Valve assets.
- Today `Highground/Assets.xcassets/AppIcon.appiconset` is empty (only a
  `Contents.json` with iOS 1024 slots for any/dark/tinted, no images).
  `ASSETCATALOG_COMPILER_APPICON_NAME` is `AppIcon` for the app target.
- Platforms: iPhone, iPad, native macOS 27 (not Catalyst). Debug config has
  display name "Highground Dev" and bundle suffix `.debug`.
- Since iOS/macOS 26, Xcode accepts an Icon Composer `.icon` bundle added to
  the target; if it is named `AppIcon.icon` it replaces the asset-catalog
  `AppIcon`. One `.icon` file covers iOS, iPadOS and macOS, and Icon Composer
  generates the dark, clear and tinted variants from the layers.

## Steps (suggested)
1. Draw the mark as 1-3 simple vector layers (SVG), for example: background
   gradient (dark, matching the app's dark theme / accent colour), a hill or
   chevron shape in the foreground, maybe a second ridge layer behind it for
   depth. Keep it bold and readable at small sizes.
2. Build `AppIcon.icon` from those layers. Icon Composer is a GUI app, so
   either write the `.icon` bundle by hand (it is a folder with `icon.json` plus
   the SVG/PNG layer assets; check the current format in Apple's docs or a
   sample), or leave the SVGs plus short instructions for Eduard to assemble it
   in Icon Composer. Set glass/specular on the foreground layers and check the
   dark and tinted/mono appearances.
3. Add the `.icon` to the Highground target (file system synchronized group, so
   it may be picked up automatically) and remove or leave unused the empty
   `AppIcon.appiconset` so there is one icon source.
4. Debug icon (only if easy): add a second icon, e.g. `AppIcon-Dev.icon` with a
   "DEV" badge layer or a different background tint, and set
   `ASSETCATALOG_COMPILER_APPICON_NAME[config=Debug]` to it. Skip and note it if
   it gets fiddly.
5. Verify with the `xcodebuild` compile (iOS and macOS destinations) and check
   there are no icon warnings. No simulator runs; Eduard checks the look.

## Done when
- An original "high ground" mark (no Valve logo or names) exists as layered
  vector art in the repo.
- The app target uses it as its icon on iPhone, iPad and macOS, with dark and
  tinted variants available.
- The build passes for iOS and macOS with no missing-icon warnings.
- Either the Debug build has a distinct Dev icon, or Notes say why it was
  skipped.

## Notes
- **Changed by Eduard (2026-12-13), overriding the trademark swap above for
  this placeholder:** use the inner shapes of the Dota 2 logo (diagonal blade
  plus the two corner shards, no rough square border) in the logo's red, as
  proper Liquid Glass layers. Debug icon: black background with a plain "DEV"
  text label. **Must be replaced with an original mark before any public or
  App Store release** (noted in PLAN.md and README.md).
- Built: `Highground/AppIcon.icon` (red gradient fill; dark appearance uses a
  deep red/black fill with red glass shapes) and `Highground/AppIcon-Dev.icon`
  (black fill + "DEV" label layer). Shapes are hand-redrawn SVG polygons, not
  the JPG. Two glass groups: "Blade" (front, specular, individual lighting,
  layer-colour shadow) and "Shards" (more translucency, blur material, lower
  opacity in tinted). Checked Default, Dark, Clear and Tinted renders with
  `ictool`.
- `ASSETCATALOG_COMPILER_APPICON_NAME` is now `AppIcon-Dev` for Debug and
  `AppIcon` for Release. The empty `AppIcon.appiconset` was removed so the
  `.icon` files are the only icon source.
- Commit: 53c6c08.
- Verified: `xcodebuild build` passes for iOS Simulator and macOS, Debug and
  Release, with no icon warnings; built Info.plists name the right icon.
- Placeholder only; a proper icon can come later (maybe from a designer).
- If Eduard still wants a Dota-themed look, it should stay inside the app (not
  the icon/name) and only after the Valve asset/trademark check in PLAN.md.
- Follow-up (2026-12-13): Eduard tuned the Release icon in Icon Composer (all
  layers 1.1x, solid white with refraction instead of translucency, neutral
  shadows, top shard moved ~33pt right). Measured and fine-tuned from there:
  the gaps from the blade to each shard were 167 vs 187pt, now both 176pt
  (top shard nudged 11pt up-right, bottom shard 11pt toward the blade). The
  whole glyph moved 4pt left and 2pt up because the heavy blade pulls the eye
  down-right (margins now L146 R154 T187 B200 at 1024pt, checked on ictool
  renders). The Dev icon uses the same geometry and settings, keeping its
  black fill and "DEV" label.
- Follow-up 2 (2026-12-13): Eduard said the icon looked a bit crooked.
  Measured: the blade's two long edges run at 46.6° and 34.3°, so its axis
  sits at about 40°, short of the 45° diagonal. The shapes are now rotated 3°
  (4.6° overcorrected and looked tipped the other way; compared renders at 0,
  1.5, 3 and 4.6°). The shards are evenly spaced from the blade (170pt each)
  and point-symmetric along it, and the glyph is centered a third of the way
  from its box center toward its visual mass. Geometry is baked into the SVGs
  as transform matrices, so every layer position is 1x/0,0 now
  (`scripts/app-icon-geometry.py` recomputes it). Refraction is off: it's the
  likely cause of a vertical band Eduard saw under the blade in Xcode's
  preview (ictool renders don't show the band, so check Xcode).
- Follow-up 3 (2026-12-13): still looked crooked; Eduard's point was the
  uneven empty space around the mark. The glyph is now built from geometry by
  `scripts/app-icon-geometry.py` (rerun it to regenerate both icons' SVGs):
  the blade is a straight wedge centred on the exact 45° diagonal with square
  ends, the shards are one trapezoid mirrored across that diagonal (inner edges
  parallel to the blade, equal gaps), and size/offset are set so the empty
  space is equal on all four sides. Measured on ictool renders (design
  generation 27, the same renderer Xcode 27 uses): margins L150 T149 R150 B150
  of 1024, blade centreline 45.4° through the diagonal. Blade/shard shadows
  lowered to 0.35. The vertical darker band from Xcode's preview did not show up in any
  ictool render; it lined up with the blade's shadow under the old flat end
  cap, which no longer exists. The Dev label moved left so it clears the blade.
- Follow-up 4 (2026-12-13): the geometric rebuild changed the logo's shapes,
  so it is reverted. Back to Eduard's hand edit: the original logo SVGs, his
  1.1x scale, solid white, refraction and shard position. The only change is
  a 1.5pt rigid move down, which centres the mark (ictool render: L150 R149,
  T197 B196 of 1024). The mark is wider than it is tall, so moving it can't
  make the side and top/bottom space equal. The dark band in Xcode's preview
  sits at the same spot (66% across) in every version, whatever the glyph
  shape, so it isn't a layer. It never appears in ictool renders or the
  built icons. The background gradient was diagonal; it is now vertical, so a
  vertical seam can't change the colour across it. The geometry script is
  removed. Same changes in the Dev icon.
