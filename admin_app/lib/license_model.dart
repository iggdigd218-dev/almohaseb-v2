// 🔑 نماذج بيانات نظام التراخيص المعزول — تطبيق إدارة التراخيص (Almohaseb License Admin).
//
// يحتوي هذا الملف على كافة النماذج المهيكلة والمعزولة لنظام التراخيص:
//  • LicenseStatus & PlanDuration
//  • LicenseModel (النموذج القياسي للترخيص)
//  • ActivationResult (نتيجة التفعيل أو التجديد)
//  • SubscriberEntry (بطاقة المشترك في لوحة التحكم)
//  • ConnectedDevice (الأجهزة المرتبطة بالترخيص)
//  • BillingRecord (سجل المدفوعات والفوترة)
//  • VoucherModel (أكواد التفعيل والشحن المسبق)
//  • SupportMessage & AdminMetrics

/// حالة الترخيص السحابي.
enum LicenseStatus {
  active('active', 'فعّال'),
  trial('trial', 'تجريبي'),
  expired('expired', 'منتهي');

  final String code;
  final String label;
  const LicenseStatus(this.code, this.label);

  static LicenseStatus fromString(String? val) {
    final v = (val ?? '').trim().toLowerCase();
    if (v == 'active') return LicenseStatus.active;
    if (v == 'expired') return LicenseStatus.expired;
    return LicenseStatus.trial;
  }
}

/// مدد خطط الاشتراك المتاحة للتفعيل أو التمديد.
enum PlanDuration {
  trial('تجريبي (14 يوماً)', Duration(days: 14)),
  month('شهر واحد', Duration(days: 30)),
  quarter('3 أشهر', Duration(days: 90)),
  semi('6 أشهر', Duration(days: 180)),
  year('سنة كاملة', Duration(days: 365)),
  lifetime('دائم (مدى الحياة)', Duration(days: 36500));

  final String label;
  final Duration span;
  const PlanDuration(this.label, this.span);
}

int asInt(Object? v, [int dflt = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim()) ?? dflt;
  return dflt;
}

int asMs(Object? v) {
  if (v == null) return 0;
  final direct = asInt(v, 0);
  if (direct > 0) return direct;
  final str = asStr(v);
  if (str.isEmpty) return 0;
  return DateTime.tryParse(str)?.millisecondsSinceEpoch ?? 0;
}

String asStr(Object? v) => v == null ? '' : '$v'.trim();

/// تطبيع رقم الهاتف لمنع تكرار الحسابات بنفس الرقم بغض النظر عن صيغة المفتاح الدولي أو المسافات.
String normalizeSubscriberPhone(String raw) {
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return '';
  if (digits.startsWith('00967') && digits.length > 9) {
    digits = digits.substring(5);
  } else if (digits.startsWith('967') && digits.length > 9) {
    digits = digits.substring(3);
  } else if (digits.startsWith('00966') && digits.length > 9) {
    digits = digits.substring(5);
  } else if (digits.startsWith('966') && digits.length > 9) {
    digits = digits.substring(3);
  }
  while (digits.startsWith('0') && digits.length > 9) {
    digits = digits.substring(1);
  }
  return digits.length >= 7 ? digits : '';
}


/// التحقق مما إذا كان اسم العميل/المالك اسماً افتراضياً عاماً وليس اسماً حقيقياً.
bool isPlaceholderClientName(String? raw) {
  final s = (raw ?? '').trim();
  if (s.isEmpty) return true;
  final lower = s.toLowerCase();
  const placeholders = <String>{
    'مستخدم جديد',
    'مستخدم',
    'المدير',
    'مدير النظام',
    'مسؤول غير محدد',
    'عميل',
    'جهاز جديد',
    'جهاز المالك',
    'جهاز موظف',
    'جهاز مرتبط',
    'جهاز عضو',
    'غير محدد',
    'بدون اسم',
    'new user',
    'admin',
    'user',
    'unknown',
    '—',
    '-',
  };
  if (placeholders.contains(lower)) return true;
  if (lower.startsWith('device-') ||
      lower.startsWith('ws_') ||
      lower.startsWith('ws-')) {
    return true;
  }
  return false;
}

/// اختيار الاسم الحقيقي للمالك/العميل وتجاهل الأسماء الافتراضية المؤقتة (مثل "مستخدم جديد").
String pickRealClientName(Iterable<dynamic> candidates) {
  String fallback = '';
  for (final c in candidates) {
    final s = asStr(c).trim();
    if (s.isEmpty) continue;
    if (!isPlaceholderClientName(s)) return s;
    if (fallback.isEmpty &&
        !s.toLowerCase().startsWith('device-') &&
        !s.toLowerCase().startsWith('ws_') &&
        !s.toLowerCase().startsWith('ws-')) {
      fallback = s;
    }
  }
  return fallback;
}

