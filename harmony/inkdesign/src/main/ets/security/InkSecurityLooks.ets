// SPDX-License-Identifier: GPL-3.0-or-later

import {
  AppLockTokens,
  AuthorColorsTokens,
  CameraControlsTokens,
  CropHandlesTokens,
  DeviceRowTokens,
  OnboardingStepTokens,
  QrPairingTokens,
  RecoveryCodeTokens,
  SharingRowTokens
} from '../ElementTokens';
import { ThemeColors } from '../Tokens';

// Group 9, Security, devices and sharing: the colors of each element, straight from its element tokens. The
// components pick from these.

/** The colors of Camera controls (design/elements/camera-controls.json), one per element token. Pure, for the tests. */
export class InkCameraControlsLook {
  view: string = '';
  paper: string = '';
  outline: string = '';
  bar: string = '';
  label: string = '';
  line: string = '';
  warning: string = '';
  toolOn: string = '';
  toolOnIcon: string = '';
  shutter: string = '';
  thumbEdge: string = '';
  countFill: string = '';
  countLabel: string = '';
  saveFill: string = '';
  saveLabel: string = '';
  menu: string = '';
  menuEdge: string = '';
  check: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkCameraControlsLook {
    const look = new InkCameraControlsLook();
    look.view = CameraControlsTokens.view(c);
    look.paper = CameraControlsTokens.paper(c);
    look.outline = CameraControlsTokens.outline(c);
    look.bar = CameraControlsTokens.bar(c);
    look.label = CameraControlsTokens.label(c);
    look.line = CameraControlsTokens.line(c);
    look.warning = CameraControlsTokens.warning(c);
    look.toolOn = CameraControlsTokens.toolOn(c);
    look.toolOnIcon = CameraControlsTokens.toolOnIcon(c);
    look.shutter = CameraControlsTokens.shutter(c);
    look.thumbEdge = CameraControlsTokens.thumbEdge(c);
    look.countFill = CameraControlsTokens.countFill(c);
    look.countLabel = CameraControlsTokens.countLabel(c);
    look.saveFill = CameraControlsTokens.saveFill(c);
    look.saveLabel = CameraControlsTokens.saveLabel(c);
    look.menu = CameraControlsTokens.menu(c);
    look.menuEdge = CameraControlsTokens.menuEdge(c);
    look.check = CameraControlsTokens.check(c);
    look.disabled = CameraControlsTokens.disabled(c);
    look.focus = CameraControlsTokens.focus(c);
    return look;
  }
}

/** The colors of Crop handles (design/elements/crop-handles.json), one per element token. Pure, for the tests. */
export class InkCropHandlesLook {
  desk: string = '';
  photo: string = '';
  edge: string = '';
  handle: string = '';
  handleFill: string = '';
  handleFocus: string = '';
  grid: string = '';
  line: string = '';
  warning: string = '';
  action: string = '';
  doneFill: string = '';
  doneLabel: string = '';
  ratio: string = '';
  ratioFill: string = '';
  ratioEdge: string = '';
  ratioLabel: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkCropHandlesLook {
    const look = new InkCropHandlesLook();
    look.desk = CropHandlesTokens.desk(c);
    look.photo = CropHandlesTokens.photo(c);
    look.edge = CropHandlesTokens.edge(c);
    look.handle = CropHandlesTokens.handle(c);
    look.handleFill = CropHandlesTokens.handleFill(c);
    look.handleFocus = CropHandlesTokens.handleFocus(c);
    look.grid = CropHandlesTokens.grid(c);
    look.line = CropHandlesTokens.line(c);
    look.warning = CropHandlesTokens.warning(c);
    look.action = CropHandlesTokens.action(c);
    look.doneFill = CropHandlesTokens.doneFill(c);
    look.doneLabel = CropHandlesTokens.doneLabel(c);
    look.ratio = CropHandlesTokens.ratio(c);
    look.ratioFill = CropHandlesTokens.ratioFill(c);
    look.ratioEdge = CropHandlesTokens.ratioEdge(c);
    look.ratioLabel = CropHandlesTokens.ratioLabel(c);
    look.disabled = CropHandlesTokens.disabled(c);
    look.focus = CropHandlesTokens.focus(c);
    return look;
  }
}

