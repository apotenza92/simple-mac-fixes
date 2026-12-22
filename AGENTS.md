# Simple Mac Fixes repository guide

One native menu-bar app that fixes small macOS behaviours people (often Windows switchers) find annoying.

## Read first

- Before changing a feature, read its entry in [feature behaviour and implementation history](docs/feature-behaviour.md). It is long, so search for the feature or type name. Keep detailed feature notes there.
- Before changing Settings, the menu, event taps, the build scripts or a release, read that section of [development, checks and releases](docs/development.md).

## Product rules

- Strong defaults: prefer a better default over a new setting.
- Every switch and setting is in the Settings window, on the tab of the thing that it changes. There is no tab of general fixes. The menu holds only what `docs/development.md` lists.
- **User-facing text** is plain language for non-technical people: say what they will see happen, no OS names, jargon or system references.
- Do not bring back other Dockmint actions, Macsimize's Restore All or full-screen mode setting, or anything Keyboard Control treats as out of scope (equalizers, per-app audio, device routing, contrast). Custom shortcuts are out of scope: Catcher owns the Hyper key, app and text shortcuts (see Keyboard ownership).

The replaced apps (Macsimize, Dockmint/Docktor, Simple Mac Keyboard Control, including their beta and dev builds) are quit at launch and whenever they start. Other overlapping utilities in `ConflictingApp.known` (LinearMouse, DockDoor…) are quit the same way while the fix they overlap is on; Settings notes any that keep running.

## Modules

- `SimpleMacFixesCore`: Finder cut, mouse scrolling, the shared `EventTap`, feature catalog, update and setup policy.
- `MaximizeFeature`: Macsimize's interception and maximize engine; public surface is `GreenButtonMaximizeFeature`.
- `DockExposeFeature`: Dock hit-testing (it re-resolves the Dock's pid after a Dock restart), window previews and Option-click folders; public surface is `DockPreviewsFeature` and `DockFolderFinderFeature`.
- `KeyboardControlFeature`: Keyboard Control's core, unchanged apart from identifiers.
- `SimpleMacFixes`: the app: `AppModel` (keyboard control, permissions, setup guide), `FeatureController` (the other fixes), menu, Settings, updates.

Ported code came from the last commits of each source repo (Macsimize 74303c0, Dockmint 2047a49, Keyboard Control 1fffbe8). Uncommitted work in those repos was not ported.

## Safety invariants

- The main thread must never block: most active event taps run on it. Accessibility queries from tap callbacks are capped (`BoundedContextResolver`), and green-button and title-bar questions keep separate resolvers. The measured limits are in `docs/development.md`; do not change them without measuring again.
- Each feature owns its own event tap and starts, stops and fails independently. One feature must never block or crash another.
- Permissions are requested only where a feature needs them. Accessibility covers every fix; Input Monitoring is only for raw brightness keys; System Audio Recording only when a fixed-volume output needs software gain; Screen Recording only for the pictures and window names in Dock previews.
- When unsure, pass events through unchanged. Finder cut treats unknown focus as text. The Dock tap is listen-only, so the Dock always receives the native click.
- Event tap handlers stay fast: no file or network IO; AX queries bounded by messaging timeouts; window counting runs off the main thread.
- Keyboard Control's invariants still apply: the audio path is fail-open; the real-time audio callback allocates no memory, does no IO and takes no locks; software dimming leaves built-in displays alone and disappears on exit; display disabling requires a verified surviving display, arms recovery first and is never persisted.

## Verification

- Run `scripts/test.sh` after application or build changes.
- Then run `scripts/run-dev.sh` after each change to the app: the dev build is the owner's only copy and does not update itself. Keep its path (`~/Applications/Simple Mac Fixes Dev.app`) and the `com.apotenza.SimpleMacFixes.dev` bundle identifier stable so permissions survive rebuilds.
- Do not kill the app with a blanket `pkill`: a `--display-recovery` helper may be restoring a display.
- Behaviour that unit tests cannot prove needs a manual check on the real Mac, recorded honestly. The list for each feature is in `docs/development.md`.
- Do not run Dock or window automation unprompted: it changes the user's Dock and open windows.

## Releases

- Stable channel only. Add `release-notes/vX.Y.Z.md`, push it to `main`, then push the tag `vX.Y.Z`; the workflow does the rest. Releases are immutable. Nothing is committed to the Homebrew tap by hand.
- Never print credentials or run `scripts/release/ci-package.sh` with shell tracing.
