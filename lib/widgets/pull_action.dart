import 'dart:async';

import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';

/// What the pill says: while pulling, once far enough, while [PullAction.onPull]
/// runs and after it succeeded; a stage without words shows no pill.
typedef PullLabels = ({
  String pull,
  String release,
  String? running,
  String? done,
});

/// A long pull down [child] runs [onPull]; a pill under the bar says what the
/// pull will do, and the content steps down under it. Any vertical scroll in
/// [child] takes the pull, nested ones included, and scrolls even when its
/// content fits.
class PullAction extends StatefulWidget {
  const PullAction({
    super.key,
    required this.labels,
    required this.onPull,
    required this.child,
  });

  final PullLabels labels;

  /// Whether the action succeeded, which shows [PullLabels.done].
  final Future<bool> Function() onPull;
  final Widget child;

  @override
  State<PullAction> createState() => _PullActionState();
}

enum _PullStage { pulling, armed, updating, updated }

class _PullActionState extends State<PullAction> {
  static const _updatedHold = Duration(milliseconds: 1600);
  static const _pillRoom = 48.0;

  /// How far past the top a finger drags before the pill shows: a touch, or
  /// a scroll that starts at the top, is not yet a pull.
  static const _revealAfter = 16.0;
  static const _armAfter = 64.0;

  _PullStage? _stage;
  double _pulled = 0;
  double _maxPull = 0;
  bool _running = false;
  Timer? _updatedTimer;

  @override
  void dispose() {
    _updatedTimer?.cancel();
    super.dispose();
  }

  void _setStage(_PullStage? stage) {
    if (stage != _stage) {
      setState(() => _stage = stage);
    }
  }

  void _resetPull() {
    _pulled = 0;
    _maxPull = 0;
    _setStage(null);
  }

  void _pullTo(double pulled) {
    _pulled = pulled;
    if (pulled > _maxPull) {
      _maxPull = pulled;
    }
    _setStage(
      pulled >= _armAfter
          ? _PullStage.armed
          : (pulled >= _revealAfter ? _PullStage.pulling : null),
    );
  }

  bool _onScroll(ScrollNotification notification) {
    if (_running || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is ScrollStartNotification) {
      _pulled = 0;
      _maxPull = 0;
    } else if (notification is OverscrollNotification) {
      if (notification.dragDetails != null && notification.overscroll < 0) {
        _pullTo(_pulled - notification.overscroll);
      } else if (notification.overscroll > 0) {
        _resetPull();
      }
    } else if (notification is ScrollUpdateNotification) {
      final metrics = notification.metrics;
      if (metrics.pixels < metrics.minScrollExtent) {
        _pullTo(metrics.minScrollExtent - metrics.pixels);
      } else if ((notification.scrollDelta ?? 0) > 0) {
        _resetPull();
      }
    } else if (notification is ScrollEndNotification) {
      final submit = _maxPull >= _armAfter;
      _pulled = 0;
      _maxPull = 0;
      if (submit) {
        unawaited(_run());
      } else {
        _setStage(null);
      }
    }
    return false;
  }

  Future<void> _run() async {
    if (_running) {
      return;
    }
    _running = true;
    _setStage(_PullStage.updating);
    final done = await widget.onPull();
    _running = false;
    if (!mounted) {
      return;
    }
    _updatedTimer?.cancel();
    if (!done || widget.labels.done == null) {
      _setStage(null);
      return;
    }
    _setStage(_PullStage.updated);
    _updatedTimer = Timer(_updatedHold, () {
      if (mounted && _stage == _PullStage.updated) {
        _setStage(null);
      }
    });
  }

  String? _labelOf(_PullStage stage) => switch (stage) {
    _PullStage.pulling => widget.labels.pull,
    _PullStage.armed => widget.labels.release,
    _PullStage.updating => widget.labels.running,
    _PullStage.updated => widget.labels.done,
  };

  @override
  Widget build(BuildContext context) {
    final stage = _stage;
    final shown = stage == _PullStage.pulling && _pulled < _revealAfter
        ? null
        : stage;
    final label = shown == null ? null : _labelOf(shown);
    final motion = context.motionDuration(const Duration(milliseconds: 220));
    return Stack(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(end: label == null ? 0 : _pillRoom),
          duration: motion,
          curve: Curves.easeOutCubic,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                physics: AlwaysScrollableScrollPhysics(
                  parent: ScrollConfiguration.of(
                    context,
                  ).getScrollPhysics(context),
                ),
                overscroll: false,
              ),
              child: widget.child,
            ),
          ),
          // A translation moves the cards without laying the list out again.
          builder: (_, shift, child) => ClipRect(
            child: Transform.translate(
              offset: Offset(0, shift),
              child: child,
            ),
          ),
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 8,
          left: 16,
          right: 16,
          child: IgnorePointer(
            child: Center(
              child: AnimatedSwitcher(
                duration: motion,
                child: shown == null || label == null
                    ? const SizedBox.shrink()
                    : _PullPill(
                        key: ValueKey(shown),
                        stage: shown,
                        label: label,
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PullPill extends StatelessWidget {
  const _PullPill({super.key, required this.stage, required this.label});

  final _PullStage stage;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final style = AppTextStyle.footnote
        .of(context, emphasized: true)
        .copyWith(color: colorScheme.onSurface);
    final Widget icon = switch (stage) {
      _PullStage.updating => const ActivityIndicator(size: 16),
      _PullStage.updated => GlyphIcon(
        AppGlyphs.check,
        size: 18,
        color: colorScheme.success,
      ),
      _ => GlyphIcon(
        AppGlyphs.refresh,
        size: 18,
        color: stage == _PullStage.armed
            ? colorScheme.primary
            : colorScheme.onSurfaceVariant,
      ),
    };
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.full,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            SizedBox.square(dimension: 18, child: Center(child: icon)),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
