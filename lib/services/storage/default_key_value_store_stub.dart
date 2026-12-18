// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'key_value_store.dart';

/// Pure-Dart default [KeyValueStore] used when running outside Flutter
/// (`dart.library.ui` unavailable).
final KeyValueStore platformDefaultKeyValueStore = InMemoryKeyValueStore();
