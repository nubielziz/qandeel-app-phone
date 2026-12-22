import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/motion/seen.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';
import 'package:imei_hub/features/catalog/domain/own_price.dart';
import 'package:imei_hub/features/catalog/domain/price_notes.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/catalog/presentation/service_head.dart';
import 'package:imei_hub/features/catalog/presentation/service_text.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

/// Everything the shop says about a service below its name.
class ServiceAbout extends ConsumerWidget {
  const ServiceAbout(this.detail, {super.key});

  final ServiceDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final merchant = ref.watch(accountProvider)?.family.isMerchant ?? false;
    // The checkout sells no file services: only a merchant orders one here.
    final ordered = merchant || detail.service.type != ServiceType.file;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (detail.description.isNotEmpty) ...[
            const _Heading('Description'),
            StaffText(detail.description, folds: true),
          ],
          _Needs(detail, merchant: merchant),
          if (ordered) ...[
            const _Heading('How it runs'),
            _Runs(detail.service, merchant: merchant),
            _Prices(detail, merchant: merchant),
          ],
          if (detail.faqs.isNotEmpty) ...[
            const _Heading('Frequently asked questions'),
            RowGroup(children: [for (final faq in detail.faqs) _Question(faq)]),
          ],
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  static const _room = EdgeInsets.only(top: 22, bottom: 10);

  @override
  Widget build(BuildContext context) => Padding(
    padding: _room,
    child: Heading(Text(text, style: AppType.subheading)),
  );
}

/// The boxes of the order form, how many can be ordered and what staff ask the buyer to prepare.
class _Needs extends StatelessWidget {
  const _Needs(this.detail, {required this.merchant});

  final ServiceDetail detail;
  final bool merchant;

  @override
  Widget build(BuildContext context) {
    final ServiceDetail(:service, :fields, :quantity, :requirements) = detail;
    final rows = [
      for (final field in fields)
        _NeedRow(
          icon: _iconOf(field.type),
          title: field.label,
          note: _noteOf(field),
          end: field.required ? 'Required' : 'Optional',
        ),
      if (merchant && service.type == ServiceType.file)
        const _NeedRow(icon: LucideIcons.paperclip, title: 'Input file', note: 'Up to 25 MB', end: 'Required'),
      if (quantity.mode is! SingleQuantity)
        _NeedRow(
          icon: LucideIcons.layoutGrid,
          title: 'Quantity',
          note: [quantity.ruleText, ?service.delivery.stockHint(service.availability, quantity)].join('. '),
        ),
    ];
    if (rows.isEmpty && requirements.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('What you need'),
        if (rows.isNotEmpty) RowGroup(children: rows),
        if (rows.isNotEmpty && requirements.isNotEmpty) const SizedBox(height: 12),
        if (requirements.isNotEmpty) StaffText(requirements),
      ],
    );
  }

  static LucideIcon _iconOf(OrderFieldType type) => switch (type) {
    OrderFieldType.imei => LucideIcons.smartphone,
    OrderFieldType.imeiBulk || OrderFieldType.select => LucideIcons.listOrdered,
    OrderFieldType.text || OrderFieldType.textarea || OrderFieldType.unknown => LucideIcons.pencil,
    OrderFieldType.miLockCode => LucideIcons.lockKeyhole,
    OrderFieldType.number ||
    OrderFieldType.imeisv ||
    OrderFieldType.serial ||
    OrderFieldType.iccid ||
    OrderFieldType.eid ||
    OrderFieldType.meid ||
    OrderFieldType.ecid ||
    OrderFieldType.macAddress ||
    OrderFieldType.boxSn => LucideIcons.hash,
  };

  /// What to type, as the order form checks it. A free text has no rule to tell.
  static String? _noteOf(OrderField field) => switch (field.type) {
    OrderFieldType.imei => '15 digits, type or paste it',
    OrderFieldType.imeiBulk => 'One IMEI per line, up to $maxImeis',
    OrderFieldType.imeisv => '16 digits',
    OrderFieldType.serial => field.required ? '5 to 30 letters and digits' : 'The serial number, if you have it',
    OrderFieldType.iccid => '18 to 22 digits, starting with 89',
    OrderFieldType.eid => '32 digits',
    OrderFieldType.meid => '14 hexadecimal characters, or 18 digits',
    OrderFieldType.ecid => '8 to 16 hexadecimal characters, or up to 20 digits',
    OrderFieldType.macAddress => '12 hexadecimal characters, like AA:BB:CC:DD:EE:FF',
    OrderFieldType.miLockCode => '6 to 64 letters, digits and dashes',
    OrderFieldType.boxSn => '4 to 32 letters, digits and dashes',
    OrderFieldType.number => 'A number',
    OrderFieldType.select => switch (field.options) {
      [] => null,
      final few when few.length <= 3 => few.join(', '),
      final many => 'One of ${many.length} choices',
    },
    OrderFieldType.text || OrderFieldType.textarea || OrderFieldType.unknown => null,
  };
}

