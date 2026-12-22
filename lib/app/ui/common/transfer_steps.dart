import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/device/file_choice.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/drawn_icon.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/remark.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/files/domain/file_size.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:material_ui/material_ui.dart' show SelectionArea;

/// "InstaPay, manual transfer", as much of it as is known and as the name does not say itself.
String methodLine(String name, MethodKind kind) => switch (kind) {
  MethodKind.manual when name.toLowerCase().contains('transfer') => name,
  MethodKind.manual => '$name, manual transfer',
  MethodKind.automatic => '$name, online payment',
  MethodKind.unknown => name,
};

/// The page around a payment: a pull reads it again, and it ends with what there is to do.
class PaymentFrame extends StatelessWidget {
  const PaymentFrame(
    this.title, {
    required this.button,
    required this.refusal,
    required this.onRefresh,
    required this.child,
    super.key,
  });

  final String title;

  /// Null while there is nothing to do.
  final Widget? button;
  final Refusal? refusal;
  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final below = button == null ? MediaQuery.paddingOf(context).bottom : 0.0;
    return AppPage(
      bar: TopBar(title),
      child: FormFrame.around(
        refusal: refusal,
        button: button,
        scroll: (end) => PullToRefresh(
          onRefresh: onRefresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(padding: EdgeInsets.fromLTRB(AppPage.side, 4, AppPage.side, 24 + below), child: child),
                ?end,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The head of a payment on a dark stage: its amount, how it stands, and the ring that goes on with it around the picture of the
/// method.
class PaymentHead extends ConsumerWidget {
  const PaymentHead({
    required this.amount,
    required this.line,
    required this.badge,
    required this.stage,
    super.key,
    this.methodId,
    this.code,
    this.type = MethodType.unknown,
    this.mark = true,
  });

  final Money amount;
  final String line;

  /// How the payment stands, in a word.
  final StateBadge badge;

  /// The same as the ring tells it.
  final OrbitStage stage;

  /// What [UsedMethodPicture] needs to show the method.
  final int? methodId;
  final String? code;
  final MethodType type;

  /// False where nobody refused the payment although its ring ends without a result: no cross stands on its plate.
  final bool mark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final soft = context.colors.stageInkSoft;
    return _PaymentStage(
      refused: stage == OrbitStage.rejected,
      orbit: OrderOrbit(
        size: _PaymentStage.ring,
        stage: stage,
        // The way of a payment that goes on is drawn when the page opens. One that is over is no news any more.
        from: stage.isOver ? null : 0,
        mark: mark,
        fills: true,
        child: UsedMethodPicture(methodId, size: Plate.sizeIn(_PaymentStage.ring), code: code, type: type, lit: true),
      ),
      words: [
        AnimatedSwitcher(
          duration: context.motion(Motion.change),
          // The new word fades in where it will stand; the one that leaves is no longer read out.
          layoutBuilder: (current, previous) => Stack(
            alignment: context.largeText ? Alignment.topCenter : AlignmentDirectional.topStart,
            children: [
              for (final word in previous) ExcludeSemantics(child: word),
              ?current,
            ],
          ),
          child: _PaymentState(badge, key: ValueKey(badge.label)),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(moneyText(ref, amount), style: AppType.largeTitle.tabular),
        ),
        Text(
          line,
          textAlign: context.largeText ? TextAlign.center : TextAlign.start,
          style: AppType.small.copyWith(color: soft),
        ),
      ],
    );
  }
}

/// How a payment stands, in gold while it goes on or went well. The icon says it too.
class _PaymentState extends StatelessWidget {
  const _PaymentState(this.badge, {super.key});

  final StateBadge badge;

  @override
  Widget build(BuildContext context) {
    final StateBadge(:label, :tone, :icon) = badge;
    final ink = tone == Tone.quiet || tone == Tone.danger ? context.colors.stageInkSoft : AppColors.gold;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        if (icon != null) AppIcon(icon, size: 14, stroke: 2.4, color: ink),
        Flexible(
          child: Text(label, style: AppType.smallStrong.copyWith(color: ink)),
        ),
      ],
    );
  }
}

/// The dark card of a payment: a ring and the words beside it, or under it when the text is large.
class _PaymentStage extends StatelessWidget {
  const _PaymentStage({required this.orbit, required this.words, this.refused = false});

