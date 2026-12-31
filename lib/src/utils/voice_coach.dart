import 'dart:async';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class VoiceOption {
  const VoiceOption({
    required this.name,
    required this.locale,
    required this.quality,
    required this.isNetwork,
    required this.label,
    this.gender = 'unknown',
  });

  final String name;
  final String locale;
  final int quality;
  final bool isNetwork;
  final String label;
  final String gender; // 'male' | 'female' | 'unknown'
}

class StudioVoicePersona {
  const StudioVoicePersona(this.id, this.title, this.subtitle);

  final String id;
  final String title;
  final String subtitle;
}

const List<StudioVoicePersona> kStudioVoicePersonas = [
  StudioVoicePersona('Charon', 'Charon', 'Grandmaster Analyst — deep, calm, authoritative'),
  StudioVoicePersona('Kore', 'Kore', 'Pro Instructor — clear, articulate, crisp'),
  StudioVoicePersona('Puck', 'Puck', 'Match Commentator — energetic, engaging'),
  StudioVoicePersona('Fenrir', 'Fenrir', 'Tactical Specialist — focused, sharp'),
  StudioVoicePersona('Zephyr', 'Zephyr', 'Warm Mentor — friendly, encouraging'),
];

class _QueuedCloudUtterance {
  const _QueuedCloudUtterance({
    required this.text,
    required this.persona,
    required this.rate,
    required this.apiKey,
    required this.endpoint,
  });

  final String text;
  final String persona;
  final double rate;
  final String apiKey;
  final String endpoint;
}

/// Professional Voice Coach supporting:
/// 1. Studio AI Neural Voice (Gemini TTS 24kHz WAV via native MediaPlayer — queued cleanly)
/// 2. Ranked HD Network/Neural Android Voices (sentence-chunked + queued so speech never cuts off)
///
/// Guarantees strict mutual exclusion between engines so two voices NEVER talk over each other,
/// and supports scoped listener ownership so disposing one screen never breaks another.
class VoiceCoach {
  VoiceCoach._();

  static const MethodChannel _channel = MethodChannel('mobile.lichess.org/tts');
  static const String _kEnabled = 'voice_coach_enabled';
  static const String _kMode = 'voice_coach_mode_v4'; // 'hd_voice' | 'hf_kokoro' | 'studio_ai'
  static const String _kRate = 'voice_coach_rate';
  static const String _kPitch = 'voice_coach_pitch_v2';
  static const String _kVoiceName = 'voice_coach_voice_name_v2';
  static const String _kPersona = 'voice_coach_studio_persona_v2';
  static const String _kApiKey = 'voice_coach_gemini_key_v2';
  static const String _kEndpoint = 'voice_coach_endpoint_v2';

  static bool _initialized = false;
  static bool _cloudPlaying = false;
  static String _activeEngine = 'none'; // 'none' | 'hd' | 'cloud'
  static int _speakSeq = 0;
  static Timer? _cloudWatchdog;
  static final List<_QueuedCloudUtterance> _cloudQueue = [];

  static String? _listenerOwner;
  static void Function()? _onStart;
  static void Function()? _onDone;
  static void Function(String error)? _onError;

