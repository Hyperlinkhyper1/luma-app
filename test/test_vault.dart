import 'dart:typed_data';

import 'package:luma/features/chat/data/chat_vault.dart';

/// A vault with a fixed key, for tests without the device's secure storage.
ChatVault testVault([int fill = 0]) =>
    ChatVault(loadKey: () async => Uint8List(32)..fillRange(0, 32, fill));
