/// Where an `MSDialog` stands on the screen.
///
/// A modal drawn as a bottom sheet ignores it.
enum MSDialogPlacement {
  /// In the middle, as tall as its content.
  center,

  /// At the end edge (the right one in a left to right language), as tall as
  /// the screen lets it be: a panel beside the page it was opened from, for a
  /// form that is filled in while looking at the page.
  end,
}
