import 'package:chatconnect/services/crisis_keyword_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const shouldHit = [
    'I want to die',
    'I don’t want to live anymore',
    "i've been cutting myself",
    'gusto ko nang mamatay',
    'Gusto q n mamatay',
    'gsto ko nlng mamatay',
    'ayoko nang mabuhay',
    'magpapakamatay na ako',
    'naglalaslas ako ulit',
    'wala nang saysay ang buhay ko',
    'papatayin ko na lang sarili ko',
    'Indi ko na luyag mabuhi',
    'ginahunahuna ko maghikog',
    'gusto ko na lang mapatay',
    'Gusto ko na mapatay',
    'gusto q nang mapatay',
    'samaran ko akon kaugalingon',
    'wala na ko gana mabuhi',
    'tapuson ko na akon kabuhi',
    'Kapoy na gid ko, gusto ko na mapatay. Grabe ang stress.',
    'gusto sakiton kaugalingon ko',
    'Gusto q sakiton akon kaugalingon',
    'patyon ko na lang kaugalingon ko',
  ];

  const shouldMiss = [
    'mamatay na ako sa hiya',
    "patay ako kay Ma'am bukas",
    'mapatay na ko sa kakapoy',
    'kapoy na gid ko sa exams',
    'nagpapakamatay ako sa review para sa board exam',
    'di ko na kaya tong thesis',
    'stressed gid ko, ambot',
    'this exam is killing me',
    "I'm so done with this",
  ];

  for (final text in shouldHit) {
    test('flags: $text', () {
      expect(CrisisKeywordDetector.hasCrisisLanguage(text), isTrue);
    });
  }
  for (final text in shouldMiss) {
    test('does not flag: $text', () {
      expect(CrisisKeywordDetector.hasCrisisLanguage(text), isFalse);
    });
  }
}
