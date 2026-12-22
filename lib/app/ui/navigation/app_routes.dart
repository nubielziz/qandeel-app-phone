import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/navigation/app_stage.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/navigation/shell.dart';
import 'package:imei_hub/app/ui/navigation/site_address.dart';
import 'package:imei_hub/app/ui/orbit/pay_handover.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/account/presentation/account_page.dart';
import 'package:imei_hub/features/account/presentation/api_keys_page.dart';
import 'package:imei_hub/features/account/presentation/become_merchant_page.dart';
import 'package:imei_hub/features/account/presentation/own_password_gate.dart';
import 'package:imei_hub/features/account/presentation/privacy_page.dart';
import 'package:imei_hub/features/account/presentation/profile_page.dart';
import 'package:imei_hub/features/account/presentation/security_page.dart';
import 'package:imei_hub/features/account/presentation/telegram_page.dart';
import 'package:imei_hub/features/account/presentation/two_factor_page.dart';
import 'package:imei_hub/features/auth/presentation/link_request_page.dart';
import 'package:imei_hub/features/auth/presentation/link_sent_page.dart';
import 'package:imei_hub/features/auth/presentation/new_password_page.dart';
import 'package:imei_hub/features/auth/presentation/set_password_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_link_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_up_page.dart';
import 'package:imei_hub/features/auth/presentation/two_step_page.dart';
import 'package:imei_hub/features/auth/presentation/verify_email_page.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/catalog/presentation/search_page.dart';
import 'package:imei_hub/features/catalog/presentation/service_page.dart';
import 'package:imei_hub/features/catalog/presentation/services_page.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_form_page.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_page.dart';
import 'package:imei_hub/features/checkout/presentation/order_form_page.dart';
import 'package:imei_hub/features/checkout/presentation/payment_wait_page.dart';
import 'package:imei_hub/features/checkout/presentation/placed_page.dart';
import 'package:imei_hub/features/invoices/presentation/invoice_page.dart';
import 'package:imei_hub/features/invoices/presentation/invoices_page.dart';
import 'package:imei_hub/features/notifications/presentation/notification_preferences_page.dart';
import 'package:imei_hub/features/notifications/presentation/notifications_page.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/presentation/merchant_order_page.dart';
import 'package:imei_hub/features/orders/presentation/tracked_order_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/presentation/new_ticket_page.dart';
import 'package:imei_hub/features/support/presentation/support_page.dart';
import 'package:imei_hub/features/support/presentation/ticket_page.dart';
import 'package:imei_hub/features/wallet/presentation/add_funds_page.dart';
import 'package:imei_hub/features/wallet/presentation/top_up_page.dart';
import 'package:material_ui/material_ui.dart';

/// Where a destination lies: on a tab, on a page over the tabs, or on the website.
sealed class _Place {
  const _Place();
}

final class _OnTab extends _Place {
  const _OnTab(this.tab);

  final AppTab tab;
}

final class _OnPage extends _Place {
  const _OnPage(this.page);

  final Widget page;
}

final class _OnSite extends _Place {
  const _OnSite(this.address);

  final Uri address;
}

/// The way between the pages of the app. One navigator holds them all: the tabs lie at its bottom, every other page over them.
///
/// It also follows the session: the steps of a sign-in come and go with it, and what a visitor asked for is opened once they are in.
final class AppRouter extends NavigatorObserver implements AppRoutes {
  AppRouter(this._ref) {
    _ref
      // What is derived from the session, such as the account, is still the old one while its listeners run.
      ..listen(sessionControllerProvider, (before, now) => scheduleMicrotask(() => _follow(before, now)))
      // Another area of the app: the pages of the old one leave with it.
      ..listen(appStageProvider, (before, now) {
        if (before.runtimeType != now.runtimeType) {
          if (now is ShopStage) shell = GlobalKey();
          _leave(_open.skip(1).where((route) => route != _link && route != _step));
        }
      })
      // They have to know of every account from the start, whichever page is open.
      ..listen(unreadTicketsProvider, (_, _) {})
      ..listen(unfinishedCheckoutProvider, (_, _) {});
  }

