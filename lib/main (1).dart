import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

// ---------------------------------------------------------------------------
// Sabitler
// ---------------------------------------------------------------------------

const String kBase = 'https://fazilettakvimi.com';

/// Fazilet Takvimi'nin gosterdigi vakitler (sirayla).
const List<String> kKeys = [
  'imsak',
  'sabah',
  'gunes',
  'ogle',
  'ikindi',
  'aksam',
  'yatsi',
];
const List<String> kNames = [
  'İmsak',
  'Sabah',
  'Güneş',
  'Öğle',
  'İkindi',
  'Akşam',
  'Yatsı',
];

/// Takip edilen (kilinan) ve bildirim gonderilen vakitler.
const Set<String> kTracked = {'sabah', 'ogle', 'ikindi', 'aksam', 'yatsi'};

String two(int n) => n.toString().padLeft(2, '0');

String dateKey(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

String normTime(String s) {
  final List<String> p = s.split(':');
  return '${two(int.parse(p[0]))}:${p[1]}';
}

String addMinutes(String hhmm, int add) {
  final List<String> p = hhmm.split(':');
  int total = int.parse(p[0]) * 60 + int.parse(p[1]) + add;
  total = total % 1440;
  return '${two(total ~/ 60)}:${two(total % 60)}';
}

String trLower(String s) {
  return s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
}

// ---------------------------------------------------------------------------
// Fazilet Takvimi veri katmani
// ---------------------------------------------------------------------------

class Place {
  final String slug;
  final String name;
  const Place(this.slug, this.name);
}

Future<String> fetchHtml(String path) async {
  final http.Response res = await http.get(
    Uri.parse('$kBase$path'),
    headers: <String, String>{
      'User-Agent': 'Mozilla/5.0 (Linux; Android 14) NamazTakip/1.0',
      'Accept-Language': 'tr-TR,tr;q=0.9',
    },
  ).timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) {
    throw Exception('HTTP ${res.statusCode}');
  }
  return utf8.decode(res.bodyBytes);
}

String stripTags(String s) {
  return s
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&#x27;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

List<Place> parsePlaces(String html, {String? ilSlug}) {
  final String pattern = ilSlug == null
      ? r'<a\s[^>]*?href="(?:https?://fazilettakvimi\.com)?/tr/namaz-vakitleri/([a-z0-9-]+)/?"[^>]*>(.*?)</a>'
      : r'<a\s[^>]*?href="(?:https?://fazilettakvimi\.com)?/tr/namaz-vakitleri/' +
          RegExp.escape(ilSlug) +
          r'/([a-z0-9-]+)/?"[^>]*>(.*?)</a>';
  final RegExp re = RegExp(pattern, dotAll: true);
  final Set<String> seen = <String>{};
  final List<Place> result = <Place>[];
  for (final RegExpMatch m in re.allMatches(html)) {
    final String slug = m.group(1)!;
    final String name = stripTags(m.group(2)!);
    if (slug == 'turkiye' || name.isEmpty || seen.contains(slug)) continue;
    seen.add(slug);
    result.add(Place(slug, name));
  }
  return result;
}

Future<List<Place>> _cachedPlaces(
  String cacheKey,
  Future<List<Place>> Function() fetcher,
  int minCount,
) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final String? cached = prefs.getString(cacheKey);
  if (cached != null) {
    try {
      final List<dynamic> raw = jsonDecode(cached) as List<dynamic>;
      final List<Place> list = raw
          .map((dynamic e) => Place(e[0].toString(), e[1].toString()))
          .toList();
      if (list.length >= minCount) return list;
    } catch (_) {}
  }
  final List<Place> fresh = await fetcher();
  if (fresh.length < minCount) {
    throw Exception('Liste okunamadı');
  }
  await prefs.setString(
    cacheKey,
    jsonEncode(fresh.map((Place p) => <String>[p.slug, p.name]).toList()),
  );
  return fresh;
}

Future<List<Place>> loadIller() {
  return _cachedPlaces('iller_v1', () async {
    final String html = await fetchHtml('/tr/namaz-vakitleri/turkiye/');
    return parsePlaces(html);
  }, 70);
}

Future<List<Place>> loadIlceler(String ilSlug) {
  return _cachedPlaces('ilceler_v1_$ilSlug', () async {
    final String html = await fetchHtml('/tr/namaz-vakitleri/$ilSlug/');
    final List<Place> list = parsePlaces(html, ilSlug: ilSlug);
    return <Place>[const Place('', 'Merkez'), ...list];
  }, 1);
}