/// دمج قائمة الأجهزة مع الحفاظ على كل جهاز مستقل بمعرفه (DEVICE-...) أو بصمته (fingerprint)
/// وعدم طمس الأجهزة المتعددة التي تشترك في بريد المنشأة (owner_email).
List<ConnectedDevice> mergeDevicesList(Iterable<ConnectedDevice> raw) {
  final byId = <String, ConnectedDevice>{};
  final fpToKey = <String, String>{};

  ConnectedDevice combine(ConnectedDevice prev, ConnectedDevice next) {
    final newer = next.lastSeenAt >= prev.lastSeenAt ? next : prev;
    final older = identical(newer, next) ? prev : next;
    final bestName = pickRealClientName([
      newer.deviceName,
      older.deviceName,
    ]);
    final prevUp = prev.deviceId.trim().toUpperCase();
    final nextUp = next.deviceId.trim().toUpperCase();
    final chosenId = (nextUp.startsWith('DEVICE-') && !prevUp.startsWith('DEVICE-'))
        ? next.deviceId.trim()
        : ((prevUp.startsWith('DEVICE-') && !nextUp.startsWith('DEVICE-'))
            ? prev.deviceId.trim()
            : (newer.deviceId.trim().isNotEmpty ? newer.deviceId : older.deviceId));
    return ConnectedDevice(
      deviceId: chosenId,
      deviceName: bestName.isNotEmpty
          ? bestName
          : (newer.deviceName.isNotEmpty ? newer.deviceName : older.deviceName),
      model: newer.model != '—' && newer.model.isNotEmpty
          ? newer.model
          : older.model,
      platform: newer.platform != '—' && newer.platform.isNotEmpty
          ? newer.platform
          : older.platform,
      linkedAt: newer.linkedAt > 0 ? newer.linkedAt : older.linkedAt,
      lastSeenAt: newer.lastSeenAt >= older.lastSeenAt
          ? newer.lastSeenAt
          : older.lastSeenAt,
      isOwner: prev.isOwner || next.isOwner,
      fingerprint: newer.fingerprint.isNotEmpty
          ? newer.fingerprint
          : older.fingerprint,
      email: newer.email.isNotEmpty ? newer.email : older.email,
      phone: newer.phone.isNotEmpty ? newer.phone : older.phone,
    );
  }

  for (final d in raw) {
    final k = d.deviceId.trim().toUpperCase();
    if (k.isEmpty) continue;
    final fp = d.fingerprint.trim().toLowerCase();

    if (fp.isNotEmpty && fpToKey.containsKey(fp)) {
      final prevKey = fpToKey[fp]!;
      final prev = byId[prevKey];
      if (prev != null) {
        final merged = combine(prev, d);
        final canonicalKey = k.startsWith('DEVICE-') ? k : prevKey;
        byId.remove(prevKey);
        byId[canonicalKey] = merged;
        fpToKey[fp] = canonicalKey;
        continue;
      }
    }

    final existing = byId[k];
    if (existing != null) {
      final merged = combine(existing, d);
      byId[k] = merged;
      if (fp.isNotEmpty) fpToKey[fp] = k;
    } else {
      byId[k] = d;
      if (fp.isNotEmpty) fpToKey[fp] = k;
    }
  }

  final list = byId.values.toList()
    ..sort((a, b) => b.lastSeenAt.compareTo(a.lastSeenAt));
  return list;
}

/// توليد كود ترخيص قياسي منظم من معرف الجهاز أو البصمة.
/// صيغة الكود: NX-XXXX-XXXX-XXXX
String generateLicenseKey(String seed) {
  if (seed.trim().isEmpty) return 'NX-KEY-0000-0001';
  final clean = seed.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  String core = clean;
  if (core.startsWith('DEVICE')) {
    core = core.substring(6);
  } else if (core.startsWith('WS')) {
    core = core.substring(2);
  }
  if (core.isEmpty) core = clean;

  if (core.length >= 12) {
    return 'NX-${core.substring(0, 4)}-${core.substring(4, 8)}-${core.substring(8, 12)}';
  } else if (core.length >= 8) {
    return 'NX-${core.substring(0, 4)}-${core.substring(4, 8)}';
  } else if (core.length >= 4) {
    return 'NX-${core.substring(0, 4)}-0001';
  }
  return 'NX-${core.padRight(4, '0')}-0001';
}

/// كائن الترخيص الكامل في قاعدة بيانات التراخيص المعزولة.
class LicenseModel {
  final String clientName;
  final String storeName;
  final String phone;
  final String deviceId;
  final String licenseKey;
  final int expiryDate; // Timestamp / Long ms
  final String status;

  final String workspaceId;
  final String planType;
  final int maxDevices;
  final int activatedAtMs;

  const LicenseModel({
    required this.clientName,
    required this.storeName,
    required this.phone,
    required this.deviceId,
    required this.licenseKey,
    required this.expiryDate,
    required this.status,
    this.workspaceId = '',
    this.planType = 'individual',
    this.maxDevices = 1,
    this.activatedAtMs = 0,
  });

  Map<String, dynamic> toJson() => {
        'clientName': clientName,
        'storeName': storeName,
        'phone': phone,
        'deviceId': deviceId,
        'licenseKey': licenseKey,
        'expiryDate': expiryDate,
        'status': status,
        'client_name': clientName,
        'store_name': storeName,
        'device_id': deviceId,
        'license_key': licenseKey,
        'expires_at': expiryDate,
        'workspace_id': workspaceId,
        'plan_type': planType,
        'max_devices': maxDevices,
        'activated_at': activatedAtMs,
        'is_active': status == 'active',
      };

