import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';

const _pictureSize = 44.0;

/// Logos that bring their own ground or margin, so they fill their plate.
const _fullLogos = {'daftar_cash', 'instapay', 'nowpayments'};

String? _kindOf(PaymentMethod method) => switch (method.kind) {
  MethodKind.manual => 'Manual transfer',
  MethodKind.automatic => 'Online payment',
  MethodKind.unknown => null,
};

/// For how long the money of this method waits before it can be used.
String? _holdOf(PaymentMethod method) => method.holdHours > 0 ? '${formatNumber(method.holdHours)} h hold' : null;

String _feeOf(WidgetRef ref, PaymentMethod method) {
  final parts = [
    if (!method.feePercent.isZero) formatPercent(method.feePercent),
    if (!method.feeFixed.isZero) moneyText(ref, method.feeFixed),
  ];
  return parts.isEmpty ? 'No fee' : 'Fee ${parts.join(' + ')}';
}

class _MethodPicture extends StatelessWidget {
  const _MethodPicture(this.method);

  final PaymentMethod method;

  @override
  Widget build(BuildContext context) => Plate(
    size: _pictureSize,
    line: true,
    fills: method.logoPath == null && _fullLogos.contains(method.preset),
    child: PaymentPicture.of(method),
  );
}

/// How the money is paid in, and the way to another method.
class MethodCard extends StatelessWidget {
  const MethodCard(this.method, {required this.onChange, super.key});

  static const _corners = 18.0;
  static const _padding = EdgeInsets.fromLTRB(11, 10, 14, 10);

  /// Null while none is chosen.
  final PaymentMethod? method;

  /// Null where there is no other method to choose.
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final method = this.method;
    final large = context.largeText;
    final change = onChange == null
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(method == null ? 'Choose' : 'Change', style: AppType.smallStrong.copyWith(color: colors.accentInk)),
              const SizedBox(width: 4),
              AppIcon(LucideIcons.chevronDown, size: 16, color: colors.accentInk),
            ],
          );
    final note = method == null ? 'Choose how to pay' : [?_kindOf(method), ?_holdOf(method)].join(' · ');
    final card = Surface(
      radius: _corners,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 66),
        child: Padding(
          padding: _padding,
          child: Row(
            children: [
              if (method == null)
                Plate(
                  size: _pictureSize,
                  line: true,
                  child: FittedBox(child: AppIcon(LucideIcons.creditCard, color: AppColors.light.inkFaint)),
                )
              else
                _MethodPicture(method),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(method?.name ?? 'Payment method', style: AppType.bodyStrong),
                    if (note.isNotEmpty) Text(note, style: AppType.small.copyWith(color: colors.inkFaint)),
                    if (large) ?change,
                  ],
                ),
              ),
              if (change != null && !large) ...[const SizedBox(width: 12), change],
            ],
          ),
        ),
      ),
    );
    if (onChange == null) return MergeSemantics(child: card);
    return Pressable(onTap: onChange, radius: BorderRadius.circular(_corners), child: card);
  }
}

/// The shape of a [MethodCard] while the methods are read.
class MethodCardBones extends StatelessWidget {
  const MethodCardBones({super.key});

  @override
  Widget build(BuildContext context) => const Breathing(
    label: 'Loading payment methods',
    child: Surface(
      radius: MethodCard._corners,
      padding: MethodCard._padding,
      child: SizedBox(
        height: 46,
        child: Row(
          children: [
            Bone(width: _pictureSize, height: _pictureSize, radius: 13),
            SizedBox(width: 12),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Bone(width: 104), SizedBox(height: 9), Bone(width: 88, height: 10)],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Asks for one of [methods]; null when the sheet was closed. With [onHold] the wallet takes no online payment.
Future<PaymentMethod?> chooseMethod(
  BuildContext context,
  List<PaymentMethod> methods, {
  required PaymentMethod? chosen,
  required bool onHold,
}) => showSheet(
  context,
  label: 'Payment method',
  builder: (context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Semantics(header: true, child: const Text('Payment method', style: AppType.heading)),
        ),
        for (final (index, method) in methods.indexed) ...[
          if (index > 0)
            Container(
              height: 1,
              margin: const EdgeInsets.symmetric(horizontal: 16),
              color: context.colors.navigationLine,
            ),
          _MethodRow(
            method,
            chosen: method.id == chosen?.id,
            usable: method.isUsable(walletOnHold: onHold),
          ),
        ],
      ],
    ),
  ),
);

class _MethodRow extends ConsumerWidget {
  const _MethodRow(this.method, {required this.chosen, required this.usable});

  final PaymentMethod method;
  final bool chosen;
  final bool usable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    Widget dimmed(Widget child) => Opacity(opacity: usable ? 1 : 0.5, child: child);
    return Pressable(
      onTap: usable ? () => Navigator.pop(context, method) : null,
      button: false,
      checked: chosen,
      choice: true,
      row: true,
      radius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 67),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              dimmed(_MethodPicture(method)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    dimmed(Text(method.name, style: AppType.bodyStrong)),
                    Text(
                      usable
                          ? [?_kindOf(method), _feeOf(ref, method), ?_holdOf(method)].join(' · ')
                          : 'Not available while your balance is on hold',
                      style: AppType.small.copyWith(color: usable ? colors.inkFaint : colors.warning),
                    ),
                  ],
                ),
              ),
              if (chosen) ...[
                const SizedBox(width: 12),
                AppIcon(LucideIcons.circleCheck, size: 22, color: colors.accentInk),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
