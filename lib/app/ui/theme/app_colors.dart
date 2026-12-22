import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Every colour of the design by its role, for one theme.
///
/// The app fades from one theme to the other through [lerp], so no widget may pick a colour by the brightness itself.
@immutable
final class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.page,
    required this.surface,
    required this.over,
    required this.sunken,
    required this.line,
    required this.lineStrong,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.control,
    required this.primary,
    required this.accent,
    required this.radio,
    required this.accentInk,
    required this.accentSoft,
    required this.navigationPill,
    required this.navigationInk,
    required this.navigationLine,
    required this.outline,
    required this.disabled,
    required this.disabledLine,
    required this.disabledInk,
    required this.segment,
    required this.segmentChosen,
    required this.onSegmentChosen,
    required this.notice,
    required this.onNotice,
    required this.noticeIcon,
    required this.stage,
    required this.stageRaised,
    required this.stageLine,
    required this.stageInkSoft,
    required this.stageButton,
    required this.onStageButton,
    required this.stageAccent,
    required this.stageLight,
    required this.stageEdge,
    required this.welcome,
    required this.welcomeInkSoft,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.plate,
    required this.plateGlow,
    required this.plateMid,
    required this.plateDeep,
    required this.pictureCentre,
    required this.pictureMid,
    required this.pictureEdge,
    required this.bone,
    required this.boneWide,
    required this.sheen,
    required this.cardShade,
    required this.floatShade,
    required this.floatShadeNear,
    required this.liftShade,
    required this.liftShadeNear,
    required this.orbitGlow,
    required this.step,
    required this.onStep,
    required this.reply,
    required this.sendIdle,
    required this.logoGround,
  });

  static const light = AppColors(
    page: Color(0xfff4f4f5),
    surface: Color(0xffffffff),
    over: Color(0xffffffff),
    sunken: Color(0xffededef),
    line: Color(0xffe4e4e7),
    lineStrong: Color(0xffd4d4d8),
    ink: Color(0xff0b0b0c),
    inkSoft: Color(0xff52525b),
    inkFaint: Color(0xff6b6b74),
    control: Color(0xff8b8b94),
    primary: Color(0xff2468c0),
    accent: Color(0xff2a78d6),
    radio: Color(0xff2468c0),
    accentInk: Color(0xff1c5cab),
    accentSoft: Color(0xffe6effb),
    navigationPill: Color(0xffe6effb),
    navigationInk: Color(0xff2468c0),
    navigationLine: Color(0xffe4e4e7),
    outline: Color(0xffffffff),
    disabled: Color(0xffededef),
    disabledLine: Color(0x00ededef),
    disabledInk: Color(0xff52525b),
    segment: Color(0xffe4e4e7),
    segmentChosen: Color(0xff18181b),
    onSegmentChosen: Color(0xffffffff),
    notice: Color(0xff18181b),
    onNotice: Color(0xffffffff),
    noticeIcon: Color(0xff4ade80),
    stage: Color(0xff111111),
    stageRaised: Color(0xff1e1e21),
    stageLine: Color(0xff2b2b2f),
    stageInkSoft: Color(0xffa1a1aa),
    stageButton: Color(0xffffffff),
    onStageButton: Color(0xff0b0b0c),
    stageAccent: Color(0xff2a78d6),
    stageLight: Color(0x1cffffff),
    stageEdge: Color(0x006da7ec),
    welcome: Color(0xff141416),
    welcomeInkSoft: Color(0xffb4b4bb),
    success: Color(0xff166534),
    successSoft: Color(0xffe9f7ee),
    warning: Color(0xff92400e),
    warningSoft: Color(0xfffef4dd),
    danger: Color(0xff991b1b),
    dangerSoft: Color(0xfffdecec),
    plate: Color(0xffffffff),
    plateGlow: Color(0xffffffff),
    plateMid: Color(0xffffffff),
    plateDeep: Color(0xffffffff),
    pictureCentre: Color(0xffffffff),
    pictureMid: Color(0xffffffff),
    pictureEdge: Color(0xffffffff),
    bone: Color(0xffe4e4e7),
    boneWide: Color(0xffededef),
    sheen: Color(0x00ffffff),
    cardShade: Color(0x0a111111),
    floatShade: Color(0x57111111),
    floatShadeNear: Color(0x24111111),
    liftShade: Color(0x38111111),
    liftShadeNear: Color(0x14111111),
    orbitGlow: Color(0x00fcac04),
    step: Color(0xff0b0b0c),
    onStep: Color(0xffffffff),
    reply: Color(0xffededef),
    sendIdle: Color(0xff71717a),
    logoGround: Color(0xff111111),
  );

  static const dark = AppColors(
    page: Color(0xff0e0f11),
    surface: Color(0xff191a1d),
    over: Color(0xff212226),
    sunken: Color(0xff292a2f),
    line: Color(0xff292a2f),
    lineStrong: Color(0xff383a41),
    ink: Color(0xfff3f3f5),
    inkSoft: Color(0xffb9bbc2),
    inkFaint: Color(0xff9698a1),
    control: Color(0xff6f727b),
    primary: Color(0xff2a6fd0),
    accent: Color(0xff3987e5),
    radio: Color(0xff3987e5),
    accentInk: Color(0xff6da7ec),
    accentSoft: Color(0xff14263d),
    navigationPill: Color(0xff1c3a66),
    navigationInk: Color(0xff6da7ec),
    navigationLine: Color(0xff383a41),
    outline: Color(0xff292a2f),
    disabled: Color(0xff17181b),
    disabledLine: Color(0xff383a41),
    disabledInk: Color(0xff9698a1),
    segment: Color(0xff292a2f),
    segmentChosen: Color(0xfff3f3f5),
    onSegmentChosen: Color(0xff0b0b0c),
    notice: Color(0xfff3f3f5),
    onNotice: Color(0xff0b0b0c),
    noticeIcon: Color(0xff166534),
    stage: Color(0xff060709),
    stageRaised: Color(0xff121317),
    stageLine: Color(0xff292a30),
    stageInkSoft: Color(0xffa3a5ae),
    stageButton: Color(0xff2a6fd0),
    onStageButton: Color(0xffffffff),
    stageAccent: Color(0xff2a6fd0),
    stageLight: Color(0x00ffffff),
    stageEdge: Color(0x996da7ec),
    welcome: Color(0xff060709),
    welcomeInkSoft: Color(0xffb4b4bb),
    success: Color(0xff5bd088),
    successSoft: Color(0xff10301f),
    warning: Color(0xffe6c58c),
    warningSoft: Color(0xff2f2817),
    danger: Color(0xfff58a8a),
    dangerSoft: Color(0xff3a181a),
    plate: Color(0xffe7e8eb),
    plateGlow: Color(0xfffff0cd),
    plateMid: Color(0xffc9cad0),
    plateDeep: Color(0xffa8aab2),
    pictureCentre: Color(0xff3a3c43),
    pictureMid: Color(0xff2a2b30),
    pictureEdge: Color(0xff222327),
    bone: Color(0xff2b2c31),
    boneWide: Color(0xff232428),
    sheen: Color(0x0affffff),
    cardShade: Color(0x00000000),
    floatShade: Color(0xe6000000),
    floatShadeNear: Color(0x00000000),
    liftShade: Color(0xd9000000),
    liftShadeNear: Color(0x00000000),
    orbitGlow: Color(0x80fcac04),
    step: Color(0xff14263d),
    onStep: Color(0xff6da7ec),
    reply: Color(0xff2f3036),
    sendIdle: Color(0xff43454c),
    logoGround: Color(0xff292a2f),
  );

  /// The gold of the logo's ring. Kept for the ring and for what is running now.
  static const gold = Color(0xfffcac04);

  /// The ring of an order that was refused.
  static const spent = Color(0xff77777f);

  static const onGold = Color(0xff0b0b0c);
  static const onPrimary = Color(0xffffffff);
  static const onStage = Color(0xffffffff);

  /// The quiet buttons and the grounds of icons on the stage.
  static const stageQuiet = Color(0x1fffffff);

  /// The small marks on the stage and the lines between its numbers.
  static const stageMark = Color(0x24ffffff);
  static const stageTrack = Color(0x2effffff);

  /// The whole ring around the sign of a message, which nothing runs along.
  static const stageOrbit = Color(0x57ffffff);

  /// The steps of an order on the stage: those that are done, and the rings of those to come.
  static const stageStep = Color(0x29ffffff);
  static const stageStepRest = Color(0x4dffffff);

  /// Under a logo that lies on a photo, and under the ring over the picture of the welcome page.
  static const plateShade = Color(0xb3000000);
  static const ringShade = Color(0x57000000);

  /// Words on the stage that lead somewhere, and those that say what is wrong.
  static const stageLink = Color(0xffa9cbf5);
  static const stageWarning = Color(0xfff7a8a8);

  /// Behind the launch mark: the same in both themes, because the system draws it before the app can know its theme.
  static const launch = Color(0xff111111);

  static const badge = Color(0xffdc2626);
  static const onBadge = Color(0xffffffff);

  /// The round marks on the ring of a finished order.
  static const markDone = Color(0xff16a34a);
  static const markRefused = Color(0xffdc2626);

  /// The green circle with a white tick away from a ring: an order in a list, a connected chat.
  static const done = Color(0xff15803d);

  static const scrim = Color(0x8f000000);

  /// 0 in the light theme and 1 in the dark one, and between them while one fades into the other.
  double get night => stageEdge.a / dark.stageEdge.a;

  final Color page;

  /// Cards and rows.
  final Color surface;

  /// What lies above the page: the navigation, sheets, the bar with the main button.
  final Color over;
  final Color sunken;
  final Color line;
  final Color lineStrong;
  final Color ink;
  final Color inkSoft;
  final Color inkFaint;
  final Color control;
  final Color primary;
  final Color accent;
  final Color radio;
  final Color accentInk;
  final Color accentSoft;
  final Color navigationPill;
  final Color navigationInk;
  final Color navigationLine;
  final Color outline;
  final Color disabled;
  final Color disabledLine;
  final Color disabledInk;
  final Color segment;
  final Color segmentChosen;
  final Color onSegmentChosen;
  final Color notice;
  final Color onNotice;
  final Color noticeIcon;

  /// The dark areas that carry the ring, in both themes.
  final Color stage;
  final Color stageRaised;
  final Color stageLine;
  final Color stageInkSoft;
  final Color stageButton;
  final Color onStageButton;
  final Color stageAccent;
  final Color stageLight;
  final Color stageEdge;

  /// The ground of the Welcome page, into which its picture sinks.
  final Color welcome;
  final Color welcomeInkSoft;

  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;

  /// Behind the logo of a service; in the dark theme lit by the ring.
  final Color plate;
  final Color plateGlow;
  final Color plateMid;
  final Color plateDeep;
  final Color pictureCentre;
  final Color pictureMid;
  final Color pictureEdge;

  /// The grey shapes while content loads.
  final Color bone;
  final Color boneWide;

  /// A thin light on the top edge of dark surfaces, which cannot throw a shadow.
  final Color sheen;
  final Color cardShade;
  final Color floatShade;
  final Color floatShadeNear;
  final Color liftShade;
  final Color liftShadeNear;

  /// The light the ring throws; none in the light theme.
  final Color orbitGlow;

  /// The circle with the number of a step.
  final Color step;
  final Color onStep;

  /// The box of a reply, which lies on [over].
  final Color reply;

  /// The round send button while there is nothing to send.
  final Color sendIdle;

  /// The circle behind the mark of the shop, which is made for a dark ground.
  final Color logoGround;

  List<BoxShadow> get cardShadow => [_shade(cardShade, 1, 2, 0), BoxShadow(color: line, spreadRadius: 1)];

  /// Under the navigation and the notices.
  List<BoxShadow> get floatShadow => [_shade(floatShade, 18, 44, -13), _shade(floatShadeNear, 4, 14, -6)];

  /// Lies on a row under the finger.
  Color get pressed => ink.withValues(alpha: 0.07);

  /// Under the search bar that lies on the edge of the stage.
  List<BoxShadow> get liftShadow => [_shade(liftShade, 14, 32, -12), _shade(liftShadeNear, 2, 6, -2)];

  /// A shadow with the design's blur, which is twice the standard deviation; Flutter counts its radius in another way.
  static BoxShadow _shade(Color color, double down, double blur, double spread) => BoxShadow(
    color: color,
    offset: Offset(0, down),
    blurRadius: math.max(0, (blur / 2 - 0.5) / 0.57735),
    spreadRadius: spread,
  );

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null || identical(this, other)) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      page: mix(page, other.page),
      surface: mix(surface, other.surface),
      over: mix(over, other.over),
      sunken: mix(sunken, other.sunken),
      line: mix(line, other.line),
      lineStrong: mix(lineStrong, other.lineStrong),
      ink: mix(ink, other.ink),
      inkSoft: mix(inkSoft, other.inkSoft),
      inkFaint: mix(inkFaint, other.inkFaint),
      control: mix(control, other.control),
      primary: mix(primary, other.primary),
      accent: mix(accent, other.accent),
      radio: mix(radio, other.radio),
      accentInk: mix(accentInk, other.accentInk),
      accentSoft: mix(accentSoft, other.accentSoft),
      navigationPill: mix(navigationPill, other.navigationPill),
      navigationInk: mix(navigationInk, other.navigationInk),
      navigationLine: mix(navigationLine, other.navigationLine),
      outline: mix(outline, other.outline),
      disabled: mix(disabled, other.disabled),
      disabledLine: mix(disabledLine, other.disabledLine),
      disabledInk: mix(disabledInk, other.disabledInk),
      segment: mix(segment, other.segment),
      segmentChosen: mix(segmentChosen, other.segmentChosen),
      onSegmentChosen: mix(onSegmentChosen, other.onSegmentChosen),
      notice: mix(notice, other.notice),
      onNotice: mix(onNotice, other.onNotice),
      noticeIcon: mix(noticeIcon, other.noticeIcon),
      stage: mix(stage, other.stage),
      stageRaised: mix(stageRaised, other.stageRaised),
      stageLine: mix(stageLine, other.stageLine),
      stageInkSoft: mix(stageInkSoft, other.stageInkSoft),
      stageButton: mix(stageButton, other.stageButton),
      onStageButton: mix(onStageButton, other.onStageButton),
      stageAccent: mix(stageAccent, other.stageAccent),
      stageLight: mix(stageLight, other.stageLight),
      stageEdge: mix(stageEdge, other.stageEdge),
      welcome: mix(welcome, other.welcome),
      welcomeInkSoft: mix(welcomeInkSoft, other.welcomeInkSoft),
      success: mix(success, other.success),
      successSoft: mix(successSoft, other.successSoft),
      warning: mix(warning, other.warning),
      warningSoft: mix(warningSoft, other.warningSoft),
      danger: mix(danger, other.danger),
      dangerSoft: mix(dangerSoft, other.dangerSoft),
      plate: mix(plate, other.plate),
      plateGlow: mix(plateGlow, other.plateGlow),
      plateMid: mix(plateMid, other.plateMid),
      plateDeep: mix(plateDeep, other.plateDeep),
      pictureCentre: mix(pictureCentre, other.pictureCentre),
      pictureMid: mix(pictureMid, other.pictureMid),
      pictureEdge: mix(pictureEdge, other.pictureEdge),
      bone: mix(bone, other.bone),
      boneWide: mix(boneWide, other.boneWide),
      sheen: mix(sheen, other.sheen),
      cardShade: mix(cardShade, other.cardShade),
      floatShade: mix(floatShade, other.floatShade),
      floatShadeNear: mix(floatShadeNear, other.floatShadeNear),
      liftShade: mix(liftShade, other.liftShade),
      liftShadeNear: mix(liftShadeNear, other.liftShadeNear),
      orbitGlow: mix(orbitGlow, other.orbitGlow),
      step: mix(step, other.step),
      onStep: mix(onStep, other.onStep),
      reply: mix(reply, other.reply),
      sendIdle: mix(sendIdle, other.sendIdle),
      logoGround: mix(logoGround, other.logoGround),
    );
  }
}

extension AppColorsOfContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}
