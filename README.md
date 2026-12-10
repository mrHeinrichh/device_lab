# device_lab

Preview a Flutter app on any device without booting a simulator.

`device_lab` wraps your app, overrides `MediaQuery`, and renders it inside a
device frame with a tools panel for size, orientation, fold posture, locale,
text scale and accessibility flags.

<p align="center">
  <img src="https://raw.githubusercontent.com/mrHeinrichh/device_lab/master/screenshots/preview-foldable.png" width="49%" alt="iPhone Duo unfolded, with a two-pane layout driven by the fold display feature">
  <img src="https://raw.githubusercontent.com/mrHeinrichh/device_lab/master/screenshots/duo-closed-rotated.png" width="49%" alt="The closed iPhone Duo turned to landscape, with its camera, buttons and spine turned with it">
</p>

150 built-in devices across 17 vendors — iPhone (including **iPhone Duo**, the
foldable), Pixel, Galaxy S/A, book-folds, flip phones, iPads, Android tablets,
laptops, watches, TV, plus generic resolution presets from 320×568 to 4K. And
any size at all via free-form mode.

```dart
void main() {
  runApp(
    DeviceLab(
      builder: (_) => const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) => MaterialApp(
        builder: DeviceLab.appBuilder,
        locale: DeviceLab.localeOf(context),
        home: const HomePage(),
      );
}
```

Two lines matter: `DeviceLab` at the root, and `builder: DeviceLab.appBuilder`
inside your `MaterialApp` so the simulated `MediaQuery` lands *below* the app
and reaches every route.

## Why not device_preview

| | device_preview | device_lab |
|---|---|---|
| Display features (`fold`, `hinge`, `cutout`) | not simulated | injected into `MediaQuery` |
| Foldables | frame art only | per-posture screens, cover + main |
| New hardware | requires a package release | `DeviceCatalog.loadJson` at runtime |
| Arbitrary resolutions | fixed list | any width × height |
| `TargetPlatform` | manual | follows the selected device |
| Golden tests | separate setup | same specs via `pumpOnDevice` |

## Foldables and flip phones

Book-folds (Galaxy Z Fold, Pixel Pro Fold, iPhone Duo, OnePlus Open) fold on a
vertical hinge; flip phones (Z Flip, Motorola Razr) fold on a horizontal one.
Both are modelled the same way — two screens plus a `HingeSpec` — and the hinge
axis rotates with the device when you flip orientation.

Flip phones get the same treatment as the iPhone Duo. Body sizes, screen
resolutions and pixel densities come from Samsung's and Motorola's own spec
sheets, and every open body is checked against the screen-to-body ratio the
vendors publish. The cover screens are the real ones, from the Flip4's wide
strip to the Flip8's full-face display, with lenses set in the body where they
sit beside the screen and cut into the screen where they sit inside it.

<p align="center">
  <img src="https://raw.githubusercontent.com/mrHeinrichh/device_lab/master/screenshots/flip-open.png" width="49%" alt="The Galaxy Z Flip8 unfolded, with its horizontal fold reported to the app">
  <img src="https://raw.githubusercontent.com/mrHeinrichh/device_lab/master/screenshots/flip-closed.png" width="49%" alt="The Galaxy Z Flip 6 closed, with lenses above a small cover screen">
</p>

The iPhone Duo is drawn from Apple's published body and display dimensions:
titanium rim, a square spine side against a round outer side, a round camera on
the cover, the buttons where Apple shows them, and no cutout on the open
display, which hides its camera under the panel. Its pixel resolutions and
densities come from Apple's spec sheet. Point sizes are not published, so they
are derived at 3x, which happens to give identical bezels on both axes.

The iPhone Duo's inner display is **landscape-natural** (its open body is
164.6mm wide by 117.8mm tall), so selecting it opens it in landscape with the
Dynamic Island along the top edge. `naturalOrientation` on `DeviceScreen`
carries that, and `safeArea` / `safeAreaRotated` are relative to it rather than
assuming portrait.

