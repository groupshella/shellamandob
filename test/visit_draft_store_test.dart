import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sixam_mart/features/employee/visits/controllers/visit_draft_store.dart';

void main() {
  test('draft round-trips per visit and is cleared', () async {
    SharedPreferences.setMockInitialValues({});
    await VisitDraftStore.save('481', {'manager_name': 'أبو فهد', 'cr_number': '1010123456', 'cr_refused': false});
    final d = await VisitDraftStore.load('481');
    expect(d?['manager_name'], 'أبو فهد');
    expect(d?['cr_number'], '1010123456');
    expect(await VisitDraftStore.load('482'), isNull);
    await VisitDraftStore.clear('481');
    expect(await VisitDraftStore.load('481'), isNull);
  });

  test('expired or corrupt drafts are ignored', () {
    final old = VisitDraftStore.encode({'a': 'b'}, savedAt: DateTime(2026, 11, 1));
    expect(VisitDraftStore.decode(old, now: DateTime(2026, 12, 2)), isNull);
    expect(VisitDraftStore.decode('not json'), isNull);
    final fresh = VisitDraftStore.encode({'a': 'b'});
    expect(VisitDraftStore.decode(fresh)?['a'], 'b');
  });
}
