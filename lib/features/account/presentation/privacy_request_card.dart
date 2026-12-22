import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/domain/data_request.dart';

/// One thing to ask the team for. Once they have the request, how it stands takes the place of the button.
class PrivacyRequestCard extends StatelessWidget {
  const PrivacyRequestCard({
    required this.icon,
    required this.tone,
    required this.title,
    required this.text,
    required this.button,
    super.key,
    this.state = const ActionIdle(),
  });

  /// Why a merchant cannot ask for an erasure.
  static const merchantRank =
      'This account has a merchant rank. Ask us to move it to the retail rank first; then you can ask for erasure.';

  final LucideIcon icon;
  final Tone tone;
  final String title;
  final String text;
  final Widget button;

  /// What became of asking, where the account can ask.
  final ActionState<DataRequest> state;

  @override
  Widget build(BuildContext context) {
    final failure = state.failure;
    final request = switch (state) {
      ActionDone(:final value) => value,
      _ => null,
    };
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconTile(icon, tone: tone, size: 42, iconSize: 21, round: false),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Heading(Text(title, style: AppType.subheading)),
                      const SizedBox(height: 4),
                      Text(text, style: AppType.body.copyWith(color: context.colors.inkSoft)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Refusal(
            switch (failure) {
              null => null,
              // The one conflict these requests know: the account got a merchant rank meanwhile.
              ApiFailure(code: ApiCodes.conflict) => merchantRank,
              _ => failureText(failure),
            },
            unsure: failure != null && failure.isOutcomeUnknown
                ? 'Your request may already have reached us. You can ask again: it stays one request.'
                : null,
            reference: failure == null ? null : failureReference(failure),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          ),
          Opening(
            child: request != null
                ? null
                : Container(width: double.infinity, padding: const EdgeInsets.fromLTRB(16, 14, 16, 16), child: button),
          ),
          Opening(
            child: request == null
                ? null
                : Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 16), child: _Receipt(request)),
          ),
        ],
      ),
    );
  }
}

/// How a request stands and by when the team answers it.
class _Receipt extends StatelessWidget {
  const _Receipt(this.request);

  final DataRequest request;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final received = switch (request.kind) {
      DataRequestKind.export => 'Request received: Data export',
      DataRequestKind.erasure => 'Request received: Data deletion',
      // What this app does not know yet, here and below.
      DataRequestKind.unknown => 'Request received',
    };
    final status = switch (request.status) {
      DataRequestStatus.open => const StateBadge('Received', tone: Tone.accent),
      DataRequestStatus.inProgress => const StateBadge(
        'In progress',
        tone: Tone.warning,
        icon: LucideIcons.circleDashed,
      ),
      DataRequestStatus.completed => const StateBadge.completed(),
      DataRequestStatus.rejected => const StateBadge.rejected(),
      DataRequestStatus.unknown => null,
    };
    final strong = AppType.bodyStrong.tabular;
    final facts = [
      if (status != null) ('Status', status),
      ('Requested on', Text(formatDate(request.requestedAt), style: strong)),
      ('We answer by', Text(formatDate(request.dueAt), style: strong)),
    ];
    return Container(
      // With its border 16 at the sides.
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: context.lineOf(AppType.bodyStrong),
                  child: Center(child: AppIcon(LucideIcons.circleCheck, size: 21, stroke: 2.3, color: colors.success)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(received, style: AppType.bodyStrong.copyWith(color: colors.success)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          for (final (index, (label, value)) in facts.indexed) _Fact(label, value, isLast: index == facts.length - 1),
        ],
      ),
    );
  }
}

/// A name with its value beside it, or under it when the text is large.
class _Fact extends StatelessWidget {
  const _Fact(this.name, this.value, {required this.isLast});

  final String name;
  final Widget value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final label = Text(name, style: AppType.body.copyWith(color: colors.inkSoft));
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: isLast
            ? null
            : BoxDecoration(
                border: Border(bottom: BorderSide(color: colors.line)),
              ),
        child: context.largeText
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [label, value])
            : Row(
                children: [
                  Expanded(child: label),
                  const SizedBox(width: 16),
                  value,
                ],
              ),
      ),
    );
  }
}
