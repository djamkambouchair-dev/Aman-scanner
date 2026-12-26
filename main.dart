import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

const channel = MethodChannel('aman/scan');
const ink = Color(0xFF12343B);
const safe = Color(0xFF1F7A5A);
const warn = Color(0xFFB7791F);
const danger = Color(0xFFB03A2E);

void main() => runApp(const AmanApp());

class AmanApp extends StatelessWidget {
  const AmanApp({super.key});
  ThemeData theme(Brightness b) => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: ink, brightness: b));
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'أمان',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        home: const Home(),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<Map> apps = [];
  Map? device;
  bool busy = false;
  String? error;

  Future<void> scan() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final d = await channel.invokeMapMethod('device');
      final a = await channel.invokeListMethod<Map>('apps');
      a!.sort((x, y) => (y['score'] as int).compareTo(x['score'] as int));
      setState(() {
        device = d;
        apps = a;
      });
    } catch (e) {
      setState(() => error = 'تعذر الفحص. أعد المحاولة.');
    }
    setState(() => busy = false);
  }

  Widget check(String title, bool ok, String advice) => ListTile(
        leading: Icon(ok ? Icons.check_circle : Icons.error,
            color: ok ? safe : warn),
        title: Text(title),
        subtitle: ok ? null : Text(advice),
      );

  @override
  Widget build(BuildContext context) {
    final review = apps.where((a) => (a['score'] as int) >= 3).toList();
    final d = device;
    return Scaffold(
      appBar: AppBar(title: const Text('أمان: فاحص الخصوصية')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        FilledButton.icon(
          onPressed: busy ? null : scan,
          icon: const Icon(Icons.shield_outlined),
          label: Text(busy ? 'جارٍ الفحص…' : 'ابدأ الفحص'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
        ),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        if (d != null) ...[
          const SizedBox(height: 24),
          Text('إعدادات الجهاز', style: Theme.of(context).textTheme.titleLarge),
          check('قفل الشاشة', d['lock'] == true, 'فعّل رمز قفل أو بصمة'),
          check('تصحيح USB متوقف', d['adb'] != true,
              'أوقفه من خيارات المطورين'),
          check('خيارات المطورين متوقفة', d['dev'] != true,
              'أوقفها إن لم تكن تحتاجها'),
          ListTile(
              leading: const Icon(Icons.update),
              title: const Text('آخر تصحيح أمني للنظام'),
              subtitle: Text('${d['patch']}')),
          const SizedBox(height: 16),
          Text('فُحص ${apps.length} تطبيقاً، ${review.length} تستحق المراجعة',
              style: Theme.of(context).textTheme.titleLarge),
          const Text(
              'هذا تقييم للأذونات ومصدر التثبيت، ولا يعني أن التطبيق ضار.'),
          for (final a in review)
            Card(
              child: ExpansionTile(
                leading: Icon(Icons.apps,
                    color: (a['score'] as int) >= 6 ? danger : warn),
                title: Text('${a['name']}'),
                subtitle: Text('${a['package']}'),
                children: [
                  for (final r in a['reasons'] as List)
                    ListTile(dense: true, title: Text('$r')),
                  TextButton(
                    onPressed: () =>
                        channel.invokeMethod('open', a['package']),
                    child: const Text('فتح إعدادات التطبيق'),
                  ),
                ],
              ),
            ),
        ],
      ]),
    );
  }
}