class _NeedRow extends StatelessWidget {
  const _NeedRow({required this.icon, required this.title, this.note, this.end});

  final LucideIcon icon;
  final String title;
  final String? note;
  final String? end;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final large = context.largeText;
    final end = this.end == null ? null : Text(this.end!, style: AppType.captionStrong.copyWith(color: colors.inkSoft));
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            IconTile(icon, tone: Tone.accent, size: 38, iconSize: 20, round: false),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: AppType.bodyStrong),
                  if (note case final note?) Text(note, style: AppType.small.copyWith(color: colors.inkFaint)),
                  if (large) ?end,
                ],
              ),
            ),
            if (end != null && !large) ...[const SizedBox(width: 12), end],
          ],
        ),
      ),
    );
  }
}

/// The three steps of an order, from the payment to the result. A ball runs the way once, and lights the sign of each step.
class _Runs extends StatelessWidget {
  const _Runs(this.service, {required this.merchant});

  final Service service;
  final bool merchant;

  @override
  Widget build(BuildContext context) {
    final steps = [
      (LucideIcons.wallet, 'Pay', merchant ? 'Held from your wallet' : 'Securely, at the checkout'),
      (LucideIcons.zap, 'Process', _process),
      (LucideIcons.fileText, 'Result', 'In the app, to copy or share'),
    ];
    if (context.largeText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: _StepsWay.gap,
        children: [for (final step in steps) _Step(step, lit: kAlwaysCompleteAnimation)],
      );
    }
    final colors = context.colors;
    return PlayOnce(
      id: 'service_runs',
      duration: Motion.story,
      builder: (context, way) => CustomPaint(
        foregroundPainter: _StepsWay(way, steps: steps.length, line: colors.lineStrong, ball: colors.accentInk),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: _StepsWay.gap,
            children: [
              for (final (index, step) in steps.indexed)
                Expanded(
                  child: _Step(step, lit: way.drive(CurveTween(curve: _StepsWay.arrival(index, steps.length)))),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String get _process {
    if (service.availability == ServiceAvailability.inStock) return 'From stock, at once';
    if (service.type == ServiceType.file) return 'Handled by our team';
    return 'Starts after the payment';
  }
}

class _Step extends StatelessWidget {
  const _Step(this.step, {required this.lit});

  /// Where the sign stands in the card.
  static const side = 12.0;
  static const sign = 20.0;

  final (LucideIcon, String, String) step;

  /// From grey to the colour of the shop.
  final Animation<double> lit;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (icon, title, text) = step;
    return MergeSemantics(
      child: Surface(
        radius: 18,
        padding: const EdgeInsets.all(side),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedBuilder(
              animation: lit,
              builder: (context, _) =>
                  AppIcon(icon, size: sign, color: Color.lerp(colors.inkFaint, colors.accentInk, lit.value)),
            ),
            const SizedBox(height: 8),
            Text(title, style: AppType.smallStrong),
            const SizedBox(height: 2),
            Text(text, style: AppType.caption.copyWith(color: colors.inkFaint)),
          ],
        ),
      ),
    );
  }
}

/// The line from the sign of one step to the next, and the ball that runs along it.
class _StepsWay extends CustomPainter {
  const _StepsWay(this.way, {required this.steps, required this.line, required this.ball}) : super(repaint: way);

