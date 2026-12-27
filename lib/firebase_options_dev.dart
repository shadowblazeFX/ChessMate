// Standalone ChessMate Firebase configuration placeholder.
// Upstream Lichess Firebase keys were removed so zero Google API keys are committed.
// Optionally supply your own project values at build time via --dart-define.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('DefaultFirebaseOptions are not configured for web.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError('DefaultFirebaseOptions are not supported for this platform.');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_DEV_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_DEV_APP_ID'),
    messagingSenderId: String.fromEnvironment('FIREBASE_DEV_MESSAGING_SENDER_ID'),
    projectId: String.fromEnvironment('FIREBASE_DEV_PROJECT_ID'),
    storageBucket: String.fromEnvironment('FIREBASE_DEV_STORAGE_BUCKET'),
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_DEV_IOS_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_DEV_IOS_APP_ID'),
    messagingSenderId: String.fromEnvironment('FIREBASE_DEV_MESSAGING_SENDER_ID'),
    projectId: String.fromEnvironment('FIREBASE_DEV_PROJECT_ID'),
    storageBucket: String.fromEnvironment('FIREBASE_DEV_STORAGE_BUCKET'),
    iosBundleId: 'com.shadowblazefx.chessmate',
  );
}
