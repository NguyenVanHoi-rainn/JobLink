import 'package:flutter_test/flutter_test.dart';
import 'package:joblink_mobile/features/worker/worker_assistant_query.dart';

void main() {
  group('WorkerAssistantQuery.parse', () {
    test('keeps a job keyword and extracts a Vietnamese location', () {
      final query = WorkerAssistantQuery.parse(
        'Tìm việc làm phục vụ ở Đà Nẵng giúp tôi',
      );

      expect(query?.keyword, 'việc làm phục vụ');
      expect(query?.location, 'Đà Nẵng');
    });

    test('accepts a common job topic without a location', () {
      final query = WorkerAssistantQuery.parse('Việc làm theo ca');

      expect(query?.keyword, 'Việc làm theo ca');
      expect(query?.location, isNull);
    });

    test('keeps periods in abbreviated city names', () {
      final query = WorkerAssistantQuery.parse(
        'Việc làm phục vụ ở TP. Hồ Chí Minh',
      );

      expect(query?.keyword, 'Việc làm phục vụ');
      expect(query?.location, 'TP. Hồ Chí Minh');
    });

    test('rejects unrelated questions', () {
      expect(WorkerAssistantQuery.parse('Thời tiết hôm nay thế nào?'), isNull);
      expect(WorkerAssistantQuery.parse('Tìm công thức nấu ăn'), isNull);
    });
  });
}
