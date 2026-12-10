import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show DefaultCupertinoLocalizations;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../model/device_spec.dart';
import 'device_lab_controller.dart';
import 'device_lab_storage.dart';
import 'device_stage.dart';
import 'tools_panel.dart';
import 'zoom_controls.dart';

/// Wraps your app in a device preview.
///
/// Place this at the root and point your `MaterialApp.builder` at
/// [appBuilder] so the simulated [MediaQuery] lands below the app and reaches
/// every route:
///
/// ```dart
/// void main() => runApp(
///       DeviceLab(
///         enabled: isDeviceLabAvailable,
///         builder: (_) => const MyApp(),
///       ),
///     );
///
/// class MyApp extends StatelessWidget {
///   @override
///   Widget build(BuildContext context) => MaterialApp(
///         builder: DeviceLab.appBuilder,
///         locale: DeviceLab.localeOf(context),
///         home: const HomePage(),
///       );
/// }
/// ```
class DeviceLab extends StatefulWidget {
  const DeviceLab({
    super.key,
    required this.builder,
    this.enabled = !kReleaseMode,
    this.controller,
    this.initialDeviceId,
    this.availableLocales = const [Locale('en')],
    this.backgroundColor,
    this.showRestoreButton = true,
    this.restoreButtonAlignment,
    this.storage = const SessionDeviceLabStorage(),
  });

  /// Builds the app being previewed.
  final WidgetBuilder builder;

  /// Whether the preview is available at all.
  ///
  /// Defaults to every build except release, so the preview never ships to
  /// production. When false the app is returned untouched and [appBuilder] is
  /// a pass-through.
  final bool enabled;

  /// An externally owned controller. One is created when this is null.
  final DeviceLabController? controller;

  /// The [DeviceSpec.id] to start on when [storage] remembers nothing.
  ///
  /// This is a seed, not an override: once a device has been picked, the
  /// remembered one wins.
  final String? initialDeviceId;

  /// Locales offered in the tools panel.
  final List<Locale> availableLocales;

  /// Colour behind the device frame.
  final Color? backgroundColor;

  /// Whether to float a restore button over the app while the preview is
  /// hidden.
  final bool showRestoreButton;

  /// The corner to dock the restore button to.
  ///
  /// Takes precedence over the value already on [controller]. Dragging the
  /// button re-docks it to the nearest corner.
  final Alignment? restoreButtonAlignment;

  /// Where the selected device, orientation and posture are remembered.
  ///
  /// Defaults to [SessionDeviceLabStorage], which keeps the selection for the
  /// lifetime of the process, so rebuilding or hiding the preview no longer
  /// snaps back to [initialDeviceId]. Pass your own implementation to persist
  /// across restarts, or null to disable.
  final DeviceLabStorage? storage;

  /// The nearest controller, or null when there is no [DeviceLab] above.
  static DeviceLabController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DeviceLabScope>()?.notifier;

  /// The nearest controller. Asserts when there is no [DeviceLab] above.
  static DeviceLabController of(BuildContext context) {
    final controller = maybeOf(context);
    assert(controller != null, 'No DeviceLab ancestor found.');
    return controller!;
  }

  /// Installs the simulated [MediaQuery] and [TargetPlatform] below your app.
  ///
  /// Assign this to `MaterialApp.builder`. It is a pass-through whenever the
  /// preview is disabled or hidden, so the app then sees the real window.
  ///
  /// While previewing, the host's software keyboard is passed on as
  /// `viewInsets.bottom`: at least its share of the device height, and more
  /// where it actually covers the drawn screen, so scaffolds resize and
  /// focused fields stay above it as they do on the device.
  static Widget appBuilder(BuildContext context, Widget? child) {
    final controller = maybeOf(context);
    final content = child ?? const SizedBox.shrink();
    if (controller == null || !controller.active) return content;

    final theme = Theme.of(context);
    final keyboard = StageKeyboard.of(context);
    var data = controller.resolveMediaQuery(MediaQuery.of(context));
    if (keyboard > 0) {
      data = data.copyWith(
        viewInsets: EdgeInsets.only(bottom: keyboard),
        padding: data.padding.copyWith(
          bottom: math.max(0.0, data.viewPadding.bottom - keyboard),
        ),
      );
    }
    return MediaQuery(
      data: data,
      child: Theme(
        data: theme.copyWith(platform: controller.device.targetPlatform),
        child: content,
      ),
    );
  }

