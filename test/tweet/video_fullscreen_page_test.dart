// ignore_for_file: implementation_imports
import 'package:better_player_plus/better_player_plus.dart';
import 'package:better_player_plus/src/video_player/video_player.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/tweet/video_fullscreen_page.dart';

import '../ui/pump_app.dart';

const _phone = Size(400, 800);
const _tablet = Size(800, 1200);
const _landscapeVideo = Size(1280, 720);
const _portraitVideo = Size(720, 1280);

/// Posts get taller in landscape, which pushes the post of the video out of the list.
const _postHeightPerWidth = 0.5;

class _FakeVideo extends Fake implements VideoPlayerController {
  @override
  final VideoPlayerValue value;

  _FakeVideo(Size size) : value = VideoPlayerValue(duration: const Duration(minutes: 1), size: size);
}

class _FakePlayer extends Fake implements BetterPlayerController {
  @override
  final VideoPlayerController videoPlayerController;

  _FakePlayer(Size size) : videoPlayerController = _FakeVideo(size);
}

/// The screen of a device, which turns when the app asks for it if [obeys].
class _Screen {
  final WidgetTester tester;
  final bool obeys;
  final bool saysItObeys;
  final requests = <List<dynamic>>[];
  final showedVideoOnTurn = <bool>[];

  _Screen(this.tester, Size size, {this.obeys = true, bool? saysItObeys}) : saysItObeys = saysItObeys ?? obeys {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    _mock(SystemChannels.platform, (call) {
      if (call.method == 'SystemChrome.setPreferredOrientations') _onRequest(call.arguments as List);
      return null;
    });
    _mock(const MethodChannel('browser_resolver'), (_) => this.saysItObeys);
  }

  bool get isLandscape => tester.view.physicalSize.width > tester.view.physicalSize.height;

  void turn() => tester.view.physicalSize = tester.view.physicalSize.flipped;

  void _mock(MethodChannel channel, Object? Function(MethodCall) onCall) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => onCall(call));
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  void _onRequest(List<dynamic> orientations) {
    requests.add(orientations);
    if (orientations.isEmpty) return;
    final wantsLandscape = orientations.contains('DeviceOrientation.landscapeLeft');
    if (obeys && wantsLandscape != isLandscape) {
      showedVideoOnTurn.add(_isVideoShown());
      turn();
    }
  }
}

class _VideoPost extends StatefulWidget {
  final VoidCallback onDestroyed;

  const _VideoPost({required this.onDestroyed});

  @override
  State<_VideoPost> createState() => _VideoPostState();
}

