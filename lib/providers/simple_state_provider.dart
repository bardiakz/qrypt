// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter_riverpod/flutter_riverpod.dart';

class SimpleNotifier<T> extends Notifier<T> {
  SimpleNotifier(this._initialState);

  final T _initialState;

  @override
  T build() => _initialState;

  @override
  set state(T value) => super.state = value;
  @override
  T get state => super.state;
}

NotifierProvider<SimpleNotifier<T>, T> simpleStateProvider<T>(T initialState) {
  return NotifierProvider<SimpleNotifier<T>, T>(
    () => SimpleNotifier<T>(initialState),
  );
}
