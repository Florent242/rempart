import 'package:blocade/engine/models.dart';
import 'package:blocade/widgets/board_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('BoardPreview dessine tous les modes, tailles et cartes', (
    tester,
  ) async {
    final cases = <(GameMode, int, String?)>[
      (GameMode.classic, 2, null),
      (GameMode.classic, 5, null),
      (GameMode.bullseye, 2, null),
      (GameMode.bullseye, 3, null),
      (GameMode.bullseye, 4, null),
      (GameMode.bullseye, 5, null),
      (GameMode.bullseye, 6, null),
      (GameMode.beacon, 2, null),
      (GameMode.beacon, 6, null),
      (GameMode.arena, 2, null),
      (GameMode.arena, 4, null),
      (GameMode.arena, 6, null),
      (GameMode.run, 2, 'bouteille'),
      (GameMode.run, 4, 'escargot'),
      (GameMode.run, 6, 'poisson'),
    ];
    for (final (mode, count, shape) in cases) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: BoardPreview(
                mode: mode,
                playerCount: count,
                runShape: shape,
                width: 180,
                height: 180,
                showPawnNumbers: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$mode $count $shape');
    }
  });

  testWidgets('BoardPreview miniature dans une carte ne déborde pas', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: BoardPreview(
              mode: GameMode.classic,
              width: 86,
              height: 86,
              badgeIcon: Icons.flag_rounded,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(BoardPreview), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });
}
