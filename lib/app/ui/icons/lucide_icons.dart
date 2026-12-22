/// One icon of Lucide: its name there and its shapes as path data on a 24 x 24 grid.
final class LucideIcon {
  const LucideIcon(this.name, this.paths);

  final String name;
  final List<String> paths;
}

/// The Lucide icons the app uses, written by `tool/lucide_icons.dart` from lucide-static 1.70.0. Never edit them by hand.
abstract final class LucideIcons {
  static const arrowDownLeft = LucideIcon('arrow-down-left', ['M17 7 7 17', 'M17 17H7V7']);
  static const arrowLeft = LucideIcon('arrow-left', ['m12 19-7-7 7-7', 'M19 12H5']);
  static const arrowRight = LucideIcon('arrow-right', ['M5 12h14', 'm12 5 7 7-7 7']);
  static const arrowUpDown = LucideIcon('arrow-up-down', ['m21 16-4 4-4-4', 'M17 20V4', 'm3 8 4-4 4 4', 'M7 4v16']);
  static const arrowUpLeft = LucideIcon('arrow-up-left', ['M7 17V7h10', 'M17 17 7 7']);
  static const badgeCheck = LucideIcon('badge-check', [
    'M3.85 8.62a4 4 0 0 1 4.78-4.77 4 4 0 0 1 6.74 0 4 4 0 0 1 4.78 4.78 4 4 0 0 1 0 6.74 4 4 0 0 1-4.77 4.78 4 4 0 0 1-6.75 0 4 4 0 0 1-4.78-4.77 4 4 0 0 1 0-6.76Z',
    'm16 9-5.5 5.5L8 12',
  ]);
  static const badgeDollarSign = LucideIcon('badge-dollar-sign', [
    'M3.85 8.62a4 4 0 0 1 4.78-4.77 4 4 0 0 1 6.74 0 4 4 0 0 1 4.78 4.78 4 4 0 0 1 0 6.74 4 4 0 0 1-4.77 4.78 4 4 0 0 1-6.75 0 4 4 0 0 1-4.78-4.77 4 4 0 0 1 0-6.76Z',
    'M16 8h-6a2 2 0 1 0 0 4h4a2 2 0 1 1 0 4H8',
    'M12 18V6',
  ]);
  static const ban = LucideIcon('ban', ['M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z', 'M4.929 4.929 19.07 19.071']);
  static const banknote = LucideIcon('banknote', [
    'M4 6h16a2 2 0 0 1 2 2v8a2 2 0 0 1 -2 2h-16a2 2 0 0 1 -2 -2v-8a2 2 0 0 1 2 -2Z',
    'M10 12a2 2 0 1 0 4 0a2 2 0 1 0 -4 0Z',
    'M6 12h.01M18 12h.01',
  ]);
  static const bell = LucideIcon('bell', [
    'M10.268 21a2 2 0 0 0 3.464 0',
    'M3.262 15.326A1 1 0 0 0 4 17h16a1 1 0 0 0 .74-1.673C19.41 13.956 18 12.499 18 8A6 6 0 0 0 6 8c0 4.499-1.411 5.956-2.738 7.326',
  ]);
  static const bookOpen = LucideIcon('book-open', [
    'M12 5v16',
    'M20.001 19A2 2 0 0022 17V5a2 2 0 00-1.999-2L16 3.002A5 5 0 0012 5a5 5 0 00-4-2H4a2 2 0 00-2 2v12a2 2 0 001.999 2H8a5 5 0 014 2 5 5 0 014-2z',
  ]);
  static const cable = LucideIcon('cable', [
    'M17 19a1 1 0 0 1-1-1v-2a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2v2a1 1 0 0 1-1 1z',
    'M17 21v-2',
    'M19 14V6.5a1 1 0 0 0-7 0v11a1 1 0 0 1-7 0V10',
    'M21 21v-2',
    'M3 5V3',
    'M4 10a2 2 0 0 1-2-2V6a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2a2 2 0 0 1-2 2z',
    'M7 5V3',
  ]);
  static const calendar = LucideIcon('calendar', [
    'M8 2v3',
    'M16 2v3',
    'M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-14a2 2 0 0 1 2 -2Z',
    'M3 9h18',
  ]);
  static const camera = LucideIcon('camera', [
    'M13.997 4a2 2 0 0 1 1.76 1.05l.486.9A2 2 0 0 0 18.003 7H20a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2h1.997a2 2 0 0 0 1.759-1.048l.489-.904A2 2 0 0 1 10.004 4z',
    'M9 13a3 3 0 1 0 6 0a3 3 0 1 0 -6 0Z',
  ]);
  static const check = LucideIcon('check', ['M20 6 9 17l-5-5']);
  static const checkCheck = LucideIcon('check-check', ['M18 6 7 17l-5-5', 'm22 10-7.5 7.5L13 16']);
  static const chevronDown = LucideIcon('chevron-down', ['m6 9 6 6 6-6']);
  static const chevronRight = LucideIcon('chevron-right', ['m9 18 6-6-6-6']);
  static const chevronUp = LucideIcon('chevron-up', ['m18 15-6-6-6 6']);
  static const chevronsUpDown = LucideIcon('chevrons-up-down', ['m7 15 5 5 5-5', 'm7 9 5-5 5 5']);
  static const circleAlert = LucideIcon('circle-alert', [
    'M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z',
    'M12 8L12 12',
    'M12 16L12.01 16',
  ]);
  static const circleCheck = LucideIcon('circle-check', [
    'M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z',
    'm16 9-5.5 5.5L8 12',
  ]);
  static const circleDashed = LucideIcon('circle-dashed', [
    'M10.1 2.182a10 10 0 0 1 3.8 0',
    'M13.9 21.818a10 10 0 0 1-3.8 0',
    'M17.609 3.721a10 10 0 0 1 2.69 2.7',
    'M2.182 13.9a10 10 0 0 1 0-3.8',
    'M20.279 17.609a10 10 0 0 1-2.7 2.69',
    'M21.818 10.1a10 10 0 0 1 0 3.8',
    'M3.721 6.391a10 10 0 0 1 2.7-2.69',
    'M6.391 20.279a10 10 0 0 1-2.69-2.7',
  ]);
  static const circleQuestionMark = LucideIcon('circle-question-mark', [
    'M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z',
    'M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3',
    'M12 17h.01',
  ]);
  static const circleX = LucideIcon('circle-x', ['M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z', 'm15 9-6 6', 'm9 9 6 6']);
  static const clipboardList = LucideIcon('clipboard-list', [
    'M9 2h6a1 1 0 0 1 1 1v2a1 1 0 0 1 -1 1h-6a1 1 0 0 1 -1 -1v-2a1 1 0 0 1 1 -1Z',
    'M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2',
    'M12 11h4',
    'M12 16h4',
    'M8 11h.01',
    'M8 16h.01',
  ]);
  static const clock = LucideIcon('clock', ['M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z', 'M12 6v6l4 2']);
  static const coins = LucideIcon('coins', [
    'M13.744 17.736a6 6 0 1 1-7.48-7.48',
    'M15 6h1v4',
    'm6.134 14.768.866-.5 2 3.464',
    'M10 8a6 6 0 1 0 12 0a6 6 0 1 0 -12 0Z',
  ]);
  static const copy = LucideIcon('copy', [
    'M10 8h10a2 2 0 0 1 2 2v10a2 2 0 0 1 -2 2h-10a2 2 0 0 1 -2 -2v-10a2 2 0 0 1 2 -2Z',
    'M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2',
  ]);
  static const creditCard = LucideIcon('credit-card', [
    'M4 5h16a2 2 0 0 1 2 2v10a2 2 0 0 1 -2 2h-16a2 2 0 0 1 -2 -2v-10a2 2 0 0 1 2 -2Z',
    'M2 10L22 10',
    'M6 14h2',
  ]);
  static const delete = LucideIcon('delete', [
    'M10 5a2 2 0 0 0-1.344.519l-6.328 5.74a1 1 0 0 0 0 1.481l6.328 5.741A2 2 0 0 0 10 19h10a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2z',
    'm12 9 6 6',
    'm18 9-6 6',
  ]);
  static const download = LucideIcon('download', [
    'M12 15V3',
    'M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4',
    'm7 10 5 5 5-5',
  ]);
  static const externalLink = LucideIcon('external-link', [
    'M15 3h6v6',
    'M10 14 21 3',
    'M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6',
  ]);
  static const eye = LucideIcon('eye', [
    'M2.062 12.348a1 1 0 0 1 0-.696 10.75 10.75 0 0 1 19.876 0 1 1 0 0 1 0 .696 10.75 10.75 0 0 1-19.876 0',
    'M9 12a3 3 0 1 0 6 0a3 3 0 1 0 -6 0Z',
  ]);
  static const eyeOff = LucideIcon('eye-off', [
    'M10.733 5.076a10.744 10.744 0 0 1 11.205 6.575 1 1 0 0 1 0 .696 10.747 10.747 0 0 1-1.444 2.49',
    'M14.084 14.158a3 3 0 0 1-4.242-4.242',
    'M17.479 17.499a10.75 10.75 0 0 1-15.417-5.151 1 1 0 0 1 0-.696 10.75 10.75 0 0 1 4.446-5.143',
    'm2 2 20 20',
  ]);
  static const fileArchive = LucideIcon('file-archive', [
    'M13.659 22H18a2 2 0 0 0 2-2V8a2.4 2.4 0 0 0-.706-1.706l-3.588-3.588A2.4 2.4 0 0 0 14 2H6a2 2 0 0 0-2 2v11.5',
    'M14 2v5a1 1 0 0 0 1 1h5',
    'M8 12v-1',
    'M8 18v-2',
    'M8 7V6',
    'M6 20a2 2 0 1 0 4 0a2 2 0 1 0 -4 0Z',
  ]);
  static const fileDown = LucideIcon('file-down', [
    'M6 22a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h8a2.4 2.4 0 0 1 1.704.706l3.588 3.588A2.4 2.4 0 0 1 20 8v12a2 2 0 0 1-2 2z',
    'M14 2v5a1 1 0 0 0 1 1h5',
    'M12 18v-6',
    'm9 15 3 3 3-3',
  ]);
  static const fileText = LucideIcon('file-text', [
    'M6 22a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h8a2.4 2.4 0 0 1 1.704.706l3.588 3.588A2.4 2.4 0 0 1 20 8v12a2 2 0 0 1-2 2z',
    'M14 2v5a1 1 0 0 0 1 1h5',
    'M10 9H8',
    'M16 13H8',
    'M16 17H8',
  ]);
  static const fingerprintPattern = LucideIcon('fingerprint-pattern', [
    'M12 10a2 2 0 0 0-2 2c0 1.02-.1 2.51-.26 4',
    'M14 13.12c0 2.38 0 6.38-1 8.88',
    'M17.29 21.02c.12-.6.43-2.3.5-3.02',
    'M2 12a10 10 0 0 1 18-6',
    'M2 16h.01',
    'M21.8 16c.2-2 .131-5.354 0-6',
    'M5 19.5C5.5 18 6 15 6 12a6 6 0 0 1 .34-2',
    'M8.65 22c.21-.66.45-1.32.57-2',
    'M9 6.8a6 6 0 0 1 9 5.2v2',
  ]);
  static const flashlight = LucideIcon('flashlight', [
    'M12 13v1',
    'M17 2a1 1 0 0 1 1 1v4a3 3 0 0 1-.6 1.8l-.6.8A4 4 0 0 0 16 12v8a2 2 0 0 1-2 2H10a2 2 0 0 1-2-2v-8a4 4 0 0 0-.8-2.4l-.6-.8A3 3 0 0 1 6 7V3a1 1 0 0 1 1-1z',
    'M6 6h12',
  ]);
  static const globe = LucideIcon('globe', [
    'M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z',
    'M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20',
    'M2 12h20',
  ]);
  static const hash = LucideIcon('hash', ['M4 9L20 9', 'M4 15L20 15', 'M10 3L8 21', 'M16 3L14 21']);
  static const headset = LucideIcon('headset', [
    'M3 11h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-5Zm0 0a9 9 0 1 1 18 0m0 0v5a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3Z',
    'M21 16v2a4 4 0 0 1-4 4h-5',
  ]);
  static const history = LucideIcon('history', [
    'M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8',
    'M3 3v5h5',
    'M12 7v5l4 2',
  ]);
  static const hourglass = LucideIcon('hourglass', [
    'M5 22h14',
    'M5 2h14',
    'M17 22v-4.172a2 2 0 0 0-.586-1.414L12 12l-4.414 4.414A2 2 0 0 0 7 17.828V22',
    'M7 2v4.172a2 2 0 0 0 .586 1.414L12 12l4.414-4.414A2 2 0 0 0 17 6.172V2',
  ]);
  static const house = LucideIcon('house', [
    'M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8',
    'M3 10a2 2 0 0 1 .709-1.528l7-6a2 2 0 0 1 2.582 0l7 6A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z',
  ]);
  static const image = LucideIcon('image', [
    'M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-14a2 2 0 0 1 2 -2Z',
    'M7 9a2 2 0 1 0 4 0a2 2 0 1 0 -4 0Z',
    'm21 15-3.086-3.086a2 2 0 0 0-2.828 0L6 21',
  ]);
  static const inbox = LucideIcon('inbox', [
    'M22 12 16 12 14 15 10 15 8 12 2 12',
    'M5.45 5.11 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-6.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11z',
  ]);
  static const info = LucideIcon('info', ['M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z', 'M12 16v-4', 'M12 8h.01']);
  static const keyRound = LucideIcon('key-round', [
    'M2.586 17.414A2 2 0 0 0 2 18.828V21a1 1 0 0 0 1 1h3a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h1a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h.172a2 2 0 0 0 1.414-.586l.814-.814a6.5 6.5 0 1 0-4-4z',
    'M16 7.5a0.5 0.5 0 1 0 1 0a0.5 0.5 0 1 0 -1 0Z',
  ]);
  static const keyboard = LucideIcon('keyboard', [
    'M10 8h.01',
    'M12 12h.01',
    'M14 8h.01',
    'M16 12h.01',
    'M18 8h.01',
    'M6 8h.01',
    'M7 16h10',
    'M8 12h.01',
    'M4 4h16a2 2 0 0 1 2 2v12a2 2 0 0 1 -2 2h-16a2 2 0 0 1 -2 -2v-12a2 2 0 0 1 2 -2Z',
  ]);
  static const landmark = LucideIcon('landmark', [
    'M10 18v-7',
    'M11.119 2.205a2 2 0 0 1 1.762 0l7.84 3.846A.5.5 0 0 1 20.5 7h-17a.5.5 0 0 1-.22-.949z',
    'M14 18v-7',
    'M18 18v-7',
    'M3 22h18',
    'M6 18v-7',
  ]);
  static const languages = LucideIcon('languages', [
    'm5 8 6 6',
    'm4 14 6-6 2-3',
    'M2 5h12',
    'M7 2h1',
    'm22 22-5-10-5 10',
    'M14 18h6',
  ]);
  static const layoutGrid = LucideIcon('layout-grid', [
    'M4 3h5a1 1 0 0 1 1 1v5a1 1 0 0 1 -1 1h-5a1 1 0 0 1 -1 -1v-5a1 1 0 0 1 1 -1Z',
    'M15 3h5a1 1 0 0 1 1 1v5a1 1 0 0 1 -1 1h-5a1 1 0 0 1 -1 -1v-5a1 1 0 0 1 1 -1Z',
    'M15 14h5a1 1 0 0 1 1 1v5a1 1 0 0 1 -1 1h-5a1 1 0 0 1 -1 -1v-5a1 1 0 0 1 1 -1Z',
    'M4 14h5a1 1 0 0 1 1 1v5a1 1 0 0 1 -1 1h-5a1 1 0 0 1 -1 -1v-5a1 1 0 0 1 1 -1Z',
  ]);
  static const link = LucideIcon('link', [
    'M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71',
    'M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71',
  ]);
  static const listOrdered = LucideIcon('list-ordered', [
    'M11 5h10',
    'M11 12h10',
    'M11 19h10',
    'M4 4h1v5',
    'M4 9h2',
    'M6.5 20H3.4c0-1 2.6-1.925 2.6-3.5a1.5 1.5 0 0 0-2.6-1.02',
  ]);
  static const lock = LucideIcon('lock', [
    'M5 11h14a2 2 0 0 1 2 2v7a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-7a2 2 0 0 1 2 -2Z',
    'M7 11V7a5 5 0 0 1 10 0v4',
  ]);
  static const lockKeyhole = LucideIcon('lock-keyhole', [
    'M11 16a1 1 0 1 0 2 0a1 1 0 1 0 -2 0Z',
    'M5 10h14a2 2 0 0 1 2 2v8a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-8a2 2 0 0 1 2 -2Z',
    'M7 10V7a5 5 0 0 1 10 0v3',
  ]);
  static const logIn = LucideIcon('log-in', [
    'm10 17 5-5-5-5',
    'M15 12H3',
    'M15 3h4a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-4',
  ]);
  static const logOut = LucideIcon('log-out', [
    'm16 17 5-5-5-5',
    'M21 12H9',
    'M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4',
  ]);
  static const mail = LucideIcon('mail', [
    'm22 7-8.991 5.727a2 2 0 0 1-2.009 0L2 7',
    'M4 4h16a2 2 0 0 1 2 2v12a2 2 0 0 1 -2 2h-16a2 2 0 0 1 -2 -2v-12a2 2 0 0 1 2 -2Z',
  ]);
  static const megaphone = LucideIcon('megaphone', [
    'M11 6a13 13 0 0 0 8.4-2.8A1 1 0 0 1 21 4v12a1 1 0 0 1-1.6.8A13 13 0 0 0 11 14H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2z',
    'M6 14a12 12 0 0 0 2.4 7.2 2 2 0 0 0 3.2-2.4A8 8 0 0 1 10 14',
    'M8 6v8',
  ]);
  static const messageCircle = LucideIcon('message-circle', [
    'M2.992 16.342a2 2 0 0 1 .094 1.167l-1.065 3.29a1 1 0 0 0 1.236 1.168l3.413-.998a2 2 0 0 1 1.099.092 10 10 0 1 0-4.777-4.719',
  ]);
  static const messageCircleQuestionMark = LucideIcon('message-circle-question-mark', [
    'M2.992 16.342a2 2 0 0 1 .094 1.167l-1.065 3.29a1 1 0 0 0 1.236 1.168l3.413-.998a2 2 0 0 1 1.099.092 10 10 0 1 0-4.777-4.719',
    'M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3',
    'M12 17h.01',
  ]);
  static const mic = LucideIcon('mic', [
    'M12 19v3',
    'M19 10v2a7 7 0 0 1-14 0v-2',
    'M12 2h0a3 3 0 0 1 3 3v7a3 3 0 0 1 -3 3h-0a3 3 0 0 1 -3 -3v-7a3 3 0 0 1 3 -3Z',
  ]);
  static const minus = LucideIcon('minus', ['M5 12h14']);
  static const moon = LucideIcon('moon', [
    'M20.985 12.486a9 9 0 1 1-9.473-9.472c.405-.022.617.46.402.803a6 6 0 0 0 8.268 8.268c.344-.215.825-.004.803.401',
  ]);
  static const packageOpen = LucideIcon('package-open', [
    'M12 22v-9',
    'M15.17 2.21a1.67 1.67 0 0 1 1.63 0L21 4.57a1.93 1.93 0 0 1 0 3.36L8.82 14.79a1.655 1.655 0 0 1-1.64 0L3 12.43a1.93 1.93 0 0 1 0-3.36z',
    'M20 13v3.87a2.06 2.06 0 0 1-1.11 1.83l-6 3.08a1.93 1.93 0 0 1-1.78 0l-6-3.08A2.06 2.06 0 0 1 4 16.87V13',
    'M21 12.43a1.93 1.93 0 0 0 0-3.36L8.83 2.2a1.64 1.64 0 0 0-1.63 0L3 4.57a1.93 1.93 0 0 0 0 3.36l12.18 6.86a1.636 1.636 0 0 0 1.63 0z',
  ]);
  static const paperclip = LucideIcon('paperclip', [
    'm16 6-8.414 8.586a2 2 0 0 0 2.829 2.829l8.414-8.586a4 4 0 1 0-5.657-5.657l-8.379 8.551a6 6 0 1 0 8.485 8.485l8.379-8.551',
  ]);
  static const pencil = LucideIcon('pencil', [
    'M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z',
    'm15 5 4 4',
  ]);
  static const play = LucideIcon('play', [
    'M5 5a2 2 0 0 1 3.008-1.728l11.997 6.998a2 2 0 0 1 .003 3.458l-12 7A2 2 0 0 1 5 19z',
  ]);
  static const plus = LucideIcon('plus', ['M5 12h14', 'M12 5v14']);
  static const receipt = LucideIcon('receipt', [
    'M12 17V7',
    'M16 8h-6a2 2 0 0 0 0 4h4a2 2 0 0 1 0 4H8',
    'M4 3a1 1 0 0 1 1-1 1.3 1.3 0 0 1 .7.2l.933.6a1.3 1.3 0 0 0 1.4 0l.934-.6a1.3 1.3 0 0 1 1.4 0l.933.6a1.3 1.3 0 0 0 1.4 0l.933-.6a1.3 1.3 0 0 1 1.4 0l.934.6a1.3 1.3 0 0 0 1.4 0l.933-.6A1.3 1.3 0 0 1 19 2a1 1 0 0 1 1 1v18a1 1 0 0 1-1 1 1.3 1.3 0 0 1-.7-.2l-.933-.6a1.3 1.3 0 0 0-1.4 0l-.934.6a1.3 1.3 0 0 1-1.4 0l-.933-.6a1.3 1.3 0 0 0-1.4 0l-.933.6a1.3 1.3 0 0 1-1.4 0l-.934-.6a1.3 1.3 0 0 0-1.4 0l-.933.6a1.3 1.3 0 0 1-.7.2 1 1 0 0 1-1-1z',
  ]);
  static const refreshCw = LucideIcon('refresh-cw', [
    'M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8',
    'M21 3v5h-5',
    'M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16',
    'M8 16H3v5',
  ]);
  static const rotateCcw = LucideIcon('rotate-ccw', ['M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8', 'M3 3v5h5']);
  static const scanLine = LucideIcon('scan-line', [
    'M3 7V5a2 2 0 0 1 2-2h2',
    'M17 3h2a2 2 0 0 1 2 2v2',
    'M21 17v2a2 2 0 0 1-2 2h-2',
    'M7 21H5a2 2 0 0 1-2-2v-2',
    'M7 12h10',
  ]);
  static const search = LucideIcon('search', ['m21 21-4.34-4.34', 'M3 11a8 8 0 1 0 16 0a8 8 0 1 0 -16 0Z']);
  static const searchX = LucideIcon('search-x', [
    'm13.5 8.5-5 5',
    'm8.5 8.5 5 5',
    'M3 11a8 8 0 1 0 16 0a8 8 0 1 0 -16 0Z',
    'm21 21-4.3-4.3',
  ]);
  static const send = LucideIcon('send', [
    'M14.536 21.686a.5.5 0 0 0 .937-.024l6.5-19a.496.496 0 0 0-.635-.635l-19 6.5a.5.5 0 0 0-.024.937l7.93 3.18a2 2 0 0 1 1.112 1.11z',
    'm21.854 2.147-10.94 10.939',
  ]);
  static const server = LucideIcon('server', [
    'M4 2h16a2 2 0 0 1 2 2v4a2 2 0 0 1 -2 2h-16a2 2 0 0 1 -2 -2v-4a2 2 0 0 1 2 -2Z',
    'M4 14h16a2 2 0 0 1 2 2v4a2 2 0 0 1 -2 2h-16a2 2 0 0 1 -2 -2v-4a2 2 0 0 1 2 -2Z',
    'M6 6L6.01 6',
    'M6 18L6.01 18',
  ]);
  static const settings = LucideIcon('settings', [
    'M9.671 4.136a2.34 2.34 0 0 1 4.659 0 2.34 2.34 0 0 0 3.319 1.915 2.34 2.34 0 0 1 2.33 4.033 2.34 2.34 0 0 0 0 3.831 2.34 2.34 0 0 1-2.33 4.033 2.34 2.34 0 0 0-3.319 1.915 2.34 2.34 0 0 1-4.659 0 2.34 2.34 0 0 0-3.32-1.915 2.34 2.34 0 0 1-2.33-4.033 2.34 2.34 0 0 0 0-3.831A2.34 2.34 0 0 1 6.35 6.051a2.34 2.34 0 0 0 3.319-1.915',
    'M9 12a3 3 0 1 0 6 0a3 3 0 1 0 -6 0Z',
  ]);
  static const share2 = LucideIcon('share-2', [
    'M15 5a3 3 0 1 0 6 0a3 3 0 1 0 -6 0Z',
    'M3 12a3 3 0 1 0 6 0a3 3 0 1 0 -6 0Z',
    'M15 19a3 3 0 1 0 6 0a3 3 0 1 0 -6 0Z',
    'M8.59 13.51L15.42 17.49',
    'M15.41 6.51L8.59 10.49',
  ]);
  static const shield = LucideIcon('shield', [
    'M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z',
  ]);
  static const shieldAlert = LucideIcon('shield-alert', [
    'M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z',
    'M12 8v4',
    'M12 16h.01',
  ]);
  static const shieldCheck = LucideIcon('shield-check', [
    'M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z',
    'm9 12 2 2 4-4',
  ]);
  static const shoppingCart = LucideIcon('shopping-cart', [
    'm2.05 2.05 1.099-.028a1 1 0 0 1 1.008.815l2.69 14.347A1 1 0 0 0 7.83 18H18',
    'M4.563 5h16.435a1 1 0 0 1 .981 1.204l-1.026 6.226A2 2 0 0 1 18.962 14H6.25',
    'M16 20a2 2 0 1 0 4 0a2 2 0 1 0 -4 0Z',
    'M6 20a2 2 0 1 0 4 0a2 2 0 1 0 -4 0Z',
  ]);
  static const slidersHorizontal = LucideIcon('sliders-horizontal', [
    'M10 5H3',
    'M12 19H3',
    'M14 3v4',
    'M16 17v4',
    'M21 12h-9',
    'M21 19h-5',
    'M21 5h-7',
    'M8 10v4',
    'M8 12H3',
  ]);
  static const smartphone = LucideIcon('smartphone', [
    'M7 2h10a2 2 0 0 1 2 2v16a2 2 0 0 1 -2 2h-10a2 2 0 0 1 -2 -2v-16a2 2 0 0 1 2 -2Z',
    'M12 18h.01',
  ]);
  static const store = LucideIcon('store', [
    'M15 21v-5a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v5',
    'M17.774 10.31a1.12 1.12 0 0 0-1.549 0 2.5 2.5 0 0 1-3.451 0 1.12 1.12 0 0 0-1.548 0 2.5 2.5 0 0 1-3.452 0 1.12 1.12 0 0 0-1.549 0 2.5 2.5 0 0 1-3.77-3.248l2.889-4.184A2 2 0 0 1 7 2h10a2 2 0 0 1 1.653.873l2.895 4.192a2.5 2.5 0 0 1-3.774 3.244',
    'M4 10.95V19a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8.05',
  ]);
  static const sun = LucideIcon('sun', [
    'M8 12a4 4 0 1 0 8 0a4 4 0 1 0 -8 0Z',
    'M12 2v2',
    'M12 20v2',
    'm4.93 4.93 1.41 1.41',
    'm17.66 17.66 1.41 1.41',
    'M2 12h2',
    'M20 12h2',
    'm6.34 17.66-1.41 1.41',
    'm19.07 4.93-1.41 1.41',
  ]);
  static const tag = LucideIcon('tag', [
    'M12.586 2.586A2 2 0 0 0 11.172 2H4a2 2 0 0 0-2 2v7.172a2 2 0 0 0 .586 1.414l8.704 8.704a2.426 2.426 0 0 0 3.42 0l6.58-6.58a2.426 2.426 0 0 0 0-3.42z',
    'M7 7.5a0.5 0.5 0 1 0 1 0a0.5 0.5 0 1 0 -1 0Z',
  ]);
  static const thumbsDown = LucideIcon('thumbs-down', [
    'M9 18.12 10 14H4.17a2 2 0 0 1-1.92-2.56l2.33-8A2 2 0 0 1 6.5 2H20a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-2.76a2 2 0 0 0-1.79 1.11L12 22a3.13 3.13 0 0 1-3-3.88Z',
    'M17 14V2',
  ]);
  static const thumbsUp = LucideIcon('thumbs-up', [
    'M15 5.88 14 10h5.83a2 2 0 0 1 1.92 2.56l-2.33 8A2 2 0 0 1 17.5 22H4a2 2 0 0 1-2-2v-8a2 2 0 0 1 2-2h2.76a2 2 0 0 0 1.79-1.11L12 2a3.13 3.13 0 0 1 3 3.88Z',
    'M7 10v12',
  ]);
  static const timer = LucideIcon('timer', ['M10 2L14 2', 'M12 14L15 11', 'M4 14a8 8 0 1 0 16 0a8 8 0 1 0 -16 0Z']);
  static const trash2 = LucideIcon('trash-2', [
    'M10 11v6',
    'M14 11v6',
    'M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6',
    'M3 6h18',
    'M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2',
  ]);
  static const trendingDown = LucideIcon('trending-down', ['M16 17h6v-6', 'm22 17-8.5-8.5-5 5L2 7']);
  static const triangleAlert = LucideIcon('triangle-alert', [
    'm21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3',
    'M12 9v4',
    'M12 17h.01',
  ]);
  static const unlink = LucideIcon('unlink', [
    'm18.84 12.25 1.72-1.71h-.02a5.004 5.004 0 0 0-.12-7.07 5.006 5.006 0 0 0-6.95 0l-1.72 1.71',
    'm5.17 11.75-1.71 1.71a5.004 5.004 0 0 0 .12 7.07 5.006 5.006 0 0 0 6.95 0l1.71-1.71',
    'M8 2L8 5',
    'M2 8L5 8',
    'M16 19L16 22',
    'M19 16L22 16',
  ]);
  static const upload = LucideIcon('upload', [
    'M12 3v12',
    'm17 8-5-5-5 5',
    'M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4',
  ]);
  static const userRound = LucideIcon('user-round', ['M7 8a5 5 0 1 0 10 0a5 5 0 1 0 -10 0Z', 'M20 21a8 8 0 0 0-16 0']);
  static const userRoundPlus = LucideIcon('user-round-plus', [
    'M2 21a8 8 0 0 1 13.292-6',
    'M5 8a5 5 0 1 0 10 0a5 5 0 1 0 -10 0Z',
    'M19 16v6',
    'M22 19h-6',
  ]);
  static const wallet = LucideIcon('wallet', [
    'M19 7V4a1 1 0 0 0-1-1H5a2 2 0 0 0 0 4h15a1 1 0 0 1 1 1v4h-3a2 2 0 0 0 0 4h3a1 1 0 0 0 1-1v-2a1 1 0 0 0-1-1',
    'M3 5v14a2 2 0 0 0 2 2h15a1 1 0 0 0 1-1v-4',
  ]);
  static const wifiOff = LucideIcon('wifi-off', [
    'M12 20h.01',
    'M8.5 16.429a5 5 0 0 1 7 0',
    'M5 12.859a10 10 0 0 1 5.17-2.69',
    'M19 12.859a10 10 0 0 0-2.007-1.523',
    'M2 8.82a15 15 0 0 1 4.177-2.643',
    'M22 8.82a15 15 0 0 0-11.288-3.764',
    'm2 2 20 20',
  ]);
  static const x = LucideIcon('x', ['M18 6 6 18', 'm6 6 12 12']);
  static const zap = LucideIcon('zap', [
    'M15.914 4a1.5 1.5 0 00-2.474-1.561l-9 9A1.5 1.5 0 005.5 14h4.002a.5.5 0 01.471.666L8.086 20a1.5 1.5 0 002.475 1.56l9-9A1.5 1.5 0 0018.5 10h-3.997a.5.5 0 01-.472-.667z',
  ]);

