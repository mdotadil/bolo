import 'dart:ffi';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const MethodChannel _device = MethodChannel('bolo/device');

/// True where the AI engine can run: Android 11+ on arm64, or iOS.
final aiSupportedProvider = FutureProvider<bool>((ref) async {
  return aiSupportedOn(
    isAndroid: Platform.isAndroid,
    isIOS: Platform.isIOS,
    arm64: Abi.current() == Abi.androidArm64,
    sdkInt: Platform.isAndroid
        ? await _device.invokeMethod<int>('sdkInt')
        : null,
  );
});

/// Pure rule behind [aiSupportedProvider], for tests.
bool aiSupportedOn({
  required bool isAndroid,
  required bool isIOS,
  required bool arm64,
  required int? sdkInt,
}) =>
    isIOS || (isAndroid && arm64 && sdkInt != null && sdkInt >= 30);