Map<String, String>? parseTimes(String html) {
  final String text = stripTags(html);

  // 1) Sayfadaki 7 vakitlik liste (Sabah dahil).
  final RegExp full = RegExp(
    r'İmsak\s*(\d{1,2}:\d{2})\s*Sabah\s*(\d{1,2}:\d{2})\s*Güneş\s*(\d{1,2}:\d{2})\s*Öğle\s*(\d{1,2}:\d{2})\s*İkindi\s*(\d{1,2}:\d{2})\s*Akşam\s*(\d{1,2}:\d{2})\s*Yatsı\s*(\d{1,2}:\d{2})',
  );
  final RegExpMatch? m = full.firstMatch(text);
  if (m != null) {
    final Map<String, String> r = <String, String>{};
    for (int i = 0; i < kKeys.length; i++) {
      r[kKeys[i]] = normTime(m.group(i + 1)!);
    }
    return r;
  }

  // 2) Yedek: aciklama metni (Sabah yok, imsak + 20 dk).
  final RegExp short = RegExp(
    r'İmsak\s*(\d{1,2}:\d{2}),\s*Güneş\s*(\d{1,2}:\d{2}),\s*Öğle\s*(\d{1,2}:\d{2}),\s*İkindi\s*(\d{1,2}:\d{2}),\s*Akşam\s*(\d{1,2}:\d{2}),\s*Yatsı\s*(\d{1,2}:\d{2})',
  );
  final RegExpMatch? s = short.firstMatch(text);
  if (s != null) {
    final String imsak = normTime(s.group(1)!);
    return <String, String>{
      'imsak': imsak,
      'sabah': addMinutes(imsak, 20),
      'gunes': normTime(s.group(2)!),
      'ogle': normTime(s.group(3)!),
      'ikindi': normTime(s.group(4)!),
      'aksam': normTime(s.group(5)!),
      'yatsi': normTime(s.group(6)!),
    };
  }
  return null;
}

// ---------------------------------------------------------------------------
// Bildirimler
// ---------------------------------------------------------------------------

final FlutterLocalNotificationsPlugin notifications =
    FlutterLocalNotificationsPlugin();

Future<void> initNotifications() async {
  try {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    const AndroidInitializationSettings android =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    await notifications
        .initialize(const InitializationSettings(android: android));
    final AndroidFlutterLocalNotificationsPlugin? impl =
        notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await impl?.requestNotificationsPermission();
  } catch (e) {
    debugPrint('Bildirim baslatma hatasi: $e');
  }
}

Future<void> scheduleAll(Map<String, String> times) async {
  try {
    await notifications.cancelAll();
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    for (int i = 0; i < kKeys.length; i++) {
      if (!kTracked.contains(kKeys[i])) continue;
      final String? t = times[kKeys[i]];
      if (t == null) continue;
      final List<String> parts = t.split(':');
      final int h = int.parse(parts[0]);
      final int m = int.parse(parts[1]);
      tz.TZDateTime when =
          tz.TZDateTime(tz.local, now.year, now.month, now.day, h, m);
      if (when.isBefore(now)) {
        when = when.add(const Duration(days: 1));
      }
      await notifications.zonedSchedule(
        i,
        '${kNames[i]} vakti',
        '${kNames[i]} vakti girdi.',
        when,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'vakit_channel',
            'Namaz Vakitleri',
            channelDescription: 'Namaz vakti bildirimleri',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
  } catch (e) {
    debugPrint('Bildirim planlama hatasi: $e');
  }
}

// ---------------------------------------------------------------------------
// Uygulama
// ---------------------------------------------------------------------------

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initNotifications();
  runApp(const NamazApp());
}

class NamazApp extends StatelessWidget {
  const NamazApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Namaz Takip',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF8B734B)),
      ),
      home: const RootPage(),
    );
  }
}

class RootPage extends StatefulWidget {
  const RootPage({super.key});

  @override
  State<RootPage> createState() => _RootPageState();
}