  factory LicenseModel.fromJson(
    Map<dynamic, dynamic> map, {
    String workspaceId = '',
  }) {
    final devId = asStr(map['deviceId'] ??
        map['device_id'] ??
        map['deviceRef'] ??
        map['device_ref']);
    final ws = asStr(map['workspaceId'] ?? map['workspace_id'] ?? workspaceId);
    final key = asStr(map['licenseKey'] ?? map['license_key'] ?? map['key']);
    final exp =
        asInt(map['expiryDate'] ?? map['expiry_date'] ?? map['expires_at']);

    return LicenseModel(
      clientName: asStr(map['clientName'] ??
          map['client_name'] ??
          map['userName'] ??
          map['user_name'] ??
          map['owner_name']),
      storeName: asStr(map['storeName'] ??
          map['store_name'] ??
          map['businessName'] ??
          map['business_name']),
      phone: asStr(map['phone'] ?? map['whatsapp'] ?? map['phoneNumber']),
      deviceId: devId,
      licenseKey: key.isNotEmpty
          ? key
          : generateLicenseKey(devId.isNotEmpty ? devId : ws),
      expiryDate: exp,
      status: asStr(map['status'] ?? 'trial').isEmpty
          ? 'trial'
          : asStr(map['status']),
      workspaceId: ws,
      planType: asStr(map['plan_type'] ?? map['planType'] ?? 'individual'),
      maxDevices: asInt(map['max_devices'] ?? map['maxDevices'], 1),
      activatedAtMs: asInt(map['activated_at'] ?? map['activatedAt']),
    );
  }

  LicenseStatus get licenseStatus => LicenseStatus.fromString(status);

  bool get isExpired =>
      expiryDate > 0 &&
      expiryDate < DateTime.now().millisecondsSinceEpoch &&
      expiryDate < DateTime(2090).millisecondsSinceEpoch;

  bool get isLifetime =>
      expiryDate >= DateTime(2090).millisecondsSinceEpoch ||
      planType == 'lifetime';
}

/// نتيجة تفعيل أو تجديد ناجحة.
class ActivationResult {
  final String workspaceId;
  final String planType;
  final int maxDevices;
  final int expiresAtMs;
  final bool lifetime;
  final String clientName;
  final String storeName;
  final String phone;
  final String licenseKey;
  final String deviceId;

  const ActivationResult({
    required this.workspaceId,
    required this.planType,
    required this.maxDevices,
    required this.expiresAtMs,
    required this.lifetime,
    this.clientName = '',
    this.storeName = '',
    this.phone = '',
    this.licenseKey = '',
    this.deviceId = '',
  });
}

/// سجل مشترك موحّد على مستوى المنشأة للعرض في قائمة المشتركين.
class SubscriberEntry {
  final String workspaceId;
  final String planType;
  final String status;
  final int maxDevices;
  final int activeDevices;
  final int expiresAtMs;
  final int activatedAtMs;
  final int lastSeenAtMs;
  final String deviceRef;
  final String clientName;
  final String storeName;
  final String phone;
  final String deviceId;
  final String licenseKey;
  final bool isFrozen;
  final Map<String, bool> featureFlags;
  final List<ConnectedDevice> rosterDevices;
  final bool hasSubscriptionNode;
  final String ownerEmail;

  int get expiryDate => expiresAtMs;

  bool get hasValidPhone => normalizeSubscriberPhone(phone).isNotEmpty;

  bool get hasValidEmail => ownerEmail.trim().contains('@');

  bool isAbandonedAt([int? nowMs]) =>
      isAbandoned(nowMs ?? DateTime.now().millisecondsSinceEpoch);

  /// هل تعتبر هذه المساحة معلقة أو مهجورة في السحابة؟
  /// (لا ترتبط ببريد إلكتروني موثق أو رقم هاتف مشترك صالح، أو ليس لها عقدة اشتراك فعالة، أو تجربة منتهية/مهجورة، أو معلقة).
  bool isAbandoned(int nowMs) {
    if (isFrozen) return true;
    if (!hasSubscriptionNode || status == 'abandoned' || status == 'none') {
      return true;
    }
    final hasValidPhone = normalizeSubscriberPhone(phone).isNotEmpty;
    final hasEmail = hasValidEmail;
    final lifetime = expiresAtMs >= DateTime(2090).millisecondsSinceEpoch;
    final isActiveSub =
        status == 'active' && (lifetime || expiresAtMs > nowMs);
    if (!hasValidPhone && !hasEmail && !isActiveSub) return true;
    if (status != 'active' &&
        (expiresAtMs <= 0 || (!lifetime && expiresAtMs <= nowMs))) {
      return true;
    }
    if (!hasValidPhone &&
        !hasEmail &&
        storeName.trim().isEmpty &&
        clientName.trim().isEmpty) {
      return true;
    }
    return false;
  }

  const SubscriberEntry({
    required this.workspaceId,
    required this.planType,
    required this.status,
    required this.maxDevices,
    required this.expiresAtMs,
    required this.activatedAtMs,
    required this.deviceRef,
    this.activeDevices = 1,
    this.lastSeenAtMs = 0,
    this.clientName = '',
    this.storeName = '',
    this.phone = '',
    this.deviceId = '',
    this.licenseKey = '',
    this.isFrozen = false,
    this.featureFlags = const {},
    this.rosterDevices = const [],
    this.hasSubscriptionNode = true,
    this.ownerEmail = '',
  });