/** The colors of QR pairing (design/elements/qr-pairing.json), one per element token. Pure, for the tests. */
export class InkQrPairingLook {
  card: string = '';
  cardEdge: string = '';
  code: string = '';
  faded: string = '';
  ringTrack: string = '';
  ring: string = '';
  time: string = '';
  text: string = '';
  wordFill: string = '';
  number: string = '';
  digitEdge: string = '';
  link: string = '';
  camera: string = '';
  corner: string = '';
  cornerRead: string = '';
  readIcon: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkQrPairingLook {
    const look = new InkQrPairingLook();
    look.card = QrPairingTokens.card(c);
    look.cardEdge = QrPairingTokens.cardEdge(c);
    look.code = QrPairingTokens.code(c);
    look.faded = QrPairingTokens.faded(c);
    look.ringTrack = QrPairingTokens.ringTrack(c);
    look.ring = QrPairingTokens.ring(c);
    look.time = QrPairingTokens.time(c);
    look.text = QrPairingTokens.text(c);
    look.wordFill = QrPairingTokens.wordFill(c);
    look.number = QrPairingTokens.number(c);
    look.digitEdge = QrPairingTokens.digitEdge(c);
    look.link = QrPairingTokens.link(c);
    look.camera = QrPairingTokens.camera(c);
    look.corner = QrPairingTokens.corner(c);
    look.cornerRead = QrPairingTokens.cornerRead(c);
    look.readIcon = QrPairingTokens.readIcon(c);
    look.disabled = QrPairingTokens.disabled(c);
    look.focus = QrPairingTokens.focus(c);
    return look;
  }
}

/** The colors of Recovery code (design/elements/recovery-code.json), one per element token. Pure, for the tests. */
export class InkRecoveryCodeLook {
  wordFill: string = '';
  word: string = '';
  number: string = '';
  text: string = '';
  muted: string = '';
  warningFill: string = '';
  warningIcon: string = '';
  actionFill: string = '';
  actionEdge: string = '';
  actionLabel: string = '';
  primaryFill: string = '';
  primaryLabel: string = '';
  link: string = '';
  done: string = '';
  fieldFill: string = '';
  fieldEdge: string = '';
  fieldFocus: string = '';
  error: string = '';
  disabledFill: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkRecoveryCodeLook {
    const look = new InkRecoveryCodeLook();
    look.wordFill = RecoveryCodeTokens.wordFill(c);
    look.word = RecoveryCodeTokens.word(c);
    look.number = RecoveryCodeTokens.number(c);
    look.text = RecoveryCodeTokens.text(c);
    look.muted = RecoveryCodeTokens.muted(c);
    look.warningFill = RecoveryCodeTokens.warningFill(c);
    look.warningIcon = RecoveryCodeTokens.warningIcon(c);
    look.actionFill = RecoveryCodeTokens.actionFill(c);
    look.actionEdge = RecoveryCodeTokens.actionEdge(c);
    look.actionLabel = RecoveryCodeTokens.actionLabel(c);
    look.primaryFill = RecoveryCodeTokens.primaryFill(c);
    look.primaryLabel = RecoveryCodeTokens.primaryLabel(c);
    look.link = RecoveryCodeTokens.link(c);
    look.done = RecoveryCodeTokens.done(c);
    look.fieldFill = RecoveryCodeTokens.fieldFill(c);
    look.fieldEdge = RecoveryCodeTokens.fieldEdge(c);
    look.fieldFocus = RecoveryCodeTokens.fieldFocus(c);
    look.error = RecoveryCodeTokens.error(c);
    look.disabledFill = RecoveryCodeTokens.disabledFill(c);
    look.disabled = RecoveryCodeTokens.disabled(c);
    return look;
  }
}

