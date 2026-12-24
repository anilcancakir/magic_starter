import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic_starter/src/ui/components/page_header/fit_longest_word.dart';

/// What a parent asks of [FitLongestWord] before or beside its layout has to
/// be the size it then draws, or a row or a scroll view places it wrongly.
///
/// The test font draws every glyph as a square of the font size, on a baseline
/// at three quarters of it: the nine letters are 360 wide at 40.
void main() {
  const double width = 100;
  const double scale = width / 360;
  const BoxConstraints narrow = BoxConstraints(maxWidth: width);

  const Widget title = FitLongestWord(
    child: Text('Workspace', style: TextStyle(fontSize: 40)),
  );

  Future<RenderBox> pumpTitle(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(alignment: Alignment.topLeft, child: child),
      ),
    );

    return tester.renderObject<RenderBox>(find.byType(FitLongestWord));
  }

  testWidgets('answers the size it draws to a parent that asks first', (
    tester,
  ) async {
    final RenderBox box = await pumpTitle(
      tester,
      const SizedBox(width: width, child: title),
    );

    expect(box.size.width, closeTo(width, 0.1));
    expect(box.size.height, closeTo(40 * scale, 0.1));
    expect(box.getMinIntrinsicHeight(width), closeTo(box.size.height, 0.1));
    expect(box.getMaxIntrinsicHeight(width), closeTo(box.size.height, 0.1));

    final Size dry = box.getDryLayout(narrow);
    expect(dry.width, closeTo(width, 0.1));
    expect(dry.height, closeTo(box.size.height, 0.1));
  });

  testWidgets('sits on the baseline of the text beside it', (tester) async {
    final RenderBox box = await pumpTitle(
      tester,
      const Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          SizedBox(width: width, child: title),
          Text('x', style: TextStyle(fontSize: 10)),
        ],
      ),
    );
    const double baseline = 30 * scale;

    expect(
      box.getDryBaseline(narrow, TextBaseline.alphabetic),
      closeTo(baseline, 0.1),
    );
    expect(
      tester.getTopLeft(find.text('x')).dy -
          tester.getTopLeft(find.byType(FitLongestWord)).dy,
      closeTo(baseline - 7.5, 0.1),
    );
  });
}
