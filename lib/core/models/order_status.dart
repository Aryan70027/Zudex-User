// Shared order status enum and mapping for all ZUDEX apps

enum OrderStatus {
  created,
  accepted,
  preparing,
  riderAssigned,
  onTheWay,
  delivered,
  cancelled,
}

extension OrderStatusX on OrderStatus {
  String get firestoreValue {
    switch (this) {
      case OrderStatus.created:
        return 'placed';
      case OrderStatus.accepted:
        return 'vendor_accepted';
      case OrderStatus.preparing:
        return 'preparing';
      case OrderStatus.riderAssigned:
        return 'rider_assigned';
      case OrderStatus.onTheWay:
        return 'picked_up';
      case OrderStatus.delivered:
        return 'delivered';
      case OrderStatus.cancelled:
        return 'cancelled';
    }
  }

  static OrderStatus fromFirestore(String? value) {
    switch ((value ?? '').trim().toLowerCase()) {
      case 'placed':
        return OrderStatus.created;
      case 'vendor_accepted':
        return OrderStatus.accepted;
      case 'preparing':
        return OrderStatus.preparing;
      case 'ready_for_pickup':
        return OrderStatus.preparing;
      case 'rider_assigned':
        return OrderStatus.riderAssigned;
      case 'picked_up':
      case 'on_the_way':
        return OrderStatus.onTheWay;
      case 'delivered':
        return OrderStatus.delivered;
      case 'cancelled':
        return OrderStatus.cancelled;
      default:
        return OrderStatus.created;
    }
  }
}
