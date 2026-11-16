class WorkerAssistantQuery {
  const WorkerAssistantQuery({required this.keyword, this.location});

  final String keyword;
  final String? location;

  static WorkerAssistantQuery? parse(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty || !_isJobRelated(trimmed)) return null;

    final locationMatch = RegExp(
      r'(?:^|\s)(?:ở|tại|quanh)\s+([^,!?\n]+)',
      caseSensitive: false,
    ).firstMatch(trimmed);
    final location = locationMatch
        ?.group(1)
        ?.replaceFirst(
          RegExp(
            r'\s+(?:giúp tôi|giúp mình|nhé|nha|với|được không)$',
            caseSensitive: false,
          ),
          '',
        )
        .trim()
        .replaceFirst(RegExp(r'\.$'), '');

    var keyword = trimmed;
    if (locationMatch != null) {
      keyword = keyword.replaceRange(locationMatch.start, trimmed.length, '');
    }
    keyword = keyword
        .replaceFirst(
          RegExp(
            r'^(?:(?:cho tôi hỏi|cho mình hỏi|mình muốn|tôi muốn|giúp tôi|giúp mình|hãy|tìm)\s+)+',
            caseSensitive: false,
          ),
          '',
        )
        .replaceFirst(
          RegExp(
            r'\s+(?:giúp tôi|giúp mình|nhé|nha|với|được không)$',
            caseSensitive: false,
          ),
          '',
        )
        .trim();

    return WorkerAssistantQuery(
      keyword: keyword.isEmpty ? trimmed : keyword,
      location: location?.isEmpty == true ? null : location,
    );
  }

  static bool _isJobRelated(String value) {
    final normalized = _foldVietnamese(value);
    return RegExp(
      r'\b(viec|viec lam|cong viec|tuyen dung|tuyen|luong|ca lam|ung tuyen|part.?time|full.?time|internship|job|phuc vu|ban hang|thu ngan|barista|pha che|giao hang|shipper|nhan vien|kho|bao ve|gia su|thuc tap|ke toan|le tan|dau bep|tap vu)\b',
    ).hasMatch(normalized);
  }

  static String _foldVietnamese(String value) {
    var result = value.toLowerCase().replaceAll('đ', 'd');
    const groups = <String, String>{
      'a': 'áàảãạăắằẳẵặâấầẩẫậ',
      'e': 'éèẻẽẹêếềểễệ',
      'i': 'íìỉĩị',
      'o': 'óòỏõọôốồổỗộơớờởỡợ',
      'u': 'úùủũụưứừửữự',
      'y': 'ýỳỷỹỵ',
    };
    for (final entry in groups.entries) {
      result = result.replaceAll(RegExp('[${entry.value}]'), entry.key);
    }
    return result;
  }
}