## Postures

Selecting a foldable exposes cover / half-open / unfolded postures. Each
posture resolves to a different screen and a different `DisplayFeature`, so
layout code written against the real API just works:

```dart
final fold = MediaQuery.of(context).separatingFold;
return fold == null
    ? const SinglePane()
    : const Row(children: [Expanded(child: List()), Expanded(child: Detail())]);
```

`FoldQuery` adds `hinges`, `cutouts`, `separatingFold`, `hasFold`,
`isBookPosture` and `isTabletopPosture` to `MediaQueryData`.

With the panel collapsed, the compact bar keeps a fold button for foldables
that steps through unfolded, half-open and cover, and its second line names the
current posture.

## Adding a device

The catalog is data, not code. Ship a JSON file and register it at startup:

```json
{"devices": [{
  "id": "acme.phone-x", "name": "Acme Phone X",
  "platform": "android", "category": "phone",
  "screens": [{
    "label": "Main",
    "logicalSize": {"w": 420, "h": 960},
    "pixelRatio": 3.0,
    "safeArea": {"t": 54, "b": 24},
    "cutouts": [{"shape": "punchHole", "size": {"w": 26, "h": 26}, "dy": 14}]
  }]
}]}
```

```dart
DeviceCatalog.loadJson(await rootBundle.loadString('assets/devices.json'));
```

Or register in Dart with `DeviceCatalog.register(DeviceSpec(...))`. Query with
`DeviceCatalog.query(category: DeviceCategory.foldable, releasedAfter: 2024)`.

## Golden tests

```dart
import 'package:device_lab/device_lab_testing.dart';

testWidgets('home renders on current phones', (tester) async {
  for (final device in DeviceCatalog.query(
    category: DeviceCategory.phone,
    releasedAfter: 2024,
  )) {
    await tester.pumpOnDevice(const MyApp(), device);
    await expectLater(
      find.byType(MyApp),
      matchesGoldenFile(goldenNameFor(device, scenario: 'home')),
    );
  }
});
```

## Device specs

Apple entries are derived from Apple's published technical specifications
(pixel resolution ÷ scale factor). Android entries are best-known logical sizes
and are approximations, as are all safe-area insets — good enough for layout
work, and correctable without touching package code. If a value is wrong for
hardware you own, open an issue with the output of `MediaQuery.of(context)`
from that device and it becomes a one-line data fix.

## Your app stays the root

The lab wraps your app in a stage, not in another app. Nothing it owns sits
between your app and its `Navigator`, `Overlay` or provider scope, so
`rootNavigator: true`, `showDialog`, `Get.bottomSheet`, pickers and any
`InheritedWidget` or `ProviderScope` you place inside `DeviceLab.builder` all
behave as they do without it, and dialogs open inside the device screen. The
app is laid out at the exact simulated size and then scaled to fit, so a
device larger than the window does not change its layout.

The lab's own controls are not an app either. Your app alone tells the
platform whether it can handle back, so Android predictive back keeps popping
your routes, and the app-switcher title and the browser URL stay yours.

## Keyboard

The software keyboard opens on the window, not inside the drawn device, so the
lab passes it on. While your app has focus, `MediaQuery.viewInsets.bottom`
inside the device is the keyboard's share of the device height, or more where
the keyboard actually covers the drawn screen, and `padding.bottom` drops as it
does on a phone. Scaffolds resize, focused fields stay above the keyboard, and
code that checks `viewInsets.bottom > 0` sees the keyboard open. Typing in the
lab's own search or resolution fields lifts the tools above the keyboard
instead and leaves your app alone.

## Rotating and zooming

Rotate turns the whole device, not just the screen. The camera cutout, side
buttons, spine and corner rounding all move with the body, and the app is
re-laid out at the turned size with its landscape insets. Cutouts are reported
through `MediaQuery.displayFeatures` in every orientation, at wherever the turn
carries them.

