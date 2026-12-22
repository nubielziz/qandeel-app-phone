import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

/// The shape of an order while it is read.
class OrderWaiting extends StatelessWidget {
  const OrderWaiting(this.title, {super.key});

  static const _ring = 214.0;

  final String title;

  static Widget _shape(double width, double height, {double? radius}) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(color: AppColors.stageQuiet, borderRadius: BorderRadius.circular(radius ?? height / 2)),
  );

  @override
  Widget build(BuildContext context) => AppPage(
    child: AnnotatedRegion(
      value: systemBars(context, overDark: true, ground: context.colors.page),
      child: ListView(
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          Stage(
            radius: Stage.headCorners,
            child: Column(
              children: [
                TopBar(title, color: AppColors.onStage),
                Breathing(
                  label: 'Loading the order',
                  child: SizedBox(
                    height: _ring + 60,
                    child: Column(
                      children: [
                        const SizedBox(height: 12),
                        Container(
                          width: 150,
                          height: 150,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.stageQuiet, width: 10),
                          ),
                          child: _shape(80, 80, radius: 24),
                        ),
                        const SizedBox(height: 26),
                        _shape(200, 18),
                        const SizedBox(height: 14),
                        _shape(260, 11),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppPage.side, 14, AppPage.side, 0),
            child: ExcludeSemantics(
              child: Surface(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                child: Column(
                  children: [
                    for (final width in const [130.0, 100.0, 150.0, 110.0])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 22),
                        child: Row(
                          children: [
                            const Bone(width: 22, height: 22),
                            const SizedBox(width: 12),
                            Bone(width: width),
                            const Spacer(),
                            const Bone(width: 52),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The page of an order that could not be read, or that there is not.
class OrderNotShown extends ConsumerWidget {
  const OrderNotShown(this.title, {required this.failure, required this.onRetry, super.key});

  final String title;

  /// Null when the shop knows no such order.
  final Object? failure;
  final VoidCallback onRetry;

  /// Whether the shop answered that there is no such order, or that the link names none.
  static bool _isMissing(Object? failure) => switch (failure) {
    null => true,
    ApiFailure(:final status) => status == 404 || status == 422,
    _ => false,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void toOrders() => Go.of(context).to(const AppDestination.orders());
    final failure = this.failure;
    return AppPage(
      bar: TopBar(title),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(AppPage.side, 8, AppPage.side, 24 + MediaQuery.paddingOf(context).bottom),
        child: failure == null || _isMissing(failure)
            ? StageMessage(
                icon: LucideIcons.searchX,
                title: 'We could not find this order',
                text: [
                  'The link may be incomplete or no longer valid.',
                  if (!ref.watch(signedOutProvider)) 'Your orders are listed in your account.',
                ].join(' '),
                actions: [AppButton('Back to my orders', kind: ButtonKind.stage, onTap: toOrders)],
              )
            : FailureMessage(
                failure,
                onRetry: onRetry,
                actions: [AppButton('Back to my orders', kind: ButtonKind.stageQuiet, onTap: toOrders)],
              ),
      ),
    );
  }
}