  /// How wide the ring is.
  static const ring = 118.0;
  static const _side = 8.0;
  static const _above = 5.0;

  final Widget orbit;
  final List<Widget> words;

  /// Whether the light of the ring goes out.
  final bool refused;

  @override
  Widget build(BuildContext context) {
    final beside = !context.largeText;
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: beside ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      spacing: 3,
      children: words,
    );
    return LayoutBuilder(
      builder: (context, room) => Between(
        on: refused,
        duration: Motion.ring,
        builder: (context, refused, child) => Stage(
          radius: BorderRadius.circular(22),
          glowHeight: 90,
          glowStrength: 0.34 - 0.14 * refused,
          edge: false,
          ringLight: RingLight(
            centre: Offset(beside ? _side + ring / 2 : room.maxWidth / 2, _above + ring / 2),
            radius: 112,
            strength: 0.16 * (1 - refused),
          ),
          child: child!,
        ),
        child: beside
            ? Padding(
                padding: const EdgeInsets.fromLTRB(_side, _above, 16, _above),
                child: Row(
                  children: [
                    orbit,
                    const SizedBox(width: 12),
                    Expanded(child: text),
                  ],
                ),
              )
            : Padding(
                padding: const EdgeInsets.fromLTRB(20, _above, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: orbit),
                    text,
                  ],
                ),
              ),
      ),
    );
  }
}

/// One numbered step of a payment by transfer, on its own card.
class TransferStep extends StatelessWidget {
  const TransferStep({required this.number, required this.title, required this.text, required this.child, super.key});

  final int number;
  final String title;
  final String text;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Surface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: colors.step),
                  child: Text(
                    '$number',
                    textScaler: TextScaler.noScaling,
                    style: AppType.smallStrong.copyWith(fontWeight: FontWeight.w700, color: colors.onStep),
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Heading(
                      // A line as high as the circle beside it.
                      Text(title, style: AppType.subheading.copyWith(height: 26 / AppType.subheading.fontSize!)),
                      label: 'Step $number: $title',
                    ),
                    const SizedBox(height: 1),
                    Text(text, style: AppType.small.copyWith(color: colors.inkSoft)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// The transfer details staff wrote, as plain text. A long press takes a part of them, the button all of them.
class TransferDetails extends StatefulWidget {
  const TransferDetails(this.instructions, {super.key});

  final String instructions;

  @override
  State<TransferDetails> createState() => _TransferDetailsState();
}

class _TransferDetailsState extends State<TransferDetails> {
  Timer? _forget;
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.instructions));
    if (!mounted) return;
    _forget?.cancel();
    _forget = Timer(Motion.notice, () => setState(() => _copied = false));
    setState(() => _copied = true);
  }

  @override
  void dispose() {
    _forget?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        decoration: BoxDecoration(color: context.colors.sunken, borderRadius: BorderRadius.circular(16)),
        child: SelectionArea(
          child: Text(
            widget.instructions,
            style: AppType.body.copyWith(fontWeight: FontWeight.w500, height: 25 / AppType.body.fontSize!),
          ),
        ),
      ),
      const SizedBox(height: 10),
      // Only a node with words of its own is read out, so the button itself is live.
      MergeSemantics(
        child: Semantics(
          liveRegion: _copied,
          child: AppButton(
            _copied ? 'Copied' : 'Copy instructions',
            icon: _copied ? LucideIcons.check : LucideIcons.copy,
            kind: ButtonKind.outline,
            small: true,
            onTap: _copy,
          ),
        ),
      ),
    ],
  );
}

/// The step that takes the receipt of a transfer and its reference.
class ReceiptStep extends StatelessWidget {
  const ReceiptStep({
    required this.slot,
    required this.reference,
    required this.boxes,
    required this.onChanged,
    super.key,
    this.fileError,
    this.referenceError,
    this.enabled = true,
  });