  /// The simulated locale. Assign to `MaterialApp.locale`.
  static Locale? localeOf(BuildContext context) => maybeOf(context)?.locale;

  /// Flips between the preview and the app's original screen.
  static void togglePreview(BuildContext context) =>
      maybeOf(context)?.togglePreview();

  /// Shows the preview, or the app's original screen.
  static void setPreviewing(BuildContext context, bool value) =>
      maybeOf(context)?.setPreviewing(value);

  /// Whether the simulated [MediaQuery] is currently applied.
  static bool isPreviewing(BuildContext context) =>
      maybeOf(context)?.active ?? false;

  @override
  State<DeviceLab> createState() => _DeviceLabState();
}

class _DeviceLabState extends State<DeviceLab> {
  late DeviceLabController _controller;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ??
        DeviceLabController(
          initialDeviceId: widget.initialDeviceId,
          enabled: widget.enabled,
          storage: widget.storage,
        );
    final alignment = widget.restoreButtonAlignment;
    if (alignment != null) _controller.setRestoreAlignment(alignment);
  }

  @override
  void didUpdateWidget(DeviceLab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled) {
      _controller.setEnabled(widget.enabled);
    }
    final alignment = widget.restoreButtonAlignment;
    if (alignment != null && alignment != oldWidget.restoreButtonAlignment) {
      _controller.setRestoreAlignment(alignment);
    }
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = Builder(builder: widget.builder);
    return DeviceLabScope(
      notifier: _controller,
      child: _PreviewShortcuts(
        controller: _controller,
        child: _DeviceLabHost(
          app: app,
          availableLocales: widget.availableLocales,
          backgroundColor: widget.backgroundColor,
          showRestoreButton: widget.showRestoreButton,
        ),
      ),
    );
  }
}

/// Exposes the [DeviceLabController] to the subtree, including across the
/// boundary into your own `MaterialApp`.
class DeviceLabScope extends InheritedNotifier<DeviceLabController> {
  /// Creates a scope around [child].
  const DeviceLabScope({
    super.key,
    required DeviceLabController super.notifier,
    required super.child,
  });
}

class _TogglePreviewIntent extends Intent {
  const _TogglePreviewIntent();
}

class _PreviewShortcuts extends StatelessWidget {
  const _PreviewShortcuts({required this.controller, required this.child});

  final DeviceLabController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!controller.enabled) return child;
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.keyD, control: true, shift: true):
            _TogglePreviewIntent(),
        SingleActivator(LogicalKeyboardKey.keyD, meta: true, shift: true):
            _TogglePreviewIntent(),
      },
      child: Actions(
        actions: {
          _TogglePreviewIntent: CallbackAction<_TogglePreviewIntent>(
            onInvoke: (_) {
              controller.togglePreview();
              return null;
            },
          ),
        },
        child: child,
      ),
    );
  }
}

class _DeviceLabHost extends StatelessWidget {
  const _DeviceLabHost({
    required this.app,
    required this.availableLocales,
    required this.showRestoreButton,
    this.backgroundColor,
  });

  final Widget app;
  final List<Locale> availableLocales;
  final bool showRestoreButton;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final controller = DeviceLab.of(context);
    if (!controller.enabled) return app;

    return MediaQuery.fromView(
      view: View.of(context),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: _HostShell(
          controller: controller,
          availableLocales: availableLocales,
          backgroundColor: backgroundColor,
          showRestoreButton: showRestoreButton,
          child: app,
        ),
      ),
    );
  }
}

class _LabChrome extends StatelessWidget {
  const _LabChrome({required this.child});

  final Widget child;

