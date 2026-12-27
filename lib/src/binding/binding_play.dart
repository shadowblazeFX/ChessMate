import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:lichess_mobile/firebase_options.dart';
import 'package:lichess_mobile/firebase_options_dev.dart' as firebase_dev;
import 'package:lichess_mobile/src/binding/binding.dart';
import 'package:lichess_mobile/src/binding/crashlytics.dart';

/// Concrete implementation of [LichessBinding] for the Play Store.
class PlayLichessBinding() extends LichessBindingBase {
  factory ensureInitialized() {
    return LichessBinding.ensureInitialized(() => PlayLichessBinding());
  }

  @override
  Future<void> initializeFirebase() async {
    // Debug builds use the lichess-dev Firebase project, while release and profile builds use
    // the production Firebase project. As a result, debug builds cannot receive FCM notifications
    // from lichess.org.
    //
    // To test notifications, target a server configured to use the lichess-dev Firebase project,
    // such as lichess.dev or preview.lichess.app.
    final options = kDebugMode
        ? firebase_dev.DefaultFirebaseOptions.currentPlatform
        : DefaultFirebaseOptions.currentPlatform;
    if (options.apiKey.isEmpty || options.projectId.isEmpty) {
      debugPrint('ChessMate: Firebase not configured for standalone build; skipping.');
      return;
    }
    try {
      await Firebase.initializeApp(options: options);

      if (kReleaseMode) {
        FlutterError.onError = firebaseCrashlytics.recordFlutterFatalError;
        PlatformDispatcher.instance.onError = (error, stack) {
          if (kDebugMode) {
            return false;
          } else {
            firebaseCrashlytics.recordError(error, stack);
            return true;
          }
        };
      }
    } catch (e) {
      // Standalone ChessMate package (com.shadowblazefx.chessmate) runs cleanly
      // even when no matching google-services.json Firebase project is bundled.
      debugPrint('ChessMate: skipping Firebase initialization ($e)');
    }
  }

  @override
  Crashlytics get firebaseCrashlytics => PlayCrashlytics(FirebaseCrashlytics.instance);
}