  final UploadSlot slot;
  final TextEditingController reference;

  /// Leads to the file or to the reference when it was refused.
  final FormBoxes boxes;

  /// Another file or another reference: what was refused before no longer counts.
  final VoidCallback onChanged;
  final String? fileError;
  final String? referenceError;

  /// False while the receipt is being sent.
  final bool enabled;

  @override
  Widget build(BuildContext context) => TransferStep(
    number: 2,
    title: 'Upload your receipt',
    text: 'PDF, JPEG or PNG, up to ${formatFileSize(slot.use.maxBytes)}.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        boxes.box(
          'fileId',
          ReceiptBox(slot: slot, error: fileError, attempt: boxes.attempt, enabled: enabled, onChanged: onChanged),
        ),
        const SizedBox(height: 16),
        boxes.box(
          'reference',
          AppField(
            label: 'Reference',
            optional: true,
            controller: reference,
            focus: boxes.focusOf('reference'),
            hint: 'As shown on the receipt',
            error: referenceError,
            attempt: boxes.attempt,
            enabled: enabled,
            action: TextInputAction.done,
            formatters: [LengthLimitingTextInputFormatter(64)],
            onChanged: (_) => onChanged(),
          ),
        ),
      ],
    ),
  );
}

/// The place of the receipt: two ways to bring a file, then the file itself with its upload.
class ReceiptBox extends ConsumerStatefulWidget {
  const ReceiptBox({
    required this.slot,
    required this.onChanged,
    super.key,
    this.error,
    this.attempt = 0,
    this.enabled = true,
  });

  final UploadSlot slot;
  final VoidCallback onChanged;

  /// Why the shop refused the file when the receipt was sent.
  final String? error;
  final int attempt;
  final bool enabled;

  @override
  ConsumerState<ReceiptBox> createState() => _ReceiptBoxState();
}

class _ReceiptBoxState extends ConsumerState<ReceiptBox> {
  /// The chosen file while it goes up, for its name and for another try. After that the app lets go of it.
  UploadFile? _file;
  bool _choosing = false;

  FileUploadController get _upload => ref.read(fileUploadProvider(widget.slot).notifier);

  Future<void> _take(Future<UploadFile?> Function(FileChoice choice) choose) async {
    if (_choosing) return;
    _choosing = true;
    try {
      final file = await takeFrom(context, ref, choose);
      if (file == null || !mounted) return;
      widget.onChanged();
      _send(file);
    } finally {
      _choosing = false;
    }
  }

  void _send(UploadFile file) {
    setState(() => _file = file);
    unawaited(_upload.upload(file));
  }

  void _remove() {
    widget.onChanged();
    _upload.remove();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    ref.listen(fileUploadProvider(widget.slot), (_, upload) {
      if (upload is! UploadRunning && upload is! UploadFailed) _file = null;
    });
    final upload = ref.watch(fileUploadProvider(widget.slot));
    final name = _file?.name ?? 'Your file';
    final error = switch (upload) {
      UploadRefused(:final issue) => issueText(issue.code),
      _ => widget.error,
    };
    final onRemove = widget.enabled ? _remove : null;
    return Shake(
      signal: error == null ? null : (error, widget.attempt, upload),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSwitcher(
            duration: context.motion(Motion.change),
            reverseDuration: context.motion(Motion.exit),
            layoutBuilder: (current, previous) =>
                Stack(alignment: Alignment.topCenter, children: [...leaving(previous), ?current]),
            child: switch (upload) {
              UploadIdle() || UploadRefused() => _Sources(
                onPhoto: () => _take((choice) => choice.takePhoto()),
                onFile: () => _take((choice) async => (await choice.pickFiles(mimeTypes: documentKinds)).firstOrNull),
              ),
              UploadRunning(:final sent, :final total) => _ChosenFile(
                key: const ValueKey('running'),
                name: name,
                note: 'Uploading… ${_percent(sent, total)}%',
                leading: OrbitSpinner(size: 24, color: colors.accentInk),
                tone: Tone.accent,
                progress: _percent(sent, total) / 100,
                onRemove: onRemove,
              ),
              UploadDone(:final file) => _ChosenFile(
                key: const ValueKey('done'),
                name: file.name,
                note: 'Ready to send',
                leading: DrawnIcon(LucideIcons.circleCheck, color: colors.success),
                tone: Tone.success,
                onRemove: onRemove,
              ),
              UploadFailed(:final failure) => _ChosenFile(
                key: const ValueKey('failed'),
                name: name,
                note: failureText(failure),
                leading: AppIcon(LucideIcons.circleAlert, color: colors.danger),
                tone: Tone.danger,
                onRetry: _file == null ? null : () => _send(_file!),
                onRemove: onRemove,
              ),
            },
          ),
          Remark(error: error, padding: const EdgeInsets.only(top: 9)),
        ],
      ),
    );
  }

  static int _percent(int sent, int total) => total <= 0 ? 0 : (100 * sent ~/ total).clamp(0, 100);
}

