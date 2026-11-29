import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) async {
  if (response.actionId == 'KILDIM_ACTION' && response.payload != null) {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    await prefs.setBool(response.payload!, true);
    if (response.id != null) {
      await flutterLocalNotificationsPlugin.cancel(response.id!);
    }
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));

  const AndroidInitializationSettings initAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  const InitializationSettings initSettings =
      InitializationSettings(android: initAndroid);

  await flutterLocalNotificationsPlugin.initialize(
    initSettings,
    onDidReceiveNotificationResponse: (NotificationResponse response) async {
      if (response.actionId == 'KILDIM_ACTION' && response.payload != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(response.payload!, true);
        if (response.id != null) {
          await flutterLocalNotificationsPlugin.cancel(response.id!);
        }
      }
    },
    onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
  );

  final androidImpl = flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
  await androidImpl?.requestNotificationsPermission();
  await androidImpl?.requestExactAlarmsPermission();

  runApp(const NamazTakipApp());
}

class NamazTakipApp extends StatelessWidget {
  const NamazTakipApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fazilet Namaz Takip',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1B365D),
          secondary: const Color(0xFFD4AF37),
        ),
        useMaterial3: true,
      ),
      home: const MainNavigationScreen(),
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  String _selectedCityName = 'İstanbul';
  String _selectedCitySlug = 'istanbul';
  Map<String, String> _todayTimes = {};
  Map<String, bool> _todayStatus = {};
  bool _isLoading = true;
  String? _errorMessage;

  // Fazilet Takvimi URL yapısına uygun 81 İl listesi
  final List> _cities = [
    {'name': 'Adana', 'slug': 'adana'},
    {'name': 'Adıyaman', 'slug': 'adiyaman'},
    {'name': 'Afyonkarahisar', 'slug': 'afyonkarahisar'},
    {'name': 'Ağrı', 'slug': 'agri'},
    {'name': 'Aksaray', 'slug': 'aksaray'},
    {'name': 'Amasya', 'slug': 'amasya'},
    {'name': 'Ankara', 'slug': 'ankara'},
    {'name': 'Antalya', 'slug': 'antalya'},
    {'name': 'Ardahan', 'slug': 'ardahan'},
    {'name': 'Artvin', 'slug': 'artvin'},
    {'name': 'Aydın', 'slug': 'aydin'},
    {'name': 'Balıkesir', 'slug': 'balikesir'},
    {'name': 'Bartın', 'slug': 'bartin'},
    {'name': 'Batman', 'slug': 'batman'},
    {'name': 'Bayburt', 'slug': 'bayburt'},
    {'name': 'Bilecik', 'slug': 'bilecik'},
    {'name': 'Bingöl', 'slug': 'bingol'},
    {'name': 'Bitlis', 'slug': 'bitlis'},
    {'name': 'Bolu', 'slug': 'bolu'},
    {'name': 'Burdur', 'slug': 'burdur'},
    {'name': 'Bursa', 'slug': 'bursa'},
    {'name': 'Çanakkale', 'slug': 'canakkale'},
    {'name': 'Çankırı', 'slug': 'cankiri'},
    {'name': 'Çorum', 'slug': 'corum'},
    {'name': 'Denizli', 'slug': 'denizli'},
    {'name': 'Diyarbakır', 'slug': 'diyarbakir'},
    {'name': 'Düzce', 'slug': 'duzce'},
    {'name': 'Edirne', 'slug': 'edirne'},
    {'name': 'Elazığ', 'slug': 'elazig'},
    {'name': 'Erzincan', 'slug': 'erzincan'},
    {'name': 'Erzurum', 'slug': 'erzurum'},
    {'name': 'Eskişehir', 'slug': 'eskisehir'},
    {'name': 'Gaziantep', 'slug': 'gaziantep'},
    {'name': 'Giresun', 'slug': 'giresun'},
    {'name': 'Gümüşhane', 'slug': 'gumushane'},
    {'name': 'Hakkari', 'slug': 'hakkari'},
    {'name': 'Hatay', 'slug': 'hatay'},
    {'name': 'Iğdır', 'slug': 'igdir'},
    {'name': 'Isparta', 'slug': 'isparta'},
    {'name': 'İstanbul', 'slug': 'istanbul'},
    {'name': 'İzmir', 'slug': 'izmir'},
    {'name': 'Kahramanmaraş', 'slug': 'kahramanmaras'},
    {'name': 'Karabük', 'slug': 'karabuk'},
    {'name': 'Karaman', 'slug': 'karaman'},
    {'name': 'Kars', 'slug': 'kars'},
    {'name': 'Kastamonu', 'slug': 'kastamonu'},
    {'name': 'Kayseri', 'slug': 'kayseri'},
    {'name': 'Kilis', 'slug': 'kilis'},
    {'name': 'Kırıkkale', 'slug': 'kirikkale'},
    {'name': 'Kırklareli', 'slug': 'kirklareli'},
    {'name': 'Kırşehir', 'slug': 'kirsehir'},
    {'name': 'Kocaeli', 'slug': 'kocaeli'},
    {'name': 'Konya', 'slug': 'konya'},
    {'name': 'Kütahya', 'slug': 'kutahya'},
    {'name': 'Malatya', 'slug': 'malatya'},
    {'name': 'Manisa', 'slug': 'manisa'},
    {'name': 'Mardin', 'slug': 'mardin'},
    {'name': 'Mersin', 'slug': 'mersin'},
    {'name': 'Muğla', 'slug': 'mugla'},
    {'name': 'Muş', 'slug': 'mus'},
    {'name': 'Nevşehir', 'slug': 'nevsehir'},
    {'name': 'Niğde', 'slug': 'nigde'},
    {'name': 'Ordu', 'slug': 'ordu'},
    {'name': 'Osmaniye', 'slug': 'osmaniye'},
    {'name': 'Rize', 'slug': 'rize'},
    {'name': 'Sakarya', 'slug': 'sakarya'},
    {'name': 'Samsun', 'slug': 'samsun'},
    {'name': 'Şanlıurfa', 'slug': 'sanliurfa'},
    {'name': 'Siirt', 'slug': 'siirt'},
    {'name': 'Sinop', 'slug': 'sinop'},
    {'name': 'Şırnak', 'slug': 'sirnak'},
    {'name': 'Sivas', 'slug': 'sivas'},
    {'name': 'Tekirdağ', 'slug': 'tekirdag'},
    {'name': 'Tokat', 'slug': 'tokat'},
    {'name': 'Trabzon', 'slug': 'trabzon'},
    {'name': 'Tunceli', 'slug': 'tunceli'},
    {'name': 'Uşak', 'slug': 'usak'},
    {'name': 'Van', 'slug': 'van'},
    {'name': 'Yalova', 'slug': 'yalova'},
    {'name': 'Yozgat', 'slug': 'yozgat'},
    {'name': 'Zonguldak', 'slug': 'zonguldak'},
  ];

  final List<String> _vakitKeys = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];
  final Map<String, String> _vakitNames = {
    'Fajr': 'Sabah (İmsak)',
    'Dhuhr': 'Öğle',
    'Asr': 'İkindi',
    'Maghrib': 'Akşam',
    'Isha': 'Yatsı',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadTodayStatus();
    }
  }

  Future<void> _initData() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _selectedCityName = prefs.getString('selected_city_name') ?? 'İstanbul';
      _selectedCitySlug = prefs.getString('selected_city_slug') ?? 'istanbul';
    });
    await _fetchFromFazilet();
  }

  String _todayStr() => DateFormat('yyyy-MM-dd').format(DateTime.now());

  // SADECE FAZİLET TAKVİMİ'NDEN VAKİT ÇEKEN MOTOR
  Future<void> _fetchFromFazilet() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final prefs = await SharedPreferences.getInstance();
    final today = _todayStr();
    final cacheKey = 'fazilet_${_selectedCitySlug}_$today';

    String? cached = prefs.getString(cacheKey);
    if (cached != null) {
      final decoded = Map<String, String>.from(jsonDecode(cached));
      setState(() {
        _todayTimes = decoded;
        _isLoading = false;
      });
      await _loadTodayStatus();
      await _scheduleSmartNotifications();
      return;
    }

    try {
      final urlsToTry = [
        Uri.parse('https://www.fazilettakvimi.com/namaz-vakitleri/$_selectedCitySlug'),
        Uri.parse('https://fazilettakvimi.com/tr/namaz-vakitleri/$_selectedCitySlug'),
      ];

      String? htmlBody;
      for (final uri in urlsToTry) {
        final response = await http.get(uri, headers: {
          'User-Agent':
              'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
          'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        });
        if (response.statusCode == 200 && response.body.isNotEmpty) {
          htmlBody = response.body;
          break;
        }
      }

      if (htmlBody == null) {
        throw Exception('Fazilet Takvimi sunucusuna ulaşılamadı.');
      }

      final document = html_parser.parse(htmlBody);
      final timeRegex = RegExp(r'\b([01]?\d|2[0-3]):([0-5]\d)\b');
      final List<String> extractedTimes = [];

      // Fazilet Takvimi vakit kartları ve tablo satırlarından saatleri ayıkla
      final candidates = document.querySelectorAll(
          '.vakit-saat, .time, td, .prayer-time, [class*="vakit"], [class*="time"]');
      for (final el in candidates) {
        final text = el.text.trim();
        if (text.length <= 15) {
          final match = timeRegex.firstMatch(text);
          if (match != null) {
            final t = match.group(0)!;
            if (!extractedTimes.contains(t)) {
              extractedTimes.add(t);
            }
          }
        }
        if (extractedTimes.length >= 6) break;
      }

      // Eğer özel sınıflarda 6 vakit bulunamadıysa sayfa metnindeki ardışık 6 vakti tara
      if (extractedTimes.length < 6) {
        extractedTimes.clear();
        final allMatches = timeRegex.allMatches(document.body?.text ?? '');
        for (final m in allMatches) {
          final t = m.group(0)!;
          if (extractedTimes.isEmpty || extractedTimes.last != t) {
            extractedTimes.add(t);
          }
          if (extractedTimes.length == 6) break;
        }
      }

      if (extractedTimes.length < 6) {
        throw Exception('Fazilet Takvimi vakit verisi ayrıştırılamadı.');
      }

      final Map<String, String> parsed = {
        'Fajr': extractedTimes[0].padLeft(5, '0'),
        'Sunrise': extractedTimes[1].padLeft(5, '0'),
        'Dhuhr': extractedTimes[2].padLeft(5, '0'),
        'Asr': extractedTimes[3].padLeft(5, '0'),
        'Maghrib': extractedTimes[4].padLeft(5, '0'),
        'Isha': extractedTimes[5].padLeft(5, '0'),
      };

      await prefs.setString(cacheKey, jsonEncode(parsed));
      setState(() {
        _todayTimes = parsed;
        _isLoading = false;
      });
      await _loadTodayStatus();
      await _scheduleSmartNotifications();
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Fazilet Takvimi vakitleri çekilemedi. İnternet bağlantını kontrol edip aşağı çekerek yenileyebilirsin.';
      });
    }
  }

  Future<void> _loadTodayStatus() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final today = _todayStr();
    final Map<String, bool> status = {};
    for (var v in _vakitKeys) {
      status[v] = prefs.getBool('status_${today}_$v') ?? false;
    }
    setState(() {
      _todayStatus = status;
    });
  }

  Future<void> _togglePrayer(String vakit, int index) async {
    final prefs = await SharedPreferences.getInstance();
    final today = _todayStr();
    final key = 'status_${today}_$vakit';
    final newVal = !(_todayStatus[vakit] ?? false);
    await prefs.setBool(key, newVal);

    if (newVal) {
      await flutterLocalNotificationsPlugin.cancel(100 + index);
    }
    await _loadTodayStatus();
  }

  Future<void> _scheduleSmartNotifications() async {
    if (_todayTimes.isEmpty) return;
    final now = DateTime.now();
    final today = _todayStr();

    final Map<String, String> endTimes = {
      'Fajr': _todayTimes['Sunrise'] ?? '07:00',
      'Dhuhr': _todayTimes['Asr'] ?? '15:30',
      'Asr': _todayTimes['Maghrib'] ?? '18:00',
      'Maghrib': _todayTimes['Isha'] ?? '19:30',
      'Isha': '23:59',
    };

    for (int i = 0; i < _vakitKeys.length; i++) {
      final vakit = _vakitKeys[i];
      if (_todayStatus[vakit] == true) continue;

      final startParts = _todayTimes[vakit]!.split(':');
      final startDt = DateTime(now.year, now.month, now.day,
          int.parse(startParts[0]), int.parse(startParts[1]));

      final endParts = endTimes[vakit]!.split(':');
      final endDt = DateTime(now.year, now.month, now.day,
          int.parse(endParts[0]), int.parse(endParts[1]));

      final durationMs = endDt.difference(startDt).inMilliseconds;
      if (durationMs <= 0) continue;

      final payloadKey = 'status_${today}_$vakit';

      final androidDetails = AndroidNotificationDetails(
        'namaz_vakit_kanali',
        'Fazilet Namaz Vakti Bildirimleri',
        channelDescription: 'Etkileşimli Fazilet Takvimi bildirimleri',
        importance: Importance.max,
        priority: Priority.high,
        ongoing: true,
        autoCancel: false,
        timeoutAfter: durationMs,
        actions: <AndroidNotificationAction>[
          const AndroidNotificationAction(
            'KILDIM_ACTION',
            '✓ Kıldım',
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      );

      if (startDt.isAfter(now)) {
        await flutterLocalNotificationsPlugin.zonedSchedule(
          100 + i,
          '${_vakitNames[vakit]} Vakti Girdi (${_todayTimes[vakit]})',
          'Fazilet Takvimi • Vakit çıkmadan kılıp işaretleyebilirsin.',
          tz.TZDateTime.from(startDt, tz.local),
          NotificationDetails(android: androidDetails),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: payloadKey,
        );
      }
    }
  }

  Future<void> _sendTestNotification() async {
    final today = _todayStr();
    final androidDetails = AndroidNotificationDetails(
      'namaz_vakit_kanali',
      'Fazilet Namaz Vakti Bildirimleri',
      importance: Importance.max,
      priority: Priority.high,
      ongoing: true,
      autoCancel: false,
      timeoutAfter: 60000,
      actions: <AndroidNotificationAction>[
        const AndroidNotificationAction(
          'KILDIM_ACTION',
          '✓ Kıldım',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ],
    );

    await flutterLocalNotificationsPlugin.show(
      999,
      'Test: Öğle Vakti Girdi',
      'Kıldım butonuna basınca anında silinir, basmazsan 1 dk sonra gider.',
      NotificationDetails(android: androidDetails),
      payload: 'status_${today}_Dhuhr',
    );
  }

  void _showCityPicker() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return ListView.builder(
          itemCount: _cities.length,
          itemBuilder: (context, idx) {
            final city = _cities[idx];
            return ListTile(
              title: Text(city['name']!),
              trailing: city['slug'] == _selectedCitySlug
                  ? const Icon(Icons.check, color: Color(0xFF1B365D))
                  : null,
              onTap: () async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('selected_city_name', city['name']!);
                await prefs.setString('selected_city_slug', city['slug']!);
                setState(() {
                  _selectedCityName = city['name']!;
                  _selectedCitySlug = city['slug']!;
                });
                if (mounted) Navigator.pop(ctx);
                await _fetchFromFazilet();
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildTodayPage(),
      StatsAndKazaPage(vakitKeys: _vakitKeys, vakitNames: _vakitNames),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1B365D),
        foregroundColor: Colors.white,
        title: const Text('Fazilet Namaz Takip'),
        actions: [
          TextButton.icon(
            onPressed: _showCityPicker,
            icon: const Icon(Icons.location_on, color: Color(0xFFD4AF37)),
            label: Text(
              _selectedCityName,
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.access_time),
            label: 'Bugün',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart),
            label: 'İstatistik & Kaza',
          ),
        ],
      ),
    );
  }

  Widget _buildTodayPage() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null && _todayTimes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.wifi_off, size: 48, color: Colors.grey),
              const SizedBox(height: 12),
              Text(_errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _fetchFromFazilet,
                child: const Text('Fazilet Takvimi\'nden Tekrar Dene'),
              ),
            ],
          ),
        ),
      );
    }

    int completedCount =
        _todayStatus.values.where((element) => element == true).length;

    return RefreshIndicator(
      onRefresh: _fetchFromFazilet,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: const Color(0xFF1B365D),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text(
                    'Fazilet Takvimi • ${DateFormat('dd.MM.yyyy').format(DateTime.now())}',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Bugün $completedCount / 5 Vakit Kılındı',
                    style: const TextStyle(
                      color: Color(0xFFD4AF37),
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ...List.generate(_vakitKeys.length, (index) {
            final vakit = _vakitKeys[index];
            final time = _todayTimes[vakit] ?? '--:--';
            final isDone = _todayStatus[vakit] ?? false;

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor:
                      isDone ? Colors.green : const Color(0xFF1B365D),
                  child: Icon(
                    isDone ? Icons.check : Icons.mosque,
                    color: Colors.white,
                  ),
                ),
                title: Text(
                  _vakitNames[vakit]!,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    decoration: isDone ? TextDecoration.lineThrough : null,
                  ),
                ),
                subtitle: Text('Fazilet Vakti: $time'),
                trailing: Checkbox(
                  value: isDone,
                  activeColor: Colors.green,
                  onChanged: (_) => _togglePrayer(vakit, index),
                ),
                onTap: () => _togglePrayer(vakit, index),
              ),
            );
          }),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _sendTestNotification,
            icon: const Icon(Icons.notifications_active),
            label: const Text('Üst Bildirim Testi Gönder'),
          ),
        ],
      ),
    );
  }
}

