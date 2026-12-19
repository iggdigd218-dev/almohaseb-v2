// ignore_for_file: deprecated_member_use
// شاشة إدارة باقات الاشتراك (/system/packages) والتفعيل السريع للمشتركين — خاصة بتطبيق الإدارة فقط.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';

import 'license_model.dart';
import 'rtdb.dart';

String _pkgFmtDate(int ms, {bool lifetime = false}) {
  if (lifetime || ms > DateTime(2090).millisecondsSinceEpoch) return 'دائم ∞';
  if (ms <= 0) return '—';
  try {
    return DateFormat('yyyy/MM/dd — hh:mm a', 'ar')
        .format(DateTime.fromMillisecondsSinceEpoch(ms));
  } catch (_) {
    return DateFormat('yyyy/MM/dd')
        .format(DateTime.fromMillisecondsSinceEpoch(ms));
  }
}

void _pkgCopy(BuildContext context, String label, String value) {
  if (value.isEmpty) return;
  Clipboard.setData(ClipboardData(text: value));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('تم نسخ $label ✓'),
        duration: const Duration(milliseconds: 1400),
        behavior: SnackBarBehavior.floating,
      ),
    );
}

Future<void> _pkgOpenWhatsApp(
  BuildContext context,
  String rawPhone,
  String msg,
) async {
  var digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.isEmpty) return;
  if (digits.length == 9 && digits.startsWith('7')) digits = '967$digits';
  final uri = Uri.parse(
    'https://wa.me/$digits?text=${Uri.encodeComponent(msg)}',
  );
  try {
    final ok = await canLaunchUrl(uri);
    if (ok) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر فتح واتساب — تأكد من تثبيته.')),
      );
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر فتح واتساب.')),
      );
    }
  }
}

