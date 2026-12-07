// test/clinic_input_test.dart
// Testar att adresskoden plockas ut rätt oavsett hur användaren skriver in den.

import 'package:flutter_test/flutter_test.dart';
import 'package:kvalprak_app/services/url_service.dart';

void main() {
  group('Adresskoden tolkas rätt', () {
    test('bara koden', () {
      expect(UrlService.normalizeSubdomain('solgarden'), 'solgarden');
    });

    test('med hela adressen', () {
      expect(UrlService.normalizeSubdomain('solgarden.orna.vardna.se'), 'solgarden');
    });

    test('med https:// framför', () {
      expect(UrlService.normalizeSubdomain('https://solgarden.orna.vardna.se'), 'solgarden');
    });

    test('med http:// framför', () {
      expect(UrlService.normalizeSubdomain('http://solgarden.orna.vardna.se'), 'solgarden');
    });

    test('med avslutande snedstreck', () {
      expect(UrlService.normalizeSubdomain('https://solgarden.orna.vardna.se/'), 'solgarden');
    });

    test('med sökväg efter adressen', () {
      expect(UrlService.normalizeSubdomain('https://solgarden.orna.vardna.se/login'), 'solgarden');
    });

    test('med www framför', () {
      expect(UrlService.normalizeSubdomain('www.solgarden.orna.vardna.se'), 'solgarden');
    });

    test('med stora bokstäver', () {
      expect(UrlService.normalizeSubdomain('SolGarden'), 'solgarden');
    });

    test('med mellanslag runt om', () {
      expect(UrlService.normalizeSubdomain('  solgarden  '), 'solgarden');
    });

    test('tomt fält ger tomt resultat', () {
      expect(UrlService.normalizeSubdomain(''), '');
      expect(UrlService.normalizeSubdomain('   '), '');
    });
  });
}
