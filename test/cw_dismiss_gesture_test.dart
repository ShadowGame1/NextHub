import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexthub_core/nexthub_core.dart';

void main() {
  testWidgets('the X as a sibling overlay never leaks taps to the card', (
    tester,
  ) async {
    var cardTaps = 0;
    var xTaps = 0;

    // The real pattern: the card's BouncyButton and the dismiss circle are
    // siblings in a Stack — the circle sits on top of the artwork's corner
    // with no gesture ancestor above it but the Stack itself.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              height: 120,
              child: Stack(
                children: [
                  BouncyButton(
                    onTap: () => cardTaps++,
                    child: const SizedBox.expand(
                      child: ColoredBox(color: Colors.black12),
                    ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: BouncyButton(
                      onTap: () => xTaps++,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black54,
                        ),
                        child: const Icon(Icons.close_rounded, size: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    expect(xTaps, 1);
    expect(cardTaps, 0);
  });

  testWidgets('tapping outside the X still resumes from the card', (
    tester,
  ) async {
    var cardTaps = 0;
    var xTaps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              height: 120,
              child: Stack(
                children: [
                  BouncyButton(
                    onTap: () => cardTaps++,
                    child: const SizedBox.expand(
                      child: ColoredBox(color: Colors.black12),
                    ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: BouncyButton(
                      onTap: () => xTaps++,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black54,
                        ),
                        child: const Icon(Icons.close_rounded, size: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    // The artwork's lower-left, far from the X (global coordinates).
    final origin = tester.getTopLeft(find.byType(BouncyButton).first);
    await tester.tapAt(origin + const Offset(40, 90));
    await tester.pumpAndSettle();

    expect(cardTaps, 1);
    expect(xTaps, 0);
  });
}
