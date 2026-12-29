import 'package:clock/clock.dart';

/// The time of the app, which never goes back.
DateTime appTime() => _appClock.now();

final _appClock = AppClock();

/// A clock that starts at the time of the phone and never goes back, even when the phone is set back.
class AppClock {
  final Stopwatch _awake;
  final DateTime _start = clock.now();
  Duration _asleep = Duration.zero;

  AppClock({Stopwatch? stopwatch}) : _awake = (stopwatch ?? clock.stopwatch())..start();

  DateTime now() {
    final awakeTime = _start.add(_awake.elapsed + _asleep);
    final phoneTime = clock.now();
    if (!phoneTime.isAfter(awakeTime)) return awakeTime;
    // The stopwatch stands still while the phone sleeps
    _asleep += phoneTime.difference(awakeTime);
    return phoneTime;
  }
}
