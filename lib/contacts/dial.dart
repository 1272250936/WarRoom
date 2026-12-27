import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

const _channel = MethodChannel('warroom/call');

/// Calls a number. Android places the call, or opens the dial pad when calling is not allowed.
/// An iPhone always asks once before it calls. False when the phone cannot call.
Future<bool> Function(String number) dial = (number) async {
  try {
    // On the website the phone itself asks before it calls.
    if (kIsWeb) return await launchUrl(Uri(scheme: 'tel', path: number), webOnlyWindowName: '_self');
    if (defaultTargetPlatform == TargetPlatform.android) return await _channel.invokeMethod<bool>('call', {'number': number}) ?? false;
    return await launchUrl(Uri(scheme: 'tel', path: number));
  } catch (_) {
    return false;
  }
};
