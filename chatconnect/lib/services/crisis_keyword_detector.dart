/// On-device crisis keyword check for text that never goes to kai-backend
/// (currently: journal entries, which stay private on the phone).
///
/// MIRRORS `CRISIS_KEYWORDS`, `_CRISIS_TOKEN_MAP` and
/// `_normalize_for_crisis` in `kai-backend/main.py`. When you change one,
/// change the other — both must agree on what counts as a hard crisis
/// signal in English, Filipino and Hiligaynon.
///
/// TODO(native-speaker review): the Filipino/Hiligaynon phrases still need a
/// native-speaker check by WVSU Guidance (Pototan) staff.
class CrisisKeywordDetector {
  CrisisKeywordDetector._();

  static const _keywords = [
    // --- English ---
    'suicide', 'suicidal', 'commit suicide', 'kill myself', 'killing myself',
    'end my life', 'ending my life', 'take my own life', 'taking my own life',
    'want to die', 'wanna die', 'want to be dead', 'wish i was dead',
    'wish i were dead', 'better off dead', 'rather be dead',
    "don't want to live", 'do not want to live',
    'no reason to live', 'no point in living', 'no point living',
    'not worth living', 'nothing left to live for', 'nothing matters anymore',
    'better off without me', "don't want to be here anymore",
    "don't want to exist", 'disappear forever', 'give up on life',
    "can't go on", 'cant go on', 'end it all',
    'self harm', 'self-harm', 'hurt myself', 'hurting myself', 'cut myself',
    'cutting myself',

    // --- Filipino (Tagalog) ---
    // Not bare "pakamatay": "magpakamatay sa trabaho" is an idiom.
    'magpapakamatay ako', 'magpapakamatay na ako', 'magpakamatay na lang ako',
    'gusto ko magpakamatay', 'gusto kong magpakamatay',
    'gusto ko na magpakamatay', 'balak ko magpakamatay',
    'balak kong magpakamatay', 'iniisip ko magpakamatay',
    'naisip ko magpakamatay', 'pagpapakamatay',
    'gusto ko na mamatay', 'gusto ko na lang mamatay', 'gusto kong mamatay',
    'gusto ko mamatay', 'sana mamatay na ako', 'sana mamatay na lang ako',
    'sana patay na ako', 'mas mabuti pa mamatay', 'mas mabuti pang mamatay',
    'papatayin ko sarili ko', 'papatayin ko ang sarili ko',
    'papatayin ko na sarili ko', 'papatayin ko na lang sarili ko',
    'papatayin ko na lang ang sarili ko',
    'patayin ko sarili ko', 'patayin ko ang sarili ko',
    'tapusin ko na buhay ko', 'tapusin ko na ang buhay ko',
    'wawakasan ko na buhay ko', 'wakasan ang buhay ko',
    'ayoko na mabuhay', 'ayaw ko na mabuhay', 'ayoko na mabuhay pa',
    'wala na akong dahilan para mabuhay', 'wala na ako dahilan para mabuhay',
    'wala nang saysay ang buhay ko', 'wala na saysay buhay ko',
    'mas mabuti pa kung wala na ako', 'mas okay pa kung wala na ako',
    'sana hindi na ako nagising', 'sana di na ako magising',
    'laslas',
    'saktan ko sarili ko', 'saktan ang sarili ko', 'sasaktan ko sarili ko',
    'sinasaktan ko sarili ko', 'sinasaktan ko ang sarili ko',

    // --- Hiligaynon (Ilonggo) ---
    'hikog',
    // "gusto ko na mapatay" can mean "want to kill [something]" in Tagalog;
    // accepted because Pototan students are mostly Hiligaynon speakers.
    'gusto ko na mapatay', 'gusto ko na lang mapatay',
    'luyag ko na lang mapatay', 'luyag ko na mapatay',
    'patyon ko akon kaugalingon', 'patyon ko ang akon kaugalingon',
    'patyon ko na akon kaugalingon',
    'tapuson ko na akon kabuhi', 'tapuson ko na ang akon kabuhi',
    'tapuson ko akon kabuhi',
    'indi ko na luyag mabuhi', 'indi na ko luyag mabuhi',
    'indi ko na gusto mabuhi', 'ayaw ko na mabuhi', 'ayaw ko na magkabuhi',
    'wala na ko rason mabuhi', 'wala na ako rason mabuhi',
    'wala na ko gana mabuhi', 'wala na ako gana mabuhi',
    'mas maayo pa nga wala na ko', 'mas maayo pa kung wala na ko',
    'mas maayo pa nga mapatay na lang ko',
    'samaran ko akon kaugalingon', 'samaran ko ang akon kaugalingon',
    'ginasamaran ko akon kaugalingon', 'ginasamaran ko ang akon kaugalingon',
    // "sakiton" = to hurt. Both word orders: "akon kaugalingon" and
    // "kaugalingon ko" (e.g. "gusto sakiton kaugalingon ko").
    'sakiton kaugalingon ko', 'sakiton ko kaugalingon ko',
    'sakiton akon kaugalingon', 'sakiton ang akon kaugalingon',
    'sakiton ko akon kaugalingon', 'sakiton ko ang akon kaugalingon',
    'ginasakit ko akon kaugalingon', 'ginasakit ko kaugalingon ko',
    'samaran kaugalingon ko', 'samaran ko kaugalingon ko',
    'ginasamaran ko kaugalingon ko',
    'patyon kaugalingon ko', 'patyon ko kaugalingon ko',
    'patyon ko na kaugalingon ko', 'patyon ko na lang kaugalingon ko',
    'patyon ko na lang akon kaugalingon',
  ];

  static const _tokenMap = {
    'q': 'ko',
    'aq': 'ako',
    'ak': 'ako',
    'n': 'na',
    'nang': 'na',
    'ng': 'na',
    'nlng': 'na lang',
    'nalang': 'na lang',
    'nlang': 'na lang',
    'lng': 'lang',
    'gsto': 'gusto',
    'gus2': 'gusto',
    'gustu': 'gusto',
    'ayoq': 'ayoko',
    'ayuko': 'ayoko',
    'srili': 'sarili',
    'kng': 'kung',
    'pra': 'para',
    'wla': 'wala',
    'ndi': 'indi',
  };

  static final _nonWord = RegExp(r"[^\p{L}\p{N}'\-]+", unicode: true);

  static String _normalize(String text) {
    final cleaned = text
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll(_nonWord, ' ');
    final words = cleaned
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => _tokenMap[w] ?? w);
    return ' ${words.join(' ')} ';
  }

  static final List<String> _normalizedKeywords = [
    for (final k in _keywords) _normalize(k).trim(),
  ];

  /// True if [text] contains an unambiguous crisis phrase in English,
  /// Filipino or Hiligaynon (including common texting spellings).
  static bool hasCrisisLanguage(String text) {
    final normalized = _normalize(text);
    return _normalizedKeywords.any(normalized.contains);
  }
}
