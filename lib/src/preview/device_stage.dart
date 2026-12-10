import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../model/device_spec.dart';
import '../model/quarter_turn.dart';
import 'device_body.dart';
import 'device_lab_controller.dart';

const _maxFitScale = 1.6;
const _floorScale = 0.05;
const _margin = 20.0;
const _panBarThickness = 14.0;

class DeviceStage extends StatefulWidget {
  const DeviceStage({
    super.key,
    required this.controller,
    required this.child,
    this.keyboardOverlap = 0,
    this.keyboardShare = 0,
  });

  final DeviceLabController controller;
  final Widget child;
  final double keyboardOverlap;
  final double keyboardShare;

  @override
  State<DeviceStage> createState() => _DeviceStageState();
}

class _DeviceStageState extends State<DeviceStage> {
  Offset _pan = Offset.zero;
  Object? _content;

  static Offset _clampPan(Offset pan, Size overflow) => Offset(
        pan.dx.clamp(-overflow.width / 2, overflow.width / 2),
        pan.dy.clamp(-overflow.height / 2, overflow.height / 2),
      );

  void _panBy(Offset delta, Size overflow) => setState(
      () => _pan = _clampPan(_clampPan(_pan, overflow) + delta, overflow));

  void _onPointerSignal(PointerSignalEvent event, Size overflow) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (resolved) =>
          _panBy(-(resolved as PointerScrollEvent).scrollDelta, overflow),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final previewing = controller.previewing;
    final screen = controller.screen;
    final orientation = controller.orientation;
    final turns =
        previewing && orientation != screen.naturalOrientation ? 1 : 0;
    final frame = previewing && controller.showFrame
        ? controller.frame
        : DeviceFrame.none;
    final bezel = turns == 1 ? rotateInsetsCcw(frame.bezel) : frame.bezel;

    final content = (
      controller.device.id,
      orientation,
      controller.posture,
      controller.freeformSize,
    );
    if (content != _content) {
      _content = content;
      _pan = Offset.zero;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        final size = previewing ? controller.logicalSize : viewport;
        final outer = Size(
          size.width + bezel.horizontal,
          size.height + bezel.vertical,
        );
        final fitLimit = math.max(
          math.min(
            (viewport.width - 2 * _margin) / outer.width,
            (viewport.height - 2 * _margin) / outer.height,
          ),
          _floorScale,
        );
        final manual = controller.zoom;
        final scale = !previewing
            ? 1.0
            : manual == null
                ? math.min(fitLimit, _maxFitScale)
                : math.max(manual, _floorScale);
        if (previewing) {
          controller.reportStage(scale: scale, fitLimit: fitLimit);
        }

        double excess(double drawn, double available) {
          final value = drawn + 2 * _margin - available;
          return value > 0.5 ? value : 0.0;
        }

        final overflow = previewing
            ? Size(
                excess(outer.width * scale, viewport.width),
                excess(outer.height * scale, viewport.height),
              )
            : Size.zero;
        final pan = _clampPan(_pan, overflow);
        final screenBottom = viewport.height / 2 +
            pan.dy +
            (bezel.top + size.height - outer.height / 2) * scale;
        final keyboardTop = viewport.height - widget.keyboardOverlap;
        final covered = widget.keyboardOverlap > 0
            ? (screenBottom - keyboardTop) / scale
            : 0.0;
        final keyboard = previewing
            ? math
                .max(covered, widget.keyboardShare * size.height)
                .clamp(0.0, size.height)
            : 0.0;

        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Listener(
                onPointerSignal: overflow == Size.zero
                    ? null
                    : (event) => _onPointerSignal(event, overflow),
                child: OverflowBox(
                  minWidth: outer.width,
                  maxWidth: outer.width,
                  minHeight: outer.height,
                  maxHeight: outer.height,
                  child: Transform.translate(
                    offset: pan,
                    child: Transform.scale(
                      scale: scale,
                      child: StageKeyboard(
                        height: keyboard,
                        child: _Frame(
                          frame: frame,
                          bezel: bezel,
                          turns: turns,
                          controller: controller,
                          screen: screen,
                          orientation: orientation,
                          size: size,
                          previewing: previewing,
                          child: widget.child,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (overflow.height > 0)
                _PanBar(
                  axis: Axis.vertical,
                  viewport: viewport.height,
                  overflow: overflow.height,
                  pan: pan.dy,
                  inset: overflow.width > 0 ? _panBarThickness : 0,
                  onPan: (d) => _panBy(Offset(0, d), overflow),
                ),
              if (overflow.width > 0)
                _PanBar(
                  axis: Axis.horizontal,
                  viewport: viewport.width,
                  overflow: overflow.width,
                  pan: pan.dx,
                  inset: overflow.height > 0 ? _panBarThickness : 0,
                  onPan: (d) => _panBy(Offset(d, 0), overflow),
                ),
            ],
          ),
        );
      },
    );
  }
}

class StageKeyboard extends InheritedWidget {
  const StageKeyboard({super.key, required this.height, required super.child});

  final double height;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StageKeyboard>()?.height ?? 0;

  @override
  bool updateShouldNotify(StageKeyboard oldWidget) =>
      oldWidget.height != height;
}

class _PanBar extends StatelessWidget {
  const _PanBar({
    required this.axis,
    required this.viewport,
    required this.overflow,
    required this.pan,
    required this.inset,
    required this.onPan,
  });

  final Axis axis;
  final double viewport;
  final double overflow;
  final double pan;
  final double inset;
  final ValueChanged<double> onPan;

