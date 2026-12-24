import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

bool _ready = false;

void _ensureTzdata() {
  if (_ready) return;
  tzdata.initializeTimeZones();
  _ready = true;
}

/// Old IANA names that browsers and phones still report, mapped to the names
/// the bundled time zone database knows (TX35).
const _zoneAliases = {
  'Asia/Calcutta': 'Asia/Kolkata',
  'Asia/Katmandu': 'Asia/Kathmandu',
  'Asia/Saigon': 'Asia/Ho_Chi_Minh',
  'Asia/Rangoon': 'Asia/Yangon',
  'Asia/Dacca': 'Asia/Dhaka',
  'Asia/Thimbu': 'Asia/Thimphu',
  'Asia/Istanbul': 'Europe/Istanbul',
  'Europe/Kiev': 'Europe/Kyiv',
  'America/Buenos_Aires': 'America/Argentina/Buenos_Aires',
  'America/Indianapolis': 'America/Indiana/Indianapolis',
  'Pacific/Samoa': 'Pacific/Pago_Pago',
  'Atlantic/Faeroe': 'Atlantic/Faroe',
};

/// A zone name the database knows. Maps old aliases, and falls back to UTC
/// for anything unknown so a strange device setting never crashes the app.
String canonicalZone(String zone) {
  _ensureTzdata();
  final name = _zoneAliases[zone] ?? zone;
  try {
    tz.getLocation(name);
    return name;
  } on tz.LocationNotFoundException {
    return 'UTC';
  }
}

/// The app's [ZoneResolver]: the domain stays free of the time zone database
/// and asks this for a zone's UTC offset at an instant (TX35).
class DeviceZones implements ZoneResolver {
  const DeviceZones();

  @override
  Duration offsetAt(String zone, DateTime instant) {
    _ensureTzdata();
    final location = tz.getLocation(canonicalZone(zone));
    final ms = instant.toUtc().millisecondsSinceEpoch;
    return Duration(milliseconds: location.timeZone(ms).offset);
  }
}

/// The device's zone as the time zone database knows it; UTC if the device
/// will not say.
Future<String> deviceTimezone() async {
  try {
    return canonicalZone((await FlutterTimezone.getLocalTimezone()).identifier);
  } catch (_) {
    return 'UTC';
  }
}