class _Sources extends StatelessWidget {
  const _Sources({required this.onPhoto, required this.onFile});

  final VoidCallback onPhoto;
  final VoidCallback onFile;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _Source('Take a photo', icon: LucideIcons.camera, onTap: onPhoto),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _Source('Choose file', icon: LucideIcons.fileText, onTap: onFile),
        ),
      ],
    ),
  );
}

class _Source extends StatelessWidget {
  const _Source(this.label, {required this.icon, required this.onTap});

  final String label;
  final LucideIcon icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      onTap: onTap,
      child: CustomPaint(
        painter: _Dashes(colors.control),
        child: Container(
          constraints: const BoxConstraints(minHeight: _ChosenFile.height),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIcon(icon, color: colors.accentInk),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: AppType.smallStrong.copyWith(color: colors.accentInk),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The dashed outline of a place that waits for a file.
class _Dashes extends CustomPainter {
  const _Dashes(this.color);

  static const _width = 1.5;
  static const _dash = 4.0;
  static const _gap = 3.0;

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(_width / 2),
      const Radius.circular(16 - _width / 2),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width
      ..color = color;
    for (final line in (Path()..addRRect(outline)).computeMetrics()) {
      // A whole number of dashes, so that none is cut where the line meets itself.
      final step = line.length / (line.length / (_dash + _gap)).round();
      for (var start = 0.0; start < line.length - _gap; start += step) {
        canvas.drawPath(line.extractPath(start, start + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}

/// A chosen file and how its upload stands, in the place of the two buttons.
class _ChosenFile extends StatelessWidget {
  const _ChosenFile({
    required this.name,
    required this.note,
    required this.leading,
    required this.tone,
    required this.onRemove,
    super.key,
    this.progress,
    this.onRetry,
  });

  static const height = 88.0;

  final String name;
  final String note;
  final Widget leading;
  final Tone tone;
  final double? progress;
  final VoidCallback? onRetry;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (ground, ink) = tone.of(colors);
    return Container(
      constraints: const BoxConstraints(minHeight: height),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              container: true,
              // The percent alone would be read out all the time.
              liveRegion: progress == null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodyStrong.copyWith(color: ink),
                  ),
                  Text(note, style: AppType.small.tabular.copyWith(color: ink)),
                  if (progress case final progress?) ...[
                    const SizedBox(height: 7),
                    _Progress(progress, color: ink, track: colors.surface),
                  ],
                ],
              ),
            ),
          ),
          if (onRetry case final onRetry?)
            AppIconButton(LucideIcons.rotateCcw, label: 'Try again', size: 20, color: ink, onTap: onRetry),
          AppIconButton(LucideIcons.trash2, label: 'Remove file', size: 20, color: ink, onTap: onRemove),
        ],
      ),
    );
  }
}