The bar and the panel share a zoom control: step down or up through presets,
drag the slider, or press fit to size the device to the space available. The
percentage is the scale the stage is actually drawing at. Zooming in stops
once at the largest scale that fits, then goes past it: the device keeps its
size and the stage shows pan bars along its edges, and a scroll wheel or
trackpad pans wherever your app does not scroll itself. Fit always fits, however
small the stage. The choice is remembered with the rest of the selection.

## Small screens

The lab is usable on a phone. In a short landscape window the tools sit beside
the stage instead of under it, the panel under the stage never takes more than
about two fifths of the height, and the stage keeps clear of the status bar,
notch and home indicator. Collapse the panel and the bar keeps rotate, fold,
zoom and show original within reach, so a large device such as the unfolded
iPhone Duo can be checked at full size on a small phone by zooming in and
panning.

## Hiding the lab

Three levels, smallest to largest:

| Control | Effect |
|---|---|
| Collapse the panel | device frame stays, a compact bar keeps the device and resolution visible |
| **Show original screen** | app fills the window, no frame, no `MediaQuery` override |
| `enabled: false` | lab is inert, zero overhead |

"Show original screen" is the runtime toggle. Reach it from the button in the
tools panel, with **Ctrl/Cmd + Shift + D**, or from your own code:

```dart
DeviceLab.togglePreview(context);
DeviceLab.setPreviewing(context, false);
DeviceLab.isPreviewing(context);
```

<p align="center">
  <img src="https://raw.githubusercontent.com/mrHeinrichh/device_lab/master/screenshots/original-screen.png" width="49%" alt="The preview hidden, app at the real window size with the restore button docked bottom-left">
</p>

While hidden, a **Device Lab** pill floats over the app to bring it back. It
docks to a corner like the Flutter Inspector button: drag it and it snaps to
whichever corner you release it nearest, so it never sits permanently on top of
your FAB or nav bar.

```dart
DeviceLab(
  restoreButtonAlignment: Alignment.bottomLeft,
  showRestoreButton: true,
  builder: (_) => const MyApp(),
)
```

The corner lives on the controller (`restoreAlignment` /
`setRestoreAlignment`), so a corner you drag it to survives hiding and showing
the lab again. `showRestoreButton: false` suppresses the pill entirely if you
would rather drive the toggle from your own debug menu.

Your app keeps its state across the toggle: the widget subtree is held behind a
`GlobalKey` and reparented rather than rebuilt, so scroll positions, form input
and navigation stack all survive.

`controller.active` is `enabled && previewing` — that is what `appBuilder`
checks, so when hidden your app sees the real window `MediaQuery` and its real
`TargetPlatform`.

## Remembering your selection

The device you pick sticks. `initialDeviceId` is only a **seed** — the device
to start on when nothing has been remembered yet. Once you pick something
else, that wins, and hiding the preview or rebuilding the widget no longer
snaps back.

By default this lasts for the lifetime of the process
(`SessionDeviceLabStorage`). To keep it across restarts, implement
`DeviceLabStorage` over whatever you already use:

```dart
class PrefsStorage extends DeviceLabStorage {
  const PrefsStorage(this.prefs);
  final SharedPreferences prefs;

  @override
  String? read(String key) => prefs.getString(key);

  @override
  void write(String key, String value) => prefs.setString(key, value);
}

DeviceLab(
  storage: PrefsStorage(prefs),
  builder: (_) => const MyApp(),
)
```

Reads and writes are synchronous, so load your store before `runApp`. Pass
`storage: null` to forget the selection on every rebuild.

## Disabling in release

`enabled` defaults to `!kReleaseMode`, so the preview never ships to
production and you do not have to remember to turn it off. When disabled,
`DeviceLab` returns your app untouched and `appBuilder` is a pass-through, so
there is no release-mode overhead.

Pass `enabled: false` to turn it off in debug too, or your own flag to gate it
behind a developer menu.
