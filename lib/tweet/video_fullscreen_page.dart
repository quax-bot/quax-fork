import 'package:better_player_plus/better_player_plus.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Shows [player] in full screen, and turns the screen to the orientation of its video.
///
/// The screen only turns while this page hides the feed: Flutter does not lay out what an opaque
/// page hides, so the feed keeps its layout, and the post of the video is not destroyed.
class VideoFullscreenPage extends StatefulWidget {
  final BetterPlayerControllerProvider player;
  final Animation<double> animation;

  /// Runs when another page covers this one.
  final Animation<double> coveringAnimation;

  /// What the player asks Android for once this page starts to close. The player takes this list before
  /// the orientation of the feed is known, so this page fills it, and empties it once closed.
  final List<DeviceOrientation> orientationsWhileClosing;

  const VideoFullscreenPage({
    super.key,
    required this.player,
    required this.animation,
    required this.coveringAnimation,
    required this.orientationsWhileClosing,
  });

  @override
  State<VideoFullscreenPage> createState() => _VideoFullscreenPageState();
}

class _VideoFullscreenPageState extends State<VideoFullscreenPage> {
  late final _videoOrientation = _orientationOf(widget.player.controller);
  Orientation? _feedOrientation;
  bool _restoringOrientation = false;
  bool _isClosing = false;

  /// Android stretches the last frame when the screen turns, so the page is all black until it has turned.
  bool _isTurning = false;

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_onAnimationStatus);
    widget.coveringAnimation.addStatusListener(_onCoveringStatus);
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final orientation = MediaQuery.orientationOf(context);
    if (_feedOrientation == null) {
      _feedOrientation = orientation;
      widget.orientationsWhileClosing.addAll(_deviceOrientations(orientation));
      _isTurning = orientation != _videoOrientation;
    } else if (_restoringOrientation && orientation == _feedOrientation) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close());
    } else if (orientation == _videoOrientation) {
      _isTurning = false;
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onAnimationStatus);
    widget.coveringAnimation.removeStatusListener(_onCoveringStatus);
    widget.orientationsWhileClosing.clear();
    _releaseOrientation();
    super.dispose();
  }

  void _open() {
    if (!_isShown) return;
    // Flutter only does it at the end of the opening animation, which this page does not show
    ModalRoute.of(context)!.overlayEntries.first.opaque = true;
    _turnScreen(_videoOrientation);
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.reverse) return;
    setState(() => _isClosing = true);
    // The screen may not have turned yet if the page closes right after it opened
    _requestOrientation(_feedOrientation!);
  }

  void _onCoveringStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _releaseOrientation();
    } else if (status == AnimationStatus.dismissed) {
      _turnScreen(_videoOrientation);
    }
  }

  /// Returns whether the screen has to turn.
  Future<bool> _turnScreen(Orientation orientation) async {
    final canTurn = await _obeysOrientationRequests();
    if (!mounted || !_isShown) return false;
    final mustTurn = canTurn && MediaQuery.orientationOf(context) != orientation;
    setState(() => _isTurning = mustTurn);
    await WidgetsBinding.instance.endOfFrame;
    if (_isShown) _requestOrientation(orientation);
    return mustTurn;
  }

  /// Only the first back press waits for the screen: a second one closes the page, in case it never turns.
  bool _mustRestoreOrientation(BuildContext context) =>
      !_restoringOrientation && MediaQuery.orientationOf(context) != _feedOrientation;

  Future<void> _restoreFeedOrientation() async {
    setState(() => _restoringOrientation = true);
    if (!await _turnScreen(_feedOrientation!)) _close();
  }

  bool get _isShown => mounted && (ModalRoute.of(context)?.isCurrent ?? false);

  void _close() {
    if (_isShown) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    if (_isClosing) return const SizedBox.shrink();
    return PopScope(
      canPop: !_mustRestoreOrientation(context),
      onPopInvokedWithResult: (didPop, _) => didPop ? null : _restoreFeedOrientation(),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: Colors.black,
        // A touch shows the video, in case the screen never turns
        body: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _isTurning ? (_) => setState(() => _isTurning = false) : null,
          child: Opacity(
            opacity: _isTurning ? 0 : 1,
            child: SizedBox.expand(child: widget.player),
          ),
        ),
      ),
    );
  }
}

Orientation _orientationOf(BetterPlayerController controller) {
  final aspectRatio = controller.videoPlayerController?.value.aspectRatio ?? 1.0;
  return aspectRatio >= 1.0 ? Orientation.landscape : Orientation.portrait;
}

Future<bool> _obeysOrientationRequests() async =>
    await const MethodChannel('browser_resolver').invokeMethod<bool>('obeysOrientationRequests') ?? false;

void _requestOrientation(Orientation orientation) =>
    SystemChrome.setPreferredOrientations(_deviceOrientations(orientation));

void _releaseOrientation() => SystemChrome.setPreferredOrientations(const []);

List<DeviceOrientation> _deviceOrientations(Orientation orientation) => switch (orientation) {
  Orientation.portrait => const [DeviceOrientation.portraitUp],
  Orientation.landscape => const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
};
