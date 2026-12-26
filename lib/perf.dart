import 'package:flutter/scheduler.dart';

/// Writes the time each frame took to the log: build and raster, in microseconds.
void logFrameTimes() => SchedulerBinding.instance.addTimingsCallback((timings) {
  // ignore: avoid_print
  print('PERF ${timings.map((t) => '${t.buildDuration.inMicroseconds},${t.rasterDuration.inMicroseconds}').join(' ')}');
});
