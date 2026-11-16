import 'package:flutter_test/flutter_test.dart';
import 'package:joblink_mobile/models/job.dart';

void main() {
  test('reads requirements from the job API response', () {
    final job = Job.fromJson({
      'id': 'job-1',
      'title': 'Cashier',
      'requirements': 'Customer service experience',
    });

    expect(job.requirements, 'Customer service experience');
  });

  test('keeps older job responses compatible without requirements', () {
    final job = Job.fromJson({'id': 'job-1', 'title': 'Cashier'});

    expect(job.requirements, isNull);
  });
}
