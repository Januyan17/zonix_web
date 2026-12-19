import 'package:flutter_test/flutter_test.dart';
import 'package:zonixweb/core/config/app_environment.dart';

void main() {
  group('AppEnvironment.resolve', () {
    test('defaults to prod when nothing is set', () {
      expect(AppEnvironment.resolve('', null), AppEnvironment.prod);
    });

    test('uses the dart-define value first', () {
      expect(AppEnvironment.resolve('dev', 'qa'), AppEnvironment.dev);
      expect(AppEnvironment.resolve('qa', null), AppEnvironment.qa);
    });

    test('falls back to the Android flavor', () {
      expect(AppEnvironment.resolve('', 'qa'), AppEnvironment.qa);
      expect(AppEnvironment.resolve('', 'prod'), AppEnvironment.prod);
    });

    test('unknown values fall back to prod', () {
      expect(AppEnvironment.resolve('staging', null), AppEnvironment.prod);
      expect(AppEnvironment.resolve('', 'staging'), AppEnvironment.prod);
    });

    test('the test run itself is prod', () {
      expect(AppEnvironment.current, AppEnvironment.prod);
    });
  });
}
