import 'package:flutter_test/flutter_test.dart';
import 'package:fcodegram_gui/models.dart';

void main() {
  test('Fcodegram catalog has Kurganium ports and no old hidden gifts', () {
    final ids = catalog.expand((s) => s.patches).map((p) => p.id).toSet();
    expect(ids.contains('profmask'), isTrue);
    expect(ids.contains('gslug'), isTrue);
    expect(ids.contains('ghidden'), isFalse);
  });
}
