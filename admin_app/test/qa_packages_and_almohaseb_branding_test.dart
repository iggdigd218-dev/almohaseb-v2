import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:license_admin/license_model.dart';

void main() {
  group('SubscriptionPackage Model', () {
    test('round-trips JSON with all 13 feature flags', () {
      final pkg = SubscriptionPackage(
        id: 'pkg_pro_yearly',
        name: 'باقة الأعمال السنوية',
        description: 'مناسبة للمحلات ذات الفروع',
        price: 120.0,
        currency: 'USD',
        durationDays: 365,
        isLifetime: false,
        planType: 'enterprise',
        maxDevices: 5,
        features: defaultPackageFeatureFlags(),
        sortOrder: 1,
        isActive: true,
        updatedAt: 1797000000000,
      );

      final parsed = SubscriptionPackage.fromJson(pkg.id, pkg.toJson());
      expect(parsed.id, 'pkg_pro_yearly');
      expect(parsed.name, 'باقة الأعمال السنوية');
      expect(parsed.price, 120.0);
      expect(parsed.maxDevices, 5);
      expect(parsed.enabledFeaturesCount, kPackageFeatureLabels.length);
      expect(parsed.features['allow_cloud_media_sync'], isTrue);
    });
  });

  group('Almohaseb Official Execution Receipt', () {
    test('includes Almohaseb branding, package, devices, and license key', () {
      final receipt = buildAlmohasebExecutionReceipt(
        storeName: 'متجر النور',
        clientName: 'أحمد',
        packageName: 'باقة الأعمال السنوية',
        durationOrExpiryLabel: '2027/12/19',
        maxDevices: 5,
        features: defaultPackageFeatureFlags(),
        licenseKey: 'NX-ABCD-1234',
        amount: 120,
        currency: 'USD',
        paymentMethod: 'حوالة بنكية',
      );
      expect(receipt, contains('تطبيق المحاسب (Almohaseb)'));
      expect(receipt, contains('متجر النور'));
      expect(receipt, contains('باقة الأعمال السنوية'));
      expect(receipt, contains('5 جهاز'));
      expect(receipt, contains('NX-ABCD-1234'));
      expect(receipt, isNot(contains('Nexora Ledger')));
    });
  });

  group('RTDB Security Rules & Protected Identifiers', () {
    test('system/packages is admin-only in both rules files', () {
      for (final path in [
        '../firebase/database.rules.json',
        'rules.license-hardened.json',
      ]) {
        final raw = File(path).readAsStringSync();
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final system = (decoded['rules'] as Map<String, dynamic>)['system']
            as Map<String, dynamic>;
        final pkg = system['packages'] as Map<String, dynamic>;
        expect('${pkg['.read']}', contains('auth.token.admin === true'));
        expect('${pkg['.write']}', contains('auth.token.admin === true'));
      }
    });

    test('protected protocol identifiers remain intact', () {
      expect(
        File('lib/recovery_packet.dart').readAsStringSync(),
        contains('nexora-ai-rpc'),
      );
      expect(
        File('lib/admin_updater.dart').readAsStringSync(),
        contains('nexora_admin/updates'),
      );
      expect(
        File('lib/main.dart').readAsStringSync(),
        isNot(contains('Nexora Admin')),
      );
      expect(
        File('lib/main.dart').readAsStringSync(),
        isNot(contains('Nexora Ledger')),
      );
    });
  });
}
