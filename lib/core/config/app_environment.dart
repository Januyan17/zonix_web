import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:zonixweb/firebase_options.dart';
import 'package:zonixweb/firebase_options_dev.dart';
import 'package:zonixweb/firebase_options_qa.dart';

enum AppEnvironment {
  dev('dev'),
  qa('qa'),
  prod('prod');

  const AppEnvironment(this.name);

  final String name;

  static const String _defined = String.fromEnvironment('ZONIX_ENV');

  static AppEnvironment get current => resolve(_defined, appFlavor);

  static AppEnvironment resolve(String defined, String? flavor) {
    final wanted = defined.isNotEmpty ? defined : flavor;
    for (final env in values) {
      if (env.name == wanted) return env;
    }
    return prod;
  }

  bool get isProd => this == prod;

  FirebaseOptions get firebaseOptions => switch (this) {
    AppEnvironment.dev => DevFirebaseOptions.currentPlatform,
    AppEnvironment.qa => QaFirebaseOptions.currentPlatform,
    AppEnvironment.prod => DefaultFirebaseOptions.currentPlatform,
  };
}
