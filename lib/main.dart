import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

const channel = MethodChannel('aman/scan');
const night = Color(0xFF0B2F33);

void main() => runApp(const AmanApp());

class AmanApp extends StatelessWidget {
  const AmanApp({super.key});
  ThemeData theme(Brightness b) => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF137A6A), brightness: b));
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

int risk(Map a) => a['trusted'] == true ? 0 : a['score'] as int;
String riskLabel(int s) =>
    s >= 6 ? 'راجعه الآن' : (s >= 3 ? 'يستحق المراجعة' : 'لا ملاحظات مهمة');

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with SingleTickerProviderStateMixin {
  late final spin =
      AnimationController(vsync: this, duration: const Duration(seconds: 2));
  List<Map> apps = [];
  Map? device;
  bool busy = false;
  String? error;
  int tab = 0;
  String query = '';
  DateTime? last;

  @override
  void dispose() {
    spin.dispose();
    super.dispose();
  }

  Future<void> scan() async {
    setState(() {
      busy = true;
      error = null;
    });
    spin.repeat();
    try {
      final d = await channel.invokeMapMethod('device');
      final a = (await channel.invokeListMethod<Map>('apps'))!;
      a.sort((x, y) => risk(y).compareTo(risk(x)));
      device = d;
      apps = a;
      last = DateTime.now();
    } catch (e) {
      error = 'تعذر الفحص. أعد المحاولة.';
    }
    if (!mounted) return;
    spin.reset();
    setState(() => busy = false);
  }

  bool get oldPatch {
    final date = DateTime.tryParse('${device?['patch']}');
    return date != null && DateTime.now().difference(date).inDays > 180;
  }

  // (العنوان، سليم؟، النصيحة، الخصم من المؤشر)
  List<(String, bool, String, int)> get checks => [
        ('قفل الشاشة', device?['lock'] == true, 'فعّل رمز قفل أو بصمة', 25),
        ('تصحيح USB', device?['adb'] != true, 'أوقفه من خيارات المطورين', 15),
        ('خيارات المطورين', device?['dev'] != true,
            'أوقفها إن لم تكن تحتاجها', 5),
        ('تحديث الأمان', !oldPatch,
            'آخر تصحيح ${device?['patch']}. ابحث عن تحديث للنظام', 15),
        if (device?['wifi'] == 'weak')
          ('شبكة Wi-Fi غير آمنة', false,
              'لا تدخل كلمات سر أو بيانات بنكية على هذه الشبكة', 0),
      ];

  String get wifiText => switch (device?['wifi']) {
        'ok' => 'الشبكة الحالية مشفرة',
        'weak' => 'الشبكة مفتوحة أو ضعيفة التشفير',
        'none' => 'غير متصل بشبكة Wi-Fi',
        _ => 'تعذر تحديد نوع التشفير',
      };

  Widget permissions() {
    if (device == null) {
      return const Center(child: Text('ابدأ الفحص من الصفحة الرئيسية'));
    }
    const groups = [
      ('camera', 'الكاميرا', Icons.photo_camera),
      ('mic', 'الميكروفون', Icons.mic),
      ('location', 'الموقع', Icons.location_on),
      ('sms', 'الرسائل النصية', Icons.sms),
      ('contacts', 'جهات الاتصال', Icons.contacts),
    ];
    return SafeArea(
      child: ListView(children: [
        const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
                'التطبيقات التي ثبتّها ولديها الإذن. اضغط على تطبيق لتعديل أذوناته، ثم أعد الفحص.')),
        for (final g in groups)
          Builder(builder: (_) {
            final list = apps
                .where((a) => (a['perms'] as List).contains(g.$1))
                .toList();
            return Card(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: ExpansionTile(
                leading: Icon(g.$3),
                title: Text(g.$2),
                subtitle: Text('عدد التطبيقات: ${list.length}'),
                children: [
                  for (final a in list)
                    ListTile(
                      leading: Image.memory(a['icon'] as Uint8List, width: 36),
                      title: Text('${a['name']}'),
                      trailing: const Icon(Icons.open_in_new),
                      onTap: () => channel.invokeMethod('open', a['package']),
                    ),
                ],
              ),
            );
          }),
      ]),
    );
  }

  static const header = Color(0xFF0B5D4E);
  static const yellow = Color(0xFFFFD45C);

  Widget hero() {
    final done = device != null && !busy;
    final notes = apps.where((a) => risk(a) >= 3).length +
        checks.where((c) => !c.$2).length;
    final title = busy
        ? 'جارٍ الفحص…'
        : !done
            ? 'افحص هاتفك'
            : notes == 0
                ? 'لم نجد ما يستدعي المراجعة'
                : 'ملاحظات تحتاج مراجعتك: $notes';
    const white = TextStyle(color: Colors.white);
    final time = last == null
        ? 'لم يُجرَ فحص بعد'
        : 'آخر فحص: ${TimeOfDay.fromDateTime(last!).format(context)}';
    return Container(
      color: header,
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
          20, MediaQuery.of(context).padding.top + 16, 20, 32),
      child: Column(children: [
        Text('أمان', style: white.copyWith(fontSize: 24, fontWeight: FontWeight.bold)),
        Text('AMAN', style: white.copyWith(letterSpacing: 4)),
        const SizedBox(height: 16),
        SizedBox.square(
          dimension: 170,
          child: AnimatedBuilder(
            animation: spin,
            builder: (_, __) => CustomPaint(
              painter: Ring(busy ? .25 : 0, spin.value, yellow),
              child: const Center(
                  child: Icon(Icons.verified_user, size: 90, color: Colors.white)),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(title,
            textAlign: TextAlign.center, style: white.copyWith(fontSize: 19)),
        Text(time, style: white),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : scan,
          style: FilledButton.styleFrom(
              backgroundColor: yellow,
              foregroundColor: night,
              minimumSize: const Size.fromHeight(54)),
          child: const Text('فحص الآن', style: TextStyle(fontSize: 18)),
        ),
      ]),
    );
  }

  Widget mark(bool ok) => CircleAvatar(
      radius: 17,
      backgroundColor: ok ? const Color(0xFF10A37A) : const Color(0xFFD98A14),
      child: Icon(ok ? Icons.check : Icons.priority_high, color: Colors.white));

  Widget section(String title, List<Widget> rows) => Card(
        margin: const EdgeInsets.fromLTRB(14, 14, 14, 0),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(title,
                      style: Theme.of(context).textTheme.titleMedium)),
            ...rows,
          ]),
        ),
      );

  Widget summary(String title, int count, String okText, int target) => ListTile(
        leading: mark(count == 0),
        title: Text(title),
        subtitle: Text(count == 0 ? okText : 'ملاحظات: $count'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => setState(() => tab = target),
      );

  Widget overview() => ListView(padding: EdgeInsets.zero, children: [
        hero(),
        if (error != null)
          Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        if (device != null && !busy) ...[
          section('', [
            summary('أمان التطبيقات', apps.where((a) => risk(a) >= 3).length,
                'لا ملاحظات على الأذونات', 1),
            summary('أمان الجهاز', checks.where((c) => !c.$2).length,
                'الإعدادات سليمة', 2),
          ]),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('يراجع التطبيق الإعدادات والأذونات، ولا يفحص الفيروسات.',
                textAlign: TextAlign.center),
          ),
        ],
      ]);

  Widget appTile(Map a) => ListTile(
        leading: Image.memory(a['icon'] as Uint8List,
            width: 42, height: 42, gaplessPlayback: true),
        title: Text('${a['name']}'),
        subtitle: Text(a['trusted'] == true ? 'موثوق' : riskLabel(risk(a))),
        trailing: mark(risk(a) < 3),
        onTap: () => showModalBottomSheet(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (sheet) => SafeArea(
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${a['name']}',
                    style: Theme.of(context).textTheme.titleLarge),
                for (final r in a['reasons'] as List)
                  ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: Text('$r')),
                if ((a['reasons'] as List).isEmpty)
                  const ListTile(title: Text('لا ملاحظات على هذا التطبيق')),
                FilledButton(
                  onPressed: () => channel.invokeMethod('open', a['package']),
                  child: const Text('إدارة الأذونات أو الحذف'),
                ),
                TextButton(
                  onPressed: () async {
                    await channel.invokeMethod('trust', a['package']);
                    if (sheet.mounted) Navigator.pop(sheet);
                    if (mounted) {
                      setState(() => a['trusted'] = a['trusted'] != true);
                    }
                  },
                  child: Text(
                      a['trusted'] == true ? 'إلغاء الثقة' : 'أثق بهذا التطبيق'),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget appList() {
    if (device == null) {
      return const Center(child: Text('ابدأ الفحص من الصفحة الرئيسية'));
    }
    final found = apps
        .where((a) =>
            '${a['name']}'.toLowerCase().contains(query.toLowerCase()))
        .toList();
    Widget group(String title, bool Function(Map) test) {
      final rows = found.where(test).map(appTile).toList();
      return rows.isEmpty ? const SizedBox() : section(title, rows);
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextFormField(
              initialValue: query,
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search), hintText: 'ابحث عن تطبيق'),
              onChanged: (v) => setState(() => query = v),
            ),
          ),
          group('تحتاج مراجعة', (a) => risk(a) >= 3),
          group('مثبتة حديثاً',
              (a) => a['recent'] == true && a['trusted'] != true && risk(a) < 3),
          group('التطبيقات الموثوقة', (a) => a['trusted'] == true),
          group('بقية التطبيقات',
              (a) => a['recent'] != true && a['trusted'] != true && risk(a) < 3),
        ]),
      ),
    );
  }

  Widget deviceList() => device == null
      ? const Center(child: Text('ابدأ الفحص من الصفحة الرئيسية'))
      : ListView(padding: const EdgeInsets.only(top: 48), children: [
          SwitchListTile(
              secondary: const Icon(Icons.notifications_active_outlined),
              title: const Text('تنبيه التطبيقات الجديدة'),
              subtitle: const Text(
                  'يتحقق دورياً وقد يتأخر التنبيه. اسمح بالإشعارات.'),
              value: device?['watch'] == true,
              onChanged: (v) async {
                await channel.invokeMethod('watch', v);
                if (mounted) setState(() => device?['watch'] = v);
              }),
          ListTile(
              leading: const Icon(Icons.wifi),
              title: const Text('شبكة Wi-Fi'),
              subtitle: Text(wifiText)),
          for (final c in checks)
            ListTile(
              leading: Icon(c.$2 ? Icons.check_circle : Icons.error,
                  color: c.$2 ? Colors.teal : Colors.orange),
              title: Text(c.$1),
              subtitle: Text(c.$2 ? 'سليم' : c.$3),
            ),
        ]);

  @override
  Widget build(BuildContext context) => Scaffold(
        body: [overview, appList, deviceList, permissions][tab](),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.shield_outlined), label: 'الرئيسية'),
            NavigationDestination(icon: Icon(Icons.apps), label: 'التطبيقات'),
            NavigationDestination(
                icon: Icon(Icons.phone_android), label: 'الجهاز'),
            NavigationDestination(
                icon: Icon(Icons.lock_outline), label: 'الأذونات'),
          ],
        ),
      );
}

class Ring extends CustomPainter {
  Ring(this.value, this.turn, this.color);
  final double value, turn;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(10);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round
      ..color = Colors.white12;
    canvas.drawArc(rect, 0, 2 * pi, false, p);
    if (value > 0) {
      canvas.drawArc(rect, -pi / 2 + turn * 2 * pi, value * 2 * pi, false,
          p..color = color);
    }
  }

  @override
  bool shouldRepaint(Ring old) =>
      old.value != value || old.turn != turn || old.color != color;
}
