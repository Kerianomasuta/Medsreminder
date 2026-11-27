import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meds_reminder/services/billing_api.dart';
import 'package:meds_reminder/widgets/caregiver_vip_section.dart';

http.Response _jsonResponse(dynamic data, [int status = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(data)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  group('CaregiverVipSection & Payment Lifecycle Tests', () {
    testWidgets('renders standard CaregiverVipSection and opens upgrade modal', (tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/v1/users/profile') {
          return _jsonResponse({'isPremium': false, 'premiumExpiresAt': null});
        }
        if (request.url.path == '/api/v1/billing/config') {
          return _jsonResponse({'is_payment_enabled': true});
        }
        if (request.url.path == '/api/v1/billing/plans') {
          return _jsonResponse({
            'plans': [
              {'plan': 'MONTH', 'amount': 49000, 'label': '1 tháng'},
              {'plan': 'YEAR', 'amount': 470400, 'label': '1 năm'},
            ],
          });
        }
        return http.Response('Not found', 404);
      });

      final billingApi = BillingApi(client: mockClient);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CaregiverVipSection(billingApi: billingApi),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Xem gói cước'), findsOneWidget);

      // Tap to open modal
      await tester.tap(find.text('Xem gói cước'));
      await tester.pumpAndSettle();

      expect(find.text('Chọn gói dịch vụ'), findsOneWidget);
      expect(find.text('1 tháng'), findsOneWidget);
      expect(find.text('1 năm'), findsOneWidget);
      expect(find.text('Gửi thông điệp & ghi âm mỗi ngày'), findsOneWidget);
      expect(find.text('Chuông báo thức theo sở thích'), findsOneWidget);
      expect(find.text('Tạo link thanh toán PayOS'), findsOneWidget);
    });

    testWidgets('creating payment link shows order code, countdown timer, and locks duplicate button', (tester) async {
      var isPremiumStatus = false;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/v1/users/profile') {
          return _jsonResponse({'isPremium': isPremiumStatus, 'premiumExpiresAt': null});
        }
        if (request.url.path == '/api/v1/billing/config') {
          return _jsonResponse({'is_payment_enabled': true});
        }
        if (request.url.path == '/api/v1/billing/plans') {
          return _jsonResponse({
            'plans': [
              {'plan': 'MONTH', 'amount': 49000, 'label': '1 tháng'},
            ],
          });
        }
        if (request.url.path == '/api/v1/billing/create-payment-link') {
          return _jsonResponse({
            'checkoutUrl': 'https://pay.payos.vn/web/test1234',
            'orderCode': 123456,
          });
        }
        return http.Response('Not found', 404);
      });

      final billingApi = BillingApi(client: mockClient);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CaregiverVipSection(billingApi: billingApi),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem gói cước'));
      await tester.pumpAndSettle();

      // Tap create payment link
      await tester.ensureVisible(find.text('Tạo link thanh toán PayOS'));
      await tester.tap(find.text('Tạo link thanh toán PayOS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Should display order code and pending badge
      expect(find.text('Đơn hàng #123456'), findsOneWidget);
      expect(find.text('Chờ thanh toán'), findsOneWidget);
      expect(find.textContaining('Hết hạn sau:'), findsOneWidget);
      expect(find.text('Mở lại trang thanh toán PayOS'), findsOneWidget);

      // Primary "Tạo link thanh toán PayOS" button is now hidden to prevent accidental duplicate orders
      expect(find.widgetWithText(FilledButton, 'Tạo link thanh toán PayOS'), findsNothing);
    });

    testWidgets('prompt confirmation when switching plan while an order is active', (tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/v1/users/profile') {
          return _jsonResponse({'isPremium': false, 'premiumExpiresAt': null});
        }
        if (request.url.path == '/api/v1/billing/config') {
          return _jsonResponse({'is_payment_enabled': true});
        }
        if (request.url.path == '/api/v1/billing/plans') {
          return _jsonResponse({
            'plans': [
              {'plan': 'MONTH', 'amount': 49000, 'label': '1 tháng'},
              {'plan': 'YEAR', 'amount': 470400, 'label': '1 năm'},
            ],
          });
        }
        if (request.url.path == '/api/v1/billing/create-payment-link') {
          return _jsonResponse({
            'checkoutUrl': 'https://pay.payos.vn/web/test1234',
            'orderCode': 777888,
          });
        }
        return http.Response('Not found', 404);
      });

      final billingApi = BillingApi(client: mockClient);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CaregiverVipSection(billingApi: billingApi),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem gói cước'));
      await tester.pumpAndSettle();

      // Create order for MONTH
      await tester.ensureVisible(find.text('Tạo link thanh toán PayOS'));
      await tester.tap(find.text('Tạo link thanh toán PayOS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Đơn hàng #777888'), findsOneWidget);

      // Tap plan YEAR while order is pending
      await tester.ensureVisible(find.text('1 năm'));
      await tester.tap(find.text('1 năm'));
      await tester.pumpAndSettle();

      // Dialog should appear
      expect(find.text('Đổi gói dịch vụ?'), findsOneWidget);
      expect(find.textContaining('777888 đang chờ thanh toán sẽ bị hủy'), findsOneWidget);

      // Confirm cancel and switch
      await tester.tap(find.text('Đồng ý đổi'));
      await tester.pumpAndSettle();

      // Old order should be cleared, and button to create payment link is available again
      expect(find.text('Đơn hàng #777888'), findsNothing);
      expect(find.text('Tạo link thanh toán PayOS'), findsOneWidget);
    });

    testWidgets('polling auto-detects isPremium: true and automatically closes modal', (tester) async {
      var isVip = false;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/v1/users/profile') {
          return _jsonResponse({
            'isPremium': isVip,
            'premiumExpiresAt': isVip ? '2026-12-31T00:00:00.000Z' : null,
          });
        }
        if (request.url.path == '/api/v1/billing/config') {
          return _jsonResponse({'is_payment_enabled': true});
        }
        if (request.url.path == '/api/v1/billing/plans') {
          return _jsonResponse({
            'plans': [
              {'plan': 'MONTH', 'amount': 49000, 'label': '1 tháng'},
            ],
          });
        }
        if (request.url.path == '/api/v1/billing/create-payment-link') {
          return _jsonResponse({
            'checkoutUrl': 'https://pay.payos.vn/web/test1234',
            'orderCode': 555666,
          });
        }
        return http.Response('Not found', 404);
      });

      final billingApi = BillingApi(client: mockClient);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CaregiverVipSection(billingApi: billingApi),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem gói cước'));
      await tester.pumpAndSettle();

      // Create order
      await tester.ensureVisible(find.text('Tạo link thanh toán PayOS'));
      await tester.tap(find.text('Tạo link thanh toán PayOS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Đơn hàng #555666'), findsOneWidget);

      // Now simulate payment webhook arrival on backend: isVip becomes true
      isVip = true;

      // Advance clock by 5 seconds to trigger polling interval
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Modal should be closed automatically!
      expect(find.text('Chọn gói dịch vụ'), findsNothing);
      expect(find.text('Thành viên VIP'), findsOneWidget);
    });
  });
}
