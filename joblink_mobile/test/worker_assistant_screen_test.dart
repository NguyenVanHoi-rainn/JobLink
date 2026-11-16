import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joblink_mobile/features/worker/worker_assistant_screen.dart';

void main() {
  testWidgets('refuses unrelated questions without staying in loading state', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: WorkerAssistantScreen(guestMode: true)),
    );

    await tester.enterText(
      find.byType(TextField),
      'Thời tiết hôm nay thế nào?',
    );
    await tester.tap(find.byTooltip('Gửi câu hỏi'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Chớp chỉ hỗ trợ tìm việc từ dữ liệu trên JobLink'),
      findsOneWidget,
    );
    expect(find.text('Chớp đang tìm việc phù hợp…'), findsNothing);
  });
}