  SubscriberEntry copyWith({
    String? workspaceId,
    String? planType,
    String? status,
    int? maxDevices,
    int? activeDevices,
    int? expiresAtMs,
    int? activatedAtMs,
    int? lastSeenAtMs,
    String? deviceRef,
    String? clientName,
    String? storeName,
    String? phone,
    String? deviceId,
    String? licenseKey,
    bool? isFrozen,
    Map<String, bool>? featureFlags,
    List<ConnectedDevice>? rosterDevices,
    bool? hasSubscriptionNode,
    String? ownerEmail,
  }) {
    return SubscriberEntry(
      workspaceId: workspaceId ?? this.workspaceId,
      planType: planType ?? this.planType,
      status: status ?? this.status,
      maxDevices: maxDevices ?? this.maxDevices,
      activeDevices: activeDevices ?? this.activeDevices,
      expiresAtMs: expiresAtMs ?? this.expiresAtMs,
      activatedAtMs: activatedAtMs ?? this.activatedAtMs,
      lastSeenAtMs: lastSeenAtMs ?? this.lastSeenAtMs,
      deviceRef: deviceRef ?? this.deviceRef,
      clientName: clientName ?? this.clientName,
      storeName: storeName ?? this.storeName,
      phone: phone ?? this.phone,
      deviceId: deviceId ?? this.deviceId,
      licenseKey: licenseKey ?? this.licenseKey,
      isFrozen: isFrozen ?? this.isFrozen,
      featureFlags: featureFlags ?? this.featureFlags,
      rosterDevices: rosterDevices ?? this.rosterDevices,
      hasSubscriptionNode: hasSubscriptionNode ?? this.hasSubscriptionNode,
      ownerEmail: ownerEmail ?? this.ownerEmail,
    );
  }

  /// دمج سجلين لنفس المنشأة أو نفس رقم الهاتف في بطاقة واحدة موحدة مع دمج الأجهزة وآخر ظهور وتاريخ الانتهاء.
  SubscriberEntry mergeWith(SubscriberEntry other) {
    var mergedList = mergeDevicesList([...rosterDevices, ...other.rosterDevices]);
    if (mergedList.isEmpty) {
      final fallbackDevs = <ConnectedDevice>[];
      for (final rawDev in [
        deviceId,
        deviceRef,
        other.deviceId,
        other.deviceRef,
      ]) {
        final k = rawDev.trim().toUpperCase();
        if (k.isNotEmpty && !fallbackDevs.any((d) => d.deviceId.toUpperCase() == k)) {
          fallbackDevs.add(ConnectedDevice(
            deviceId: rawDev.trim(),
            deviceName: rawDev.trim(),
            model: 'جهاز مرتبط',
            platform: 'Android',
            lastSeenAt: lastSeenAtMs > other.lastSeenAtMs
                ? lastSeenAtMs
                : other.lastSeenAtMs,
          ));
        }
      }
      mergedList = fallbackDevs;
    }

    final bestExpires =
        expiresAtMs >= other.expiresAtMs ? expiresAtMs : other.expiresAtMs;
    final bestActivated = activatedAtMs >= other.activatedAtMs
        ? activatedAtMs
        : other.activatedAtMs;
    var bestLastSeen =
        lastSeenAtMs >= other.lastSeenAtMs ? lastSeenAtMs : other.lastSeenAtMs;
    for (final d in mergedList) {
      if (d.lastSeenAt > bestLastSeen) bestLastSeen = d.lastSeenAt;
    }

    final bestStatus = (status == 'active' || other.status == 'active')
        ? 'active'
        : (status.isNotEmpty ? status : other.status);
    final bestMaxDevices =
        maxDevices >= other.maxDevices ? maxDevices : other.maxDevices;
    final computedActive = mergedList.isNotEmpty
        ? mergedList.length
        : (activeDevices >= other.activeDevices
            ? activeDevices
            : other.activeDevices);
    final bestPlan =
        (planType == 'enterprise' || other.planType == 'enterprise' || bestMaxDevices > 1)
            ? 'enterprise'
            : (planType.isNotEmpty ? planType : other.planType);

    bool isDerivedWs(String id) {
      final up = id.trim().toUpperCase();
      return up.startsWith('WS_DEVICE-') || up.startsWith('DEVICE-');
    }

    final useOtherAsPrimary = (!hasSubscriptionNode && other.hasSubscriptionNode) ||
        (hasSubscriptionNode == other.hasSubscriptionNode &&
            isDerivedWs(workspaceId) &&
            !isDerivedWs(other.workspaceId)) ||
        (hasSubscriptionNode == other.hasSubscriptionNode &&
            isDerivedWs(workspaceId) == isDerivedWs(other.workspaceId) &&
            status != 'active' &&
            other.status == 'active');
    final primary = useOtherAsPrimary ? other : this;
    final secondary = useOtherAsPrimary ? this : other;

    return SubscriberEntry(
      workspaceId: primary.workspaceId.isNotEmpty
          ? primary.workspaceId
          : secondary.workspaceId,
      planType: bestPlan,
      status: bestStatus,
      maxDevices: bestMaxDevices,
      activeDevices: computedActive < 0 ? 0 : computedActive,
      expiresAtMs: bestExpires,
      activatedAtMs: bestActivated,
      lastSeenAtMs: bestLastSeen,
      deviceRef:
          primary.deviceRef.isNotEmpty ? primary.deviceRef : secondary.deviceRef,
      clientName: pickRealClientName([
        primary.clientName,
        secondary.clientName,
        ...mergedList.where((d) => d.isOwner).map((d) => d.deviceName),
      ]),
      storeName:
          primary.storeName.isNotEmpty ? primary.storeName : secondary.storeName,
      phone: primary.phone.isNotEmpty ? primary.phone : secondary.phone,
      deviceId:
          primary.deviceId.isNotEmpty ? primary.deviceId : secondary.deviceId,
      licenseKey: primary.licenseKey.isNotEmpty
          ? primary.licenseKey
          : secondary.licenseKey,
      isFrozen: (primary.hasSubscriptionNode && secondary.hasSubscriptionNode)
          ? (primary.isFrozen && secondary.isFrozen)
          : primary.isFrozen,
      featureFlags: {...secondary.featureFlags, ...primary.featureFlags},
      rosterDevices: mergedList,
      hasSubscriptionNode: hasSubscriptionNode || other.hasSubscriptionNode,
      ownerEmail: primary.ownerEmail.isNotEmpty
          ? primary.ownerEmail
          : secondary.ownerEmail,
    );
  }