  /// Between two cards.
  static const gap = 10.0;

  /// Between a sign and its line.
  static const _room = 8.0;

  final Animation<double> way;
  final int steps;
  final Color line;
  final Color ball;

  /// When the ball reaches the sign of a step, and how long the sign takes to light up.
  static Curve arrival(int step, int steps) {
    final at = step / (steps - 1) * 0.86;
    return Interval(at, at + 0.14, curve: Motion.enterCurve);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final card = (size.width - (steps - 1) * gap) / steps;
    const y = _Step.side + _Step.sign / 2;
    final paint = Paint()
      ..color = line
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    // Up to the arrival at the last sign.
    final gone = way.value / 0.86 * (steps - 1);
    for (var step = 0; step < steps - 1; step++) {
      final from = Offset(step * (card + gap) + _Step.side + _Step.sign + _room, y);
      final to = Offset((step + 1) * (card + gap) + _Step.side - _room, y);
      canvas.drawLine(from, to, paint);
      final part = gone - step;
      if (part <= 0 || part >= 1) continue;
      canvas.drawCircle(Offset.lerp(from, to, Motion.changeCurve.transform(part))!, 4, Paint()..color = ball);
    }
  }

  @override
  bool shouldRepaint(_StepsWay old) => old.way != way || old.steps != steps || old.line != line || old.ball != ball;
}

/// What the price of one unit does not say: what an order of more costs, and the tax of a customer. A merchant's price has none.
class _Prices extends ConsumerWidget {
  const _Prices(this.detail, {required this.merchant});

  final ServiceDetail detail;
  final bool merchant;

  /// Whether the shop takes no tax anywhere in the country of this customer.
  static bool _isTaxFree(WidgetRef ref) {
    final country = ref.watch(accountProvider)?.country ?? '';
    final rates = ref.watch(shopConfigProvider).value?.taxRates;
    return country.isNotEmpty && rates != null && rates.every((rate) => rate.country != country);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ServiceDetail(:service, :quantity) = detail;
    final unit = switch (ref.watch(ownPriceProvider(service.id))) {
      PublicPrice() => service.price.net,
      OwnPrice(:final price) => price,
      PendingPrice() || UnavailablePrice() || FailedPrice() => null,
    };
    if (unit == null) return const SizedBox.shrink();
    final notes = priceNotes(unit, quantity);
    final tax = merchant || service.price.taxRate.isZero ? null : service.price;
    String units(int count) => '${formatNumber(count)} units';

    final rows = [
      if (notes?.exact case (:final quantity, :final amount)?) (units(quantity), moneyText(ref, amount)),
      if (notes case (from: final from?, exact: _, packs: []))
        ('Smallest order, ${units(quantity.defaultQuantity)}', moneyText(ref, from)),
      for (final (:quantity, :amount) in notes?.packs ?? const <Estimate>[])
        (units(quantity), 'about ${moneyText(ref, amount)}'),
      if (tax != null)
        ('Tax${notes == null ? '' : ' per unit'}, ${formatPercent(tax.taxRate)}', moneyText(ref, tax.tax)),
    ];
    final words = [
      if (notes != null) 'Prices are per unit. The ${merchant ? 'order form' : 'checkout'} shows your exact total.',
      if (tax != null)
        'Tax is added at checkout.'
      else if (!merchant && !_isTaxFree(ref))
        'Tax is added at checkout, based on your country.',
    ];
    if (rows.isEmpty && words.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Price'),
        if (rows.isNotEmpty) ...[
          RowGroup(
            children: [
              for (final (name, value) in rows)
                Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: ValueRow(name, value)),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Text(words.join(' '), style: AppType.small.copyWith(color: context.colors.inkFaint)),
      ],
    );
  }
}

/// A question that opens to its answer.
class _Question extends StatefulWidget {
  const _Question(this.faq);