class _VideoPostState extends State<_VideoPost> {
  @override
  void dispose() {
    widget.onDestroyed();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Text('Video post');
}

Widget _feed({required VoidCallback onVideoPostDestroyed}) => LayoutBuilder(
  builder: (context, constraints) => ListView.builder(
    itemBuilder: (_, index) => SizedBox(
      height: constraints.maxWidth * _postHeightPerWidth,
      child: index == 3 ? _VideoPost(onDestroyed: onVideoPostDestroyed) : Text('Post $index'),
    ),
  ),
);

/// Opens the page like the player does, without waiting for the end of the route's animation.
Future<void> _openFullscreen(
  WidgetTester tester,
  Size video, {
  List<DeviceOrientation>? orientationsWhileClosing,
}) async {
  Navigator.of(tester.element(find.byType(Scaffold))).push(
    PageRouteBuilder<void>(
      pageBuilder: (_, animation, coveringAnimation) => VideoFullscreenPage(
        player: BetterPlayerControllerProvider(
          controller: _FakePlayer(video),
          child: const SizedBox.expand(key: Key('player')),
        ),
        animation: animation,
        coveringAnimation: coveringAnimation,
        orientationsWhileClosing: orientationsWhileClosing ?? [],
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Draws the frames the page waits for, while no time passes.
Future<void> _pumpFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 5; frame++) {
    await tester.pump();
  }
}

final _page = find.byType(VideoFullscreenPage);
final _player = find.byKey(const Key('player'));

bool _isVideoShown() => _player.evaluate().single.findAncestorWidgetOfExactType<Opacity>()!.opacity == 1;

void main() {
  for (final (device, size) in [('phone', _phone), ('tablet', _tablet)]) {
    testWidgets('Should turn the screen of a $device for a landscape video, and back before the feed shows', (
      tester,
    ) async {
      final screen = _Screen(tester, size);
      var destroyed = false;
      await pumpInApp(tester, _feed(onVideoPostDestroyed: () => destroyed = true));

      await _openFullscreen(tester, _landscapeVideo);
      await tester.pumpAndSettle();

      expect(screen.isLandscape, isTrue, reason: 'The whole screen should turn, for the other apps to turn too');
      expect(destroyed, isFalse, reason: 'The post of the video should survive the rotation of the screen');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(_page, findsNothing, reason: 'Back should leave full screen in one press');
      expect(screen.isLandscape, isFalse, reason: 'The feed should show in the orientation it had');
      expect(destroyed, isFalse, reason: 'The post of the video should still be there on the way back');
    });
  }

  testWidgets('Should turn a landscape screen for a portrait video, and back', (tester) async {
    final screen = _Screen(tester, _phone.flipped);
    await pumpInApp(tester, const Text('Feed'));
    await _openFullscreen(tester, _portraitVideo);
    await tester.pumpAndSettle();
    expect(screen.isLandscape, isFalse, reason: 'A portrait video should fill the screen');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(screen.isLandscape, isTrue, reason: 'The feed should show in the orientation it had');
  });

  testWidgets('Should open and close full screen at once', (tester) async {
    final screen = _Screen(tester, _phone);
    await pumpInApp(tester, const Text('Feed'));
    await _openFullscreen(tester, _landscapeVideo);
    await _pumpFrames(tester);
    expect(screen.isLandscape, isTrue, reason: 'The screen should turn without waiting for an animation');
    expect(tester.getSize(_player), _phone.flipped, reason: 'The video should fill the turned screen');

    await tester.binding.handlePopRoute();
    await _pumpFrames(tester);
    expect(_player, findsNothing, reason: 'The feed should show as soon as the screen has turned back');
    await tester.pumpAndSettle();
  });

  testWidgets('Should be all black while the screen turns', (tester) async {
    final screen = _Screen(tester, _phone);
    await pumpInApp(tester, const Text('Feed'));
    await _openFullscreen(tester, _landscapeVideo);
    await tester.pumpAndSettle();
    expect(screen.showedVideoOnTurn, [false], reason: 'Android would stretch the video while the screen turns');
    expect(_isVideoShown(), isTrue, reason: 'The video should show once the screen has turned');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(screen.showedVideoOnTurn, [false, false], reason: 'Android would stretch the video on the way back too');
  });

  testWidgets('Should show the video when Android does not turn the screen', (tester) async {
    _Screen(tester, _tablet, obeys: false);
    await pumpInApp(tester, const Text('Feed'));
    await _openFullscreen(tester, _landscapeVideo);
    await tester.pumpAndSettle();
    expect(_isVideoShown(), isTrue, reason: 'The page should not wait for a rotation that never comes');
  });

  testWidgets('Should show the video on a touch when the screen unexpectedly does not turn', (tester) async {
    _Screen(tester, _phone, obeys: false, saysItObeys: true);
    await pumpInApp(tester, const Text('Feed'));
    await _openFullscreen(tester, _landscapeVideo);
    await tester.pumpAndSettle();
    expect(_isVideoShown(), isFalse, reason: 'The page should still wait for the screen');

    await tester.tapAt(const Offset(200, 400));
    await tester.pump();
    expect(_isVideoShown(), isTrue, reason: 'The user should not be stuck on a black screen');
  });

  testWidgets('Should give the feed its orientation back when closed before the screen turned', (tester) async {
    final screen = _Screen(tester, _phone, obeys: false);
    await pumpInApp(tester, const Text('Feed'));
    await _openFullscreen(tester, _landscapeVideo);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(screen.requests.last, [
      'DeviceOrientation.portraitUp',
    ], reason: 'A late rotation would turn the feed while it is visible');
    await tester.pumpAndSettle();
  });

  testWidgets('Should hold the orientation of the feed until the page is closed', (tester) async {
    _Screen(tester, _phone);
    final held = <DeviceOrientation>[];
    await pumpInApp(tester, const Text('Feed'));
    await _openFullscreen(tester, _landscapeVideo, orientationsWhileClosing: held);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(_page, findsOneWidget, reason: 'The closing animation should still run');
    expect(held, [DeviceOrientation.portraitUp], reason: 'The feed is visible, so it should not turn yet');
    await tester.pumpAndSettle();
    expect(held, isEmpty, reason: 'The screen should be free to turn once back in the feed');
  });

  testWidgets('Should free the screen while another page covers the video', (tester) async {
    final screen = _Screen(tester, _phone);
    await pumpInApp(tester, const Text('Feed'));
    await _openFullscreen(tester, _landscapeVideo);
    await tester.pumpAndSettle();
    final requests = screen.requests..clear();

    Navigator.of(tester.element(_page)).push(MaterialPageRoute<void>(builder: (_) => const Text('Link')));
    await tester.pumpAndSettle();
    expect(requests, [isEmpty], reason: 'The page of a link should not be stuck in the orientation of the video');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      requests.last,
      contains('DeviceOrientation.landscapeLeft'),
      reason: 'The video should turn the screen again',
    );
  });

  testWidgets('Should keep the screen in portrait for a portrait video', (tester) async {
    final screen = _Screen(tester, _phone);
    await pumpInApp(tester, const Text('Feed'));
    await _openFullscreen(tester, _portraitVideo);
    await tester.pumpAndSettle();

    expect(screen.isLandscape, isFalse, reason: 'A portrait video already fills a portrait screen');
  });

  testWidgets('Should keep the screen in landscape when it already is', (tester) async {
    final screen = _Screen(tester, _phone.flipped);
    await pumpInApp(tester, const Text('Feed'));
    await _openFullscreen(tester, _landscapeVideo);
    expect(screen.isLandscape, isTrue, reason: 'Turning to portrait first would lay out the feed again');
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(screen.isLandscape, isTrue, reason: 'The feed should show in the orientation it had');
  });

  testWidgets('Should leave full screen at once when Android does not turn the screen back', (tester) async {
    final screen = _Screen(tester, _tablet, obeys: false);
    await pumpInApp(tester, const Text('Feed'));
    await _openFullscreen(tester, _landscapeVideo);
    await tester.pumpAndSettle();
    // The user turns the device by hand
    screen.turn();
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_page, findsNothing, reason: 'Back should not wait for a rotation that never comes');
  });
}
