import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/telegram_controllers.dart';
import 'package:imei_hub/features/account/domain/telegram.dart';
import 'package:imei_hub/features/account/presentation/telegram_content.dart';
import 'package:imei_hub/features/account/presentation/telegram_head.dart';
import 'package:imei_hub/features/catalog/application/home_controllers.dart';
import 'package:imei_hub/features/catalog/domain/home.dart';

/// Connects the account with a Telegram chat: one press makes a link and opens Telegram with it, the person presses Start there,
/// and the page shows the chat when they come back.
class TelegramPage extends ConsumerStatefulWidget {
  const TelegramPage({super.key});

  @override
  ConsumerState<TelegramPage> createState() => _TelegramPageState();
}

class _TelegramPageState extends ConsumerState<TelegramPage> {
  /// The bot of the link that was made here, without its code.
  Uri? _bot;
  bool _checking = false;

  /// What the last press led to, when that is not in a controller. It stays until the next one.
  String? _answer;

  TelegramState? get _state => ref.read(telegramProvider).value;

  void _onState(AsyncValue<TelegramState>? before, AsyncValue<TelegramState> now) {
    if (before?.value.runtimeType != now.value.runtimeType) _answer = null;
    switch (now.value) {
      case TelegramWaiting(:final link):
        _bot = Uri(scheme: link.url.scheme, host: link.url.host, path: link.url.path);
      case TelegramConnected() when before?.value is TelegramWaiting:
        Haptics.success();
      default:
    }
  }

  void _say(String? answer) {
    if (mounted && _answer != answer) setState(() => _answer = answer);
  }

  Future<void> _open(Uri address) async {
    _say(null);
    if (!await ref.read(externalLauncherProvider).openOutside(address)) _say('Telegram could not be opened.');
  }

  /// Makes a link and opens it with the same press.
  Future<void> _connect() async {
    _say(null);
    await ref.read(telegramActionProvider.notifier).connect();
    if (!mounted || ref.read(telegramActionProvider) is! ActionDone<void>) return;
    if (_state case TelegramWaiting(:final link)) await _open(link.url);
  }