  final ServiceFaq faq;

  @override
  State<_Question> createState() => _QuestionState();
}

class _QuestionState extends State<_Question> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Pressable(
        onTap: () => setState(() => _open = !_open),
        row: true,
        radius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    expanded: _open,
                    child: Text(widget.faq.question, style: AppType.bodyStrong),
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: context.motion(Motion.change),
                  curve: Motion.changeCurve,
                  child: AppIcon(LucideIcons.chevronDown, size: 20, color: context.colors.inkFaint),
                ),
              ],
            ),
          ),
        ),
      ),
      Opening(
        child: _open
            ? Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: StaffText(widget.faq.answer))
            : null,
      ),
    ],
  );
}

/// The other services of the category, once they are read. Without any the page simply ends.
class SameCategory extends ConsumerStatefulWidget {
  const SameCategory(this.service, {super.key, this.imei});

  final Service service;

  /// Goes along to the page of another service.
  final String? imei;

  @override
  ConsumerState<SameCategory> createState() => _SameCategoryState();
}

class _SameCategoryState extends ConsumerState<SameCategory> {
  static const _most = 10;

  /// This page and the one a card opens show rows of the same services: only the tapped picture may fly.
  late final _place = 'the category of ${widget.service.id}, ${identityHashCode(this)}';

  @override
  Widget build(BuildContext context) {
    final ServiceCategory(:id, :name) = widget.service.category;
    final listed = ref.watch(catalogListProvider(CatalogQuery(categories: [(id: id, name: name)]))).value;
    final others = [...?listed?.items.where((other) => other.id != widget.service.id).take(_most)];
    if (others.isEmpty) return const SizedBox.shrink();
    return RiseIn(
      rises: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
            child: Row(
              children: [
                const Expanded(child: Heading(Text('Same category', style: AppType.heading))),
                const SizedBox(width: 12),
                LinkButton(
                  'View all',
                  icon: LucideIcons.arrowRight,
                  onTap: () => Go.of(context).to(servicesOf(widget.service.category)),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: ServiceCardWidth.gap,
              children: [
                for (final other in others)
                  SizedBox(
                    width: context.largeText ? ServiceCardWidth.large : ServiceCardWidth.usual,
                    child: ServiceTile(other, key: ValueKey(other.id), place: _place, imei: widget.imei),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The measures of the cards that stand in one row that scrolls sideways.
abstract final class ServiceCardWidth {
  static const usual = 168.0;

  /// A large text needs more room beside the edge of the phone.
  static const large = 264.0;
  static const gap = 10.0;
}

/// The grey shapes of [ServiceAbout].
class ServiceAboutBones extends StatelessWidget {
  const ServiceAboutBones({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _HeadingBone(118),
        const RowBones(count: 2),
        const _HeadingBone(96),
        Row(
          spacing: 10,
          children: [
            for (var i = 0; i < 3; i++)
              const Expanded(
                child: Surface(
                  radius: 18,
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    height: 82,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Bone(width: 20, height: 20, radius: 6),
                        SizedBox(height: 13),
                        Bone(width: 48),
                        SizedBox(height: 9),
                        Bone(height: 9),
                        SizedBox(height: 7),
                        FractionallySizedBox(widthFactor: 0.6, child: Bone(height: 9)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class _HeadingBone extends StatelessWidget {
  const _HeadingBone(this.width);

  final double width;

  @override
  Widget build(BuildContext context) => Padding(
    padding: _Heading._room,
    child: SizedBox(
      height: context.lineOf(AppType.subheading),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Bone(width: width, height: 14),
      ),
    ),
  );
}