  final Ref _ref;

  /// The tabs. While one area fades into the next there can be two of them for a moment, so each gets a key of its own.
  GlobalKey<ShellState> shell = GlobalKey();

  /// Every page and sheet, from the bottom to the top.
  final List<Route<Object?>> _open = [];

  /// The first page of a sign-in that is under way: what lies over it belongs to it.
  Route<Object?>? _signIn;

  /// The page of the step the API still asks for.
  Route<Object?>? _step;

  /// The page of an emailed link. It says itself how the link ended, so a new session does not close it.
  Route<Object?>? _link;

  /// The first page of an order that is being placed.
  Route<Object?>? _order;

  /// What a visitor wanted to see when the sign-in came in between.
  AppDestination? _wanted;

  bool get _signedIn => _ref.read(sessionControllerProvider) is SignedIn;

  @override
  void to(AppDestination destination, {bool replace = false}) {
    final account = _ref.read(accountProvider);
    final allowed = account == null ? destination : destinationFor(account.family, destination);
    if (account == null && needsAccount(allowed)) {
      // The account is still on the phone: its page says why it cannot be read, and tries again.
      if (_ref.read(sessionControllerProvider) is SessionUnreachable) {
        return to(const AppDestination.account(), replace: replace);
      }
      to(const AppDestination.signIn(), replace: replace);
      _wanted = allowed;
      return;
    }
    // A second tap while the page is on its way.
    if (_open.lastOrNull?.settings.arguments == allowed) return;
    switch (_placeOf(allowed)) {
      case _OnTab(:final tab):
        _openTab(tab);
      case _OnSite(:final address):
        unawaited(_openSite(address));
      case _OnPage(:final page):
        final route = _pageRoute(needsAccount(allowed) ? OwnPasswordGate(child: page) : page, allowed);
        switch (allowed) {
          case SignInDestination() || SignUpDestination() || ForgotPasswordDestination():
            _push(route, replace: replace);
            _signIn ??= route;
          case SignInLinkDestination() || SetPasswordLinkDestination() || VerifyEmailLinkDestination():
            // The link goes on with the sign-in it takes the place of.
            final wanted = _wanted;
            _pushInstead(route, of: _link ?? _signIn);
            _wanted = wanted;
            _link = route;
          case CheckoutSessionDestination() || CheckoutResumeDestination() || CheckoutReturnDestination():
            // Two pages of one purchase would both follow its payment.
            _order == null ? _push(route, replace: replace) : _pushInstead(route, of: _order);
            _order = route;
          case _:
            _push(route, replace: replace);
            // It took the place of the first page of a sign-in or an order, but belongs to neither.
            if (_signIn == route) _signIn = null;
            if (_order == route) _order = null;
        }
    }
  }

  Future<void> _openSite(Uri address) async {
    final notices = NoticeHost.of(navigator!.context);
    if (await _ref.read(externalLauncherProvider).openInBrowserTab(address)) return;
    notices.problem('No app on this phone opens this.');
  }