/// حوار التفعيل السريع لعميل باستخدام باقة من /system/packages مع تعديلات استثنائية مؤقتة.
Future<void> showPackageActivationDialog(
  BuildContext context, {
  required SubscriberEntry subscriber,
  VoidCallback? onActivated,
}) async {
  List<SubscriptionPackage> allPackages;
  try {
    allPackages = await Rtdb.instance.getPackages();
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تعذّر تحميل الباقات: $e'),
        backgroundColor: const Color(0xFFDC2626),
      ),
    );
    return;
  }

  final activePackages = allPackages.where((p) => p.isActive).toList();
  if (!context.mounted) return;

  if (activePackages.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'لا توجد باقات مفعّلة بعد — أنشئ باقة من تبويب «الباقات والأكواد ← الباقات».',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return;
  }

  SubscriptionPackage selected = activePackages.first;
  final daysCtrl = TextEditingController(text: '${selected.durationDays}');
  final devicesCtrl = TextEditingController(text: '${selected.maxDevices}');
  final priceCtrl = TextEditingController(text: '${selected.price}');
  final currencyCtrl = TextEditingController(text: selected.currency);
  final notesCtrl = TextEditingController();
  var isLifetime = selected.isLifetime;
  var extend = true;
  var paymentMethod = 'نقداً';
  var flags = selected.resolvedFeatures();

  void applyPackage(SubscriptionPackage pkg, StateSetter setD) {
    setD(() {
      selected = pkg;
      daysCtrl.text = '${pkg.durationDays}';
      devicesCtrl.text = '${pkg.maxDevices}';
      priceCtrl.text = '${pkg.price}';
      currencyCtrl.text = pkg.currency;
      isLifetime = pkg.isLifetime;
      flags = pkg.resolvedFeatures();
    });
  }

  final result = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.inventory_2_outlined, color: Color(0xFF0284C7)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'تفعيل باقة — ${subscriber.storeName.isNotEmpty ? subscriber.storeName : subscriber.workspaceId}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                value: selected.id,
                decoration: const InputDecoration(
                  labelText: 'اختر الباقة',
                  prefixIcon: Icon(Icons.workspace_premium_outlined),
                ),
                items: activePackages
                    .map(
                      (p) => DropdownMenuItem<String>(
                        value: p.id,
                        child: Text(
                          '${p.name} — ${p.price} ${p.currency} (${p.maxDevices} أجهزة)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (id) {
                  if (id == null) return;
                  final found = activePackages.firstWhere((p) => p.id == id);
                  applyPackage(found, setD);
                },
              ),
              if (selected.description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  selected.description,
                  style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: priceCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'المبلغ الفعلي'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 90,
                    child: TextField(
                      controller: currencyCtrl,
                      decoration: const InputDecoration(labelText: 'العملة'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: daysCtrl,
                      enabled: !isLifetime,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'المدة (أيام)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: devicesCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'الأجهزة المتاحة'),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('صلاحية مدى الحياة ∞'),
                value: isLifetime,
                onChanged: (v) => setD(() => isLifetime = v),
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('تمديد فوق الصلاحية الحالية'),
                subtitle: const Text(
                  'عند الإيقاف يبدأ الحساب من اليوم',
                  style: TextStyle(fontSize: 11),
                ),
                value: extend,
                onChanged: (v) => setD(() => extend = v),
              ),
              DropdownButtonFormField<String>(
                value: paymentMethod,
                decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                items: const [
                  DropdownMenuItem(value: 'نقداً', child: Text('نقداً')),
                  DropdownMenuItem(value: 'حوالة بنكية', child: Text('حوالة بنكية')),
                  DropdownMenuItem(value: 'محفظة إلكترونية', child: Text('محفظة إلكترونية')),
                  DropdownMenuItem(value: 'مجاني / تعويضي', child: Text('مجاني / تعويضي')),
                ],
                onChanged: (v) {
                  if (v != null) setD(() => paymentMethod = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'ملاحظة مالية (اختياري — لا تعدّل الباقة الأصلية)',
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'المزايا المفعّلة لهذا العميل:',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: kPackageFeatureLabels.entries.map((e) {
                  final on = flags[e.key] == true;
                  return FilterChip(
                    label: Text(e.value, style: const TextStyle(fontSize: 11)),
                    selected: on,
                    onSelected: (v) => setD(() => flags[e.key] = v),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.check_circle_outline, size: 18),
            label: const Text('تأكيد وتفعيل'),
            onPressed: () {
              final amount = double.tryParse(priceCtrl.text.trim()) ?? selected.price;
              final days = int.tryParse(daysCtrl.text.trim()) ?? selected.durationDays;
              final seats =
                  (int.tryParse(devicesCtrl.text.trim()) ?? selected.maxDevices)
                      .clamp(1, 100);
              Navigator.pop(ctx, {
                'package': selected,
                'amount': paymentMethod == 'مجاني / تعويضي' ? 0.0 : amount,
                'currency': currencyCtrl.text.trim().isNotEmpty
                    ? currencyCtrl.text.trim()
                    : selected.currency,
                'days': days < 1 ? 30 : days,
                'isLifetime': isLifetime,
                'seats': seats,
                'extend': extend,
                'paymentMethod': paymentMethod,
                'notes': notesCtrl.text.trim(),
                'flags': Map<String, bool>.from(flags),
              });
            },
          ),
        ],
      ),
    ),
  );

  daysCtrl.dispose();
  devicesCtrl.dispose();
  priceCtrl.dispose();
  currencyCtrl.dispose();
  notesCtrl.dispose();

  if (result == null) return;

  final pkg = result['package'] as SubscriptionPackage;
  final amount = result['amount'] as double;
  final currency = result['currency'] as String;
  final days = result['days'] as int;
  final lifetime = result['isLifetime'] as bool;
  final seats = result['seats'] as int;
  final ext = result['extend'] as bool;
  final method = result['paymentMethod'] as String;
  final notes = result['notes'] as String;
  final overriddenFlags = result['flags'] as Map<String, bool>;

  try {
    final res = await Rtdb.instance.activateWithPackage(
      subscriber: subscriber,
      package: pkg,
      overrideDurationDays: days,
      overrideLifetime: lifetime,
      overrideMaxDevices: seats,
      overrideFeatures: overriddenFlags,
      overrideAmount: amount,
      overrideCurrency: currency,
      extend: ext,
      paymentMethod: method,
      notes: notes,
    );
    onActivated?.call();
    if (!context.mounted) return;
    final receipt = buildAlmohasebExecutionReceipt(
      storeName: subscriber.storeName,
      clientName: subscriber.clientName,
      packageName: pkg.name,
      durationOrExpiryLabel: _pkgFmtDate(res.expiresAtMs, lifetime: res.lifetime),
      maxDevices: res.maxDevices,
      features: overriddenFlags,
      licenseKey: subscriber.licenseKey,
      amount: amount,
      currency: currency,
      paymentMethod: method,
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.verified_rounded, color: Color(0xFF16A34A)),
            SizedBox(width: 8),
            Text('سند التفعيل — Almohaseb'),
          ],
        ),
        content: SelectableText(
          receipt,
          style: const TextStyle(fontSize: 12.5, height: 1.5),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              _pkgCopy(context, 'سند التفعيل', receipt);
              Navigator.pop(ctx);
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('نسخ السند'),
          ),
          if (subscriber.phone.isNotEmpty)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _pkgOpenWhatsApp(context, subscriber.phone, receipt);
              },
              icon: const Icon(Icons.send, size: 16),
              label: const Text('إرسال واتساب'),
            ),
        ],
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تعذّر تفعيل الباقة: $e'),
        backgroundColor: const Color(0xFFDC2626),
      ),
    );
  }
}