/// A thin line that fills up. It moves on from where it is with every part that was sent.
class _Progress extends StatelessWidget {
  const _Progress(this.value, {required this.color, required this.track});

  final double value;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(2),
    child: SizedBox(
      height: 4,
      width: double.infinity,
      child: ColoredBox(
        color: track,
        child: TweenAnimationBuilder(
          tween: Tween<double>(end: value),
          duration: context.motion(Motion.change),
          curve: Motion.enterCurve,
          builder: (context, filled, _) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: filled,
            child: ColoredBox(color: color),
          ),
        ),
      ),
    ),
  );
}

/// The button that sends the receipt. Until a file is there it says what is missing.
class SendReceiptButton extends ConsumerWidget {
  const SendReceiptButton({required this.slot, required this.busy, required this.onSend, super.key});

  final UploadSlot slot;
  final bool busy;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final upload = ref.watch(fileUploadProvider(slot));
    final (label, icon) = switch (upload) {
      UploadDone() => ('Send receipt', LucideIcons.send),
      UploadRunning() => ('Uploading your receipt', null),
      _ => ('Add your receipt to continue', null),
    };
    return AppButton(label, icon: icon, busy: busy, onTap: upload is UploadDone ? onSend : null);
  }
}

/// Says how a payment stands, or what comes next, where there is nothing to fill in.
class StateCard extends StatelessWidget {
  const StateCard({
    required this.title,
    required this.text,
    super.key,
    this.icon,
    this.tone = Tone.quiet,
    this.note,
    this.action,
  });

  /// Null while something is on its way: the small ring turns there.
  final LucideIcon? icon;
  final Tone tone;
  final String title;
  final String text;

  /// What staff wrote about it.
  final StaffNote? note;
  final LinkButton? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Surface(
      // The button at the end brings its own room.
      padding: EdgeInsets.fromLTRB(16, 16, 16, action == null ? 16 : 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon case final icon?)
            IconTile(icon, tone: tone, size: 40, iconSize: 20)
          else
            SizedBox.square(
              dimension: 40,
              child: Center(child: OrbitSpinner(color: colors.accentInk)),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppType.subheading),
                      const SizedBox(height: 2),
                      Text(text, style: AppType.body.copyWith(color: colors.inkSoft)),
                    ],
                  ),
                ),
                ?note,
                ?action,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What staff wrote to the person, as plain text, inside a [StateCard].
class StaffNote extends StatelessWidget {
  const StaffNote(this.title, this.text, {super.key});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    decoration: BoxDecoration(color: context.colors.sunken, borderRadius: BorderRadius.circular(14)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppType.smallStrong),
        const SizedBox(height: 2),
        Text(text, style: AppType.body),
      ],
    ),
  );
}

/// How an online payment is followed after its page was opened.
enum PaymentWatch { off, on, over }

/// What an open online payment waits for.
class OnlinePaymentCard extends StatelessWidget {
  const OnlinePaymentCard(this.watch, {required this.outcome, super.key});

  final PaymentWatch watch;

  /// What the payment brings, as the start of a sentence: "Your wallet is credited".
  final String outcome;

  @override
  Widget build(BuildContext context) => switch (watch) {
    PaymentWatch.off => StateCard(
      icon: LucideIcons.creditCard,
      tone: Tone.accent,
      title: 'Finish your payment',
      text: "Pay on the payment provider's page. $outcome as soon as the payment is confirmed.",
    ),
    PaymentWatch.on => const StateCard(
      title: 'Confirming your payment',
      text: 'This usually takes a few seconds. If you paid, your payment will not be lost.',
    ),
    PaymentWatch.over => StateCard(
      icon: LucideIcons.clock,
      tone: Tone.warning,
      title: 'Still waiting for confirmation',
      text: 'We could not confirm the payment yet. You do not need to stay here. $outcome as soon as it is confirmed.',
    ),
  };
}

/// The two things to do about an open online payment: go to its page, or ask whether it arrived.
class OnlinePaymentButtons extends ConsumerStatefulWidget {
  const OnlinePaymentButtons({required this.page, required this.onOpened, required this.onCheck, super.key});