  factory SubscriberEntry.fromSubscriptionMap(
    String wsId,
    Map<dynamic, dynamic> map, {
    List<ConnectedDevice> rosterDevices = const [],
  }) {
    final devId = asStr(map['deviceId'] ??
        map['device_id'] ??
        map['deviceRef'] ??
        map['device_ref'] ??
        '');
    var key =
        asStr(map['licenseKey'] ?? map['license_key'] ?? map['key'] ?? '');
    if (key.isEmpty && devId.isNotEmpty) {
      final clean =
          devId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
      final part = clean.length > 8
          ? clean.substring(clean.length - 8)
          : clean.padRight(8, '0');
      key = 'NX-$part-AUTO';
    } else if (key.isEmpty) {
      key = 'NX-KEY-${DateTime.now().year}';
    }

    final flagsRaw = map['features'] ?? map['feature_flags'];
    final flags = <String, bool>{};
    if (flagsRaw is Map) {
      flagsRaw.forEach((k, v) => flags['$k'] = v == true);
    }

    final actAt = asMs(map['activated_at'] ?? map['activatedAt']);
    final seenAt = asMs(map['last_seen_at'] ??
        map['lastSeenAt'] ??
        map['updated_at'] ??
        map['updatedAt'] ??
        actAt);
    final activeCount = rosterDevices.isNotEmpty
        ? rosterDevices.length
        : asInt(map['active_devices'] ?? map['activeDevices'], 1);

    return SubscriberEntry(
      workspaceId: wsId,
      planType: asStr(map['plan_type'] ?? map['planType'] ?? 'individual'),
      status: asStr(map['status'] ?? 'active'),
      maxDevices: asInt(map['max_devices'] ?? map['maxDevices'], 1),
      activeDevices: activeCount < 1 ? 1 : activeCount,
      expiresAtMs:
          asMs(map['expires_at'] ?? map['expiresAt'] ?? map['expiryDate']),
      activatedAtMs: actAt,
      lastSeenAtMs: seenAt,
      deviceRef: devId,
      clientName: pickRealClientName([
        map['owner_name'],
        map['ownerName'],
        map['clientName'],
        map['client_name'],
        map['userName'],
        ...rosterDevices.where((d) => d.isOwner).map((d) => d.deviceName),
      ]),
      storeName:
          asStr(map['storeName'] ?? map['store_name'] ?? map['businessName']),
      phone: asStr(map['phone'] ?? map['phone_number'] ?? map['whatsapp']),
      deviceId: devId,
      licenseKey: key,
      isFrozen: map['is_frozen'] == true || map['frozen'] == true,
      featureFlags: flags,
      rosterDevices: rosterDevices,
      ownerEmail: asStr(map['owner_email'] ??
          map['ownerEmail'] ??
          map['email'] ??
          map['user_email']),
    );
  }
}

/// معاينة بيانات المنشأة المسترجعة تلقائياً في شاشة التفعيل الذكي.
class WorkspaceLookupPreview {
  final String workspaceId;
  final String storeName;
  final String ownerName;
  final String ownerEmail;
  final String phone;
  final String deviceId;
  final String fingerprint;
  final int activeDevices;
  final int maxDevices;
  final String planType;
  final String status;
  final int expiresAtMs;
  final List<ConnectedDevice> rosterDevices;
  final bool foundInCloud;

  const WorkspaceLookupPreview({
    required this.workspaceId,
    this.storeName = '',
    this.ownerName = '',
    this.ownerEmail = '',
    this.phone = '',
    this.deviceId = '',
    this.fingerprint = '',
    this.activeDevices = 1,
    this.maxDevices = 1,
    this.planType = 'individual',
    this.status = 'trial',
    this.expiresAtMs = 0,
    this.rosterDevices = const [],
    this.foundInCloud = true,
  });
}

/// جهاز مسجل ضمن ترخيص المنشأة (Roster / Connected Device).
class ConnectedDevice {
  final String deviceId;
  final String deviceName;
  final String model;
  final String platform;
  final int linkedAt;
  final int lastSeenAt;
  final bool isOwner;
  final String fingerprint;
  final String email;
  final String phone;