class _RootPageState extends State<RootPage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _tab == 0 ? const TodayPage() : const StatsPage(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (int i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.access_time), label: 'Bugün'),
          NavigationDestination(
              icon: Icon(Icons.bar_chart), label: 'İstatistik'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Il / ilce secici
// ---------------------------------------------------------------------------

class PlacePickerPage extends StatefulWidget {
  final String title;
  final Future<List<Place>> Function() loader;
  const PlacePickerPage({super.key, required this.title, required this.loader});

  @override
  State<PlacePickerPage> createState() => _PlacePickerPageState();
}

class _PlacePickerPageState extends State<PlacePickerPage> {
  List<Place> _all = <Place>[];
  String _query = '';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<Place> list = await widget.loader();
      if (!mounted) return;
      setState(() {
        _all = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Liste alınamadı. İnternet bağlantını kontrol et.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final String q = trLower(_query);
    final List<Place> shown = _all
        .where((Place p) => q.isEmpty || trLower(p.name).contains(q))
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!),
                      const SizedBox(height: 12),
                      FilledButton(
                          onPressed: _load, child: const Text('Tekrar dene')),
                    ],
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: TextField(
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Ara',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (String v) => setState(() => _query = v),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (BuildContext c, int i) {
                          return ListTile(
                            title: Text(shown[i].name),
                            onTap: () => Navigator.pop(context, shown[i]),
                          );
                        },
                      ),
                    ),
                  ],
                ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bugun sayfasi
// ---------------------------------------------------------------------------

class TodayPage extends StatefulWidget {
  const TodayPage({super.key});

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  String _locPath = 'istanbul';
  String _locName = 'İstanbul';
  Map<String, String>? _times;
  Set<String> _done = <String>{};
  bool _loading = true;
  String? _error;
  DateTime _now = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    _locPath = prefs.getString('loc_path') ?? 'istanbul';
    _locName = prefs.getString('loc_name') ?? 'İstanbul';

    final String today = dateKey(DateTime.now());
    _done = (prefs.getStringList('done_$today') ?? <String>[]).toSet();

    final String cacheKey = 'times_v2_${_locPath.replaceAll('/', '_')}_$today';
    Map<String, String>? result;
    try {
      final String html = await fetchHtml('/tr/namaz-vakitleri/$_locPath/');
      result = parseTimes(html);
      if (result != null) {
        await prefs.setString(cacheKey, jsonEncode(result));
      }
    } catch (e) {
      debugPrint('Vakit alma hatasi: $e');
    }

    if (result == null) {
      final String? cached = prefs.getString(cacheKey);
      if (cached != null) {
        final Map<String, dynamic> raw =
            jsonDecode(cached) as Map<String, dynamic>;
        result = raw.map((String k, dynamic v) => MapEntry(k, v.toString()));
      }
    }

    if (!mounted) return;
    if (result == null) {
      setState(() {
        _loading = false;
        _error = 'Vakitler alınamadı. İnternet bağlantını kontrol et.';
      });
      return;
    }

