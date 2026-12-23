import 'package:flutter/widgets.dart';

typedef MagicStarterViewBuilder = Widget Function();
typedef MagicStarterLayoutBuilder = Widget Function(Widget child);
typedef MagicStarterModalBuilder = Widget Function();

/// Slot builder receives the current [BuildContext] and returns a widget.
typedef MagicStarterSlotBuilder = Widget Function(BuildContext context);

/// Registry for starter view builders.
///
/// Allows overriding default screens (login/register/team/profile) by string key.
class MagicStarterViewRegistry {
  final Map<String, MagicStarterViewBuilder> _builders =
      <String, MagicStarterViewBuilder>{};

  /// Builders that take data, behind a cast to the type they were registered
  /// with. A key lives here or in [_builders], never in both.
  final Map<String, Widget Function(Object? data)> _dataBuilders =
      <String, Widget Function(Object? data)>{};
  final Map<String, MagicStarterLayoutBuilder> _layouts =
      <String, MagicStarterLayoutBuilder>{};
  final Map<String, MagicStarterModalBuilder> _modals =
      <String, MagicStarterModalBuilder>{};

  /// Slot builders keyed by `'view.slot'` (e.g. `'auth.login.header'`).
  final Map<String, MagicStarterSlotBuilder> _slots =
      <String, MagicStarterSlotBuilder>{};

  /// Register a builder under the given key.
  void register(String key, MagicStarterViewBuilder builder) {
    _dataBuilders.remove(key);
    _builders[key] = builder;
  }

  /// Register a builder for a view the starter hands data to.
  ///
  /// [T] is the type documented for [key], and naming it is what gives the
  /// builder's parameter its type:
  ///
  /// ```dart
  /// MagicStarter.view.registerFor<MagicStarterUpdateOffer>(
  ///   'app_update.banner',
  ///   (offer) => MyUpdateCard(offer: offer),
  /// );
  /// ```
  ///
  /// It shares its keys with [register]: the last registration wins, and a
  /// view that needs no data can use either. A type other than the documented
  /// one throws a [StateError] when the view is built.
  void registerFor<T>(String key, Widget Function(T data) builder) {
    _builders.remove(key);
    _dataBuilders[key] = (Object? data) {
      if (data is! T) {
        throw StateError(
          'The view builder for key "$key" is registered for $T, but the view '
          'is given ${data.runtimeType}.',
        );
      }

      return builder(data);
    };
  }

  /// Register a layout builder under the given key.
  void registerLayout(String key, MagicStarterLayoutBuilder builder) {
    _layouts[key] = builder;
  }

  /// Returns true when a builder exists for [key], with data or without.
  bool has(String key) =>
      _builders.containsKey(key) || _dataBuilders.containsKey(key);

  /// Returns true when a layout builder exists for [key].
  bool hasLayout(String key) => _layouts.containsKey(key);

  /// Build a widget by [key].
  ///
  /// Throws [StateError] when the key is not registered, or was registered
  /// with [registerFor] and needs [makeFor].
  Widget make(String key) {
    final builder = _builders[key];

    if (builder == null) {
      throw StateError(
        _dataBuilders.containsKey(key)
            ? 'The view builder for key "$key" takes data; use makeFor().'
            : 'No view builder registered for key "$key".',
      );
    }

    return builder();
  }

  /// Build a widget by [key], handing [data] to a builder registered with
  /// [registerFor].
  ///
  /// Throws [StateError] when the key is not registered.
  Widget makeFor<T>(String key, T data) {
    final builder = _dataBuilders[key];

    return builder == null ? make(key) : builder(data);
  }

  /// Build a layout by [key] wrapping [child].
  ///
  /// [child] reaches the builder as it was passed. Under a route group it is
  /// go_router's shell child, the nested `Navigator` that holds the pages, so
  /// each page is already its own route with its own element tree and a route
  /// change mounts and unmounts pages without any key from this side.
  ///
  /// Do not key [child] on the route path, here or in a layout a host
  /// registers. go_router 18 keys the shell navigator's state with a plain
  /// `ValueKey` of its navigator key; a path key above it recreates that state
  /// on every route change while the `Navigator` itself survives, so the
  /// outgoing page rebuilds against a state registry that does not know it
  /// and `GoRouterState.of` in its `build` never returns.
  ///
  /// Throws [StateError] when the key is not registered.
  Widget makeLayout(String key, {required Widget child}) {
    final builder = _layouts[key];

    if (builder == null) {
      throw StateError('No layout builder registered for key "$key".');
    }

    return builder(child);
  }

  /// Register a modal builder under the given key.
  void registerModal(String key, MagicStarterModalBuilder builder) {
    _modals[key] = builder;
  }

  /// Returns true when a modal builder exists for [key].
  bool hasModal(String key) => _modals.containsKey(key);

  /// Build a modal widget by [key].
  ///
  /// Throws [StateError] when the key is not registered.
  Widget makeModal(String key) {
    final builder = _modals[key];

    if (builder == null) {
      throw StateError('No modal builder registered for key "$key".');
    }

    return builder();
  }

  // -------------------------------------------------------------------------
  // Slot API
  // -------------------------------------------------------------------------

  /// Register a slot builder for a named slot within a view.
  ///
  /// [viewKey] is the view identifier (e.g. `'auth.login'`).
  /// [slot] is the slot name (e.g. `'header'`, `'footer'`).
  /// [builder] receives [BuildContext] and returns the injected widget.
  ///
  /// ```dart
  /// MagicStarter.view.slot('auth.login', 'header', (context) {
  ///   return WText('Welcome back!', className: 'text-2xl font-bold text-center');
  /// });
  /// ```
  void slot(String viewKey, String slotName, MagicStarterSlotBuilder builder) {
    _slots['$viewKey.$slotName'] = builder;
  }

  /// Returns true when a slot builder is registered for [viewKey] + [slot].
  bool hasSlot(String viewKey, String slot) =>
      _slots.containsKey('$viewKey.$slot');

  /// Build the slot widget for [viewKey] + [slot], or `null` when not registered.
  ///
  /// ```dart
  /// final headerSlot = MagicStarter.view.buildSlot('auth.login', 'header', context);
  /// if (headerSlot != null) ...[headerSlot, const WSpacer(className: 'h-4')],
  /// ```
  Widget? buildSlot(String viewKey, String slot, BuildContext context) {
    final builder = _slots['$viewKey.$slot'];
    return builder?.call(context);
  }

  // -------------------------------------------------------------------------
  // Cleanup
  // -------------------------------------------------------------------------

  /// Remove all builders (useful for tests).
  void clear() {
    _builders.clear();
    _dataBuilders.clear();
    _layouts.clear();
    _modals.clear();
    _slots.clear();
  }
}
