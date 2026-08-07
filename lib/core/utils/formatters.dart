// Offers convenient text formatters for currency and timings.
import 'package:intl/intl.dart';

final _currencyFormat = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

String formatCurrency(double value) => _currencyFormat.format(value);

String formatEta(int minutes) {
  if (minutes <= 0) {
    return 'Arriving now';
  }
  return '$minutes mins';
}

String formatDateTime(DateTime value) {
  return DateFormat('MMM d, h:mm a').format(value);
}
