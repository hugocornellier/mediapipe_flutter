import 'dart:async';
import 'dart:ui' as ui;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import 'catalog.dart';
import 'gallery_theme.dart';
import 'live/task_settings.dart';
import 'live/task_settings_panel.dart';
import 'main.dart';
import 'track/tracker_controller.dart';
import 'ui/components.dart';
import 'ui/design.dart';
import 'ui/workspace.dart';

/// Mask Tracker on the bundled clip: the first frame is shown paused, a tap
/// adds the object under it, a drag adds the object in the box drawn, and
/// Play tracks the clip's frames in order, each object's mask drawn in its
/// own color.
///
/// The page opens the task on the CPU with a mask per object, and leaves out
/// what the task also takes: strokes, points outside an object, a new
/// selection for a tracked object, and the color-coded mask. It plays the
/// bundled clip only, forwards only: the task takes no rotation, and its
/// timestamps cannot go back, so Reset is the way to the first frame.
class MaskTrackerPage extends StatefulWidget {
  const MaskTrackerPage({
    super.key,
    required this.task,
    required this.assets,
    this.onOpenMenu,
    this.openTracker,
  });

  final GalleryTask task;
  final GalleryAssets assets;
  final VoidCallback? onOpenMenu;

  /// Opens the task in place of `MaskTracker.create`, for tests, which run
  /// the page on a fake backend.
  final Future<MaskTracker> Function()? openTracker;

  @override
  State<MaskTrackerPage> createState() => _MaskTrackerPageState();
}

