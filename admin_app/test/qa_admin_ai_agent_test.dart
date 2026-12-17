// 🤖 QA — اختبارات وكيل الذكاء الاصطناعي الإداري الشامل (AI Agent)
// يختبر هذا الملف:
// 1. تنسيق عناوين الإجراءات الإدارية (formatAdminActionTitle) لكافة العمليات.
// 2. تنفيذ الأوامر الإدارية (executeAiAdminCommand) للإشعارات العامة والجدولة والتمديد والتجميد وفك الأجهزة.
// 3. بناء سياق الذكاء الحي (buildLiveAdminAiContext) مع البحث الديناميكي وتصفية المنشآت المطابقة والإحصائيات.

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:license_admin/rtdb.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object? body, {int code = 200}) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      code,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AI-01 تنسيق عناوين الإجراءات الإدارية formatAdminActionTitle', () {
    test('تنسيق عنوان الإشعار العام الفوري', () {
      final title = formatAdminActionTitle({
        'op': 'broadcast_notification',
        'title': 'عرض خاص',
        'body': 'خصم 20% لكافة المشتركين بمناسبة التحديث',
      });
      expect(title, contains('📢 إرسال إشعار عام للعملاء'));
      expect(title, contains('عرض خاص'));
    });

    test('تنسيق عنوان الإشعار المجدول اليومي', () {
      final title = formatAdminActionTitle({
        'op': 'schedule_notification',
        'title': 'تذكير إغلاق الصندوق',
        'body': 'يرجى مراجعة وتوريد الصندوق قبل نهاية الوردية',
        'hour': 21,
        'minute': 30,
      });
      expect(title, contains('⏰ جدولة إشعار يومي (21:30)'));
      expect(title, contains('تذكير إغلاق الصندوق'));
    });

    test('تنسيق عنوان حذف الإشعار المجدول', () {
      final title = formatAdminActionTitle({
        'op': 'delete_scheduled_notification',
        'id': 'rule_123',
      });
      expect(title, contains('🗑️ حذف إشعار مجدول: rule_123'));
    });

    test('تنسيق عنوان التنبيه المباشر لمنشأة محددة', () {
      final title = formatAdminActionTitle({
        'op': 'send_alert',
        'workspace_id': 'WS-AMAL-01',
        'title': 'تنبيه انتهاء الاشتراك',
        'body': 'ينتهي اشتراككم خلال 3 أيام',
      });
      expect(title, contains('📩 إرسال تنبيه مباشر للمنشأة (WS-AMAL-01)'));
    });

    test('تنسيق عنوان التجميد وفك التجميد', () {
      expect(
        formatAdminActionTitle({'op': 'toggle_freeze', 'workspace_id': 'WS-TEST', 'freeze': true}),
        contains('🛑 تجميد وقفل المنشأة: WS-TEST'),
      );
      expect(
        formatAdminActionTitle({'op': 'toggle_freeze', 'workspace_id': 'WS-TEST', 'freeze': false}),
        contains('🔓 فك تجميد المنشأة: WS-TEST'),
      );
    });

    test('تنسيق عنوان فك ارتباط الأجهزة وتمديد الترخيص', () {
      expect(
        formatAdminActionTitle({'op': 'unlink_device', 'workspace_id': 'WS-DEV-1'}),
        contains('📱 فك ارتباط الأجهزة للمنشأة: WS-DEV-1'),
      );
      expect(
        formatAdminActionTitle({'op': 'extend_subscription', 'workspace_id': 'WS-EXT-1', 'days': 60}),
        contains('⏳ تمديد ترخيص المنشأة (WS-EXT-1) لمدة 60 يوماً'),
      );
    });
  });

  group('AI-02 تنفيذ الأوامر الإدارية executeAiAdminCommand', () {
    test('إرسال إشعار عام يكتب في مساري broadcast_notifications و broadcast_alerts', () async {
      final writtenPaths = <String, dynamic>{};
      final client = MockClient((req) async {
        final path = req.url.path;
        if (req.method == 'PUT') {
          writtenPaths[path] = jsonDecode(req.body);
          return _json({'status': 'ok'});
        }
        return _json(null);
      });

      final rtdb = Rtdb.testInstance(
        baseUrl: 'https://test-broker.firebaseio.com',
        adminToken: 'TEST_ID_TOKEN',
        client: client,
      );

      final res = await rtdb.executeAiAdminCommand({
        'op': 'broadcast_notification',
        'title': 'تحديث هام',
        'body': 'يرجى تثبيت التحديث الجديد v3.98.98',
      });

      expect(res, contains('تم إرسال الإشعار العام لجميع أجهزة العملاء بنجاح'));
      expect(writtenPaths.keys.any((p) => p.contains('system/broadcast_notifications')), isTrue);
      expect(writtenPaths.keys.any((p) => p.contains('system/broadcast_alerts')), isTrue);
    });

    test('حفظ إشعار مجدول يكتب الوقت والعنوان في قواعد الجدولة', () async {
      final writtenPaths = <String, dynamic>{};
      final client = MockClient((req) async {
        final path = req.url.path;
        if (req.method == 'PUT') {
          writtenPaths[path] = jsonDecode(req.body);
          return _json({'status': 'ok'});
        }
        return _json(null);
      });

      final rtdb = Rtdb.testInstance(
        baseUrl: 'https://test-broker.firebaseio.com',
        adminToken: 'TEST_ID_TOKEN',
        client: client,
      );

      final res = await rtdb.executeAiAdminCommand({
        'op': 'schedule_notification',
        'title': 'إشعار المساء',
        'body': 'تأكد من إغلاق الصناديق',
        'hour': 22,
        'minute': 15,
      });

      expect(res, contains('تم حفظ وجدولة الإشعار اليومي في الساعة (22:15) بنجاح'));
      final rulePayload = writtenPaths.values.firstWhere((v) => v is Map && v['title'] == 'إشعار المساء') as Map;
      expect(rulePayload['hour'], 22);
      expect(rulePayload['minute'], 15);
      expect(rulePayload['enabled'], isTrue);
    });

    test('حذف إشعار مجدول يستدعي delete على مساري الجدولة', () async {
      final deletedPaths = <String>[];
      final client = MockClient((req) async {
        final path = req.url.path;
        if (req.method == 'DELETE') {
          deletedPaths.add(path);
          return _json(null);
        }
        return _json(null);
      });

      final rtdb = Rtdb.testInstance(
        baseUrl: 'https://test-broker.firebaseio.com',
        adminToken: 'TEST_ID_TOKEN',
        client: client,
      );

      final res = await rtdb.executeAiAdminCommand({
        'op': 'delete_scheduled_notification',
        'id': 'rule_night_close',
      });

      expect(res, contains('تم حذف الإشعار المجدول (rule_night_close) بنجاح'));
      expect(deletedPaths.any((p) => p.contains('broadcast_notifications/_scheduled_rules/rule_night_close')), isTrue);
      expect(deletedPaths.any((p) => p.contains('broadcast_alerts/_scheduled_rules/rule_night_close')), isTrue);
    });

    test('إرسال تنبيه مباشر يكتب في alerts المنشأة المحددة', () async {
      final writtenPaths = <String, dynamic>{};
      final client = MockClient((req) async {
        final path = req.url.path;
        if (req.method == 'PUT') {
          writtenPaths[path] = jsonDecode(req.body);
          return _json({'status': 'ok'});
        }
        return _json(null);
      });

      final rtdb = Rtdb.testInstance(
        baseUrl: 'https://test-broker.firebaseio.com',
        adminToken: 'TEST_ID_TOKEN',
        client: client,
      );

      final res = await rtdb.executeAiAdminCommand({
        'op': 'send_alert',
        'workspace_id': 'WS-STORE-99',
        'title': 'تنبيه خاص',
        'body': 'يرجى مراجعة إدارة النظام',
      });

      expect(res, contains('تم إرسال الإشعار المباشر للمنشأة (WS-STORE-99) بنجاح'));
      expect(writtenPaths.keys.any((p) => p.contains('workspaces/WS-STORE-99/alerts/')), isTrue);
    });
  });

  group('AI-03 بناء سياق الذكاء الحي buildLiveAdminAiContext', () {
    test('تضمين إحصائيات المشتركين والمنشآت وقواعد الإشعارات المجدولة في السياق', () async {
      final client = MockClient((req) async {
        final path = req.url.path;
        if (path.contains('system/broadcast_notifications/_scheduled_rules')) {
          return _json({
            'rule_1': {
              'id': 'rule_1',
              'title': 'إشعار الصباح',
              'body': 'صباح الخير والبركة',
              'hour': 8,
              'minute': 0,
              'enabled': true,
            }
          });
        }
        if (path.endsWith('workspaces.json')) {
          return _json({
            'WS-ACTIVE-1': true,
            'WS-FROZEN-2': true,
          });
        }
        if (path.contains('workspaces/WS-ACTIVE-1/subscription')) {
          return _json({
            'store_name': 'سوبرماركت البركة',
            'client_name': 'محمد علي',
            'phone': '777111222',
            'status': 'active',
            'is_frozen': false,
            'expires_at': DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch,
          });
        }
        if (path.contains('workspaces/WS-FROZEN-2/subscription')) {
          return _json({
            'store_name': 'مؤسسة النور',
            'client_name': 'خالد ناصر',
            'phone': '777333444',
            'status': 'active',
            'is_frozen': true,
            'expires_at': DateTime.now().add(const Duration(days: 5)).millisecondsSinceEpoch,
          });
        }
        if (path.contains('/roster')) {
          return _json({});
        }
        return _json(null);
      });

      final rtdb = Rtdb.testInstance(
        baseUrl: 'https://test-broker.firebaseio.com',
        adminToken: 'TEST_ID_TOKEN',
        client: client,
      );

      final ctx = await rtdb.buildLiveAdminAiContext(userQuery: 'ابحث عن سوبرماركت البركة');
      expect(ctx, contains('بنية النظام والصلاحيات التنفيذية الكاملة لمساعد الأدمن الذكي'));
      expect(ctx, contains('إحصائيات المشتركين والمنشآت الحالية'));
      expect(ctx, contains('الإشعارات التلقائية المجدولة حالياً'));
      expect(ctx, contains('إشعار الصباح'));
      expect(ctx, contains('سوبرماركت البركة'));
    });
  });
}