  static void _ensureHandler() {
    if (_initialized) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onSpeechStart':
          _onStart?.call();
        case 'onSpeechDone':
          if (_cloudPlaying) {
            _cloudPlaying = false;
            _cloudWatchdog?.cancel();
            if (_cloudQueue.isNotEmpty) {
              final next = _cloudQueue.removeAt(0);
              await _dispatchCloud(next);
              return;
            }
          }
          _activeEngine = 'none';
          _onDone?.call();
        case 'onSpeechError':
          final msg = call.arguments is String ? call.arguments as String : 'Voice playback error.';
          _cloudPlaying = false;
          _cloudWatchdog?.cancel();
          _onError?.call(msg);
          if (_cloudQueue.isNotEmpty) {
            final next = _cloudQueue.removeAt(0);
            await _dispatchCloud(next);
            return;
          }
          _activeEngine = 'none';
          _onDone?.call();
      }
    });
  }

  static void setListeners({
    String owner = 'global',
    void Function()? onStart,
    void Function()? onDone,
    void Function(String error)? onError,
  }) {
    _ensureHandler();
    _listenerOwner = owner;
    _onStart = onStart;
    _onDone = onDone;
    _onError = onError;
  }

  static void clearListeners({String? owner}) {
    if (owner != null && _listenerOwner != null && _listenerOwner != owner) {
      return;
    }
    _listenerOwner = null;
    _onStart = null;
    _onDone = null;
    _onError = null;
  }

  static Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kEnabled) ?? true;
  }

  static Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabled, value);
    if (!value) await stop();
  }

  static Future<String> getMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kMode) ?? 'hd_voice';
  }

  static Future<void> setMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kMode, mode);
    // Cleanly stop active voice when switching models so both never overlap.
    await stop();
  }

  static Future<double> getRate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_kRate) ?? 0.98;
  }

  static Future<void> setRate(double rate) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kRate, rate.clamp(0.75, 1.45));
  }

  static Future<double> getPitch() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_kPitch) ?? 1.0;
  }

  static Future<void> setPitch(double pitch) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kPitch, pitch.clamp(0.8, 1.2));
  }

  static Future<String> getVoiceName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kVoiceName) ?? '';
  }

  static Future<void> setVoiceName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kVoiceName, name);
  }

  static Future<String> getCoachVoiceName(String coachId) async {
    final prefs = await SharedPreferences.getInstance();
    final specific = prefs.getString('voice_coach_for_${coachId.toLowerCase()}_v1');
    if (specific != null && specific.isNotEmpty) return specific;
    return '';
  }

  static Future<void> setCoachVoiceName(String coachId, String voiceName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('voice_coach_for_${coachId.toLowerCase()}_v1', voiceName);
  }

  static String coachGenderLabel(String? coachId) =>
      coachId?.toLowerCase() == 'opening' ? 'Female' : 'Male';

  static Future<String> getStudioPersona() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kPersona) ?? 'Charon';
  }

  static Future<void> setStudioPersona(String persona) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kPersona, persona);
  }

  static Future<String> getApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kApiKey) ?? '';
  }

  static Future<void> setApiKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kApiKey, key.trim());
  }

  static Future<String> getCustomEndpoint() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kEndpoint) ?? '';
  }

  static Future<void> setCustomEndpoint(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kEndpoint, url.trim());
  }

  static const String defaultCoachId = 'tactical'; // Coach Vishy
  static const double defaultCoachRate = 1.02;
  static const double defaultCoachPitch = 1.00;

  static String hfKokoroVoiceForCoach(String? coachId) => switch (coachId?.toLowerCase()) {
        'tactical' => 'bm_lewis',
        'mentor' => 'am_michael',
        'opening' => 'af_heart',
        'endgame' => 'bm_george',
        _ => 'bm_lewis',
      };

  static Future<void> previewVishy() => speak(
        'Hello! I am Coach Vishy. I will highlight tactics, key moments, and your best moves across ChessMate.',
        coachId: defaultCoachId,
        rate: defaultCoachRate,
        pitch: defaultCoachPitch,
        force: true,
        interrupt: true,
      );

  static Future<String> activeEngineLabel() async {
    final mode = await getMode();
    if (mode == 'hf_kokoro') {
      return 'Cloud HF Kokoro · Slow Backup';
    }
    final key = await getApiKey();
    final endpoint = await getCustomEndpoint();
    if (mode == 'studio_ai' && (key.isNotEmpty || endpoint.isNotEmpty)) {
      final persona = await getStudioPersona();
      return 'Custom API Voice · $persona';
    }
    final name = await getVoiceName();
    return name.isNotEmpty ? 'Instant TTS · ${name.split('-').last}' : 'Instant TTS · 4 Coach Voices';
  }

  static Future<List<VoiceOption>> getVoices() async {
    _ensureHandler();
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getVoices');
      if (raw == null) return const [];
      return raw.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return VoiceOption(
          name: m['name'] as String? ?? '',
          locale: m['locale'] as String? ?? 'en-US',
          quality: m['quality'] as int? ?? 0,
          isNetwork: m['isNetwork'] as bool? ?? false,
          label: m['label'] as String? ?? (m['name'] as String? ?? 'Voice'),
          gender: m['gender'] as String? ?? 'unknown',
        );
      }).toList();
    } on MissingPluginException {
      return const [];
    } catch (_) {
      return const [];
    }
  }

  static void _resetCloudWatchdog() {
    _cloudWatchdog?.cancel();
    _cloudWatchdog = Timer(const Duration(seconds: 25), () {
      if (_cloudPlaying) {
        _cloudPlaying = false;
        if (_cloudQueue.isNotEmpty) {
          final next = _cloudQueue.removeAt(0);
          _dispatchCloud(next);
        } else {
          _activeEngine = 'none';
          _onDone?.call();
        }
      }
    });
  }

  static Future<void> _dispatchCloud(_QueuedCloudUtterance item) async {
    _cloudPlaying = true;
    _activeEngine = 'cloud';
    _resetCloudWatchdog();
    try {
      await _channel.invokeMethod<void>('speakCloud', <String, dynamic>{
        'text': item.text,
        'voice': item.persona,
        'rate': item.rate,
        'apiKey': item.apiKey,
        'endpoint': item.endpoint,
      });
    } on PlatformException catch (e) {
      _cloudPlaying = false;
      _cloudWatchdog?.cancel();
      _activeEngine = 'none';
      _onError?.call(e.message ?? 'Studio AI Voice unavailable.');
      _onDone?.call();
    } catch (e) {
      _cloudPlaying = false;
      _cloudWatchdog?.cancel();
      _activeEngine = 'none';
      _onError?.call('Studio AI Voice error: $e');
      _onDone?.call();
    }
  }

  /// Speaks [text]. Guarantees mutual exclusion between Studio AI Voice and local HD TTS
  /// so two voice models never collide.
  static Future<void> speak(
    String text, {
    double? rate,
    double? pitch,
    String? coachId,
    bool force = false,
    bool interrupt = false,
  }) async {
    _ensureHandler();
    final seq = ++_speakSeq;
    final clean = text
        .replaceAll(RegExp(r'[`*_#~]+'), '')
        .replaceAll('!!', '')
        .replaceAll('!?', '')
        .replaceAll('?!', '')
        .replaceAll('??', '')
        .replaceAll(' — ', ', ').replaceAll('→', 'to')
        .replaceAll('✕', '')
        .replaceAll('★', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (clean.isEmpty) {
      if (interrupt) _onDone?.call();
      return;
    }
    if (!force && !await isEnabled()) return;
    if (seq != _speakSeq && interrupt) return;

    final effectiveCoachId = (coachId != null && coachId.trim().isNotEmpty) ? coachId : defaultCoachId;
    final effectiveRate = rate ?? (effectiveCoachId == defaultCoachId ? defaultCoachRate : await getRate());
    final mode = await getMode();
    final apiKey = await getApiKey();
    final endpoint = await getCustomEndpoint();
    if (seq != _speakSeq && interrupt) return;

    final useHfKokoro = mode == 'hf_kokoro';
    final useCloud = mode == 'studio_ai' && (apiKey.isNotEmpty || endpoint.isNotEmpty);

    // Guarantee mutual exclusion so two voice engines never overlap.
    if (useHfKokoro) {
      if (_activeEngine != 'none') {
        _cloudWatchdog?.cancel();
        _cloudQueue.clear();
        _cloudPlaying = false;
        await _channel.invokeMethod<void>('stop').catchError((_) {});
        _activeEngine = 'none';
      }
      final effectivePitch = pitch ?? await getPitch();
      final fallbackVoiceName = await getVoiceName();
      if (seq != _speakSeq && interrupt) return;
      try {
        _activeEngine = 'hf';
        await _channel.invokeMethod<void>('speakHfKokoro', <String, dynamic>{
          'text': clean,
          'coachId': effectiveCoachId,
          'voice': hfKokoroVoiceForCoach(effectiveCoachId),
          'rate': effectiveRate,
          'pitch': effectivePitch,
          'fallbackVoiceName': fallbackVoiceName,
        });
      } on MissingPluginException {
        _activeEngine = 'none';
        _onError?.call('Voice engine unavailable on this platform.');
        _onDone?.call();
      } catch (_) {
        _activeEngine = 'none';
        _onError?.call('Could not start Hugging Face voice.');
        _onDone?.call();
      }
      return;
    }

    // If switching voice models while another is active, stop cleanly first.
    if (useCloud && (_activeEngine == 'hd' || _activeEngine == 'hf')) {
      await _channel.invokeMethod<void>('stop').catchError((_) {});
      _activeEngine = 'none';
    } else if (!useCloud && (_activeEngine == 'cloud' || _activeEngine == 'hf')) {
      _cloudWatchdog?.cancel();
      _cloudQueue.clear();
      _cloudPlaying = false;
      await _channel.invokeMethod<void>('stop').catchError((_) {});
      _activeEngine = 'none';
    }

    if (useCloud) {
      final persona = await getStudioPersona();
      if (seq != _speakSeq && interrupt) return;
      final item = _QueuedCloudUtterance(
        text: clean,
        persona: persona,
        rate: effectiveRate,
        apiKey: apiKey,
        endpoint: endpoint,
      );
      if (interrupt) {
        _cloudQueue.clear();
        await _dispatchCloud(item);
      } else if (_cloudPlaying) {
        if (_cloudQueue.length >= 2) _cloudQueue.removeAt(0);
        _cloudQueue.add(item);
      } else {
        await _dispatchCloud(item);
      }
      return;
    }

    try {
      final effectivePitch = pitch ?? await getPitch();
      final perCoachVoice = await getCoachVoiceName(effectiveCoachId);
      final voiceName = perCoachVoice.isNotEmpty ? perCoachVoice : await getVoiceName();
      if (seq != _speakSeq && interrupt) return;
      _activeEngine = 'hd';
      await _channel.invokeMethod<void>('speak', <String, dynamic>{
        'text': clean,
        'rate': effectiveRate,
        'pitch': effectivePitch,
        'voiceName': voiceName,
        'coachId': effectiveCoachId,
        'interrupt': interrupt,
      });
    } on MissingPluginException {
      _activeEngine = 'none';
      _onError?.call('Voice engine unavailable on this platform.');
      _onDone?.call();
    } catch (_) {
      _activeEngine = 'none';
      _onError?.call('Could not start voice coach.');
      _onDone?.call();
    }
  }

  static Future<void> stop({bool notifyDone = false}) async {
    _ensureHandler();
    _speakSeq++;
    _cloudWatchdog?.cancel();
    _cloudQueue.clear();
    _cloudPlaying = false;
    _activeEngine = 'none';
    try {
      await _channel.invokeMethod<void>('stop', <String, dynamic>{
        'notifyDone': notifyDone,
      });
    } on MissingPluginException {
      // Ignore on unsupported platforms
    } catch (_) {
      // Ignore
    }
  }
}