/** The colors of Device row (design/elements/device-row.json), one per element token. Pure, for the tests. */
export class InkDeviceRowLook {
  icon: string = '';
  nameColor: string = '';
  meta: string = '';
  thisFill: string = '';
  thisLabel: string = '';
  state: string = '';
  synced: string = '';
  syncing: string = '';
  offline: string = '';
  chevron: string = '';
  divider: string = '';
  hover: string = '';
  detailKey: string = '';
  danger: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkDeviceRowLook {
    const look = new InkDeviceRowLook();
    look.icon = DeviceRowTokens.icon(c);
    look.nameColor = DeviceRowTokens.nameColor(c);
    look.meta = DeviceRowTokens.meta(c);
    look.thisFill = DeviceRowTokens.thisFill(c);
    look.thisLabel = DeviceRowTokens.thisLabel(c);
    look.state = DeviceRowTokens.state(c);
    look.synced = DeviceRowTokens.synced(c);
    look.syncing = DeviceRowTokens.syncing(c);
    look.offline = DeviceRowTokens.offline(c);
    look.chevron = DeviceRowTokens.chevron(c);
    look.divider = DeviceRowTokens.divider(c);
    look.hover = DeviceRowTokens.hover(c);
    look.detailKey = DeviceRowTokens.detailKey(c);
    look.danger = DeviceRowTokens.danger(c);
    look.disabled = DeviceRowTokens.disabled(c);
    look.focus = DeviceRowTokens.focus(c);
    return look;
  }
}

/** The colors of Sharing row (design/elements/sharing-row.json), one per element token. Pure, for the tests. */
export class InkSharingRowLook {
  avatarFill: string = '';
  avatarLabel: string = '';
  nameColor: string = '';
  meta: string = '';
  owner: string = '';
  roleLabel: string = '';
  roleEdge: string = '';
  roleHover: string = '';
  divider: string = '';
  askFill: string = '';
  askEdge: string = '';
  askText: string = '';
  letInFill: string = '';
  letInLabel: string = '';
  declineFill: string = '';
  declineEdge: string = '';
  declineLabel: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkSharingRowLook {
    const look = new InkSharingRowLook();
    look.avatarFill = SharingRowTokens.avatarFill(c);
    look.avatarLabel = SharingRowTokens.avatarLabel(c);
    look.nameColor = SharingRowTokens.nameColor(c);
    look.meta = SharingRowTokens.meta(c);
    look.owner = SharingRowTokens.owner(c);
    look.roleLabel = SharingRowTokens.roleLabel(c);
    look.roleEdge = SharingRowTokens.roleEdge(c);
    look.roleHover = SharingRowTokens.roleHover(c);
    look.divider = SharingRowTokens.divider(c);
    look.askFill = SharingRowTokens.askFill(c);
    look.askEdge = SharingRowTokens.askEdge(c);
    look.askText = SharingRowTokens.askText(c);
    look.letInFill = SharingRowTokens.letInFill(c);
    look.letInLabel = SharingRowTokens.letInLabel(c);
    look.declineFill = SharingRowTokens.declineFill(c);
    look.declineEdge = SharingRowTokens.declineEdge(c);
    look.declineLabel = SharingRowTokens.declineLabel(c);
    look.disabled = SharingRowTokens.disabled(c);
    look.focus = SharingRowTokens.focus(c);
    return look;
  }
}

/** The colors of Author colors (design/elements/author-colors.json), one per element token. Pure, for the tests. */
export class InkAuthorColorsLook {
  text: string = '';
  p1Line: string = '';
  p1Wash: string = '';
  p2Line: string = '';
  p2Wash: string = '';
  legend: string = '';
  legendEdge: string = '';
  chip: string = '';
  label: string = '';
  avatarLabel: string = '';
  hide: string = '';
  pop: string = '';
  popEdge: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkAuthorColorsLook {
    const look = new InkAuthorColorsLook();
    look.text = AuthorColorsTokens.text(c);
    look.p1Line = AuthorColorsTokens.p1Line(c);
    look.p1Wash = AuthorColorsTokens.p1Wash(c);
    look.p2Line = AuthorColorsTokens.p2Line(c);
    look.p2Wash = AuthorColorsTokens.p2Wash(c);
    look.legend = AuthorColorsTokens.legend(c);
    look.legendEdge = AuthorColorsTokens.legendEdge(c);
    look.chip = AuthorColorsTokens.chip(c);
    look.label = AuthorColorsTokens.label(c);
    look.avatarLabel = AuthorColorsTokens.avatarLabel(c);
    look.hide = AuthorColorsTokens.hide(c);
    look.pop = AuthorColorsTokens.pop(c);
    look.popEdge = AuthorColorsTokens.popEdge(c);
    look.disabled = AuthorColorsTokens.disabled(c);
    look.focus = AuthorColorsTokens.focus(c);
    return look;
  }
}

