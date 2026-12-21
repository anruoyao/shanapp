import 'package:book/common/common.dart';
import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_payment.dart';

class PendingRecharges {
  PendingRecharges(int accountId)
    : _key = '${PrefsKeys.platformRechargeOrders}_$accountId';

  final String _key;
  static final _writes = <String, Future<void>>{};

  List<PlatformRechargeOrder> load() {
    final orders = <PlatformRechargeOrder>[];
    for (final json in SpUtil.getObjectList(_key) ?? const []) {
      final order = PlatformRechargeOrder.tryParse(json);
      if (order != null) orders.add(order);
    }
    return orders;
  }

  Future<void> add(PlatformRechargeOrder order) => _update(
    (orders) => [...orders.where((item) => item.number != order.number), order],
  );

  Future<void> remove(String number) => _update(
    (orders) => orders.where((item) => item.number != number).toList(),
  );

  Future<void> _update(
    List<PlatformRechargeOrder> Function(List<PlatformRechargeOrder>) change,
  ) {
    // Merge with the latest orders for this account, not a widget snapshot.
    final before = _writes[_key] ?? Future<void>.value();
    final write = before.then((_) => _save(change(load())));
    final tail = write.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _writes[_key] = tail;
    tail.then((_) {
      if (identical(_writes[_key], tail)) _writes.remove(_key);
    });
    return write;
  }

  Future<void> _save(List<PlatformRechargeOrder> orders) async {
    final saved = orders.isEmpty
        ? await SpUtil.remove(_key)
        : await SpUtil.putObjectList(_key, [
            for (final order in orders) order.toJson(),
          ]);
    if (!saved) throw StateError('无法保存充值订单');
  }
}