class _MaskTrackerPageState extends State<MaskTrackerPage>
    with RevisionedState {
  late final TrackerController _controller;
  late final _values = TaskSettingValues(widget.task.runtimeId);

  /// Where the pointer went down, and the drag from there while one is
  /// drawn, in the canvas's own pixels.
  Offset? _down;
  Offset? _dragFrom;
  Offset? _dragTo;

  /// A drag whose box is narrower or shorter than this share of the frame is
  /// taken as a point where it began: the tracker refuses a box without
  /// width or height.
  static const _smallestBox = 0.01;

  @override
  void initState() {
    super.initState();
    _controller = TrackerController(
      openTracker:
          widget.openTracker ??
          () =>
              MaskTracker.create(MaskTrackerOptions(model: widget.task.model)),
      path: widget.assets.path(widget.task.sample),
      name: widget.task.sample,
    )..addListener(_onChanged);
    unawaited(_controller.open());
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {
      // The canvas drops its gesture handlers once nothing can be selected,
      // so a drag in progress then never ends: its box goes with them.
      if (!_controller.canSelect) _down = _dragFrom = _dragTo = null;
    });
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  NormalizedKeypoint _pointFor(Offset local, Size size) => NormalizedKeypoint(
    x: (local.dx / size.width).clamp(0.0, 1.0),
    y: (local.dy / size.height).clamp(0.0, 1.0),
  );

  void _endDrag(Size size) {
    final from = _dragFrom;
    final to = _dragTo;
    setState(() => _down = _dragFrom = _dragTo = null);
    if (from == null || to == null) return;
    final a = _pointFor(from, size);
    final b = _pointFor(to, size);
    final box = RectF(
      left: a.x < b.x ? a.x : b.x,
      top: a.y < b.y ? a.y : b.y,
      right: a.x < b.x ? b.x : a.x,
      bottom: a.y < b.y ? b.y : a.y,
    );
    _controller.select(
      box.width < _smallestBox || box.height < _smallestBox
          ? ObjectSelection(positivePoints: [a])
          : ObjectSelection(box: box),
    );
  }

  String _hint() {
    final controller = _controller;
    if (controller.done) return 'The clip has ended. Reset to start again.';
    if (controller.entries.length >= TrackerController.maxObjects) {
      return 'This page tracks ${TrackerController.maxObjects} objects at '
          'most.';
    }
    return 'Tap an object, or drag a box around it, to track it.';
  }

  static String _count(int count, String noun) =>
      '$count $noun${count == 1 ? '' : 's'}';

  String _stateOf(TrackedEntry entry) {
    if (entry.lost) return 'Lost';
    if (entry.share case final share?) {
      return '${(share * 100).toStringAsFixed(1)}% of the frame';
    }
    return _controller.done
        ? 'Added after the last frame'
        : 'From the next frame';
  }

  // The page opens the task on the CPU, the one delegate the package offers
  // for it, and with the one model the package pins.
  Widget _panel() => TaskSettingsPanel(
    settings: const [],
    values: _values,
    delegates: const [Delegate.cpu],
    delegate: Delegate.cpu,
    enabled: !_controller.loading,
    onChanged: (_, _) {},
    onDelegate: (_) {},
    models: const [],
    model: null,
    uploaded: null,
    modelStatus: null,
    onModel: (_) {},
    onUpload: null,
    bundledModel: widget.task.modelFile,
  );

  Widget _canvas(TrackerController controller, ui.Size frame) => Center(
    child: AspectRatio(
      aspectRatio: frame.width / frame.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final selecting = controller.canSelect;
          return GestureDetector(
            key: const ValueKey('track-canvas'),
            // Pointer events carry where the user pressed; a tap that
            // arrives through semantics has no position.
            excludeFromSemantics: true,
            // A press that moves less than the framework's drag distance
            // ends as a tap, and one that moves further as a drag.
            onTapUp: selecting
                ? (details) => controller.select(
                    ObjectSelection(
                      positivePoints: [_pointFor(details.localPosition, size)],
                    ),
                  )
                : null,
            onPanDown: selecting
                ? (details) => _down = details.localPosition
                : null,
            onPanStart: selecting
                ? (details) => setState(() {
                    _dragFrom = _down ?? details.localPosition;
                    _dragTo = details.localPosition;
                  })
                : null,
            onPanUpdate: selecting
                ? (details) => setState(() => _dragTo = details.localPosition)
                : null,
            onPanEnd: selecting ? (_) => _endDrag(size) : null,
            onPanCancel: selecting
                ? () => setState(() => _down = _dragFrom = _dragTo = null)
                : null,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RawImage(image: controller.picture, fit: BoxFit.fill),
                if (controller.overlay case final overlay?)
                  RawImage(
                    key: const ValueKey('track-overlay'),
                    image: overlay,
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.low,
                  ),
                if ((_dragFrom, _dragTo) case (final from?, final to?))
                  CustomPaint(
                    key: const ValueKey('track-box'),
                    painter: _BoxPainter(Rect.fromPoints(from, to)),
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = GalleryColors.of(context);
    final controller = _controller;
    final error = controller.error;
    final failure = controller.failure;
    final frame = controller.frameSize;
    final entries = controller.entries;
    return TaskWorkspace(
      title: widget.task.title,
      onOpenMenu: widget.onOpenMenu,
      // Rebuilt with the page, so the sheet shows the current values.
      settings: ListenableBuilder(
        listenable: revision,
        builder: (context, _) => _panel(),
      ),
      children: [
        TaskToolbar(task: widget.task),
        FeedFrame(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Opening the task or the clip failed: nothing to draw on.
              if (error != null)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      error,
                      key: const ValueKey('track-error'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFFF0F3F2)),
                    ),
                  ),
                )
              else if (controller.picture == null || frame == null)
                const Center(child: CircularProgressIndicator())
              else
                _canvas(controller, frame),
              // A call failed: the frame and the objects stay.
              if (error == null && failure != null)
                Positioned(
                  left: 14,
                  right: 14,
                  top: 14,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xDD101715),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Text(
                          'Tracking failed: $failure',
                          key: const ValueKey('track-failure'),
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xFFF0F3F2)),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 14,
                bottom: 14,
                child: Row(
                  children: [
                    if (controller.playing)
                      FeedButton(
                        icon: LucideIcons.pause,
                        tooltip: 'Pause',
                        onPressed: controller.pause,
                      )
                    else
                      FeedButton(
                        icon: LucideIcons.play,
                        tooltip: 'Play',
                        onPressed: controller.canPlay ? controller.play : null,
                      ),
                    const SizedBox(width: 7),
                    FeedButton(
                      icon: LucideIcons.rotateCcw,
                      tooltip: 'Reset',
                      // Also the way to try again after the task or the
                      // clip failed to open.
                      onPressed: controller.loading
                          ? null
                          : () => unawaited(controller.reset()),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        FeedStatus(
          parts: [
            controller.name,
            '${_count(controller.frames, 'frame')}'
                '${controller.done ? ' done' : ''}',
            _count(entries.length, 'object'),
            if (controller.frames > 0) ...[
              // What the tracker reported, whatever the card lists.
              '${controller.reported} in the last result',
              '${controller.averageFrameMilliseconds.toStringAsFixed(1)} ms '
                  'per frame',
            ],
            if (controller.duplicates > 0) '${controller.duplicates} repeated',
          ],
          delegate: 'CPU',
        ),
        const SizedBox(height: 11),
        OutputCard(
          title: 'Objects',
          count: entries.isEmpty ? null : _count(entries.length, 'object'),
          empty: _hint(),
          child: entries.isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final entry in entries)
                      Row(
                        key: ValueKey('track-object-${entry.id}'),
                        children: [
                          StatusDot(color: entry.color),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Object ${entry.id}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: c.text,
                                fontSize: Sizes.sm,
                              ),
                            ),
                          ),
                          Flexible(
                            child: Text(
                              _stateOf(entry),
                              key: ValueKey('track-object-${entry.id}-state'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: c.muted,
                                fontSize: Sizes.sm,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          OutlineButton(
                            icon: LucideIcons.x,
                            tooltip: 'Remove object ${entry.id}',
                            bordered: false,
                            onPressed: () => controller.remove(entry.id),
                          ),
                        ],
                      ),
                    const SizedBox(height: 10),
                    Text(
                      _hint(),
                      style: TextStyle(color: c.muted, fontSize: Sizes.sm),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// The box being dragged, in the canvas's own pixels.
class _BoxPainter extends CustomPainter {
  const _BoxPainter(this.box);

  final Rect box;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRect(
        box,
        Paint()..color = GalleryTheme.accentLight.withValues(alpha: 0.15),
      )
      ..drawRect(
        box,
        Paint()
          ..color = GalleryTheme.accentLight
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
  }

  @override
  bool shouldRepaint(_BoxPainter oldDelegate) => oldDelegate.box != box;
}
