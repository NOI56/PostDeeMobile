import 'package:postdee_mobile/features/billing/addon_pending_store.dart';

/// An [AddonPendingStore] that keeps the record in memory, for tests.
///
/// It refuses a save that would replace another intent or change a saved
/// grant or receipt, the same check `SharedPreferencesAddonPendingStore`
/// makes; `addon_pending_store_test.dart` runs both stores through the same
/// conflict cases so the two stay alike.
class InMemoryAddonPendingStore implements AddonPendingStore {
  InMemoryAddonPendingStore({AddonPendingRecord? initialRecord})
      : _record = initialRecord;
  AddonPendingRecord? _record;

  @override
  Future<AddonPendingRecord?> load() async => _record;

  @override
  Future<void> save(AddonPendingRecord record) async {
    final current = _record;
    if (current != null &&
        (current.intentId != record.intentId ||
            current.productId != record.productId ||
            current.version != record.version ||
            current.expectedPostUnits != record.expectedPostUnits ||
            current.expectedAiCaptions != record.expectedAiCaptions ||
            (current.transactionId != null &&
                (current.transactionId != record.transactionId ||
                    current.transactionIdKind != record.transactionIdKind)))) {
      throw const AddonPendingConflictException();
    }
    _record = record;
  }

  @override
  Future<void> clear({required String intentId}) async {
    if (_record?.intentId == intentId) _record = null;
  }
}