  _Place _placeOf(AppDestination destination) => switch (destination) {
    HomeDestination() => const _OnTab(AppTab.home),
    ServicesDestination() =>
      destination == const AppDestination.services()
          ? const _OnTab(AppTab.services)
          : _OnPage(ServicesPage(start: destination)),
    OrdersDestination() => const _OnTab(AppTab.orders),
    WalletDestination(:final returnedTopUp) =>
      returnedTopUp == null ? const _OnTab(AppTab.wallet) : _OnPage(TopUpPage(returnedTopUp, returned: true)),
    ServiceDestination(:final slug, :final quantity) => _OnPage(ServicePage(slug: slug, quantity: quantity)),
    HelpCentreDestination() ||
    HelpArticleDestination() ||
    SitePageDestination() => _OnSite(siteAddress(_ref.read(appLinksProvider).shopOrigin, destination)),
    WebPage(:final address) => _OnSite(address),
    SupportDestination(:final order) => _OnPage(SupportPage(order: order)),
    TicketsDestination() => const _OnPage(SupportPage()),
    GuestTicketDestination(:final token) => _OnPage(TicketPage.guest(token)),
    TicketDestination(:final id) => _OnPage(TicketPage.account(id)),
    NewTicketDestination(:final order) => _OnPage(NewTicketPage(order: order)),
    SignInDestination() => const _OnPage(SignInPage()),
    SignUpDestination() => _OnPage(SignUpPage(onLinkSent: _signUpLinkSent)),
    ForgotPasswordDestination() => _OnPage(LinkRequestPage.password(email: _ref.read(accountProvider)?.email ?? '')),
    BecomeMerchantDestination() => const _OnPage(BecomeMerchantPage()),
    SignInLinkDestination(:final token) => _OnPage(SignInLinkPage(token: token)),
    SetPasswordLinkDestination(:final token) => _OnPage(SetPasswordPage(token: token)),
    VerifyEmailLinkDestination(:final token) => _OnPage(VerifyEmailPage(token: token)),
    CheckoutSessionDestination(:final token) || CheckoutResumeDestination(:final token) => _OnPage(CheckoutPage(token)),
    CheckoutReturnDestination(:final token) => _OnPage(PaymentWaitPage(token)),
    AccountDestination() => const _OnPage(AccountPage()),
    OrderDestination(:final id) => _OnPage(switch (merchantOrderId(id)) {
      final number? => MerchantOrderPage(number),
      null => TrackedOrderPage(id),
    }),
    AddFundsDestination() => const _OnPage(AddFundsPage()),
    TopUpDestination(:final id) => _OnPage(TopUpPage(id)),
    InvoicesDestination() => const _OnPage(InvoicesPage()),
    InvoiceDestination(:final id) => _OnPage(InvoicePage(id)),
    NotificationsDestination() => const _OnPage(NotificationsPage()),
    SettingsDestination() => const _OnPage(ProfilePage()),
    SecurityDestination() => _OnPage(SecurityPage(onTwoStep: _twoStep)),
    NotificationPreferencesDestination() => const _OnPage(NotificationPreferencesPage()),
    ApiKeysDestination() => const _OnPage(ApiKeysPage()),
    PrivacyDestination() => const _OnPage(PrivacyPage()),
    TelegramDestination() => const _OnPage(TelegramPage()),
  };

  @override
  void service(Service service, {String? imei, Object? heroTag}) => _push(
    _pageRoute(
      ServicePage(slug: service.slug, known: service, imei: imei, heroTag: heroTag),
      AppDestination.service(service.slug),
    ),
  );

  @override
  void order(Service service, {String? imei, int? quantity}) => _startOrder(
    _ref.read(accountProvider)?.family.isMerchant ?? false
        ? OwnPasswordGate(
            child: OrderFormPage(serviceId: service.id, known: service, imei: imei, quantity: quantity),
          )
        : CheckoutFormPage(slug: service.slug, known: service, imei: imei, quantity: quantity),
  );

  @override
  void orderAgain(
    int serviceId, {
    String? imei,
    int? quantity,
    Map<String, String> inputs = const {},
    bool replace = false,
  }) => _startOrder(
    OwnPasswordGate(
      child: OrderFormPage(serviceId: serviceId, imei: imei, quantity: quantity, inputs: inputs),
    ),
    replace: replace,
  );

  void _startOrder(Widget page, {bool replace = false}) {
    final route = _pageRoute(page);
    if (replace && _order != null) {
      // Also from the checkout that lies over its form: that form must not come back under the new one.
      _pushInstead(route, of: _order);
      _order = route;
    } else {
      _push(route, replace: replace);
      _order ??= route;
    }
  }

  @override
  void placed(PlacedOrder order, {Rect? from}) => _pushInstead(
    PayHandover.route<void>((_) => PlacedPage(order, from: from)),
    of: _order ?? (_open.length > 1 ? _open.last : null),
  );

  @override
  void search({String text = ''}) => _push(_pageRoute(SearchPage(text: text)));

  /// The form stays under it: an address that was mistyped is put right there.
  void _signUpLinkSent(String email) => _push(_pageRoute(LinkSentPage(kind: LinkKind.signUp, email: email)));

