class PlayStoreApp {
  final String id;
  final String title;
  final String developer;
  final double rating;
  final String iconUrl;

  const PlayStoreApp({
    required this.id,
    required this.title,
    required this.developer,
    required this.rating,
    required this.iconUrl,
  });
}

class PlayStoreScraper {
  static const List<PlayStoreApp> _localApps = [
    // Social
    PlayStoreApp(
      id: 'com.facebook.katana',
      title: 'Facebook',
      developer: 'Meta Platforms, Inc.',
      rating: 4.1,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.instagram.android',
      title: 'Instagram',
      developer: 'Meta Platforms, Inc.',
      rating: 4.3,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.snapchat.android',
      title: 'Snapchat',
      developer: 'Snap Inc',
      rating: 4.1,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.twitter.android',
      title: 'X',
      developer: 'X Corp.',
      rating: 4.0,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'org.telegram.messenger',
      title: 'Telegram',
      developer: 'Telegram FZ-LLC',
      rating: 4.3,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.linkedin.android',
      title: 'LinkedIn',
      developer: 'LinkedIn',
      rating: 4.3,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.google.android.youtube',
      title: 'YouTube',
      developer: 'Google LLC',
      rating: 4.2,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.instagram.barcelona',
      title: 'Threads',
      developer: 'Instagram',
      rating: 4.1,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.whatsapp',
      title: 'WhatsApp',
      developer: 'WhatsApp LLC',
      rating: 4.2,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.zhiliaoapp.musically',
      title: 'TikTok',
      developer: 'TikTok Pte. Ltd.',
      rating: 4.4,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'in.mohalla.sharechat',
      title: 'ShareChat',
      developer: 'ShareChat',
      rating: 4.3,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.eterno.shortvideos',
      title: 'Josh',
      developer: 'VerSe Innovation',
      rating: 4.1,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'in.mohalla.video',
      title: 'Moj',
      developer: 'ShareChat',
      rating: 4.2,
      iconUrl: '',
    ),

    // Games
    PlayStoreApp(
      id: 'com.pubg.imobile',
      title: 'BGMI',
      developer: 'KRAFTON, Inc.',
      rating: 4.3,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.dts.freefireth',
      title: 'Free Fire',
      developer: 'Garena International I',
      rating: 4.0,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.tencent.ig',
      title: 'PUBG Mobile',
      developer: 'Level Infinite',
      rating: 4.2,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.king.candycrushsaga',
      title: 'Candy Crush Saga',
      developer: 'King',
      rating: 4.6,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.kiloo.subwaysurf',
      title: 'Subway Surfers',
      developer: 'SYBO Games',
      rating: 4.5,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.tencent.iglite',
      title: 'PUBG Lite',
      developer: 'Level Infinite',
      rating: 4.1,
      iconUrl: '',
    ),

    // Utilities & AI
    PlayStoreApp(
      id: 'com.openai.chatgpt',
      title: 'ChatGPT',
      developer: 'OpenAI',
      rating: 4.7,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.google.android.apps.bard',
      title: 'Gemini',
      developer: 'Google LLC',
      rating: 4.5,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'ai.anthropic.claude',
      title: 'Claude',
      developer: 'Anthropic',
      rating: 4.6,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'ai.x.grok',
      title: 'Grok',
      developer: 'xAI',
      rating: 4.0,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'ai.perplexity.app.android',
      title: 'Perplexity',
      developer: 'Perplexity AI',
      rating: 4.7,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.google.android.googlequicksearchbox',
      title: 'Google App',
      developer: 'Google LLC',
      rating: 4.1,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.android.chrome',
      title: 'Chrome',
      developer: 'Google LLC',
      rating: 4.1,
      iconUrl: '',
    ),

    // Food & Entertainment
    PlayStoreApp(
      id: 'in.swiggy.android',
      title: 'Swiggy',
      developer: 'Swiggy',
      rating: 4.4,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.application.zomato',
      title: 'Zomato',
      developer: 'Zomato',
      rating: 4.5,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.grofers.customerapp',
      title: 'Blinkit',
      developer: 'Blinkit',
      rating: 4.5,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.mxtech.videoplayer.ad',
      title: 'MX Player',
      developer: 'MX Media',
      rating: 4.3,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.netflix.mediaclient',
      title: 'Netflix',
      developer: 'Netflix, Inc.',
      rating: 4.3,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.amazon.avod.thirdpartyclient',
      title: 'Amazon Prime Video',
      developer: 'Amazon Mobile LLC',
      rating: 4.1,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'in.startv.hotstar',
      title: 'Disney+ Hotstar',
      developer: 'Novi Digital',
      rating: 4.0,
      iconUrl: '',
    ),
    PlayStoreApp(
      id: 'com.spotify.music',
      title: 'Spotify',
      developer: 'Spotify AB',
      rating: 4.4,
      iconUrl: '',
    ),
  ];

  static Future<List<PlayStoreApp>> searchApps(String query) async {
    if (query.trim().isEmpty) return [];

    final q = query.trim().toLowerCase();

    // Filter local list
    final results = _localApps.where((app) {
      return app.title.toLowerCase().contains(q) ||
          app.id.toLowerCase().contains(q);
    }).toList();

    return Future.value(results);
  }

  static PlayStoreApp? getAppById(String id) {
    try {
      return _localApps.firstWhere((app) => app.id == id);
    } catch (_) {
      return null;
    }
  }
}
