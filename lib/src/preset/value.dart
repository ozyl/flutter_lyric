import 'package:flutter/foundation.dart';

/// Value equality shared by immutable preset components.
@immutable
abstract class PresetValue {
  const PresetValue();
  @protected
  List<Object?> get values;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PresetValue &&
          runtimeType == other.runtimeType &&
          listEquals(values, other.values);

  @override
  int get hashCode => Object.hash(runtimeType, Object.hashAll(values));
}
