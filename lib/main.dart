import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

// ---------------------------------------------------------------------------
// Veri
// ---------------------------------------------------------------------------

class City {
  final String name;
  final double lat;
  final double lon;
  const City(this.name, this.lat, this.lon);
}

const List<City> kCities = [
  City('İstanbul', 41.0082, 28.9784),
  City('Ankara', 39.9334, 32.8597),
  City('İzmir', 38.4237, 27.1428),
  City('Bursa', 40.1885, 29.0610),
  City('Antalya', 36.8969, 30.7133),
  City('Adana', 37.0000, 35.3213),
  City('Konya', 37.8746, 32.4932),
  City('Gaziantep', 37.0662, 37.3833),
  City('Şanlıurfa', 37.1591, 38.7969),
  City('Kayseri', 38.7312, 35.4787),
  City('Trabzon', 41.0027, 39.7168),
  City('Diyarbakır', 37.9144, 40.2306),
  City('Samsun', 41.2867, 36.3300),
  City('Erzurum', 39.9000, 41.2700),
  City('Eskişehir', 39.7767, 30.5206),
  City('Mersin', 36.8121, 34.6415),
  City('Van', 38.4891, 43.4089),
  City('Malatya', 38.3552, 38.3095),
  City('Sakarya', 40.7569, 30.3781),
  City('Kocaeli', 40.7654, 29.9408),
  City('Denizli', 37.7765, 29.0864),
  City('Balıkesir', 39.6484, 27.8826),
  City('Çanakkale', 40.1553, 26.4142),
  City('Edirne', 41.6818, 26.5623),
  City('Muğla', 37.2153, 28.3636),
  City('Aydın', 37.8560, 27.8416),
  City('Tekirdağ', 40.9780, 27.5110),
  City('Sivas', 39.7477, 37.0179),
  City('Hatay', 36.4018, 36.3498),
  City('Manisa', 38.6191, 27.4289),
];

const List<String> kKeys = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];
const List<String> kNames = ['İmsak', 'Öğle', 'İkindi', 'Akşam', 'Yatsı'];

String two(int n) => n.toString().padLeft(2, '0');

String dateKey(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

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
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1B6B4A)),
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
          NavigationDestination(
              icon: Icon(Icons.access_time), label: 'Bugün'),
          NavigationDestination(
              icon: Icon(Icons.bar_chart), label: 'İstatistik'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bugün sayfası
// ---------------------------------------------------------------------------

class TodayPage extends StatefulWidget {
  const TodayPage({super.key});

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  int _cityIdx = 0;
  Map<String, String>? _times;
  Set<int> _done = <int>{};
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
    _cityIdx = prefs.getInt('city') ?? 0;
    if (_cityIdx < 0 || _cityIdx >= kCities.length) _cityIdx = 0;

    final List<String> doneList =
        prefs.getStringList('done_${dateKey(DateTime.now())}') ?? <String>[];
    _done = doneList.map((String s) => int.parse(s)).toSet();

    final City city = kCities[_cityIdx];
    final String today = dateKey(DateTime.now());
    final String cacheKey = 'times_${city.name}_$today';

    Map<String, String>? result;
    try {
      final DateTime d = DateTime.now();
      final Uri uri = Uri.https(
        'api.aladhan.com',
        '/v1/timings/${two(d.day)}-${two(d.month)}-${d.year}',
        <String, String>{
          'latitude': city.lat.toString(),
          'longitude': city.lon.toString(),
          'method': '13',
        },
      );
      final http.Response res =
          await http.get(uri).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final dynamic body = jsonDecode(res.body);
        final dynamic timings = body['data']['timings'];
        final Map<String, String> parsed = <String, String>{};
        for (final String k in kKeys) {
          final Match? m =
              RegExp(r'(\d{1,2}):(\d{2})').firstMatch(timings[k].toString());
          if (m != null) {
            parsed[k] = '${two(int.parse(m.group(1)!))}:${m.group(2)}';
          }
        }
        if (parsed.length == kKeys.length) {
          result = parsed;
          await prefs.setString(cacheKey, jsonEncode(parsed));
        }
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

  Future<void> _toggle(int i, bool value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    setState(() {
      if (value) {
        _done.add(i);
      } else {
        _done.remove(i);
      }
    });
    await prefs.setStringList(
      'done_${dateKey(DateTime.now())}',
      _done.map((int e) => e.toString()).toList(),
    );
  }

  Future<void> _pickCity() async {
    final int? picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (BuildContext c, ScrollController controller) {
            return ListView.builder(
              controller: controller,
              itemCount: kCities.length,
              itemBuilder: (BuildContext c2, int i) {
                return ListTile(
                  title: Text(kCities[i].name),
                  trailing: i == _cityIdx ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(ctx, i),
                );
              },
            );
          },
        );
      },
    );
    if (picked != null) {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt('city', picked);
      await _load();
    }
  }

  DateTime _timeToday(String hhmm) {
    final List<String> p = hhmm.split(':');
    return DateTime(
        _now.year, _now.month, _now.day, int.parse(p[0]), int.parse(p[1]));
  }

  @override
  Widget build(BuildContext context) {
    final City city = kCities[_cityIdx];
    return Scaffold(
      appBar: AppBar(
        title: Text(city.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.location_city),
            tooltip: 'Şehir seç',
            onPressed: _pickCity,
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
        for (int i = 0; i < kKeys.length; i++)
          Card(
            shape: i == nextIdx
                ? RoundedRectangleBorder(
                    side: BorderSide(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2),
                    borderRadius: BorderRadius.circular(12),
                  )
                : null,
            child: CheckboxListTile(
              value: _done.contains(i),
              onChanged: (bool? v) => _toggle(i, v ?? false),
              title: Text(kNames[i]),
              subtitle: Text(_done.contains(i) ? 'Kılındı' : 'Bekliyor'),
              secondary: Text(times[kKeys[i]]!,
                  style: Theme.of(context).textTheme.titleLarge),
            ),
          ),
        const SizedBox(height: 8),
        Center(
          child: Text('Bugün: ${_done.length}/5 vakit',
              style: Theme.of(context).textTheme.bodyLarge),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// İstatistik sayfası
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
      counts.add((prefs.getStringList('done_${dateKey(d)}') ?? <String>[])
          .length);
    }

    int streak = 0;
    for (int i = 0; i < 365; i++) {
      final DateTime d = DateTime(today.year, today.month, today.day - i);
      final int c =
          (prefs.getStringList('done_${dateKey(d)}') ?? <String>[]).length;
      if (c == 5) {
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
    const List<String> dayNames = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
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
