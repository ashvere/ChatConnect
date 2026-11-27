class MentalHealthQuote {
  const MentalHealthQuote({required this.text, required this.author});

  final String text;
  final String author;
}

class MentalHealthQuotes {
  MentalHealthQuotes._();

  static const all = [
    MentalHealthQuote(
      text:
          "You don't have to control your thoughts. You just have to "
          'stop letting them control you.',
      author: 'Dan Millman',
    ),
    MentalHealthQuote(
      text: 'It is okay to not be okay, as long as you are not giving up.',
      author: 'Karen Salmansohn',
    ),
    MentalHealthQuote(
      text: 'Self-care is how you take your power back.',
      author: 'Lalah Delia',
    ),
    MentalHealthQuote(
      text: 'You are not your illness. You have an individual story to tell.',
      author: 'Julian Seifter',
    ),
    MentalHealthQuote(text: 'Progress, not perfection.', author: 'Anonymous'),
    MentalHealthQuote(
      text:
          'Rest is not idleness, and lying sometimes on the grass under '
          'trees on a summer\'s day is by no means a waste of time.',
      author: 'John Lubbock',
    ),
    MentalHealthQuote(
      text:
          'Your present circumstances don\'t determine where you can go; '
          'they merely determine where you start.',
      author: 'Nido Qubein',
    ),
    MentalHealthQuote(
      text: 'Healing takes time, and asking for help is a courageous step.',
      author: 'Mariska Hargitay',
    ),
    MentalHealthQuote(
      text:
          "You've survived 100% of your worst days. You're doing better "
          'than you think.',
      author: 'Anonymous',
    ),
    MentalHealthQuote(
      text: 'Small steps still move you forward.',
      author: 'Anonymous',
    ),
  ];

  /// Quotes matched to each mood on the Dashboard's "How are you feeling"
  /// row. Only well-known quotes with a reliable source are used here.
  static const byMood = <String, List<MentalHealthQuote>>{
    'Happy': [
      MentalHealthQuote(
        text:
            'Happiness is not something ready made. It comes from your own '
            'actions.',
        author: 'Dalai Lama',
      ),
      MentalHealthQuote(
        text:
            'The best way to cheer yourself up is to try to cheer somebody '
            'else up.',
        author: 'Mark Twain',
      ),
      MentalHealthQuote(
        text:
            'Count your age by friends, not years. Count your life by '
            'smiles, not tears.',
        author: 'John Lennon',
      ),
    ],
    'Okay': [
      MentalHealthQuote(
        text:
            'Almost everything will work again if you unplug it for a few '
            'minutes, including you.',
        author: 'Anne Lamott',
      ),
      MentalHealthQuote(text: 'Progress, not perfection.', author: 'Anonymous'),
      MentalHealthQuote(
        text: 'Small steps still move you forward.',
        author: 'Anonymous',
      ),
    ],
    'Sad': [
      MentalHealthQuote(
        text: "There is hope, even when your brain tells you there isn't.",
        author: 'John Green',
      ),
      MentalHealthQuote(
        text: 'Even the darkest night will end and the sun will rise.',
        author: 'Victor Hugo',
      ),
      MentalHealthQuote(
        text: 'It is okay to not be okay, as long as you are not giving up.',
        author: 'Karen Salmansohn',
      ),
    ],
    'Angry': [
      MentalHealthQuote(
        text:
            'When angry, count ten before you speak; if very angry, a '
            'hundred.',
        author: 'Thomas Jefferson',
      ),
      MentalHealthQuote(
        text:
            'Speak when you are angry and you will make the best speech you '
            'will ever regret.',
        author: 'Ambrose Bierce',
      ),
      MentalHealthQuote(
        text:
            "You don't have to control your thoughts. You just have to stop "
            'letting them control you.',
        author: 'Dan Millman',
      ),
    ],
    'Anxious': [
      MentalHealthQuote(
        text:
            'Worry does not empty tomorrow of its sorrow. It empties today of '
            'its strength.',
        author: 'Corrie ten Boom',
      ),
      MentalHealthQuote(
        text:
            'Feelings come and go like clouds in a windy sky. Conscious '
            'breathing is my anchor.',
        author: 'Thich Nhat Hanh',
      ),
      MentalHealthQuote(
        text: 'Nothing diminishes anxiety faster than action.',
        author: 'Walter Anderson',
      ),
    ],
  };

  static int _dayOfYear() {
    final now = DateTime.now();
    return now.difference(DateTime(now.year, 1, 1)).inDays;
  }

  /// Stable for the whole day (not re-randomized on every rebuild) so the
  /// card doesn't flicker to a different quote on every setState elsewhere
  /// on the Dashboard.
  static MentalHealthQuote quoteOfTheDay() => all[_dayOfYear() % all.length];

  /// The quote for the mood the student just logged (also stable for the
  /// day), or the general [quoteOfTheDay] when no mood is logged yet.
  static MentalHealthQuote forMood(String? moodLabel) {
    final list = byMood[moodLabel];
    if (list == null || list.isEmpty) return quoteOfTheDay();
    return list[_dayOfYear() % list.length];
  }
}
