import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/widgets/street_board.dart';

void main() {
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );
  for (final size in [const Size(320, 48), const Size(600, 98)]) {
    testWidgets('Storefront hit targets and closed hours at $size', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox.fromSize(
              size: size,
              child: StreetBoardDock(
                destinations: [
                  StreetDestination(
                    name: '手机店',
                    image: png,
                    open: true,
                    onTap: () => taps++,
                  ),
                  StreetDestination(name: '超市', image: png, open: false),
                  StreetDestination(
                    name: '百元店',
                    image: png,
                    open: true,
                    onTap: () => taps++,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('超市 · 休息中'));
      expect(taps, 0);
      await tester.tap(find.text('手机店'));
      expect(taps, 1);
    });
  }
}
