import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class StudioStore {
  StudioStore._();

  static const String _kBlunders = 'studio_blunder_notes_v1';
  static const String _kMasteredDrills = 'studio_mastered_drills_v1';
  static const String _kSavedVideos = 'studio_saved_videos_v1';
  static const String _kRepertoire = 'studio_repertoire_lines_v1';
  static const String _kBestCoord = 'studio_coord_best_v1';
  static const String _kCheckedPatterns = 'studio_checked_patterns_v1';
  static const String _kOpeningStyle = 'studio_opening_style_v1';
  static const String _kOpeningDrillDeck = 'studio_opening_drill_deck_v1';
  static const String _kCoachStyle = 'studio_coach_style_v1';
  static const String _kCoachEvalBar = 'studio_coach_eval_bar_v1';
  static const String _kCoachLiveReview = 'studio_coach_live_review_v1';
  static const String _kCoachAutoVoice = 'studio_coach_auto_voice_v1';
  static const String _kCoachOpeningGuide = 'studio_coach_opening_guide_v1';
  static const String _kReviewEvalBar = 'studio_review_eval_bar_v1';
  static const String _kReviewMoveBadges = 'studio_review_move_badges_v1';
  static const String _kReviewEngine = 'studio_review_engine_v1';
  static const String _kReviewDepthMode = 'studio_review_depth_mode_v1';
  static const String _kReviewFixedDepth = 'studio_review_fixed_depth_v1';
  static const String _kReviewMultiPv = 'studio_review_multipv_v1';
  static const String _kReviewUseBook = 'studio_review_use_book_v1';
  static const String _kReviewGreenArrow = 'studio_review_green_arrow_v1';
  static const String _kOpeningProgress = 'studio_opening_progress_v1';
  static const String _kExternalUserPrefix = 'studio_ext_user_';
  static const String _kWatchedVideos = 'studio_watched_videos_v1';
  static const String _kCoachSpeakOpponent = 'studio_coach_speak_opp_v1';
  static const String _kCoachLevel = 'studio_coach_level_v1';
  static const String _kReviewFeedbackSfx = 'studio_review_sfx_v1';
  static const String _kReviewEvalGraph = 'studio_review_eval_graph_v1';
  static const String _kReviewAutoDelayMs = 'studio_review_auto_delay_v1';
  static const String _kReviewThreatArrow = 'studio_review_threat_arrow_v1';
  static const String _kReviewStrictChessCom = 'studio_review_strict_cc_v1';
  static const String _kReviewShowForcedBadge = 'studio_review_forced_badge_v1';
  static const String _kReviewUseTablebase = 'studio_review_tablebase_v1';
  static const String _kReviewMaxPlies = 'studio_review_max_plies_v1';
  static const String _kLowRamMode = 'studio_low_ram_mode_v1';

  static Future<List<String>> getMasteredDrills() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_kMasteredDrills) ?? <String>[];
  }

  static Future<void> markDrillMastered(String id) async {
    final p = await SharedPreferences.getInstance();
    final list = (p.getStringList(_kMasteredDrills) ?? <String>[]).toSet()..add(id);
    await p.setStringList(_kMasteredDrills, list.toList());
  }

  static Future<List<String>> getSavedVideos() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_kSavedVideos) ?? <String>[];
  }

  static Future<List<String>> toggleSavedVideo(String id) async {
    final p = await SharedPreferences.getInstance();
    final set = (p.getStringList(_kSavedVideos) ?? <String>[]).toSet();
    if (!set.add(id)) set.remove(id);
    final next = set.toList();
    await p.setStringList(_kSavedVideos, next);
    return next;
  }

  static Future<List<Map<String, dynamic>>> getBlunderNotes() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kBlunders);
    if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static Future<void> addBlunderNote(Map<String, dynamic> note) async {
    final list = await getBlunderNotes();
    list.insert(0, note);
    final p = await SharedPreferences.getInstance();
    await p.setString(_kBlunders, jsonEncode(list));
  }

  static Future<void> saveBlunderNotes(List<Map<String, dynamic>> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kBlunders, jsonEncode(list));
  }

  static Future<List<Map<String, dynamic>>> getRepertoireLines() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kRepertoire);
    if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static Future<void> saveRepertoireLines(List<Map<String, dynamic>> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kRepertoire, jsonEncode(list));
  }

  static Future<int> getBestCoordScore() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_kBestCoord) ?? 0;
  }

  static Future<void> setBestCoordScore(int score) async {
    final p = await SharedPreferences.getInstance();
    final current = p.getInt(_kBestCoord) ?? 0;
    if (score > current) await p.setInt(_kBestCoord, score);
  }

  static Future<List<String>> getCheckedPatterns() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_kCheckedPatterns) ?? <String>[];
  }

  static Future<void> setCheckedPatterns(List<String> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_kCheckedPatterns, list);
  }

  static Future<String> getOpeningStyle() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kOpeningStyle) ?? 'aggressive';
  }

  static Future<void> setOpeningStyle(String style) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kOpeningStyle, style);
  }

  static Future<String> getCoachStyle() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kCoachStyle) ?? 'tactical';
  }

  static Future<void> setCoachStyle(String style) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kCoachStyle, style);
  }

  // ---- Per-user toggles for Coach Mode & Review ONLY ----

  // Unified with Review display prefs so Coach Mode & Game Review never drift.
  static Future<bool> getCoachShowEvalBar() => getReviewShowEvalBar();

  static Future<void> setCoachShowEvalBar(bool v) => setReviewShowEvalBar(v);

  static Future<bool> getCoachShowLiveReview() => getReviewShowMoveBadges();

  static Future<void> setCoachShowLiveReview(bool v) => setReviewShowMoveBadges(v);

  static Future<bool> getLowRamMode() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kLowRamMode) ?? false;
  }

  static Future<void> setLowRamMode(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kLowRamMode, v);
  }

  static Future<bool> getCoachAutoVoice() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kCoachAutoVoice) ?? true;
  }

  static Future<void> setCoachAutoVoice(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kCoachAutoVoice, v);
  }

  static Future<bool> getCoachOpeningGuide() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kCoachOpeningGuide) ?? true;
  }

  static Future<void> setCoachOpeningGuide(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kCoachOpeningGuide, v);
  }

  static Future<bool> getReviewShowEvalBar() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kReviewEvalBar) ?? true;
  }

  static Future<void> setReviewShowEvalBar(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kReviewEvalBar, v);
  }

  static Future<bool> getReviewShowMoveBadges() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kReviewMoveBadges) ?? true;
  }

  static Future<void> setReviewShowMoveBadges(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kReviewMoveBadges, v);
  }

  /// 'auto' | 'sf_light' | 'sf_latest' | 'fast_local'
  static Future<String> getReviewEngine() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kReviewEngine) ?? 'auto';
  }

  static Future<void> setReviewEngine(String v) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kReviewEngine, v);
  }

  /// 'fast' | 'balanced' | 'deep' | 'ultra' | 'depth'
  static Future<String> getReviewDepthMode() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kReviewDepthMode) ?? 'balanced';
  }

  static Future<void> setReviewDepthMode(String v) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kReviewDepthMode, v);
  }

  static Future<int> getReviewFixedDepth() async {
    final p = await SharedPreferences.getInstance();
    return (p.getInt(_kReviewFixedDepth) ?? 12).clamp(8, 18);
  }

  static Future<void> setReviewFixedDepth(int v) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kReviewFixedDepth, v.clamp(8, 18));
  }

  static Future<int> getReviewMultiPv() async {
    final p = await SharedPreferences.getInstance();
    return (p.getInt(_kReviewMultiPv) ?? 2).clamp(1, 3);
  }

  static Future<void> setReviewMultiPv(int v) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kReviewMultiPv, v.clamp(1, 3));
  }

  static Future<bool> getReviewUseBook() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kReviewUseBook) ?? true;
  }

  static Future<void> setReviewUseBook(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kReviewUseBook, v);
  }

  static Future<bool> getReviewShowGreenArrow() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kReviewGreenArrow) ?? true;
  }

  static Future<void> setReviewShowGreenArrow(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kReviewGreenArrow, v);
  }

  // ---- Opening Drill Deck & Practice Progress (updated by Coach Mode!) ----

  static Future<List<Map<String, dynamic>>> getOpeningDrillDeck() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kOpeningDrillDeck);
    if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static Future<void> upsertOpeningDrill(Map<String, dynamic> entry) async {
    final deck = await getOpeningDrillDeck();
    final id = entry['id'] as String?;
    final idx = deck.indexWhere((e) => e['id'] == id);
    if (idx >= 0) {
      deck[idx] = {...deck[idx], ...entry};
    } else {
      deck.insert(0, entry);
    }
    final p = await SharedPreferences.getInstance();
    await p.setString(_kOpeningDrillDeck, jsonEncode(deck));
  }

  /// SM-2 spaced-repetition scheduler (inspired by Opening Gym / Listudy / Anki).
  static Future<void> recordDrillReview(String id, {required bool success}) async {
    final deck = await getOpeningDrillDeck();
    final idx = deck.indexWhere((e) => e['id'] == id);
    if (idx < 0) return;
    final item = Map<String, dynamic>.from(deck[idx]);
    int reps = item['reps'] as int? ?? 0;
    int lapses = item['lapses'] as int? ?? 0;
    double ease = (item['ease'] as num?)?.toDouble() ?? 2.5;
    int interval = item['intervalDays'] as int? ?? 1;
    if (success) {
      reps += 1;
      interval = reps == 1 ? 1 : (reps == 2 ? 4 : (interval * ease).round().clamp(1, 180));
      ease = (ease + 0.1).clamp(1.3, 3.0);
    } else {
      lapses += 1;
      reps = 0;
      interval = 1;
      ease = (ease - 0.2).clamp(1.3, 3.0);
    }
    item['reps'] = reps;
    item['lapses'] = lapses;
    item['ease'] = ease;
    item['intervalDays'] = interval;
    item['dueAt'] = DateTime.now().add(Duration(days: interval)).toIso8601String();
    deck[idx] = item;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kOpeningDrillDeck, jsonEncode(deck));
  }

  static Future<void> removeOpeningDrill(String id) async {
    final deck = await getOpeningDrillDeck();
    deck.removeWhere((e) => e['id'] == id);
    final p = await SharedPreferences.getInstance();
    await p.setString(_kOpeningDrillDeck, jsonEncode(deck));
  }

  static Future<Map<String, Map<String, dynamic>>> getOpeningProgress() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kOpeningProgress);
    if (raw == null || raw.isEmpty) return <String, Map<String, dynamic>>{};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)));
    } catch (_) {
      return <String, Map<String, dynamic>>{};
    }
  }

  static Future<void> recordOpeningPractice(String key, {required bool struggled}) async {
    if (key.trim().isEmpty) return;
    final map = await getOpeningProgress();
    final prev = map[key] ?? <String, dynamic>{'played': 0, 'clean': 0, 'mistakes': 0};
    final played = (prev['played'] as int? ?? 0) + 1;
    final clean = (prev['clean'] as int? ?? 0) + (struggled ? 0 : 1);
    final mistakes = (prev['mistakes'] as int? ?? 0) + (struggled ? 1 : 0);
    map[key] = <String, dynamic>{
      'played': played,
      'clean': clean,
      'mistakes': mistakes,
      'updatedAt': DateTime.now().toIso8601String(),
    };
    final p = await SharedPreferences.getInstance();
    await p.setString(_kOpeningProgress, jsonEncode(map));
  }

  static Future<String> getExternalUsername(String platform) async {
    final p = await SharedPreferences.getInstance();
    return p.getString('$_kExternalUserPrefix$platform') ?? '';
  }

  static Future<bool> getCoachSpeakOpponent() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kCoachSpeakOpponent) ?? false; // Voice only explains YOUR move by default!
  }

  static Future<void> setCoachSpeakOpponent(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kCoachSpeakOpponent, v);
  }

  static Future<String> getCoachLevelId() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kCoachLevel) ?? 'club';
  }

  static Future<void> setCoachLevelId(String levelId) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kCoachLevel, levelId);
  }

  static Future<List<String>> getWatchedVideos() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_kWatchedVideos) ?? <String>[];
  }

  static Future<List<String>> markVideoWatched(String id) async {
    final p = await SharedPreferences.getInstance();
    final set = (p.getStringList(_kWatchedVideos) ?? <String>[]).toSet()..add(id);
    final next = set.toList();
    await p.setStringList(_kWatchedVideos, next);
    return next;
  }

  static Future<void> setExternalUsername(String platform, String username) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('$_kExternalUserPrefix$platform', username.trim());
  }

  static Future<bool> getReviewFeedbackSfx() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kReviewFeedbackSfx) ?? true;
  }

  static Future<void> setReviewFeedbackSfx(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kReviewFeedbackSfx, v);
  }

  static Future<bool> getReviewShowEvalGraph() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kReviewEvalGraph) ?? false;
  }

  static Future<void> setReviewShowEvalGraph(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kReviewEvalGraph, v);
  }

  static Future<int> getReviewAutoDelayMs() async {
    final p = await SharedPreferences.getInstance();
    return (p.getInt(_kReviewAutoDelayMs) ?? 2200).clamp(1000, 5000);
  }

  static Future<void> setReviewAutoDelayMs(int v) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kReviewAutoDelayMs, v.clamp(1000, 5000));
  }

  static Future<bool> getReviewShowThreatArrow() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kReviewThreatArrow) ?? false;
  }

  static Future<void> setReviewShowThreatArrow(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kReviewThreatArrow, v);
  }

  static Future<bool> getReviewStrictChessCom() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kReviewStrictChessCom) ?? false;
  }

  static Future<void> setReviewStrictChessCom(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kReviewStrictChessCom, v);
  }

  /// Default `false`: matches Chess.com V2 (11 types, single legal moves score as Best).
  /// When `true`, displays a separate Forced (→) badge.
  static Future<bool> getReviewShowForcedBadge() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kReviewShowForcedBadge) ?? false;
  }

  static Future<void> setReviewShowForcedBadge(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kReviewShowForcedBadge, v);
  }

  static Future<bool> getReviewUseTablebase() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kReviewUseTablebase) ?? true;
  }

  static Future<void> setReviewUseTablebase(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kReviewUseTablebase, v);
  }

  /// `0` = Full Game (no ply limit), otherwise max plies to analyze.
  static Future<int> getReviewMaxPlies() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_kReviewMaxPlies) ?? 0;
  }

  static Future<void> setReviewMaxPlies(int v) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kReviewMaxPlies, v.clamp(0, 400));
  }

  /// Unified Blunder Notebook note builder (shared by Game Review & Lichess Analysis).
  static Map<String, dynamic> buildUnifiedBlunderNote({
    required String title,
    required String opening,
    required String summary,
    String fen = '',
    String playedSan = '',
    String bestSan = '',
    String principle = '',
    String moveType = '',
  }) {
    final now = DateTime.now();
    return <String, dynamic>{
      'id': '${now.microsecondsSinceEpoch}',
      'title': title,
      'opening': opening,
      'summary': summary,
      'note': summary,
      'fen': fen,
      'playedSan': playedSan,
      'bestSan': bestSan,
      'principle': principle,
      'moveType': moveType,
      'solved': false,
      'createdAt': now.toIso8601String(),
    };
  }
}
