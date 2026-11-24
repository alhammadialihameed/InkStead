// SPDX-License-Identifier: GPL-3.0-or-later

// The test runner's own window: empty, the tests drive the app itself.
@Entry
@Component
struct Index {
  build() {
    Column()
      .width('100%')
      .height('100%')
  }
}
