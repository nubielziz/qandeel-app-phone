import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';

const _pictureSize = 46.0;
const _badgeGap = 4.0;
const _padding = EdgeInsets.fromLTRB(12, 10, 14, 10);

/// The height of a row at the normal text size, without the line under it.
const _height = 74.0;

/// One invoice of the list: how it is paid, its number, its total and its state.
class InvoiceRow extends ConsumerWidget {
  const InvoiceRow(this.invoice, {super.key});

  final Invoice invoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final large = context.largeText;
    final now = ref.read(clockProvider)();
    final total = Text(moneyText(ref, invoice.total), style: AppType.buttonSmall.tabular);
    final badge = switch (invoice.status) {
      InvoiceStatus.open => const StateBadge('Unpaid', tone: Tone.warning),
      InvoiceStatus.paid => const StateBadge('Paid', tone: Tone.success),
      InvoiceStatus.voided => const StateBadge('Void'),
      InvoiceStatus.unknown => null,
    };
    return Pressable(
      onTap: () => Go.of(context).to(AppDestination.invoice(invoice.id)),
      row: true,
      radius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _height),
        child: Padding(
          padding: _padding,
          child: Row(
            children: [
              _Picture(invoice),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Invoice ${invoice.number}', style: AppType.bodyStrong),
                    Text(
                      [formatRelativeTime(invoice.createdAt, now: now), ?invoice.gatewayName].join(' · '),
                      maxLines: large ? null : 1,
                      overflow: large ? null : TextOverflow.ellipsis,
                      style: AppType.small.copyWith(color: colors.inkFaint),
                    ),
                    if (large) ...[
                      const SizedBox(height: _badgeGap),
                      Wrap(
                        spacing: 10,
                        runSpacing: _badgeGap,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [total, ?badge],
                      ),
                    ],
                  ],
                ),
              ),
              if (!large) ...[
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    total,
                    if (badge != null) ...[const SizedBox(height: _badgeGap), badge],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The logo of the payment method; a sheet of paper for an invoice of another kind, or of a method that is no longer offered.
class _Picture extends ConsumerWidget {
  const _Picture(this.invoice);

  /// Logos that bring their own ground or margin, so they fill their plate.
  static const _fullLogos = {'daftar_cash', 'instapay', 'nowpayments'};

  final Invoice invoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final methods = ref.watch(paymentMethodsProvider);
    final method = methods.value?.where((method) => method.id == invoice.gatewayId).firstOrNull;
    // An icon that turns into a logo a moment later would look like a mistake: the plate waits empty.
    final waits = invoice.gatewayId != null && !methods.hasValue && !methods.hasError;
    return Plate(
      size: _pictureSize,
      line: true,
      fills: method != null && method.logoPath == null && _fullLogos.contains(method.preset),
      child: method != null
          ? PaymentPicture.of(method)
          : waits
          ? const SizedBox.expand()
          : Center(child: AppIcon(LucideIcons.fileText, size: 22, color: AppColors.light.inkFaint)),
    );
  }
}

/// The shape of a list of invoices while it is read.
class InvoicesBones extends StatelessWidget {
  const InvoicesBones({super.key});

  @override
  Widget build(BuildContext context) => Breathing(
    label: 'Loading invoices',
    child: RowGroup(
      children: [
        for (var row = 0; row < 6; row++)
          SizedBox(
            height: math.max(
              _height,
              _padding.vertical + context.lineOf(AppType.bodyStrong) + context.lineOf(AppType.small),
            ),
            child: Padding(
              padding: _padding,
              child: Row(
                children: [
                  const Bone(width: _pictureSize, height: _pictureSize, radius: 13),
                  const SizedBox(width: 12),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Bone(width: row.isEven ? 96 : 112),
                      const SizedBox(height: 10),
                      Bone(width: row.isEven ? 128 : 104, height: 10),
                    ],
                  ),
                  const Spacer(),
                  const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [Bone(width: 56, height: 12), SizedBox(height: 8), Bone(width: 50, height: 22)],
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
