/// The part of a host's [extra] sign-up fields that goes into a request: no
/// null value, and none of the [reserved] keys the starter sends itself.
Map<String, Object> signUpExtra(
  Map<String, Object?> extra,
  Set<String> reserved,
) => {
  for (final MapEntry(:String key, :Object? value) in extra.entries)
    if (value != null && !reserved.contains(key)) key: value,
};
