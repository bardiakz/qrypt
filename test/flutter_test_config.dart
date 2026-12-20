// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:async';

import 'package:qrypt_core/qrypt_core.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  OqsLoader.initialize();
  await testMain();
}
