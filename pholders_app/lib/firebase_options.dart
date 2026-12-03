import 'package:firebase_core/firebase_core.dart';

/// The Firebase project the app reports to (pholders-55212), as the Firebase
/// console gives it for the web app.
///
/// These values identify the project; they are not secrets. Access is
/// controlled by Firebase's security rules and the API key's restrictions
/// in Google Cloud.
abstract final class DefaultFirebaseOptions {
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDQoaY0DithSKYFFq7sP77KR1Tu2uSmjRU',
    authDomain: 'pholders-55212.firebaseapp.com',
    projectId: 'pholders-55212',
    storageBucket: 'pholders-55212.firebasestorage.app',
    messagingSenderId: '800932307691',
    appId: '1:800932307691:web:ae69057f6f9fc4db9554ae',
    measurementId: 'G-DVZ78GLKWJ',
  );

  /// The public key browsers use to subscribe to push for this project:
  /// Firebase console → Project settings → Cloud Messaging → Web Push
  /// certificates → Key pair. Public, like the values above.
  ///
  /// Empty means browser notifications are not set up: the settings page
  /// says so and nothing asks for permission.
  static const String webPushVapidKey =
      'BJQOZX3ceoCMXojzcmZpf8k1CKCntiIWmUFZY1wwQKUG0vtgqePo3GlRLDZH2iRV1UCuayfFZJ7RyzWA3KEPdtQ';
}