  void _twoStep() => _push(_pageRoute(const TwoFactorPage()));

  void _openTab(AppTab tab) {
    _leave(_open.skip(1));
    if (_ref.read(appStageProvider) is! ShopStage) _ref.read(entranceProvider.notifier).browse();
    if (shell.currentState case final tabs?) {
      tabs.open(tab);
    } else {
      // The tabs come with the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => shell.currentState?.open(tab));
    }
  }

  void _follow(SessionState? before, SessionState now) {
    if (navigator == null) return;
    // The area under the pages changes first, then the pages.
    _ref.read(appStageProvider);
    _leave([?_step]);
    if (now case SignInPending(:final step)) {
      _push(
        _step = _pageRoute(switch (step) {
          SignInStep.code => const TwoStepPage(),
          SignInStep.newPassword => const NewPasswordPage(),
        }),
      );
    } else if (now is SignedIn && before is! SignedIn) {
      // Also a sign-in that took the place of a link's page. Any other link lies under it.
      if (_signIn case final signIn?) _leave(_open.skipWhile((route) => route != signIn));
      _continue();
    } else if (now is SignedOut && _signIn == null && _link == null) {
      _wanted = null;
    }
  }

  /// Opens what a visitor asked for before the sign-in. The page of a link is read first.
  void _continue() {
    if (_link != null) return;
    final wanted = _wanted;
    _wanted = null;
    if (wanted != null) to(wanted);
  }

  Route<T> _pageRoute<T extends Object?>(Widget page, [AppDestination? destination]) => MaterialPageRoute<T>(
    settings: RouteSettings(arguments: destination),
    builder: (_) => page,
  );

  void _push(Route<Object?> route, {bool replace = false}) => unawaited(
    replace && _open.length > 1 ? navigator!.pushReplacement<Object?, Object?>(route) : navigator!.push(route),
  );

  /// Opens [route] in place of the page [of] and everything over it. They leave once the new page covers them.
  void _pushInstead(Route<Object?> route, {required Route<Object?>? of}) {
    final below = of == null ? _open.last : _open[_open.indexOf(of) - 1];
    unawaited(navigator!.pushAndRemoveUntil(route, (page) => page == below));
  }

  /// Closes these pages. Those under others are simply gone; the one on top, which is the last, goes the way it came.
  void _leave(Iterable<Route<Object?>> pages) {
    for (final route in pages.toList()) {
      if (!route.isActive) continue;
      route.isCurrent ? navigator!.pop() : navigator!.removeRoute(route);
    }
  }

  @override
  void didPush(Route<Object?> route, Route<Object?>? previousRoute) {
    _open.add(route);
    moved();
  }

  @override
  void didPop(Route<Object?> route, Route<Object?>? previousRoute) => _gone(route);

  @override
  void didRemove(Route<Object?> route, Route<Object?>? previousRoute) => _gone(route);

  @override
  void didReplace({Route<Object?>? newRoute, Route<Object?>? oldRoute}) {
    if (oldRoute == null || newRoute == null) return;
    _open[_open.indexOf(oldRoute)] = newRoute;
    if (oldRoute == _signIn) _signIn = newRoute;
    if (oldRoute == _link) _link = newRoute;
    if (oldRoute == _order) _order = newRoute;
    moved();
  }

  void _gone(Route<Object?> route) {
    _open.remove(route);
    if (route == _step) _step = null;
    if (route == _order) _order = null;
    if (route == _signIn) {
      _signIn = null;
      if (!_signedIn) _wanted = null;
    }
    if (route == _link) {
      _link = null;
      if (_signedIn) {
        // The navigator is still busy with this page.
        scheduleMicrotask(_continue);
      } else if (_ref.read(sessionControllerProvider) is! SignInPending) {
        // A sign-in that still asks for a step goes on without the link.
        _wanted = null;
      }
    }
    moved();
  }

  /// Support gets its dot when the person moves on in the app.
  void moved() => unawaited(_ref.read(unreadTicketsProvider.notifier).onNavigation());
}

final appRouterProvider = Provider<AppRouter>(AppRouter.new);
