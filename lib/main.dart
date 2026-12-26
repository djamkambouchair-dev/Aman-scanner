import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

const channel = MethodChannel('aman/scan');
const night = Color(0xFF0B2F33);
const mint = Color(0xFF5FE0B0);
const amber = Color(0xFFF2B84B);
const coral = Color(0xFFF0705E);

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

int risk(Map a) => a['score'] as int;
Color riskColor(int s) => s >= 6 ? coral : (s >= 3 ? amber : mint);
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
  bool onlyFlagged = true;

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
      ];

  int get index {
    var lost = 0;
    for (final c in checks) {
      if (!c.$2) lost += c.$4;
    }
    var fromApps = 0;
    for (final a in apps) {
      fromApps += risk(a) >= 6 ? 10 : (risk(a) >= 3 ? 3 : 0);
    }
    return max(0, 100 - lost - min(40, fromApps));
  }

  Widget dial() {
    final done = device != null && !busy;
    final color = index >= 80 ? mint : (index >= 55 ? amber : coral);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: BoxDecoration(
          color: night, borderRadius: BorderRadius.circular(32)),
      child: Column(children: [
        SizedBox.square(
          dimension: 210,
          child: AnimatedBuilder(
            animation: spin,
            builder: (_, __) => CustomPaint(
              painter: Ring(
                  busy ? .25 : (done ? index / 100 : 0),
                  busy ? spin.value : 0,
                  done ? color : mint),
              child: Center(
                child: done
                    ? Text('$index',
                        style: const TextStyle(
                            fontSize: 64,
                            fontWeight: FontWeight.w800,
                            color: Colors.white))
                    : const Icon(Icons.shield_outlined,
                        size: 72, color: mint),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
            busy
                ? 'نفحص تطبيقاتك…'
                : (done ? 'مؤشر الخصوصية من 100' : 'هاتفك لم يُفحص بعد'),
            style: const TextStyle(color: Colors.white, fontSize: 18)),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : scan,
          style: FilledButton.styleFrom(
              backgroundColor: mint,
              foregroundColor: night,
              minimumSize: const Size(200, 52)),
          child: Text(done ? 'أعد الفحص' : 'ابدأ الفحص'),
        ),
      ]),
    );
  }

  Widget stat(String label, int n, Color color) => Expanded(
        child: Card(
          child: InkWell(
            onTap: () => setState(() => tab = 1),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Icon(Icons.circle, size: 12, color: color),
                Text('$n', style: Theme.of(context).textTheme.headlineMedium),
                Text(label, textAlign: TextAlign.center),
              ]),
            ),
          ),
        ),
      );

  Widget appTile(Map a) => ListTile(
        leading: Image.memory(a['icon'] as Uint8List,
            width: 44, height: 44, gaplessPlayback: true),
        title: Text('${a['name']}'),
        subtitle: Text(riskLabel(risk(a))),
        trailing: Icon(Icons.circle, size: 12, color: riskColor(risk(a))),
        onTap: () => showModalBottomSheet(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (_) => SafeArea(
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
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton(
                    onPressed: () =>
                        channel.invokeMethod('open', a['package']),
                    child: const Text('إدارة الأذونات أو الحذف'),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget overview() => ListView(padding: const EdgeInsets.all(16), children: [
        dial(),
        if (error != null)
          Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        if (device != null && !busy) ...[
          const SizedBox(height: 16),
          Row(children: [
            stat('راجعها الآن', apps.where((a) => risk(a) >= 6).length, coral),
            stat('للمراجعة',
                apps.where((a) => risk(a) >= 3 && risk(a) < 6).length, amber),
            stat('بلا ملاحظات مهمة',
                apps.where((a) => risk(a) < 3).length, mint),
          ]),
          const SizedBox(height: 16),
          const Text(
              'المؤشر يقيّم الإعدادات والأذونات، وليس فحصاً للفيروسات.',
              textAlign: TextAlign.center),
        ],
      ]);

  Widget appList() {
    final list = apps
        .where((a) =>
            (!onlyFlagged || risk(a) >= 3) &&
            '${a['name']}'.toLowerCase().contains(query.toLowerCase()))
        .toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextFormField(
          initialValue: query,
          decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search), hintText: 'ابحث عن تطبيق'),
          onChanged: (v) => setState(() => query = v),
        ),
      ),
      SwitchListTile(
          title: const Text('ما يحتاج مراجعة فقط'),
          value: onlyFlagged,
          onChanged: (v) => setState(() => onlyFlagged = v)),
      Expanded(
        child: list.isEmpty
            ? Center(
                child: Text(device == null
                    ? 'ابدأ الفحص من الصفحة الرئيسية'
                    : 'لا توجد تطبيقات مطابقة'))
            : ListView.builder(
                itemCount: list.length,
                itemBuilder: (_, i) => appTile(list[i])),
      ),
    ]);
  }

  Widget deviceList() => device == null
      ? const Center(child: Text('ابدأ الفحص من الصفحة الرئيسية'))
      : ListView(children: [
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
        appBar: AppBar(title: const Text('أمان')),
        body: [overview, appList, deviceList][tab](),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.shield_outlined), label: 'الرئيسية'),
            NavigationDestination(icon: Icon(Icons.apps), label: 'التطبيقات'),
            NavigationDestination(
                icon: Icon(Icons.phone_android), label: 'الجهاز'),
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