class StatsAndKazaPage extends StatefulWidget {
  final List<String> vakitKeys;
  final Map<String, String> vakitNames;

  const StatsAndKazaPage({
    super.key,
    required this.vakitKeys,
    required this.vakitNames,
  });

  @override
  State<StatsAndKazaPage> createState() => _StatsAndKazaPageState();
}

class _StatsAndKazaPageState extends State<StatsAndKazaPage> {
  int _totalPrayed = 0;
  int _totalMissed = 0;
  Map<String, int> _manualKaza = {};

  @override
  void initState() {
    super.initState();
    _calculateStats();
  }

  Future<void> _calculateStats() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final keys = prefs.getKeys();

    int prayed = 0;
    int missed = 0;
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    for (var k in keys) {
      if (k.startsWith('status_')) {
        bool val = prefs.getBool(k) ?? false;
        if (val) {
          prayed++;
        } else if (!k.contains(today)) {
          missed++;
        }
      }
    }

    final Map<String, int> kazaMap = {};
    for (var v in widget.vakitKeys) {
      kazaMap[v] = prefs.getInt('kaza_$v') ?? 0;
    }

    setState(() {
      _totalPrayed = prayed;
      _totalMissed = missed;
      _manualKaza = kazaMap;
    });
  }

  Future<void> _updateKaza(String vakit, int delta) async {
    final prefs = await SharedPreferences.getInstance();
    int current = _manualKaza[vakit] ?? 0;
    int updated = (current + delta).clamp(0, 99999);
    await prefs.setInt('kaza_$vakit', updated);
    await _calculateStats();
  }

  @override
  Widget build(BuildContext context) {
    int total = _totalPrayed + _totalMissed;
    double rate = total == 0 ? 100 : (_totalPrayed / total) * 100;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: const Color(0xFF1B365D),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _statItem('Kılınan', '$_totalPrayed', Colors.greenAccent),
                _statItem('Başarı', '%${rate.toStringAsFixed(0)}',
                    const Color(0xFFD4AF37)),
                _statItem('Kaçırılan', '$_totalMissed', Colors.redAccent),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Kaza Namazı Çetelesi',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...widget.vakitKeys.map((v) {
          return Card(
            child: ListTile(
              title: Text(widget.vakitNames[v]!),
              subtitle: Text('Kalan Kaza: ${_manualKaza[v] ?? 0}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline,
                        color: Colors.green),
                    onPressed: () => _updateKaza(v, -1),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline,
                        color: Colors.red),
                    onPressed: () => _updateKaza(v, 1),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _statItem(String label, String value, Color color) {
    return Column(
      children: [
        Text(value,
            style: TextStyle(
                fontSize: 24, fontWeight: FontWeight.bold, color: color)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ],
    );
  }
}