  const ConnectedDevice({
    required this.deviceId,
    this.deviceName = '',
    this.model = '',
    this.platform = '',
    this.linkedAt = 0,
    this.lastSeenAt = 0,
    this.isOwner = false,
    this.fingerprint = '',
    this.email = '',
    this.phone = '',
  });

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'device_name': deviceName,
        'model': model,
        'platform': platform,
        'linked_at': linkedAt,
        'last_seen_at': lastSeenAt,
        'is_owner': isOwner,
        'fingerprint': fingerprint,
        'email': email,
        'phone': phone,
      };

  factory ConnectedDevice.fromJson(String id, Map<dynamic, dynamic> map) {
    final ownerFlag = asInt(map['is_owner'] ?? map['isOwner']) == 1 ||
        map['is_owner'] == true ||
        asStr(map['role']).toLowerCase() == 'owner' ||
        asStr(map['role']).toLowerCase() == 'admin';
    final resolvedId = asStr(map['deviceId'] ?? map['device_id']).trim().isNotEmpty
        ? asStr(map['deviceId'] ?? map['device_id']).trim()
        : id.trim();
    final bestName = pickRealClientName([
      map['user_name'],
      map['userName'],
      map['name'],
      map['device_name'],
      map['deviceName'],
      if (ownerFlag) map['owner_name'],
      if (ownerFlag) map['ownerName'],
      if (ownerFlag) map['client_name'],
      if (ownerFlag) map['clientName'],
    ]);
    return ConnectedDevice(
      deviceId: resolvedId,
      deviceName: bestName.isNotEmpty
          ? bestName
          : asStr(map['device_name'] ?? map['deviceName'] ?? map['name'] ?? resolvedId),
      model: asStr(map['model'] ??
          map['device_model'] ??
          (ownerFlag ? 'جهاز المالك' : 'جهاز موظف')),
      platform: asStr(map['platform'] ?? map['os'] ?? 'Android'),
      linkedAt: asMs(map['linked_at'] ??
          map['linkedAt'] ??
          map['created_at'] ??
          map['createdAt']),
      lastSeenAt: asMs(map['last_seen_at'] ??
          map['lastSeenAt'] ??
          map['last_seen'] ??
          map['last_sync_at'] ??
          map['updated_at'] ??
          map['updatedAt']),
      isOwner: ownerFlag,
      fingerprint: asStr(map['fingerprint'] ??
          map['hw_fingerprint'] ??
          map['device_fingerprint']),
      email: asStr(map['email'] ??
          map['user_email'] ??
          (ownerFlag ? map['owner_email'] : null)),
      phone: asStr(map['phone'] ?? map['phone_number'] ?? map['whatsapp']),
    );
  }
}

/// سجل مدفوعات وتحصيل التراخيص.
class BillingRecord {
  final String id;
  final String workspaceId;
  final String clientName;
  final String storeName;
  final double amount;
  final String currency;
  final String paymentMethod;
  final int durationDays;
  final bool isLifetime;
  final String notes;
  final int timestamp;

  const BillingRecord({
    required this.id,
    required this.workspaceId,
    this.clientName = '',
    this.storeName = '',
    required this.amount,
    this.currency = 'YER',
    this.paymentMethod = 'نقداً',
    this.durationDays = 30,
    this.isLifetime = false,
    this.notes = '',
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'workspace_id': workspaceId,
        'client_name': clientName,
        'store_name': storeName,
        'amount': amount,
        'currency': currency,
        'payment_method': paymentMethod,
        'duration_days': durationDays,
        'is_lifetime': isLifetime,
        'notes': notes,
        'timestamp': timestamp,
      };

  factory BillingRecord.fromJson(String id, Map<dynamic, dynamic> map) {
    return BillingRecord(
      id: id,
      workspaceId: asStr(map['workspace_id']),
      clientName: asStr(map['client_name']),
      storeName: asStr(map['store_name']),
      amount: (map['amount'] is num)
          ? (map['amount'] as num).toDouble()
          : (double.tryParse('${map['amount']}') ?? 0.0),
      currency: asStr(map['currency'] ?? 'YER'),
      paymentMethod: asStr(map['payment_method'] ?? 'نقداً'),
      durationDays: asInt(map['duration_days'], 30),
      isLifetime: map['is_lifetime'] == true,
      notes: asStr(map['notes']),
      timestamp: asMs(map['timestamp']),
    );
  }
}

/// كود تفعيل مسبق الدفع (Voucher).
class VoucherModel {
  final String code;
  final int durationDays;
  final bool isLifetime;
  final int createdAt;
  final bool isUsed;
  final String usedByWs;
  final int usedAt;

  const VoucherModel({
    required this.code,
    required this.durationDays,
    this.isLifetime = false,
    required this.createdAt,
    this.isUsed = false,
    this.usedByWs = '',
    this.usedAt = 0,
  });

  String get durationLabel {
    if (isLifetime) return 'تفعيل دائم (مدى الحياة)';
    if (durationDays >= 365) return 'سنة كاملة ($durationDays يوماً)';
    if (durationDays >= 90) return '3 أشهر ($durationDays يوماً)';
    return '$durationDays يوماً';
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'duration_days': durationDays,
        'is_lifetime': isLifetime,
        'created_at': createdAt,
        'is_used': isUsed,
        'used_by_ws': usedByWs,
        'used_at': usedAt,
      };

