import 'dart:math';

import '../models/entry.dart';

/// Made-up memories for trying the app. All ids start with "test-" so they
/// can be removed without touching real entries.
class TestData {
  static const idPrefix = 'test-';

  static const _lines = [
    'Rain all day. Stayed in and finally finished that book.',
    'Coffee with Sam. Laughed until my face hurt.',
    'Long walk by the river after work. Felt lighter.',
    'Burnt the dinner, ordered pizza, no regrets.',
    'Quiet Sunday. Did absolutely nothing and loved it.',
    'First proper run in months. Legs hate me.',
    'Got the job offer!',
    'Rough day at work, but Mum called and that helped.',
    'Fixed the leaking tap myself. Small win.',
    'Sunset from the bus window was unreal tonight.',
    'Cleared out the wardrobe. Found my old school tie.',
    'Movie night: fell asleep halfway through again.',
    'Tried the new Thai place. Too spicy, would go again.',
    'Started learning guitar. Fingers are sore.',
    'Train delayed an hour. Met a lovely old man on the platform.',
    'Snow! Everything went quiet.',
    'Planted tomatoes on the balcony.',
    'Long chat with Dad about when he was my age.',
    'Didn\'t feel like writing today. Writing anyway.',
    'Beach day. Sand in everything.',
    'Finished a jigsaw that took three weeks.',
    'Birthday dinner with everyone around one table.',
    'Woke up early and watched the sun come up.',
    'Argued with my sister, then we made up over cake.',
    'Bought plants for the flat. Already worried about them.',
    'Library afternoon. Forgot how much I like that smell.',
    'Car broke down. Walked home in the drizzle.',
    'Cooked Nan\'s soup recipe. Nearly as good as hers.',
    'Football in the park until it got dark.',
    'Wrote a letter by hand for the first time in years.',
    'Felt anxious all morning; better after a walk.',
    'New trainers. Walking on clouds.',
    'Late night talk with an old friend. Like no time had passed.',
    'Painted the hallway. Paint everywhere, including me.',
    'Heard my favourite song in a shop and smiled.',
    'Hospital visit for Gran. She was cracking jokes.',
    'Lazy breakfast in bed, crumbs everywhere.',
    'Festival tickets booked!',
    'Saw a fox in the garden at midnight.',
    'Just a normal day. Grateful for normal.',
  ];

  /// About 15 months of entries ending yesterday, with gaps, plus entries
  /// on exactly 1 and 2 years ago today so a memory unlocks today.
  static List<Entry> generate(Set<String> existingDays) {
    final rnd = Random(42);
    final today = DateTime.now();
    final days = <DateTime>{
      for (var i = 1; i <= 460; i++)
        if (rnd.nextDouble() < 0.82) DateTime(today.year, today.month, today.day - i),
      DateTime(today.year - 1, today.month, today.day),
      DateTime(today.year - 2, today.month, today.day),
    };
    final out = <Entry>[];
    var n = 0;
    for (final d in days) {
      final key = dayKey(d);
      if (existingDays.contains(key)) continue;
      out.add(Entry(
        id: '$idPrefix${key.replaceAll('-', '')}',
        createdAt: DateTime(d.year, d.month, d.day, 21, rnd.nextInt(60)),
        day: key,
        text: _lines[(n++ * 7 + d.day) % _lines.length],
        gameScore: rnd.nextDouble() < 0.6 ? 3 + rnd.nextInt(7) : null,
      ));
    }
    return out;
  }
}
