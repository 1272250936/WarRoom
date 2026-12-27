import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'heard.dart';
import 'ui/kit.dart';

enum Mic { idle, starting, listening, finishing }

const languages = {'en-IN': 'English', 'hi-IN': 'हिन्दी', 'mr-IN': 'मराठी'};

/// Turns speech into words with the phone's own recogniser. Phones stop listening after a short
/// silence, so it starts again by itself until the person taps stop.
class Dictation extends ChangeNotifier {
  Dictation(this.onText, {this.best});
  /// Chooses among the phone's guesses for the same words.
  final String Function(List<String>)? best;
  final void Function(String) onText;
  static final _stt = SpeechToText();
  static Dictation? _now;

  late final _heard = Heard((t) => onText(t));
  Mic state = Mic.idle;
  /// The words still being guessed.
  String get hearing => _heard.now;
  bool _want = false, _gone = false;
  /// Silent rounds of about six seconds before giving up: about two minutes to think.
  static const _patience = 20;
  int _silent = 0, _round = 0;
  bool _last = false;
  String _lang = 'en-IN';

  void _set(Mic m) {
    if (_gone) return;
    state = m;
    notifyListeners();
  }

  Future<void> toggle(String lang) => state == Mic.idle ? start(lang) : stop();

  Future<void> start(String lang) async {
    if (_now != null && _now != this) await _now!.stop();
    _now = this;
    _lang = lang;
    _want = true;
    _silent = 0;
    _set(Mic.starting);
    try {
      final ok = await _stt.initialize(onStatus: (s) => _now?._status(s), onError: (e) => _now?._error(e)).timeout(const Duration(seconds: 60));
      if (!ok) return _end(await _stt.hasPermission ? _none : 'The microphone is not allowed. You can type instead');
      // Never ask Android for its list of languages: some phones do not answer at all, and the list
      // covers offline speech only. A language it does not know comes back as an error instead.
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        final l = await _stt.locales().timeout(const Duration(seconds: 3), onTimeout: () => []);
        if (l.isNotEmpty && !l.any((x) => x.localeId.startsWith(lang.substring(0, 2)))) return _end('$_name is not available for speaking here. Use the mic on your keyboard');
      }
      if (!_want) return;
    } catch (_) {
      return _end(_none);
    }
    await _listen();
  }

  static const _none = kIsWeb ? 'Speaking is not available here. Use the mic on your keyboard' : 'Speaking is not available on this phone. You can type instead';

  Future<void> _listen() async {
    if (!_want || _gone) return;
    final round = ++_round;
    _last = false;
    _heard.fresh();
    try {
      await _stt.listen(
        onResult: (r) => _result(r, round),
        listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: true, listenMode: ListenMode.dictation, autoPunctuation: true, localeId: _lang, pauseFor: const Duration(seconds: 6), listenFor: const Duration(minutes: 5)));
      if (_want) _set(Mic.listening);
    } catch (_) {
      _end('The microphone stopped. Tap to try again');
    }
  }

  void _result(SpeechRecognitionResult r, int round) {
    if (round != _round || state == Mic.idle || _gone) return;
    if (r.recognizedWords.isNotEmpty) _silent = 0;
    if (r.finalResult) _last = true;
    _heard.take(r.finalResult && best != null ? best!([for (final a in r.alternates) a.recognizedWords]) : r.recognizedWords, last: r.finalResult);
    notifyListeners();
  }

  void _status(String s) {
    final round = _round;
    // Some phones close the microphone without a last result, and then "done" comes seconds late or never.
    if (s == SpeechToText.notListeningStatus) {
      Timer(const Duration(milliseconds: 1500), () {
        if (round == _round && state != Mic.idle) _status(SpeechToText.doneStatus);
      });
    }
    if (s != SpeechToText.doneStatus) return;
    // The last words can arrive just after the phone says it is done. When they are here already,
    // listening starts again at once, so nothing said in between is lost.
    Timer(Duration(milliseconds: _last ? 30 : 250), () {
      if (round != _round) return;
      if (_gone) return;
      _heard.keep();
      if (!_want) return _set(Mic.idle);
      if (++_silent > _patience) return _end('Stopped listening. Your words are kept. Tap to go on');
      _listen();
    });
  }

  void _error(SpeechRecognitionError e) {
    final m = e.errorMsg;
    // Silence is not a failure: keep listening for a while.
    if (m.contains('no_match') || m.contains('speech_timeout') || m.contains('no-speech')) return _status(SpeechToText.doneStatus);
    // The last round has not quite closed yet. Try again in a moment.
    if (_want && m.contains('busy')) return _status(SpeechToText.doneStatus);
    if (m.contains('permission')) return _end('The microphone is not allowed. You can type instead');
    if (m.contains('network') || m.contains('server')) return _end('Speech needs the internet. Try again');
    if (m.contains('language')) return _end('$_name is not available for speaking here. Use the mic on your keyboard');
    if (m.contains('client') && !_want) return;
    _end('The microphone stopped. Tap to try again');
  }

  String get _name => const {'en-IN': 'English', 'hi-IN': 'Hindi', 'mr-IN': 'Marathi'}[_lang] ?? 'This language';

  void _end(String why) {
    _want = false;
    if (!_gone) _heard.keep();
    _set(Mic.idle);
    if (why.isNotEmpty && !_gone) toast(why);
  }

  /// Keeps what was heard so far.
  Future<void> stop() async {
    if (state == Mic.idle) return;
    _want = false;
    _set(Mic.finishing);
    try {
      await _stt.stop();
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (_gone) return;
    if (!_want) _heard.keep();
    if (!_want) _set(Mic.idle);
  }

  @override
  void dispose() {
    _want = false;
    _gone = true;
    if (_now == this) {
      _now = null;
      if (state != Mic.idle) unawaited(_stt.cancel());
    }
    super.dispose();
  }
}

/// Adds spoken words after what is already there.
String join(String had, String more) => had.isEmpty || RegExp(r'\s$').hasMatch(had) ? had + more : '$had $more';