/** The colors of App lock (design/elements/app-lock.json), one per element token. Pure, for the tests. */
export class InkAppLockLook {
  screen: string = '';
  tile: string = '';
  tileEdge: string = '';
  icon: string = '';
  title: string = '';
  text: string = '';
  unlockFill: string = '';
  unlockLabel: string = '';
  quiet: string = '';
  failedTile: string = '';
  failedIcon: string = '';
  mark: string = '';
  tabStrip: string = '';
  tab: string = '';
  tabEdge: string = '';
  tabLabel: string = '';
  tabMuted: string = '';
  disabledFill: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkAppLockLook {
    const look = new InkAppLockLook();
    look.screen = AppLockTokens.screen(c);
    look.tile = AppLockTokens.tile(c);
    look.tileEdge = AppLockTokens.tileEdge(c);
    look.icon = AppLockTokens.icon(c);
    look.title = AppLockTokens.title(c);
    look.text = AppLockTokens.text(c);
    look.unlockFill = AppLockTokens.unlockFill(c);
    look.unlockLabel = AppLockTokens.unlockLabel(c);
    look.quiet = AppLockTokens.quiet(c);
    look.failedTile = AppLockTokens.failedTile(c);
    look.failedIcon = AppLockTokens.failedIcon(c);
    look.mark = AppLockTokens.mark(c);
    look.tabStrip = AppLockTokens.tabStrip(c);
    look.tab = AppLockTokens.tab(c);
    look.tabEdge = AppLockTokens.tabEdge(c);
    look.tabLabel = AppLockTokens.tabLabel(c);
    look.tabMuted = AppLockTokens.tabMuted(c);
    look.disabledFill = AppLockTokens.disabledFill(c);
    look.disabled = AppLockTokens.disabled(c);
    look.focus = AppLockTokens.focus(c);
    return look;
  }
}

/** The colors of Onboarding step (design/elements/onboarding-step.json), one per element token. Pure, for the tests. */
export class InkOnboardingStepLook {
  page: string = '';
  dots: string = '';
  stroke: string = '';
  title: string = '';
  text: string = '';
  check: string = '';
  count: string = '';
  icon: string = '';
  quiet: string = '';
  dot: string = '';
  dotNow: string = '';
  primaryFill: string = '';
  primaryLabel: string = '';
  disabledFill: string = '';
  disabledLabel: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkOnboardingStepLook {
    const look = new InkOnboardingStepLook();
    look.page = OnboardingStepTokens.page(c);
    look.dots = OnboardingStepTokens.dots(c);
    look.stroke = OnboardingStepTokens.stroke(c);
    look.title = OnboardingStepTokens.title(c);
    look.text = OnboardingStepTokens.text(c);
    look.check = OnboardingStepTokens.check(c);
    look.count = OnboardingStepTokens.count(c);
    look.icon = OnboardingStepTokens.icon(c);
    look.quiet = OnboardingStepTokens.quiet(c);
    look.dot = OnboardingStepTokens.dot(c);
    look.dotNow = OnboardingStepTokens.dotNow(c);
    look.primaryFill = OnboardingStepTokens.primaryFill(c);
    look.primaryLabel = OnboardingStepTokens.primaryLabel(c);
    look.disabledFill = OnboardingStepTokens.disabledFill(c);
    look.disabledLabel = OnboardingStepTokens.disabledLabel(c);
    look.focus = OnboardingStepTokens.focus(c);
    return look;
  }
}
