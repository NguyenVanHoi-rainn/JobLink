import 'package:flutter_test/flutter_test.dart';
import 'package:joblink_mobile/features/employer/job_draft_helper.dart';

void main() {
  group('JobDraftHelper', () {
    test('composes stable editable text from entered job data', () {
      const inputs = {
        'title': 'Nhân viên bán hàng',
        'category': 'Bán lẻ',
        'location': 'Quận 1',
        'salary': '30000',
        'salaryType': 'HOURLY',
        'shiftType': 'MORNING',
        'startTime': '08:00',
        'endTime': '12:00',
        'workDays': ['T2', 'T4'],
        'skills': ['Giao tiếp', 'Thu ngân'],
      };

      final first = JobDraftHelper.compose(
        title: inputs['title']! as String,
        category: inputs['category']! as String,
        location: inputs['location']! as String,
        salary: inputs['salary']! as String,
        salaryType: inputs['salaryType']! as String,
        shiftType: inputs['shiftType']! as String,
        startTime: inputs['startTime']! as String,
        endTime: inputs['endTime']! as String,
        workDays: inputs['workDays']! as List<String>,
        skills: inputs['skills']! as List<String>,
      );
      final second = JobDraftHelper.compose(
        title: 'Nhân viên bán hàng',
        category: 'Bán lẻ',
        location: 'Quận 1',
        salary: '30000',
        salaryType: 'HOURLY',
        shiftType: 'MORNING',
        startTime: '08:00',
        endTime: '12:00',
        workDays: const ['T2', 'T4'],
        skills: const ['Giao tiếp', 'Thu ngân'],
      );

      expect(first.description, second.description);
      expect(first.requirements, second.requirements);
      expect(first.description, contains('Vị trí: Nhân viên bán hàng'));
      expect(first.description, contains('Mức lương: 30000 VNĐ/giờ'));
      expect(
        first.requirements,
        contains('Kỹ năng liên quan: Giao tiếp, Thu ngân'),
      );
      expect(first.description, contains('Vui lòng bổ sung'));
      expect(first.requirements, contains('Vui lòng bổ sung'));
    });

    test('does not invent values for fields that were not entered', () {
      final suggestion = JobDraftHelper.compose(
        title: '',
        category: '',
        location: '',
        salary: '',
        salaryType: 'HOURLY',
        shiftType: 'FLEXIBLE',
        startTime: '',
        endTime: '',
        workDays: const [],
        skills: const [],
      );

      expect(suggestion.description, isNot(contains('Vị trí:')));
      expect(suggestion.description, isNot(contains('Địa điểm:')));
      expect(suggestion.description, isNot(contains('VNĐ/giờ')));
      expect(suggestion.requirements, contains('Vui lòng bổ sung yêu cầu'));
    });
  });
}
