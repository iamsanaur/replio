import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/cart_model.dart';

final retailerCartProvider =
    NotifierProvider<RetailerCartNotifier, List<CartLine>>(RetailerCartNotifier.new);

class RetailerCartNotifier extends Notifier<List<CartLine>> {
  @override
  List<CartLine> build() => [];

  int get totalItemCount =>
      state.fold<int>(0, (sum, line) => sum + line.quantity);

  void addOrMerge(CartLine line) {
    final idx = state.indexWhere((l) => l.mergeKey == line.mergeKey);
    if (idx < 0) {
      state = [...state, line];
      return;
    }
    final copy = [...state];
    final existing = copy[idx];
    copy[idx] = existing.copyWith(quantity: existing.quantity + line.quantity);
    state = copy;
  }

  void setQuantity(String mergeKey, int quantity) {
    if (quantity < 1) {
      remove(mergeKey);
      return;
    }
    final idx = state.indexWhere((l) => l.mergeKey == mergeKey);
    if (idx < 0) return;
    final copy = [...state];
    copy[idx] = copy[idx].copyWith(quantity: quantity);
    state = copy;
  }

  void remove(String mergeKey) {
    state = state.where((l) => l.mergeKey != mergeKey).toList();
  }

  void clear() {
    state = [];
  }

  /// After partial checkout: drop lines for distributors whose orders were created.
  void removeDistributors(Set<String> distributorIds) {
    state = state.where((l) => !distributorIds.contains(l.distributorId)).toList();
  }
}
