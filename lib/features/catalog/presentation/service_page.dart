import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/catalog/presentation/service_about.dart';
import 'package:imei_hub/features/catalog/presentation/service_bar.dart';
import 'package:imei_hub/features/catalog/presentation/service_head.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The page of one service: what it does, what an order needs, the price of whoever looks, and the way to the order.
///
/// With [known], a service that was already on screen, its picture, name and price are there at once; [heroTag] is the tag of
/// the picture that flies here. [imei] and [quantity] go along to the order.
class ServicePage extends ConsumerStatefulWidget {
  const ServicePage({required this.slug, super.key, this.known, this.imei, this.quantity, this.heroTag});

  final String slug;
  final Service? known;
  final String? imei;
  final int? quantity;
  final Object? heroTag;

  @override
  ConsumerState<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends ConsumerState<ServicePage> {
  static const _loading = 'Loading the service';

  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _share() =>
      unawaited(ref.read(phoneProvider).shareText(ref.read(appLinksProvider).serviceAddress(widget.slug).toString()));

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountProvider);
    // The country of a customer decides the tax. A merchant's price has none.
    final country = account == null || account.family.isMerchant || account.country.isEmpty ? null : account.country;
    final page = servicePageProvider((slug: widget.slug, buyerCountry: country, region: null));
    final answer = ref.watch(page);
    void readAgain() => ref.invalidate(page);

    final detail = answer.value;
    if (answer.hasValue && detail == null) return const _NotOnSale();
    final service = detail?.service ?? widget.known;
    final refused = isRefusedAddress(widget.slug, answer.error);
    if (service == null && answer.hasError) {
      return _MessagePage(child: refused ? const _Refused() : FailureMessage(answer.error!, onRetry: readAgain));
    }

    final heroTag = widget.known == null ? null : widget.heroTag;
    final photo = widget.known != null && photoFlies(widget.known!);
    final dark = service != null && !hasPhoto(service);
    return AppPage(
      bottom: service == null
          ? const ServiceBarBones()
          : ServiceBar(
              service,
              perUnit: detail != null && detail.quantity.mode is! SingleQuantity,
              readable: !refused,
              imei: widget.imei,
              quantity: widget.quantity,
            ),
      child: Stack(
        children: [
          Positioned.fill(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.only(bottom: 24),
              child: LoadingSwap(
                ready: service != null,
                waiting: const Breathing(label: _loading, child: _Bones()),
                child: service == null
                    ? const SizedBox.shrink()
                    : ServiceSheet(
                        picture: ServicePicture(service, heroTag: photo ? heroTag : null),
                        plate: ServicePlate(service, heroTag: photo ? null : heroTag),
                        badges: serviceBadges(service),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ServiceNames(service),
                            AfterFlight(
                              child: Loaded(
                                answer.whenData((detail) => detail!),
                                waiting: const Breathing(label: _loading, child: ServiceAboutBones()),
                                onRetry: readAgain,
                                failure: (failure) => Padding(
                                  padding: const EdgeInsets.only(top: 20),
                                  child: refused
                                      ? const PartMessage(
                                          icon: LucideIcons.fileText,
                                          title: 'No description to show',
                                          text: 'The details of this service cannot be shown in the app yet.',
                                        )
                                      : PartMessage.failure(
                                          failure,
                                          title: failure is NetworkFailure ? 'You are offline' : 'This did not work',
                                          onRetry: readAgain,
                                        ),
                                ),
                                builder: (detail) => Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    ServiceAbout(detail),
                                    SameCategory(detail.service, imei: widget.imei),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
          _StatusGround(_scroll),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 12,
            right: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OnPictureButton(
                  LucideIcons.arrowLeft,
                  label: 'Back',
                  dark: dark,
                  onTap: () => Navigator.maybePop(context),
                ),
                OnPictureButton(LucideIcons.share2, label: 'Share', size: 20, dark: dark, onTap: _share),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Covers the page under the signs of the status bar once the picture has moved away from there.
class _StatusGround extends StatelessWidget {
  const _StatusGround(this.scroll);

  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.paddingOf(context).top + 60;
    final sheet = ServiceSheet.topOf(context);
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: height,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: scroll,
          builder: (context, child) {
            final reached = scroll.hasClients ? (scroll.offset - sheet + height) / 28 : 0.0;
            return Opacity(opacity: reached.clamp(0, 1), child: child);
          },
          child: ColoredBox(color: context.colors.page),
        ),
      ),
    );
  }
}

/// The whole page in grey, for a service that is only known by its address.
class _Bones extends StatelessWidget {
  const _Bones();

  @override
  Widget build(BuildContext context) => ServiceSheet(
    picture: ColoredBox(color: context.colors.boneWide),
    plate: DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.bone,
        borderRadius: BorderRadius.circular(23),
        boxShadow: [BoxShadow(color: context.colors.page, spreadRadius: 4)],
      ),
    ),
    badges: const [Bone(width: 72, height: 24)],
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [ServiceNamesBones(), ServiceAboutBones()],
    ),
  );
}

/// One message in the middle of the page, with the way back over it.
class _MessagePage extends StatelessWidget {
  const _MessagePage({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AppPage(
    bar: const TopBar('Service'),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppPage.side),
      child: RiseIn(child: child),
    ),
  );
}

/// The API takes no question about this service ([isRefusedAddress]).
class _Refused extends StatelessWidget {
  const _Refused();

  @override
  Widget build(BuildContext context) => StageMessage(
    icon: LucideIcons.fileText,
    title: 'This service cannot be shown in the app yet',
    text: 'Our team will tell you about it and help you to order it.',
    actions: [
      AppButton(
        'Contact support',
        kind: ButtonKind.stage,
        onTap: () => Go.of(context).to(const AppDestination.support()),
      ),
      AppButton(
        'Browse services',
        kind: ButtonKind.stageQuiet,
        onTap: () => Go.of(context).to(const AppDestination.services()),
      ),
    ],
  );
}

/// The shop took the service off its list, or never had one at this address.
class _NotOnSale extends StatelessWidget {
  const _NotOnSale();

  @override
  Widget build(BuildContext context) => _MessagePage(
    child: StageMessage(
      icon: LucideIcons.packageOpen,
      title: 'This service is not available right now',
      text: 'It is no longer listed. Browse our services to find an alternative.',
      actions: [
        AppButton(
          'Browse services',
          kind: ButtonKind.stage,
          onTap: () => Go.of(context).to(const AppDestination.services()),
        ),
      ],
    ),
  );
}
