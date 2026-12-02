const shannonsPerCkb = 100000000;

/// Fiat divided by the price, in shannons, rounded half away from zero.
/// This is the same rounding the daemon uses for the trade size.
BigInt? fiatToShannons(String fiatAmount, String pricePerCkb) {
  final fiat = _decimal(fiatAmount);
  final price = _decimal(pricePerCkb);
  if (fiat == null || price == null) return null;
  if (fiat.digits <= BigInt.zero || price.digits <= BigInt.zero) return null;
  final numerator =
      fiat.digits * _pow10(price.scale) * BigInt.from(shannonsPerCkb);
  final denominator = price.digits * _pow10(fiat.scale);
  if (denominator == BigInt.zero) return null;
  return (numerator + denominator ~/ BigInt.two) ~/ denominator;
}

/// The buyer's invoice is the trade minus half the desk fee.
/// An odd shannon stays on the seller.
({BigInt invoice, BigInt buyer, BigInt seller}) splitDeskFee(
  BigInt principal,
  int percent,
) {
  if (principal <= BigInt.zero || percent <= 0) {
    return (invoice: principal, buyer: BigInt.zero, seller: BigInt.zero);
  }
  final total =
      (principal * BigInt.from(percent) + BigInt.from(99)) ~/ BigInt.from(100);
  final buyer = total ~/ BigInt.two;
  final seller = total - buyer;
  final invoice = principal - buyer;
  return (invoice: invoice, buyer: buyer, seller: seller);
}

class _Decimal {
  const _Decimal(this.digits, this.scale);

  final BigInt digits;
  final int scale;
}

_Decimal? _decimal(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final parts = text.split('.');
  if (parts.length > 2) return null;
  final whole = parts.first.isEmpty ? '0' : parts.first;
  final fraction = parts.length == 2 ? parts[1] : '';
  if (!RegExp(r'^\d+$').hasMatch(whole)) return null;
  if (fraction.isNotEmpty && !RegExp(r'^\d+$').hasMatch(fraction)) return null;
  return _Decimal(BigInt.parse('$whole$fraction'), fraction.length);
}

BigInt _pow10(int scale) {
  var value = BigInt.one;
  for (var i = 0; i < scale; i++) {
    value *= BigInt.from(10);
  }
  return value;
}

String? aboutCkb(String fiatAmount, String pricePerCkb) {
  final fiat = double.tryParse(fiatAmount.trim());
  final price = double.tryParse(pricePerCkb.trim());
  if (fiat == null || price == null || fiat <= 0 || price <= 0) return null;
  final ckb = fiat / price;
  if (ckb >= 100) return ckb.toStringAsFixed(0);
  if (ckb >= 1) return ckb.toStringAsFixed(2);
  return ckb.toStringAsFixed(4);
}

String shannonsToCkb(String shannons) {
  final value = BigInt.tryParse(shannons.trim());
  if (value == null || value.isNegative) return shannons;
  final unit = BigInt.from(shannonsPerCkb);
  final whole = value ~/ unit;
  final fraction = (value % unit).toString().padLeft(8, '0');
  final trimmed = fraction.replaceFirst(RegExp(r'0+$'), '');
  if (trimmed.isEmpty) return whole.toString();
  return '$whole.$trimmed';
}