    setState(() {
      _times = result;
      _loading = false;
    });
    await scheduleAll(result);
  }

  Future<void> _toggle(String key, bool value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    setState(() {
      if (value) {
        _done.add(key);
      } else {
        _done.remove(key);
      }
    });
    await prefs.setStringList(
      'done_${dateKey(DateTime.now())}',
      _done.toList(),
    );
  }

  Future<void> _pickLocation() async {
    final Place? il = await Navigator.push<Place>(
      context,
      MaterialPageRoute<Place>(
        builder: (BuildContext c) =>
            PlacePickerPage(title: 'İl seç', loader: loadIller),
      ),
    );
    if (il == null || !mounted) return;
    final Place? ilce = await Navigator.push<Place>(
      context,
      MaterialPageRoute<Place>(
        builder: (BuildContext c) => PlacePickerPage(
          title: '${il.name} - ilçe seç',
          loader: () => loadIlceler(il.slug),
        ),
      ),
    );
    if (ilce == null) return;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (ilce.slug.isEmpty) {
      await prefs.setString('loc_path', il.slug);
      await prefs.setString('loc_name', il.name);
    } else {
      await prefs.setString('loc_path', '${il.slug}/${ilce.slug}');
      await prefs.setString('loc_name', '${il.name} / ${ilce.name}');
    }
    await _load();
  }

  DateTime _timeToday(String hhmm) {
    final List<String> p = hhmm.split(':');
    return DateTime(
        _now.year, _now.month, _now.day, int.parse(p[0]), int.parse(p[1]));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_locName),
        actions: [
          IconButton(
            icon: const Icon(Icons.location_city),
            tooltip: 'İl / ilçe seç',
            onPressed: _pickLocation,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Yenile',
            onPressed: _load,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || _times == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error ?? 'Bilinmeyen hata', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Tekrar dene')),
            ],
          ),
        ),
      );
    }

    final Map<String, String> times = _times!;

    int nextIdx = -1;
    DateTime? nextTime;
    for (int i = 0; i < kKeys.length; i++) {
      final DateTime t = _timeToday(times[kKeys[i]]!);
      if (t.isAfter(_now)) {
        nextIdx = i;
        nextTime = t;
        break;
      }
    }
    if (nextIdx == -1) {
      nextIdx = 0;
      nextTime = _timeToday(times[kKeys[0]]!).add(const Duration(days: 1));
    }
    final Duration left = nextTime!.difference(_now);
    final String countdown =
        '${two(left.inHours)}:${two(left.inMinutes % 60)}:${two(left.inSeconds % 60)}';

    int doneCount = 0;
    for (final String k in kTracked) {
      if (_done.contains(k)) doneCount++;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text('${kNames[nextIdx]} vaktine kalan',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(countdown,
                    style: Theme.of(context)
                        .textTheme
                        .displaySmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (int i = 0; i < kKeys.length; i++) _row(i, times, nextIdx),
        const SizedBox(height: 8),
        Center(
          child: Text('Bugün: $doneCount/5 vakit',
              style: Theme.of(context).textTheme.bodyLarge),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text('Kaynak: Fazilet Takvimi',
              style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }

  Widget _row(int i, Map<String, String> times, int nextIdx) {
    final String key = kKeys[i];
    final bool highlight = i == nextIdx;
    final ShapeBorder? shape = highlight
        ? RoundedRectangleBorder(
            side: BorderSide(
                color: Theme.of(context).colorScheme.primary, width: 2),
            borderRadius: BorderRadius.circular(12),
          )
        : null;
    final Text timeText =
        Text(times[key]!, style: Theme.of(context).textTheme.titleLarge);

    if (!kTracked.contains(key)) {
      return Card(
        shape: shape,
        child: ListTile(
          title: Text(kNames[i]),
          subtitle: const Text('Bilgi'),
          trailing: timeText,
        ),
      );
    }
    return Card(
      shape: shape,
      child: CheckboxListTile(
        value: _done.contains(key),
        onChanged: (bool? v) => _toggle(key, v ?? false),
        title: Text(kNames[i]),
        subtitle: Text(_done.contains(key) ? 'Kılındı' : 'Bekliyor'),
        secondary: timeText,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Istatistik sayfasi
// ---------------------------------------------------------------------------

class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  List<int> _counts = <int>[];
  List<DateTime> _days = <DateTime>[];
  int _streak = 0;
  int _total = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final DateTime today = DateTime.now();
    final List<int> counts = <int>[];
    final List<DateTime> days = <DateTime>[];
    for (int i = 6; i >= 0; i--) {
      final DateTime d = DateTime(today.year, today.month, today.day - i);
      days.add(d);
      counts.add(
          (prefs.getStringList('done_${dateKey(d)}') ?? <String>[]).length);
    }

    int streak = 0;
    for (int i = 0; i < 365; i++) {
      final DateTime d = DateTime(today.year, today.month, today.day - i);
      final int c =
          (prefs.getStringList('done_${dateKey(d)}') ?? <String>[]).length;
      if (c >= 5) {
        streak++;
      } else if (i == 0) {
        continue; // bugun henuz tamamlanmadiysa seriyi bozma
      } else {
        break;
      }
    }

    int total = 0;
    for (final String k in prefs.getKeys()) {
      if (k.startsWith('done_')) {
        total += (prefs.getStringList(k) ?? <String>[]).length;
      }
    }

    if (!mounted) return;
    setState(() {
      _counts = counts;
      _days = days;
      _streak = streak;
      _total = total;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    const List<String> dayNames = [
      'Pzt',
      'Sal',
      'Çar',
      'Per',
      'Cum',
      'Cmt',
      'Paz'
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('İstatistik')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                        child: _statCard(
                            context, '$_streak', 'Gün serisi (5/5)')),
                    const SizedBox(width: 12),
                    Expanded(
                        child: _statCard(context, '$_total', 'Toplam vakit')),
                  ],
                ),
                const SizedBox(height: 20),
                Text('Son 7 gün',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                for (int i = 0; i < _days.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        SizedBox(
                            width: 40,
                            child: Text(dayNames[_days[i].weekday - 1])),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: _counts[i] / 5,
                              minHeight: 14,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text('${_counts[i]}/5'),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _statCard(BuildContext context, String value, String label) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(value,
                style: Theme.of(context)
                    .textTheme
                    .headlineMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(label, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
