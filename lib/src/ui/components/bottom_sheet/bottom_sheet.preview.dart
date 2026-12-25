import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../button/index.dart';
import 'bottom_sheet.dart';

/// Static preview for the [MSBottomSheet] component.
///
/// Renders the sheet panel inline (not via showModalBottomSheet) so the
/// preview catalog can display it in light and dark. The expandable sheet
/// exists only on a route, so a button opens it. One preview class per file is
/// the canonical Wave 4 contract.
class BottomSheetPreview extends StatelessWidget {
  /// Creates the bottom sheet preview.
  const BottomSheetPreview({super.key});

  @override
  Widget build(BuildContext context) {
    return WDiv(
      className: 'flex flex-col gap-6 p-6',
      children: [
        // Sheet with title + description + footer.
        MSBottomSheet(
          title: 'Select an option',
          description: 'Choose the action you want to perform.',
          body: WDiv(
            className: 'flex flex-col gap-3',
            children: const [
              WText('Option A', className: 'text-sm'),
              WText('Option B', className: 'text-sm'),
              WText('Option C', className: 'text-sm'),
            ],
          ),
          footerBuilder: (_) => WDiv(
            className: 'flex flex-row justify-end gap-2 wrap',
            children: [
              WDiv(
                className: 'px-4 py-2 rounded-lg bg-primary text-white text-sm',
                child: const WText('Confirm'),
              ),
            ],
          ),
        ),
        // Controls at both ends of the header, the title centred between them.
        const MSBottomSheet(
          title: 'New entry',
          leading: WDiv(
            className:
                'w-9 h-9 rounded-full flex items-center justify-center '
                'bg-gray-100 dark:bg-gray-700',
            child: WText('X', className: 'text-sm'),
          ),
          trailing: WText('Done', className: 'text-sm font-semibold'),
          body: WText(
            'The buttons at either end may differ in width.',
            className: 'text-sm',
          ),
        ),
        // Sheet body only.
        const MSBottomSheet(
          body: WText(
            'A minimal bottom sheet with no title or footer.',
            className: 'text-sm',
          ),
        ),
        // Sheet that opens at half height and drags to full.
        MSButton(
          onPressed: () => MSBottomSheet.show<void>(
            context,
            title: 'Filters',
            expandable: true,
            body: WDiv(
              className: 'flex flex-col gap-3',
              children: [
                for (int i = 1; i <= 30; i++)
                  WText('Filter $i', className: 'text-sm'),
              ],
            ),
          ),
          child: const WText('Open an expandable sheet'),
        ),
      ],
    );
  }
}
