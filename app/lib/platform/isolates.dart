import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

// Android runs a reminder's button, the widget's Done, the hourly task and a
// push each in an isolate of its own, all in one process. They share the
// database but no memory, so they find each other by name here.

const _jobName = 'tend/background-job';
const _appName = 'tend/open-app';

/// Runs [job] when no other isolate, nor this one, is running one (RV14).
///
/// Android can end an isolate halfway, which leaves its name behind: a holder
/// that has kept everyone waiting for [patience] is taken to be gone.
Future<T> oneAtATime<T>(
  Future<T> Function() job, {
  Duration patience = const Duration(seconds: 15),
}) async {
  final port = ReceivePort();
  final mine = port.sendPort;
  SendPort? holder;
  final waited = Stopwatch()..start();
  while (!IsolateNameServer.registerPortWithName(mine, _jobName)) {
    final now = IsolateNameServer.lookupPortByName(_jobName);
    if (now != holder) {
      holder = now;
      waited.reset();
    } else if (waited.elapsed > patience) {
      IsolateNameServer.removePortNameMapping(_jobName);
      continue;
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  try {
    return await job();
  } finally {
    // Not if somebody gave up on this one and took its place.
    if (IsolateNameServer.lookupPortByName(_jobName) == mine) {
      IsolateNameServer.removePortNameMapping(_jobName);
    }
    port.close();
  }
}

/// Calls [onChanged] whenever a background job may have written something,
/// for as long as the app runs (TX44). Returns what stops it.
void Function() hearBackgroundJobs(void Function() onChanged) {
  final port = ReceivePort()..listen((_) => onChanged());
  // An earlier run of the app in this process may have left its own.
  IsolateNameServer.removePortNameMapping(_appName);
  IsolateNameServer.registerPortWithName(port.sendPort, _appName);
  return () {
    if (IsolateNameServer.lookupPortByName(_appName) == port.sendPort) {
      IsolateNameServer.removePortNameMapping(_appName);
    }
    port.close();
  };
}

/// Tells the app, if it is open, to read the database again.
void tellOpenApp() => IsolateNameServer.lookupPortByName(_appName)?.send(null);