  static final ThemeData _theme = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF3D5AFE),
      brightness: Brightness.dark,
    ),
  );

  @override
  Widget build(BuildContext context) =>
      NotificationListener<NavigationNotification>(
        onNotification: (_) => true,
        child: Shortcuts(
          shortcuts: WidgetsApp.defaultShortcuts,
          child: DefaultTextEditingShortcuts(
            child: Actions(
              actions: WidgetsApp.defaultActions,
              child: FocusTraversalGroup(
                policy: ReadingOrderTraversalPolicy(),
                child: TapRegionSurface(
                  child: Localizations(
                    locale: const Locale('en', 'US'),
                    delegates: const [
                      DefaultMaterialLocalizations.delegate,
                      DefaultCupertinoLocalizations.delegate,
                      DefaultWidgetsLocalizations.delegate,
                    ],
                    child: Theme(
                      data: _theme,
                      child: DefaultSelectionStyle(
                        selectionColor:
                            _theme.colorScheme.primary.withValues(alpha: 0.4),
                        cursorColor: _theme.colorScheme.primary,
                        child: ScrollConfiguration(
                          behavior: const MaterialScrollBehavior(),
                          child: HeroControllerScope.none(
                            child: Navigator(
                              pages: [
                                MaterialPage<void>(
                                  key: const ValueKey('device_lab.tools'),
                                  child: child,
                                ),
                              ],
                              onDidRemovePage: (_) {},
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class _ShellLayout {
  const _ShellLayout({required this.sidebar, required this.toolsExtent});

  static const none = _ShellLayout(sidebar: false, toolsExtent: 0);

  final bool sidebar;
  final double toolsExtent;

  static _ShellLayout resolve(
    Size size, {
    required bool expanded,
    required bool collapsed,
    required double bottomInset,
  }) {
    if (expanded) {
      final sidebar =
          size.width >= 900 || (size.width >= 560 && size.width > size.height);
      if (sidebar) {
        return _ShellLayout(
          sidebar: true,
          toolsExtent: (size.width * 0.4).clamp(280.0, 320.0),
        );
      }
      return _ShellLayout(
        sidebar: false,
        toolsExtent: math.min(300.0, math.max(180.0, size.height * 0.42)),
      );
    }
    if (collapsed) {
      return _ShellLayout(
        sidebar: false,
        toolsExtent: _CompactBar.heightFor(size.width, bottomInset),
      );
    }
    return none;
  }
}

class _HostShell extends StatefulWidget {
  const _HostShell({
    required this.controller,
    required this.availableLocales,
    required this.showRestoreButton,
    required this.child,
    this.backgroundColor,
  });

  final DeviceLabController controller;
  final List<Locale> availableLocales;
  final bool showRestoreButton;
  final Widget child;
  final Color? backgroundColor;

  @override
  State<_HostShell> createState() => _HostShellState();
}

class _HostShellState extends State<_HostShell> {
  final FocusScopeNode _toolsFocus =
      FocusScopeNode(debugLabel: 'DeviceLab tools');

  @override
  void dispose() {
    _toolsFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _toolsFocus,
        builder: _buildShell,
      );

  Widget _buildShell(BuildContext context, Widget? _) {
    final controller = widget.controller;
    final previewing = controller.previewing;
    final expanded = previewing && controller.toolsVisible;
    final collapsed = previewing && !controller.toolsVisible;
    final padding = MediaQuery.paddingOf(context);
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final typingInTools = keyboard > 0 && _toolsFocus.hasFocus;

    return Padding(
      padding: EdgeInsets.only(bottom: typingInTools ? keyboard : 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final layout = _ShellLayout.resolve(
            constraints.biggest,
            expanded: expanded,
            collapsed: collapsed,
            bottomInset: viewPadding.bottom,
          );
          final stagePadding = previewing
              ? EdgeInsets.only(
                  top: padding.top,
                  left: layout.sidebar ? 0 : padding.left,
                  right: padding.right,
                  bottom: layout.sidebar || layout.toolsExtent == 0
                      ? padding.bottom
                      : 0,
                )
              : EdgeInsets.zero;
          final belowStage =
              (layout.sidebar ? 0.0 : layout.toolsExtent) + stagePadding.bottom;
          final tools = expanded
              ? ToolsPanel(
                  controller: controller,
                  availableLocales: widget.availableLocales,
                )
              : collapsed
                  ? _CompactBar(controller: controller)
                  : null;

          return Stack(
            children: [
              Positioned.fill(
                child: Flex(
                  direction: layout.sidebar ? Axis.horizontal : Axis.vertical,
                  textDirection: TextDirection.rtl,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ColoredBox(
                        color: previewing
                            ? (widget.backgroundColor ??
                                const Color(0xFF15151A))
                            : const Color(0x00000000),
                        child: Padding(
                          padding: stagePadding,
                          child: DeviceStage(
                            controller: controller,
                            keyboardOverlap: typingInTools
                                ? 0
                                : math.max(0.0, keyboard - belowStage),
                            keyboardShare:
                                typingInTools || constraints.maxHeight <= 0
                                    ? 0
                                    : keyboard / constraints.maxHeight,
                            child: widget.child,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: layout.sidebar ? layout.toolsExtent : null,
                      height: layout.sidebar ? null : layout.toolsExtent,
                      child: tools == null
                          ? null
                          : FocusScope(
                              node: _toolsFocus,
                              child: MediaQuery.removePadding(
                                context: context,
                                removeTop: !layout.sidebar,
                                removeRight: layout.sidebar,
                                child: _LabChrome(child: tools),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              Positioned.fill(
                child: _Chrome(
                  controller: controller,
                  showRestoreButton: widget.showRestoreButton,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

IconData _categoryIcon(DeviceCategory category) => switch (category) {
      DeviceCategory.phone => Icons.smartphone,
      DeviceCategory.foldable => Icons.book_outlined,
      DeviceCategory.tablet => Icons.tablet_mac,
      DeviceCategory.desktop => Icons.desktop_windows,
      DeviceCategory.watch => Icons.watch,
      DeviceCategory.tv => Icons.tv,
    };

class _CompactBar extends StatelessWidget {
  const _CompactBar({required this.controller});

  static const double wideBreakpoint = 640;

  static double heightFor(double width, double bottomInset) =>
      1 + (width >= wideBreakpoint ? 56 : 92) + bottomInset;

  final DeviceLabController controller;

  static IconData _postureIcon(FoldPosture posture) => switch (posture) {
        FoldPosture.flat => Icons.menu_book,
        FoldPosture.halfOpened => Icons.laptop,
        FoldPosture.folded => Icons.smartphone,
      };

  static FoldPosture _nextPosture(FoldPosture posture) => switch (posture) {
        FoldPosture.flat => FoldPosture.halfOpened,
        FoldPosture.halfOpened => FoldPosture.folded,
        FoldPosture.folded => FoldPosture.flat,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= _CompactBar.wideBreakpoint;
                final info = Expanded(child: _DeviceInfo(controller));
                final actions = [
                  IconButton(
                    tooltip: 'Rotate',
                    iconSize: 20,
                    onPressed: controller.canRotate
                        ? controller.toggleOrientation
                        : null,
                    icon: const Icon(Icons.screen_rotation),
                  ),
                  if (controller.canFold)
                    IconButton(
                      tooltip: 'Fold or unfold',
                      iconSize: 20,
                      onPressed: () => controller
                          .setPosture(_nextPosture(controller.posture)),
                      icon: Icon(_postureIcon(controller.posture)),
                    ),
                  IconButton(
                    tooltip: 'Show original screen',
                    iconSize: 20,
                    onPressed: () => controller.setPreviewing(false),
                    icon: const Icon(Icons.fullscreen),
                  ),
                  IconButton(
                    tooltip: 'Show options',
                    iconSize: 22,
                    onPressed: () => controller.setToolsVisible(true),
                    icon: const Icon(Icons.keyboard_arrow_up),
                  ),
                  const SizedBox(width: 4),
                ];

                if (wide) {
                  return SizedBox(
                    height: 56,
                    child: Row(
                      children: [
                        const SizedBox(width: 14),
                        _DeviceIcon(controller),
                        const SizedBox(width: 10),
                        info,
                        SizedBox(
                          width: math.min(300.0, constraints.maxWidth * 0.38),
                          child: ZoomControls(controller: controller),
                        ),
                        ...actions,
                      ],
                    ),
                  );
                }

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 52,
                      child: Row(
                        children: [
                          const SizedBox(width: 14),
                          _DeviceIcon(controller),
                          const SizedBox(width: 10),
                          info,
                          ...actions,
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 40,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: ZoomControls(controller: controller),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceIcon extends StatelessWidget {
  const _DeviceIcon(this.controller);

  final DeviceLabController controller;

  @override
  Widget build(BuildContext context) => Icon(
        _categoryIcon(
          controller.isFreeform
              ? DeviceCategory.desktop
              : controller.device.category,
        ),
        size: 18,
      );
}

class _DeviceInfo extends StatelessWidget {
  const _DeviceInfo(this.controller);

  final DeviceLabController controller;

  @override
  Widget build(BuildContext context) {
    final size = controller.logicalSize;
    final screen = controller.screen;
    final ppi = screen.ppi;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          controller.isFreeform ? 'Custom viewport' : controller.device.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        Text(
          '${controller.canFold && !controller.isFreeform ? '${postureLabel(controller.posture)}  ·  ' : ''}'
          '${size.width.toStringAsFixed(0)} × ${size.height.toStringAsFixed(0)} dp'
          '  ·  @${screen.pixelRatio}x'
          '${ppi == null ? '' : '  ·  ${ppi.round()} ppi'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11, color: muted),
        ),
      ],
    );
  }
}

class _Chrome extends StatelessWidget {
  const _Chrome({required this.controller, required this.showRestoreButton});

  final DeviceLabController controller;
  final bool showRestoreButton;

  @override
  Widget build(BuildContext context) {
    if (!controller.previewing) {
      if (!showRestoreButton) return const SizedBox.shrink();
      return _RestoreLayer(controller: controller);
    }
    return const SizedBox.shrink();
  }
}

class _RestoreLayer extends StatefulWidget {
  const _RestoreLayer({required this.controller});

  final DeviceLabController controller;

  @override
  State<_RestoreLayer> createState() => _RestoreLayerState();
}

class _RestoreLayerState extends State<_RestoreLayer> {
  bool _dragging = false;

  Alignment get _alignment => widget.controller.restoreAlignment;

  void _moveTo(Offset globalPosition) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || box.size.isEmpty) return;
    final local = box.globalToLocal(globalPosition);
    widget.controller.setRestoreAlignment(
      Alignment(
        (local.dx / box.size.width * 2 - 1).clamp(-1.0, 1.0),
        (local.dy / box.size.height * 2 - 1).clamp(-1.0, 1.0),
      ),
    );
  }

  static Alignment _dock(Alignment a) =>
      Alignment(a.x < 0 ? -1 : 1, a.y < 0 ? -1 : 1);

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: AnimatedAlign(
            alignment: _alignment,
            duration:
                _dragging ? Duration.zero : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: GestureDetector(
              onPanStart: (d) {
                setState(() => _dragging = true);
                _moveTo(d.globalPosition);
              },
              onPanUpdate: (d) => _moveTo(d.globalPosition),
              onPanEnd: (_) {
                widget.controller.setRestoreAlignment(_dock(_alignment));
                setState(() => _dragging = false);
              },
              child: _RestorePill(
                onTap: () => widget.controller.setPreviewing(true),
              ),
            ),
          ),
        ),
      );
}

class _RestorePill extends StatelessWidget {
  const _RestorePill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFF3D5AFE),
        shape: const StadiumBorder(),
        elevation: 8,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.phonelink, size: 17, color: Color(0xFFFFFFFF)),
                SizedBox(width: 8),
                DefaultTextStyle(
                  style: TextStyle(
                    color: Color(0xFFFFFFFF),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                  child: Text('Device Lab'),
                ),
              ],
            ),
          ),
        ),
      );
}

bool get isDeviceLabAvailable => !kReleaseMode;