  /// Reads the connection again because the person asks.
  Future<void> _check() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _answer = null;
    });
    final failure = await ref.read(telegramProvider.notifier).refresh();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _answer = failure != null
          ? failureText(failure)
          : _state is TelegramWaiting
          ? 'Not connected yet. Open Telegram and press Start in the chat.'
          : null;
    });
  }

  Future<void> _disconnect() async {
    final sure = await showSheet<bool>(context, label: _AskSheet.title, builder: (context) => const _AskSheet());
    if (!mounted || sure != true) return;
    _say(null);
    final notices = NoticeHost.of(context);
    await ref.read(telegramActionProvider.notifier).disconnect();
    if (mounted && ref.read(telegramActionProvider) is ActionDone<void>) notices.done('Telegram disconnected');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(telegramProvider, _onState);
    final state = ref.watch(telegramProvider).value;
    final action = ref.watch(telegramActionProvider);
    return AppPage(
      bottom: switch (state) {
        TelegramStart() => _bar(action, [
          AppButton('Connect Telegram', icon: LucideIcons.send, busy: action.isRunning, onTap: _connect),
          const _LinkNote(),
        ]),
        TelegramWaiting(:final link) => _bar(action, [
          AppButton('Open Telegram', icon: LucideIcons.send, onTap: () => _open(link.url)),
          const SizedBox(height: 6),
          AppButton('I pressed Start', kind: ButtonKind.text, busy: _checking, onTap: _check),
        ]),
        TelegramConnected() => _bar(action, [
          ..._openBot(),
          AppButton(
            'Disconnect',
            kind: ButtonKind.text,
            color: context.colors.danger,
            busy: action.isRunning,
            onTap: _disconnect,
          ),
        ]),
        TelegramUnavailable() || null => null,
      },
      child: SingleChildScrollView(
        child: LoadingSwap(
          ready: state != null,
          waiting: const TelegramBones(),
          child: switch (state) {
            null => const SizedBox.shrink(),
            TelegramUnavailable() => _Unavailable(busy: _checking, onRetry: _check),
            _ => _connection(state, action),
          },
        ),
      ),
    );
  }

  Widget _connection(TelegramState state, ActionState<void> action) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TelegramHead(
        bridge: switch (state) {
          TelegramConnected() => TelegramBridge.joined,
          TelegramWaiting() => TelegramBridge.waiting,
          _ => TelegramBridge.open,
        },
        words: switch (state) {
          TelegramConnected(:final username, :final linkedAt) => TelegramWords(
            'Telegram is connected',
            key: const ValueKey('connected'),
            text: _connectedAs(username, linkedAt),
          ),
          TelegramWaiting() => const TelegramWords(
            'Press Start in Telegram',
            key: ValueKey('waiting'),
            text: TextSpan(text: 'Press Start in the chat with our bot, then come back here.'),
          ),
          _ => TelegramWords(
            // Two lines of about the same length, while the letters leave room for them.
            context.largeText ? 'Connect your account to Telegram' : 'Connect your\naccount to Telegram',
            key: const ValueKey('start'),
            text: const TextSpan(text: 'Order, follow your orders and get your results in a chat with our bot.'),
          ),
        },
      ),
      FadesOver(
        child: state is TelegramConnected
            ? const TelegramUse()
            : TelegramSteps(
                first: state is TelegramWaiting ? 1 : 0,
                hasExpired: state is TelegramStart && state.expired,
                after: state is TelegramWaiting
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _LinkNote(),
                          AppButton(
                            'Make a new link',
                            kind: ButtonKind.text,
                            icon: LucideIcons.refreshCw,
                            busy: action.isRunning,
                            onTap: _connect,
                          ),
                        ],
                      )
                    : null,
              ),
      ),
    ],
  );

  static InlineSpan? _connectedAs(String? username, DateTime? linkedAt) {
    if (username == null && linkedAt == null) return null;
    return TextSpan(
      text: username == null ? 'Connected' : 'Connected as ',
      children: [
        if (username != null)
          TextSpan(
            text: '@$username',
            style: const TextStyle(color: AppColors.onStage, fontWeight: FontWeight.w600),
          ),
        if (linkedAt != null) TextSpan(text: '${username == null ? ' ' : '\n'}since ${formatDate(linkedAt)}'),
      ],
    );
  }

  /// The connection does not say which bot it is. Without a link that was made here, the home page's section about it does.
  List<Widget> _openBot() {
    final sections = _bot == null ? ref.watch(homeSectionsProvider) : null;
    final bot = _bot ?? sections?.value?.whereType<VoiceSearchSection>().firstOrNull?.voice.bot.address;
    if (bot == null && !(sections?.isLoading ?? false)) return const [];
    return [
      AppButton('Open Telegram', icon: LucideIcons.send, onTap: bot == null ? null : () => _open(bot)),
      const SizedBox(height: 6),
    ];
  }

  Widget _bar(ActionState<void> action, List<Widget> children) => BottomBar(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_answer case final answer?)
          Refusal(answer, padding: _overButton)
        else
          Refusal.of(action.failure, padding: _overButton),
        ...children,
      ],
    ),
  );

  static const _overButton = EdgeInsets.only(bottom: 12);
}

/// The small print about the link.
class _LinkNote extends StatelessWidget {
  const _LinkNote();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 9),
    child: Text(
      'The link works once and for 10 minutes.',
      textAlign: TextAlign.center,
      style: AppType.caption.copyWith(color: context.colors.inkFaint),
    ),
  );
}

/// The shop has no bot, or the connection could not be read: the API does not tell the two apart.
class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.busy, required this.onRetry});

  final bool busy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const TopBar(TelegramHead.title),
      Padding(
        padding: const EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, AppPage.side),
        child: StageMessage(
          icon: LucideIcons.send,
          title: 'Telegram is not available',
          text: 'We could not reach the Telegram connection. Try again in a moment.',
          actions: [AppButton('Try again', kind: ButtonKind.stage, busy: busy, onTap: onRetry)],
        ),
      ),
    ],
  );
}

/// Asks before the chat is disconnected. True when the person is sure.
class _AskSheet extends StatelessWidget {
  const _AskSheet();

  static const title = 'Disconnect Telegram?';

  @override
  Widget build(BuildContext context) => SheetMessage(
    title: title,
    text:
        'The bot stops sending you notices and stops answering that chat for your account. '
        'You can connect again at any time.',
    actions: [
      AppButton('Keep it connected', onTap: () => Navigator.pop(context, false)),
      AppButton('Yes, disconnect', kind: ButtonKind.danger, onTap: () => Navigator.pop(context, true)),
    ],
  );
}