  factory VoucherModel.fromJson(String code, Map<dynamic, dynamic> map) {
    return VoucherModel(
      code: code,
      durationDays: asInt(map['duration_days'] ?? map['durationDays'], 30),
      isLifetime: map['is_lifetime'] == true || map['isLifetime'] == true,
      createdAt: asMs(map['created_at'] ?? map['createdAt']),
      isUsed: map['is_used'] == true || map['isUsed'] == true,
      usedByWs: asStr(map['used_by_ws'] ?? map['usedByWs']),
      usedAt: asMs(map['used_at'] ?? map['usedAt']),
    );
  }
}

/// رسالة دعم فني.
class SupportMessage {
  final String id;
  final String sender;
  final String text;
  final int timestamp;
  final bool isAutoSupport;
  final bool isEscalated;
  final bool hasError;
  final String? errorText;

  const SupportMessage({
    required this.id,
    required this.sender,
    required this.text,
    required this.timestamp,
    this.isAutoSupport = false,
    this.isEscalated = false,
    this.hasError = false,
    this.errorText,
  });

  SupportMessage copyWith({
    String? id,
    String? sender,
    String? text,
    int? timestamp,
    bool? isAutoSupport,
    bool? isEscalated,
    bool? hasError,
    String? errorText,
  }) {
    return SupportMessage(
      id: id ?? this.id,
      sender: sender ?? this.sender,
      text: text ?? this.text,
      timestamp: timestamp ?? this.timestamp,
      isAutoSupport: isAutoSupport ?? this.isAutoSupport,
      isEscalated: isEscalated ?? this.isEscalated,
      hasError: hasError ?? this.hasError,
      errorText: errorText,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'sender': sender,
        'text': text,
        'timestamp': timestamp,
        'isAutoSupport': isAutoSupport,
        'isEscalated': isEscalated,
      };

  factory SupportMessage.fromJson(String id, Map<dynamic, dynamic> map) {
    final txt = asStr(map['text']);
    final esc = map['isEscalated'] == true ||
        map['is_escalated'] == true ||
        txt.contains('يدخل مدير المشروع بنفسه');
    return SupportMessage(
      id: id,
      sender: asStr(map['sender'] ?? 'client'),
      text: txt,
      timestamp: asMs(map['timestamp'] ?? map['created_at'] ?? map['createdAt']),
      isAutoSupport:
          map['isAutoSupport'] == true || map['is_auto_support'] == true,
      isEscalated: esc,
    );
  }
}

/// مؤشرات لوحة التحكم الإحصائية.
class AdminMetrics {
  final int totalWorkspaces;
  final int activePaid;
  final int activeTrials;
  final int expired;
  final int noPlan;
  final int expiringIn7Days;
  final double monthlyRevenue;
  final double totalRevenue;

  const AdminMetrics({
    required this.totalWorkspaces,
    required this.activePaid,
    required this.activeTrials,
    required this.expired,
    this.noPlan = 0,
    this.expiringIn7Days = 0,
    this.monthlyRevenue = 0.0,
    this.totalRevenue = 0.0,
  });
}


/// المفاتيح القياسية الـ 13 لمزايا اشتراك تطبيق المحاسب (Almohaseb).
const Map<String, String> kPackageFeatureLabels = <String, String>{
  'can_use_categories': 'التصنيفات',
  'can_send_notifications': 'الإشعارات',
  'can_cloud_backup': 'النسخ السحابي',
  'can_restore_data': 'الاستعادة',
  'can_advanced_search': 'البحث المتقدم',
  'multi_device_sync': 'مزامنة الأجهزة',
  'role_permissions': 'صلاحيات الأدوار',
  'audit_log': 'سجل التدقيق',
  'cloud_sync': 'المزامنة السحابية',
  'multi_branch': 'تعدد الفروع',
  'multi_user': 'تعدد المستخدمين',
  'advanced_invoicing': 'الفوترة المتقدمة',
  'allow_cloud_media_sync': 'مزامنة الصور السحابية',
};

Map<String, bool> defaultPackageFeatureFlags() => {
      for (final k in kPackageFeatureLabels.keys) k: true,
    };

String summarizeEnabledFeatures(Map<String, bool> flags) {
  final enabled = <String>[];
  kPackageFeatureLabels.forEach((key, label) {
    if (flags[key] == true) enabled.add(label);
  });
  if (enabled.isEmpty) return 'الأساسيات فقط';
  if (enabled.length == kPackageFeatureLabels.length) {
    return 'كافة المزايا المتقدمة (${enabled.length}/${kPackageFeatureLabels.length})';
  }
  return enabled.join('، ');
}

/// نموذج باقة الاشتراك القابلة للإدارة من لوحة الأدمن (/system/packages).
class SubscriptionPackage {
  final String id;
  final String name;
  final String description;
  final double price;
  final String currency;
  final int durationDays;
  final bool isLifetime;
  final String planType;
  final int maxDevices;
  final Map<String, bool> features;
  final int sortOrder;
  final bool isActive;
  final int updatedAt;

  const SubscriptionPackage({
    required this.id,
    required this.name,
    this.description = '',
    this.price = 0.0,
    this.currency = 'USD',
    this.durationDays = 365,
    this.isLifetime = false,
    this.planType = 'enterprise',
    this.maxDevices = 3,
    this.features = const <String, bool>{},
    this.sortOrder = 0,
    this.isActive = true,
    this.updatedAt = 0,
  });

  int get enabledFeaturesCount {
    var count = 0;
    for (final k in kPackageFeatureLabels.keys) {
      if (features[k] == true) count++;
    }
    return count;
  }