  @override
  Widget build(BuildContext context) {
    final vertical = axis == Axis.vertical;
    return Positioned(
      top: vertical ? 0 : null,
      left: vertical ? null : 0,
      right: vertical ? 0 : inset,
      bottom: vertical ? inset : 0,
      width: vertical ? _panBarThickness : null,
      height: vertical ? null : _panBarThickness,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final track = vertical ? constraints.maxHeight : constraints.maxWidth;
          final thumb = math.min(
            track,
            math.max(32.0, track * viewport / (viewport + overflow)),
          );
          final travel = track - thumb;
          final progress = ((overflow / 2 - pan) / overflow).clamp(0.0, 1.0);
          void drag(double delta) {
            if (travel > 0) onPan(-delta / travel * overflow);
          }

          return Semantics(
            container: true,
            label: vertical
                ? 'Pan preview vertically'
                : 'Pan preview horizontally',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: vertical ? (d) => drag(d.delta.dy) : null,
              onHorizontalDragUpdate: vertical ? null : (d) => drag(d.delta.dx),
              child: ColoredBox(
                color: const Color(0x33000000),
                child: Stack(
                  children: [
                    Positioned(
                      top: vertical ? progress * travel : 3,
                      left: vertical ? 3 : progress * travel,
                      width: vertical ? _panBarThickness - 6 : thumb,
                      height: vertical ? thumb : _panBarThickness - 6,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(0xB3FFFFFF),
                          borderRadius: BorderRadius.all(Radius.circular(4)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({
    required this.frame,
    required this.bezel,
    required this.turns,
    required this.controller,
    required this.screen,
    required this.orientation,
    required this.size,
    required this.previewing,
    required this.child,
  });

  final DeviceFrame frame;
  final EdgeInsets bezel;
  final int turns;
  final DeviceLabController controller;
  final DeviceScreen screen;
  final Orientation orientation;
  final Size size;
  final bool previewing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final decorated = previewing && controller.showFrame;
    final cutoutRects =
        decorated ? screen.cutoutRectsFor(orientation) : const <Rect>[];

    return CustomPaint(
      painter: DeviceBodyPainter(frame: frame, turns: turns),
      child: Padding(
        padding: bezel,
        child: ClipRRect(
          borderRadius: decorated
              ? screen.borderRadiusFor(orientation)
              : BorderRadius.zero,
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                child,
                if (previewing && controller.showSafeAreas)
                  _SafeAreaOverlay(
                    padding: controller.isFreeform
                        ? EdgeInsets.zero
                        : screen.paddingFor(orientation),
                  ),
                if (decorated)
                  for (var i = 0; i < cutoutRects.length; i++)
                    _CutoutOverlay(
                      shape: screen.cutouts[i].shape,
                      rect: cutoutRects[i],
                    ),
                if (decorated && screen.hinge != null)
                  _HingeOverlay(
                    hinge: screen.hinge!,
                    posture: controller.posture,
                    axis: screen.hingeAxisFor(orientation),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SafeAreaOverlay extends StatelessWidget {
  const _SafeAreaOverlay({required this.padding});

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(
          painter: _SafeAreaPainter(padding),
          size: Size.infinite,
        ),
      );
}

class _SafeAreaPainter extends CustomPainter {
  const _SafeAreaPainter(this.padding);

  final EdgeInsets padding;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = const Color(0x2600E5FF);
    final rect = Offset.zero & size;
    final inner = padding.deflateRect(rect);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(rect),
        Path()..addRect(inner),
      ),
      fill,
    );
    canvas.drawRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x9900E5FF),
    );
  }

  @override
  bool shouldRepaint(_SafeAreaPainter old) => old.padding != padding;
}

class _CutoutOverlay extends StatelessWidget {
  const _CutoutOverlay({required this.shape, required this.rect});

  final CutoutShape shape;
  final Rect rect;

  @override
  Widget build(BuildContext context) => Positioned.fromRect(
        rect: rect,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFF000000),
              borderRadius: BorderRadius.circular(
                switch (shape) {
                  CutoutShape.notch => 16,
                  CutoutShape.none => 0,
                  _ => rect.shortestSide / 2,
                },
              ),
            ),
          ),
        ),
      );
}

class _HingeOverlay extends StatelessWidget {
  const _HingeOverlay({
    required this.hinge,
    required this.posture,
    required this.axis,
  });

  final HingeSpec hinge;
  final FoldPosture posture;
  final Axis axis;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(
          painter: _HingePainter(hinge, posture, axis),
          size: Size.infinite,
        ),
      );
}

class _HingePainter extends CustomPainter {
  const _HingePainter(this.hinge, this.posture, this.axis);

  final HingeSpec hinge;
  final FoldPosture posture;
  final Axis axis;

  @override
  void paint(Canvas canvas, Size size) {
    final vertical = axis == Axis.vertical;
    final width = hinge.thickness > 0 ? hinge.thickness : 16.0;
    final strength = posture == FoldPosture.halfOpened ? 1.8 : 1.0;
    final center = size.center(Offset.zero);
    final rect = vertical
        ? Rect.fromCenter(center: center, width: width, height: size.height)
        : Rect.fromCenter(center: center, width: size.width, height: width);
    final valley = Color.fromRGBO(0, 0, 0, (0.16 * strength).clamp(0.0, 1.0));
    final ridge =
        Color.fromRGBO(255, 255, 255, (0.10 * strength).clamp(0.0, 1.0));
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: vertical ? Alignment.centerLeft : Alignment.topCenter,
          end: vertical ? Alignment.centerRight : Alignment.bottomCenter,
          colors: [
            const Color(0x00000000),
            valley,
            ridge,
            const Color(0x00000000),
          ],
          stops: const [0, 0.46, 0.54, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_HingePainter old) =>
      old.posture != posture || old.hinge != hinge || old.axis != axis;
}
