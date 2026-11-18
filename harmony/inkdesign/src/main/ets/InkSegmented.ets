// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308 (Button / Text field / Segmented control). Its final look comes when #308
// is approved.

import { ItemRestriction, SegmentButton, SegmentButtonOptions, SegmentButtonTextItem } from '@kit.ArkUI';

function items(titles: ResourceStr[]): ItemRestriction<SegmentButtonTextItem> {
  const t = (i: number): SegmentButtonTextItem => {
    return { text: i < titles.length ? titles[i] : '' };
  };
  if (titles.length >= 5) {
    return [t(0), t(1), t(2), t(3), t(4)];
  }
  if (titles.length === 4) {
    return [t(0), t(1), t(2), t(3)];
  }
  if (titles.length === 3) {
    return [t(0), t(1), t(2)];
  }
  return [t(0), t(1)];
}

/** A segmented control: two to five options side by side, one selected (by index). */
@Component
export struct InkSegmented {
  @Prop titles: ResourceStr[] = [];
  @Prop @Watch('fromParent') selected: number = 0;
  onSelect: (index: number) => void = () => {
  };
  @State options: SegmentButtonOptions = SegmentButtonOptions.capsule({ buttons: items(['', '']) });
  @State @Watch('picked') indexes: number[] = [0];

  aboutToAppear(): void {
    this.options = SegmentButtonOptions.capsule({ buttons: items(this.titles), multiply: false });
    this.indexes = [this.selected];
  }

  fromParent(): void {
    if (this.indexes[0] !== this.selected) {
      this.indexes = [this.selected];
    }
  }

  picked(): void {
    const i = this.indexes.length > 0 ? this.indexes[0] : 0;
    if (i !== this.selected) {
      this.onSelect(i);
    }
  }

  build() {
    SegmentButton({ options: this.options, selectedIndexes: $indexes })
  }
}
