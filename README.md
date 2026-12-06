
# BNGMenu Advanced — iOS dylib project

## GitHub Actions
1. Upload the repository contents to GitHub.
2. Open Actions → Build BNGMenu iOS dylib → Run workflow.
3. Download BNGMenu-dylib from the run's Artifacts.

## Included UI
- 36 switches across Player, Visuals, World, and Tools.
- Floating BNG button that can be dragged around the screen.
- Tap the floating button to show/hide the menu.
- Draggable menu panel, clamped to the visible screen area.
- Category navigation and a back arrow to the main page.
- Scrollable feature lists so controls remain reachable on smaller screens.
- Switch state is maintained while navigating between categories.

## Feature integration
The switches update local UI state and post BNGMenuFeatureChanged notifications
with feature and enabled values. They do not implement game mechanics by
themselves. Connect them to documented APIs in your own game. This project
does not include private memory offsets, injected gameplay hooks, or bypasses.

## Compatibility and testing
This builds an arm64 iOS dynamic library against the iOS 15 SDK. GitHub Actions
compiles the binary; it does not sign, inject, or verify runtime compatibility
with ESign or a particular app. Test on a development build of your own app.
No crash-free guarantee is possible without testing on the target build/device.
