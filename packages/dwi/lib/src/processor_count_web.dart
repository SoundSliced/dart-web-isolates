import 'dart:js_interop';

@JS('navigator.hardwareConcurrency')
external JSNumber? get _hardwareConcurrency;

/// Logical processors the browser reports; 4 when it reports none.
int processorCount() => _hardwareConcurrency?.toDartInt ?? 4;