  static const all = [
    arrowDownLeft,
    arrowLeft,
    arrowRight,
    arrowUpDown,
    arrowUpLeft,
    badgeCheck,
    badgeDollarSign,
    ban,
    banknote,
    bell,
    bookOpen,
    cable,
    calendar,
    camera,
    check,
    checkCheck,
    chevronDown,
    chevronRight,
    chevronUp,
    chevronsUpDown,
    circleAlert,
    circleCheck,
    circleDashed,
    circleQuestionMark,
    circleX,
    clipboardList,
    clock,
    coins,
    copy,
    creditCard,
    delete,
    download,
    externalLink,
    eye,
    eyeOff,
    fileArchive,
    fileDown,
    fileText,
    fingerprintPattern,
    flashlight,
    globe,
    hash,
    headset,
    history,
    hourglass,
    house,
    image,
    inbox,
    info,
    keyRound,
    keyboard,
    landmark,
    languages,
    layoutGrid,
    link,
    listOrdered,
    lock,
    lockKeyhole,
    logIn,
    logOut,
    mail,
    megaphone,
    messageCircle,
    messageCircleQuestionMark,
    mic,
    minus,
    moon,
    packageOpen,
    paperclip,
    pencil,
    play,
    plus,
    receipt,
    refreshCw,
    rotateCcw,
    scanLine,
    search,
    searchX,
    send,
    server,
    settings,
    share2,
    shield,
    shieldAlert,
    shieldCheck,
    shoppingCart,
    slidersHorizontal,
    smartphone,
    store,
    sun,
    tag,
    thumbsDown,
    thumbsUp,
    timer,
    trash2,
    trendingDown,
    triangleAlert,
    unlink,
    upload,
    userRound,
    userRoundPlus,
    wallet,
    wifiOff,
    x,
    zap,
  ];
}
