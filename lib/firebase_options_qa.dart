import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class QaFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'QaFirebaseOptions are only configured for web and Android.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBkkpygMvz5TIqXeMOfPO9K1ZdR_ntn_Dk',
    appId: '1:396924711912:web:c67c099826a7b29e25ea5d',
    messagingSenderId: '396924711912',
    projectId: 'zonix-pos-qa',
    authDomain: 'zonix-pos-qa.firebaseapp.com',
    storageBucket: 'zonix-pos-qa.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCFlqoRFkgyA_fIVDxdS5TP_u3nCpaEdmw',
    appId: '1:396924711912:android:54f5fe0e9008a66d25ea5d',
    messagingSenderId: '396924711912',
    projectId: 'zonix-pos-qa',
    storageBucket: 'zonix-pos-qa.firebasestorage.app',
  );
}