/// شاشة إدارة الباقات المحددة (/system/packages) — CRUD كامل للمطور فقط.
class PackagesScreen extends StatefulWidget {
  const PackagesScreen({super.key});

  @override
  State<PackagesScreen> createState() => _PackagesScreenState();
}

class _PackagesScreenState extends State<PackagesScreen> {
  List<SubscriptionPackage> _items = [];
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
      final list = await Rtdb.instance.getPackages();
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _openEditor({SubscriptionPackage? existing}) async {
    final isNew = existing == null;
    final idCtrl = TextEditingController(
      text: existing?.id ?? 'pkg_${DateTime.now().millisecondsSinceEpoch}',
    );
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final priceCtrl = TextEditingController(
      text: existing != null ? '${existing.price}' : '0',
    );
    final currencyCtrl = TextEditingController(
      text: existing?.currency ?? 'USD',
    );
    final daysCtrl = TextEditingController(
      text: '${existing?.durationDays ?? 365}',
    );
    final devicesCtrl = TextEditingController(
      text: '${existing?.maxDevices ?? 3}',
    );
    final orderCtrl = TextEditingController(
      text: '${existing?.sortOrder ?? _items.length}',
    );
    var isLifetime = existing?.isLifetime ?? false;
    var isActive = existing?.isActive ?? true;
    var planType = existing?.planType ?? 'enterprise';
    var flags = existing?.resolvedFeatures() ?? defaultPackageFeatureFlags();

    final saved = await showDialog<SubscriptionPackage>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(isNew ? 'إضافة باقة جديدة' : 'تعديل الباقة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الباقة (مثال: باقة الأعمال السنوية)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: idCtrl,
                  enabled: isNew,
                  decoration: const InputDecoration(
                    labelText: 'المعرّف السحابي (ID)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'وصف مختصر (اختياري)',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(labelText: 'السعر'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 88,
                      child: TextField(
                        controller: currencyCtrl,
                        decoration: const InputDecoration(labelText: 'العملة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: daysCtrl,
                        enabled: !isLifetime,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'المدة (أيام)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: devicesCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'عدد الأجهزة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: planType,
                        decoration: const InputDecoration(labelText: 'نوع الخطة'),
                        items: const [
                          DropdownMenuItem(
                            value: 'individual',
                            child: Text('فردي (Individual)'),
                          ),
                          DropdownMenuItem(
                            value: 'enterprise',
                            child: Text('مؤسسة (Enterprise)'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setD(() => planType = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 88,
                      child: TextField(
                        controller: orderCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'الترتيب'),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('صلاحية مدى الحياة ∞'),
                  value: isLifetime,
                  onChanged: (v) => setD(() => isLifetime = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('مفعّلة وجاهزة للتفعيل'),
                  value: isActive,
                  onChanged: (v) => setD(() => isActive = v),
                ),
                const SizedBox(height: 6),
                const Text(
                  'مزايا الباقة (13 ميزة):',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: kPackageFeatureLabels.entries.map((e) {
                    return FilterChip(
                      label: Text(e.value, style: const TextStyle(fontSize: 11)),
                      selected: flags[e.key] == true,
                      onSelected: (v) => setD(() => flags[e.key] = v),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                final id = idCtrl.text.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
                if (name.isEmpty || id.isEmpty) return;
                Navigator.pop(
                  ctx,
                  SubscriptionPackage(
                    id: id,
                    name: name,
                    description: descCtrl.text.trim(),
                    price: double.tryParse(priceCtrl.text.trim()) ?? 0.0,
                    currency: currencyCtrl.text.trim().isNotEmpty
                        ? currencyCtrl.text.trim()
                        : 'USD',
                    durationDays:
                        (int.tryParse(daysCtrl.text.trim()) ?? 365).clamp(1, 36500),
                    isLifetime: isLifetime,
                    planType: planType,
                    maxDevices:
                        (int.tryParse(devicesCtrl.text.trim()) ?? 3).clamp(1, 100),
                    features: Map<String, bool>.from(flags),
                    sortOrder: int.tryParse(orderCtrl.text.trim()) ?? 0,
                    isActive: isActive,
                  ),
                );
              },
              child: const Text('حفظ الباقة'),
            ),
          ],
        ),
      ),
    );

    idCtrl.dispose();
    nameCtrl.dispose();
    descCtrl.dispose();
    priceCtrl.dispose();
    currencyCtrl.dispose();
    daysCtrl.dispose();
    devicesCtrl.dispose();
    orderCtrl.dispose();

    if (saved == null) return;
    try {
      await Rtdb.instance.savePackage(saved);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم حفظ باقة «${saved.name}» بنجاح ✓')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذّر حفظ الباقة: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  Future<void> _duplicate(SubscriptionPackage p) async {
    final copy = p.copyWith(
      id: 'pkg_${DateTime.now().millisecondsSinceEpoch}',
      name: '${p.name} (نسخة)',
      sortOrder: _items.length,
    );
    await _openEditor(existing: copy);
  }

  Future<void> _delete(SubscriptionPackage p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الباقة'),
        content: Text('هل تريد حذف باقة «${p.name}» نهائياً؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Rtdb.instance.deletePackage(p.id);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: const Color(0xFFDC2626)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add),
        label: const Text('باقة جديدة'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      Text(
                        'تعذّر تحميل الباقات: $_error',
                        style: const TextStyle(color: Color(0xFFDC2626)),
                      ),
                    ],
                  )
                : _items.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(24),
                        children: const [
                          SizedBox(height: 60),
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 56,
                            color: Color(0xFF94A3B8),
                          ),
                          SizedBox(height: 12),
                          Text(
                            'لا توجد باقات معرّفة بعد',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'اضغط «باقة جديدة» لإنشاء باقاتك الجاهزة وتفعيل العملاء بها بنقرة واحدة (حصرية للمطور فقط).',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (ctx, i) {
                          final p = _items[i];
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          p.name,
                                          style: const TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.isActive
                                              ? const Color(0xFFDCFCE7)
                                              : const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          p.isActive ? 'مفعّلة' : 'معطّلة',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: p.isActive
                                                ? const Color(0xFF15803D)
                                                : const Color(0xFF64748B),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (p.description.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      p.description,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: Color(0xFF475569),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      _metaChip(Icons.payments_outlined, '${p.price} ${p.currency}'),
                                      _metaChip(Icons.schedule_outlined, p.durationLabel),
                                      _metaChip(Icons.devices_outlined, '${p.maxDevices} أجهزة'),
                                      _metaChip(
                                        Icons.auto_awesome_outlined,
                                        '${p.enabledFeaturesCount}/${kPackageFeatureLabels.length} مزايا',
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 20),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      TextButton.icon(
                                        onPressed: () => _openEditor(existing: p),
                                        icon: const Icon(Icons.edit_outlined, size: 16),
                                        label: const Text('تعديل'),
                                      ),
                                      TextButton.icon(
                                        onPressed: () => _duplicate(p),
                                        icon: const Icon(Icons.copy_all_outlined, size: 16),
                                        label: const Text('تكرار'),
                                      ),
                                      TextButton.icon(
                                        onPressed: () async {
                                          await Rtdb.instance.savePackage(
                                            p.copyWith(isActive: !p.isActive),
                                          );
                                          await _load();
                                        },
                                        icon: Icon(
                                          p.isActive
                                              ? Icons.pause_circle_outline
                                              : Icons.play_circle_outline,
                                          size: 16,
                                        ),
                                        label: Text(p.isActive ? 'تعطيل' : 'تفعيل'),
                                      ),
                                      IconButton(
                                        tooltip: 'حذف',
                                        onPressed: () => _delete(p),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: Color(0xFFDC2626),
                                          size: 19,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
      ),
    );
  }

  Widget _metaChip(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: const Color(0xFF0284C7)),
            const SizedBox(width: 4),
            Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}