  String get durationLabel {
    if (isLifetime) return 'مدى الحياة ∞';
    if (durationDays == 30) return 'شهر واحد (30 يوماً)';
    if (durationDays == 90) return '3 أشهر (90 يوماً)';
    if (durationDays == 180) return '6 أشهر (180 يوماً)';
    if (durationDays == 365) return 'سنة كاملة (365 يوماً)';
    return '$durationDays يوماً';
  }

  Map<String, bool> resolvedFeatures() {
    final base = defaultPackageFeatureFlags();
    if (features.isEmpty) return base;
    for (final k in kPackageFeatureLabels.keys) {
      base[k] = features[k] == true;
    }
    return base;
  }

  SubscriptionPackage copyWith({
    String? id,
    String? name,
    String? description,
    double? price,
    String? currency,
    int? durationDays,
    bool? isLifetime,
    String? planType,
    int? maxDevices,
    Map<String, bool>? features,
    int? sortOrder,
    bool? isActive,
    int? updatedAt,
  }) {
    return SubscriptionPackage(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      price: price ?? this.price,
      currency: currency ?? this.currency,
      durationDays: durationDays ?? this.durationDays,
      isLifetime: isLifetime ?? this.isLifetime,
      planType: planType ?? this.planType,
      maxDevices: maxDevices ?? this.maxDevices,
      features: features ?? Map<String, bool>.from(this.features),
      sortOrder: sortOrder ?? this.sortOrder,
      isActive: isActive ?? this.isActive,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'price': price,
        'currency': currency,
        'duration_days': durationDays,
        'is_lifetime': isLifetime,
        'plan_type': planType,
        'max_devices': maxDevices,
        'features': resolvedFeatures(),
        'sort_order': sortOrder,
        'is_active': isActive,
        'updated_at': updatedAt > 0
            ? updatedAt
            : DateTime.now().millisecondsSinceEpoch,
      };

  factory SubscriptionPackage.fromJson(
    String id,
    Map<dynamic, dynamic> map,
  ) {
    final rawPrice = map['price'];
    final price = rawPrice is num
        ? rawPrice.toDouble()
        : (double.tryParse('$rawPrice') ?? 0.0);
    final rawFlags = map['features'];
    final flags = <String, bool>{};
    if (rawFlags is Map) {
      rawFlags.forEach((k, v) => flags['$k'] = v == true);
    }
    return SubscriptionPackage(
      id: asStr(map['id']).isNotEmpty ? asStr(map['id']) : id,
      name: asStr(map['name']),
      description: asStr(map['description']),
      price: price,
      currency: asStr(map['currency']).isNotEmpty
          ? asStr(map['currency'])
          : 'USD',
      durationDays: asInt(map['duration_days'] ?? map['durationDays'], 365),
      isLifetime: map['is_lifetime'] == true || map['isLifetime'] == true,
      planType: asStr(map['plan_type'] ?? map['planType']).isNotEmpty
          ? asStr(map['plan_type'] ?? map['planType'])
          : 'enterprise',
      maxDevices: asInt(map['max_devices'] ?? map['maxDevices'], 3).clamp(1, 100),
      features: flags.isEmpty ? defaultPackageFeatureFlags() : flags,
      sortOrder: asInt(map['sort_order'] ?? map['sortOrder'], 0),
      isActive: map['is_active'] != false && map['isActive'] != false,
      updatedAt: asMs(map['updated_at'] ?? map['updatedAt']),
    );
  }
}

/// القالب الرسمي لسند تفعيل أو تجديد الاشتراك — تطبيق المحاسب (Almohaseb).
String buildAlmohasebExecutionReceipt({
  required String storeName,
  required String clientName,
  required String packageName,
  required String durationOrExpiryLabel,
  required int maxDevices,
  required Map<String, bool> features,
  required String licenseKey,
  double? amount,
  String currency = '',
  String paymentMethod = '',
}) {
  final safeStore = storeName.trim().isNotEmpty ? storeName.trim() : '—';
  final safeClient = clientName.trim().isNotEmpty ? clientName.trim() : '—';
  final safePkg = packageName.trim().isNotEmpty ? packageName.trim() : 'باقة مخصصة';
  final safeKey = licenseKey.trim().isNotEmpty ? licenseKey.trim() : '—';
  final featSummary = summarizeEnabledFeatures(features);
  final paymentLine = (amount != null && amount > 0)
      ? '\n💰 *المبلغ المحصّل:* $amount ${currency.trim()}${paymentMethod.trim().isNotEmpty ? ' ($paymentMethod)' : ''}'
      : '';
  return '''✅ *تم تفعيل اشتراكك بنجاح — تطبيق المحاسب (Almohaseb)*
━━━━━━━━━━━━━━━━━━━━━━
🏢 *المنشأة:* $safeStore
👤 *العميل:* $safeClient
📦 *الباقة:* $safePkg
📅 *الصلاحية / الانتهاء:* $durationOrExpiryLabel
📱 *الأجهزة المتاحة:* $maxDevices جهاز
✨ *المزايا المفعّلة:* $featSummary
🔑 *كود التفعيل:* $safeKey$paymentLine
━━━━━━━━━━━━━━━━━━━━━━
📌 *ملاحظة التفعيل:*
افتح التطبيق مع توفّر الإنترنت (أو من الإعدادات ← الاشتراك ← التحقق الآن) وسيتم تفعيل كافة المزايا فوراً دون مسح أي بيانات.

شكراً لثقتك بتطبيق المحاسب (Almohaseb) 🤍''';
}
