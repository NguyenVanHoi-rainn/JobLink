class JobDraftSuggestion {
  const JobDraftSuggestion({
    required this.description,
    required this.requirements,
  });

  final String description;
  final String requirements;
}

class JobDraftHelper {
  const JobDraftHelper._();

  static JobDraftSuggestion compose({
    required String title,
    required String category,
    required String location,
    required String salary,
    required String salaryType,
    required String shiftType,
    required String startTime,
    required String endTime,
    required List<String> workDays,
    required List<String> skills,
  }) {
    final descriptionLines = <String>[];
    _addLine(descriptionLines, 'Vị trí', title);
    _addLine(descriptionLines, 'Ngành nghề', category);
    _addLine(descriptionLines, 'Địa điểm', location);
    final cleanSalary = salary.trim();
    if (cleanSalary.isNotEmpty) {
      _addLine(
        descriptionLines,
        'Mức lương',
        [
          cleanSalary,
          _salaryTypeText(salaryType),
        ].where((part) => part.isNotEmpty).join(' '),
      );
    }

    final schedule = [
      _shiftTypeText(shiftType),
      if (startTime.trim().isNotEmpty || endTime.trim().isNotEmpty)
        '${startTime.trim()} - ${endTime.trim()}',
    ].where((part) => part.isNotEmpty).join(' • ');
    _addLine(descriptionLines, 'Thời gian', schedule);

    if (workDays.isNotEmpty) {
      _addLine(descriptionLines, 'Ngày làm việc', workDays.join(', '));
    }

    descriptionLines.addAll([
      '',
      'Nội dung công việc:',
      'Vui lòng bổ sung các nhiệm vụ và trách nhiệm chính của vị trí.',
    ]);

    final cleanSkills = skills
        .map((skill) => skill.trim())
        .where((skill) => skill.isNotEmpty)
        .toList();
    final requirements = StringBuffer();
    if (cleanSkills.isNotEmpty) {
      requirements.writeln('Kỹ năng liên quan: ${cleanSkills.join(', ')}');
      requirements.writeln();
    }
    requirements.write(
      'Vui lòng bổ sung yêu cầu về kinh nghiệm, bằng cấp/chứng chỉ '
      'hoặc tiêu chí phù hợp khác cho vị trí.',
    );

    return JobDraftSuggestion(
      description: descriptionLines.join('\n'),
      requirements: requirements.toString(),
    );
  }

  static void _addLine(List<String> lines, String label, String value) {
    final cleanValue = value.trim();
    if (cleanValue.isNotEmpty) {
      lines.add('$label: $cleanValue');
    }
  }

  static String _salaryTypeText(String value) {
    switch (value) {
      case 'HOURLY':
        return 'VNĐ/giờ';
      case 'DAILY':
        return 'VNĐ/ngày';
      case 'SHIFT':
        return 'VNĐ/ca';
      case 'MONTHLY':
        return 'VNĐ/tháng';
      case 'FIXED':
        return 'VNĐ/trọn việc';
      default:
        return '';
    }
  }

  static String _shiftTypeText(String value) {
    switch (value) {
      case 'MORNING':
        return 'Ca sáng';
      case 'AFTERNOON':
        return 'Ca chiều';
      case 'EVENING':
        return 'Ca tối';
      case 'NIGHT':
        return 'Ca đêm';
      case 'FLEXIBLE':
        return 'Linh hoạt';
      default:
        return '';
    }
  }
}
