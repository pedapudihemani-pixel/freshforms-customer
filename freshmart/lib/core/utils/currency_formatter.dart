import '../constants/app_constants.dart';

class CurrencyFormatter {
  static String format(double amount) {
    if (amount == amount.roundToDouble()) {
      return '${AppConstants.currencySymbol}${amount.toInt()}';
    }
    return '${AppConstants.currencySymbol}${amount.toStringAsFixed(2)}';
  }
}