  final Uri page;
  final VoidCallback onOpened;
  final Future<void> Function() onCheck;

  @override
  ConsumerState<OnlinePaymentButtons> createState() => _OnlinePaymentButtonsState();
}

class _OnlinePaymentButtonsState extends ConsumerState<OnlinePaymentButtons> {
  bool _opening = false;
  bool _checking = false;

  Future<void> _open() async {
    // A second tap before the browser is there would open the page twice.
    if (_opening) return;
    _opening = true;
    final notices = NoticeHost.of(context);
    final opened = await ref.read(externalLauncherProvider).openInBrowserTab(widget.page);
    _opening = false;
    if (opened) {
      if (mounted) widget.onOpened();
    } else {
      notices.problem('The payment page could not be opened. Try again.');
      Haptics.refusal();
    }
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    await widget.onCheck();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppButton('Continue to payment', icon: LucideIcons.externalLink, onTap: _open),
      const SizedBox(height: 10),
      AppButton('Check again', icon: LucideIcons.refreshCw, kind: ButtonKind.outline, busy: _checking, onTap: _check),
    ],
  );
}

typedef PaymentFact = ({String name, String value});

/// The numbers and dates of a payment that its head does not say.
class PaymentFacts extends StatelessWidget {
  const PaymentFacts(this.facts, {super.key});

  final List<PaymentFact> facts;

  @override
  Widget build(BuildContext context) => Surface(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Heading(Text('Details', style: AppType.subheading)),
        const SizedBox(height: 2),
        for (final (:name, :value) in facts) ValueRow(name, value),
      ],
    ),
  );
}

/// The cards under the head. When the payment moves on, its new cards fade in where the old ones were.
class PaymentCards extends StatelessWidget {
  const PaymentCards({required this.state, required this.children, super.key});

  /// Another state is another set of cards; a change inside a card does not move the others.
  final Object state;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(Motion.enter),
    reverseDuration: context.motion(Motion.exit),
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.topCenter,
      children: [
        // Cards that leave are no longer read out.
        for (final cards in [...previous, ?current])
          ExcludeSemantics(key: cards.key, excluding: cards != current, child: cards),
      ],
    ),
    child: Column(
      key: ValueKey(state),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: children,
    ),
  );
}

/// The grey shape of a payment by transfer: its head and its two steps.
class PaymentBones extends StatelessWidget {
  const PaymentBones({required this.label, super.key});

  final String label;

  static const _title = Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Bone(width: 26, height: 26),
      SizedBox(width: 11),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 6),
            Bone(width: 136, height: 14),
            SizedBox(height: 11),
            Bone(width: 208),
            SizedBox(height: 4),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Breathing(
    label: label,
    child: Column(
      spacing: 12,
      children: [
        _PaymentStage(
          orbit: const SizedBox.square(
            dimension: _PaymentStage.ring,
            child: Center(child: Bone(width: 56, height: 56, radius: 16, onStage: true)),
          ),
          words: [
            for (final (style, width, height) in [
              (AppType.smallStrong, 112.0, 11.0),
              (AppType.largeTitle, 128.0, 24.0),
              (AppType.small, 150.0, 11.0),
            ])
              SizedBox(
                height: context.lineOf(style),
                child: Center(
                  widthFactor: 1,
                  child: Bone(width: width, height: height, onStage: true),
                ),
              ),
          ],
        ),
        const Surface(
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              _title,
              SizedBox(height: 12),
              Bone(height: 100, radius: 16),
              SizedBox(height: 10),
              Bone(height: 48, radius: 16),
            ],
          ),
        ),
        Surface(
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              _title,
              SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: Bone(height: _ChosenFile.height, radius: 16)),
                  SizedBox(width: 10),
                  Expanded(child: Bone(height: _ChosenFile.height, radius: 16)),
                ],
              ),
              SizedBox(height: 42),
              Bone(height: 52, radius: 14),
            ],
          ),
        ),
      ],
    ),
  );
}
