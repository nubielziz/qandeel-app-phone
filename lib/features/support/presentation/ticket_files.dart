import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/files/domain/file_size.dart';
import 'package:imei_hub/features/support/application/support_providers.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:material_ui/material_ui.dart';

/// One file of a message: a small picture that opens, or a row that saves the file on the phone.
class TicketFileView extends StatelessWidget {
  const TicketFileView(this.target, {super.key});

  /// A larger picture is only fetched when the person asks for it.
  static const _previewMax = 2 * 1024 * 1024;
  static const _pictures = {'image/jpeg', 'image/png'};

  final TicketFile target;

  @override
  Widget build(BuildContext context) {
    final TicketAttachment(:mimeType, :size) = target.file;
    return _pictures.contains(mimeType) && size <= _previewMax ? _Preview(target) : _FileRow(target);
  }
}

/// Fetches the file once and lets the person keep it.
Future<void> _save(BuildContext context, WidgetRef ref, TicketFile target) async {
  final notices = NoticeHost.of(context);
  final provider = ticketFileProvider(target);
  final file = switch (ref.read(provider)) {
    ActionDone(:final value) => value,
    _ => await ref.read(provider.notifier).download(),
  };
  if (!context.mounted) return;
  if (file != null) return saveFile(context, ref, file);
  if (ref.read(provider).failure case final failure?) {
    notices.problem(failureText(failure));
    Haptics.refusal();
  }
}

class _FileRow extends ConsumerWidget {
  const _FileRow(this.target);

  final TicketFile target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final file = target.file;
    final busy = ref.watch(ticketFileProvider(target).select((state) => state.isRunning));
    final corners = BorderRadius.circular(12);
    final size = formatFileSize(file.size);
    return Pressable(
      onTap: () => unawaited(_save(context, ref, target)),
      busy: busy,
      radius: corners,
      label: '${busy ? 'Fetching' : 'Save'} ${file.name}, $size',
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.fromLTRB(12, 7, 14, 7),
        decoration: BoxDecoration(color: colors.sunken, borderRadius: corners),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 22,
              child: LoadingSwap(
                ready: !busy,
                waiting: OrbitSpinner(size: 22, color: colors.accentInk),
                child: AppIcon(
                  file.mimeType.startsWith('image/') ? LucideIcons.image : LucideIcons.fileText,
                  size: 20,
                  color: colors.inkSoft,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.smallStrong.copyWith(color: colors.ink),
                  ),
                  Text(size, style: AppType.caption.copyWith(color: colors.inkFaint)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A picture of a message at a fixed size, so that nothing moves when it arrives. A tap shows it whole.
class _Preview extends ConsumerStatefulWidget {
  const _Preview(this.target);

  final TicketFile target;

  @override
  ConsumerState<_Preview> createState() => _PreviewState();
}

class _PreviewState extends ConsumerState<_Preview> {
  static const _width = 216.0;
  static const _height = 150.0;

  /// The row stays while the person tries once more from it.
  bool _failed = false;

  /// Where the conversation stands: listened to until the picture is asked for.
  ScrollPosition? _place;
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _place?.removeListener(_ask);
    _place = Scrollable.of(context).position..addListener(_ask);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
  }

  /// Fetches the picture once it is two screens away or nearer: a long conversation would else load all of them when it opens.
  void _ask() {
    if (!mounted || _asked) return;
    final picture = context.findRenderObject()!;
    final there = RenderAbstractViewport.of(picture).getOffsetToReveal(picture, 0).offset;
    if ((there - _place!.pixels).abs() > 2 * _place!.viewportDimension) return;
    _asked = true;
    _place!.removeListener(_ask);
    unawaited(ref.read(ticketFileProvider(widget.target).notifier).download());
  }

  @override
  void dispose() {
    _place?.removeListener(_ask);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ticketFileProvider(widget.target));
    _failed = state is ActionFailed || (_failed && state is! ActionDone);
    final corners = BorderRadius.circular(12);
    if (_failed) {
      return Container(
        width: _width,
        constraints: const BoxConstraints(minHeight: _height),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: context.colors.bone, borderRadius: corners),
        child: _FileRow(widget.target),
      );
    }
    final name = widget.target.file.name;
    final file = state is ActionDone<DownloadedFile> ? state.value : null;
    return Pressable(
      onTap: file == null
          ? null
          : () => Navigator.push(
              context,
              MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => _PicturePage(widget.target)),
            ),
      label: 'Picture $name',
      radius: corners,
      child: ClipRRect(
        borderRadius: corners,
        child: ColoredBox(
          color: context.colors.bone,
          child: SizedBox(
            width: _width,
            height: _height,
            child: LoadingSwap(
              ready: file != null,
              waiting: Center(child: OrbitSpinner(color: context.colors.inkSoft)),
              child: file == null
                  ? const SizedBox.shrink()
                  : _Picture(file.bytes, room: const Size(_width, _height), fit: BoxFit.cover),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bytes of a picture, decoded no larger than [room] needs it.
class _Picture extends StatelessWidget {
  const _Picture(this.bytes, {required this.room, required this.fit, this.label});

  final Uint8List bytes;
  final Size room;
  final BoxFit fit;
  final String? label;

  @override
  Widget build(BuildContext context) {
    // A picture that covers its frame is larger than it on one side.
    final pixels = MediaQuery.devicePixelRatioOf(context) * 2;
    return Image(
      image: ResizeImage(
        MemoryImage(bytes),
        width: (room.width * pixels).ceil(),
        height: (room.height * pixels).ceil(),
        policy: ResizeImagePolicy.fit,
      ),
      width: room.width,
      height: room.height,
      fit: fit,
      semanticLabel: label,
      excludeFromSemantics: label == null,
      gaplessPlayback: true,
      errorBuilder: (context, _, _) => Center(child: AppIcon(LucideIcons.image, color: context.colors.inkFaint)),
    );
  }
}

/// A picture of a message on the whole screen. Two fingers make it larger.
///
/// It reads the file from its provider, which forgets it when the account changes: the page is then empty too.
class _PicturePage extends ConsumerWidget {
  const _PicturePage(this.target);

  final TicketFile target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = switch (ref.watch(ticketFileProvider(target))) {
      ActionDone(:final value) => value,
      _ => null,
    };
    return AppPage(
      color: context.colors.stage,
      overDark: true,
      bar: TopBar(
        target.file.name,
        close: true,
        color: AppColors.onStage,
        actions: [
          AppIconButton(
            LucideIcons.download,
            label: 'Save the picture',
            color: AppColors.onStage,
            onTap: file == null ? null : () => unawaited(saveFile(context, ref, file)),
          ),
        ],
      ),
      child: file == null
          ? const SizedBox.expand()
          : LayoutBuilder(
              builder: (context, room) => InteractiveViewer(
                maxScale: 5,
                child: _Picture(file.bytes, room: room.biggest, fit: BoxFit.contain, label: target.file.name),
              ),
            ),
    );
  }
}
