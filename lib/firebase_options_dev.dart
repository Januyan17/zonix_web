import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DevFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DevFirebaseOptions are only configured for web and Android.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAwSnvPeIYz4u98CCGToiF8FE7Mdxvzo5A',
    appId: '1:725216986099:web:7285da1ef293502baa4886',
    messagingSenderId: '725216986099',
    projectId: 'zonix-pos-dev',
    authDomain: 'zonix-pos-dev.firebaseapp.com',
    storageBucket: 'zonix-pos-dev.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDTuPbQ46KLS9F1etb1MySBqKoWDdrhTHg',
    appId: '1:725216986099:android:fff1ad0e911fd049aa4886',
    messagingSenderId: '725216986099',
    projectId: 'zonix-pos-dev',
    storageBucket: 'zonix-pos-dev.firebasestorage.app',
  );
}
