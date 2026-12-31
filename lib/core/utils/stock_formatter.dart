import 'package:intl/intl.dart';

/// Pure formatting utilities for stock quantities and currency values in Arabic.
class StockFormatter {
  StockFormatter._();

  static final NumberFormat _currencyFormatter = NumberFormat('#,##0.00', 'en');
  static final NumberFormat _intFormatter = NumberFormat('#,##0', 'en');

  /// Converts [totalPieces] and [piecesPerCarton] into a clear Arabic string,
  /// e.g. "3 كرتونة و 4 قطع", "5 كرتونة", "7 قطع", or "0 قطعة".
  static String format(int totalPieces, int piecesPerCarton) {
    if (totalPieces == 0) {
      return '0 قطعة';
    }

    final isNegative = totalPieces < 0;
    final absPieces = totalPieces.abs();
    final safePack = piecesPerCarton < 1 ? 1 : piecesPerCarton;

    final String body;
    if (safePack == 1) {
      body = _formatPieces(absPieces);
    } else {
      final cartons = absPieces ~/ safePack;
      final remainingPieces = absPieces % safePack;

      if (cartons > 0 && remainingPieces > 0) {
        body = '${_formatCartons(cartons)} و ${_formatPieces(remainingPieces)}';
      } else if (cartons > 0) {
        body = _formatCartons(cartons);
      } else {
        body = _formatPieces(remainingPieces);
      }
    }

    return isNegative ? '-$body' : body;
  }

  static String _formatCartons(int count) {
    if (count == 1) return 'كرتونة واحدة';
    if (count == 2) return 'كرتونتان';
    return '${_intFormatter.format(count)} كرتونة';
  }

  static String _formatPieces(int count) {
    if (count == 1) return 'قطعة واحدة';
    if (count == 2) return 'قطعتان';
    if (count >= 3 && count <= 10) {
      return '${_intFormatter.format(count)} قطع';
    }
    return '${_intFormatter.format(count)} قطعة';
  }

  /// Formats monetary values cleanly with tabular numbers and currency suffix.
  static String formatCurrency(double amount, {String currency = 'ج.م'}) {
    return '${_currencyFormatter.format(amount)} $currency';
  }

  /// Formats integer counts cleanly.
  static String formatCount(int count) {
    return _intFormatter.format(count);
  }
}
