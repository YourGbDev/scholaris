import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';

void main() {
  test('disbursement rows map to record_disbursement params without '
      'client-supplied actor fields', () {
    final params = disbursementRpcParams({
      'application_id': 'app-1',
      'scholarship_id': 'sch-1',
      'recipient_id': 'stu-1',
      'amount': 5000.0,
      'status': 'released',
      'payment_method': 'Direct Bank Remittance',
      'reference_number': 'REF-9',
      'released_by': 'someone-else',
      'released_at': '2026-01-01T00:00:00Z',
      'notes': null,
    });
    expect(params, {
      'p_application_id': 'app-1',
      'p_scholarship_id': 'sch-1',
      'p_recipient_id': 'stu-1',
      'p_amount': 5000.0,
      'p_status': 'released',
      'p_payment_method': 'Direct Bank Remittance',
      'p_reference_number': 'REF-9',
      'p_notes': null,
    });
  });

  test('missing status defaults to pending', () {
    expect(disbursementRpcParams({'application_id': 'a'})['p_status'], 'pending');
  });
}
