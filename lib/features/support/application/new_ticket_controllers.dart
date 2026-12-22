import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/ticket_links.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/orders_repository.dart';
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/application/attachment_uploads.dart';
import 'package:imei_hub/features/support/application/support_providers.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';
import 'package:imei_hub/features/support/domain/order_choices.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';

const _signedOut = ApiFailure(status: 401, code: ApiCodes.unauthorized);

/// How many of the newest orders a new ticket can be about.
const _recentOrders = 50;

/// The picker of the order in the form of an account's ticket: its newest orders, and the one named in advance. It is a
/// convenience: when the orders cannot be read it holds the named one alone, never a failure.
final class TicketOrderChoicesController extends RefreshableNotifier<List<OrderChoice>> {
  TicketOrderChoicesController(this.named);

  final int? named;

  @override
  Read<List<OrderChoice>> source() {
    final family = ref.watchAccountScope().family;
    final orders = ref.watch(ordersRepositoryProvider);
    return (cancellation) async {
      try {
        return orderChoices(family, await _recent(orders, family, cancellation), named);
      } on CancelledFailure {
        rethrow;
      } on Failure {
        // What was read before stays on screen.
        if (state.hasValue) rethrow;
        return orderChoices(family, const [], named);
      }
    };
  }

  Future<List<RecentOrder>> _recent(
    OrdersRepository orders,
    AccountFamily family,
    RequestCancellation cancellation,
  ) async {
    if (family.isMerchant) {
      const all = MerchantOrderFilter();
      final page = await orders.merchantOrders(all, start: 0, limit: _recentOrders, cancellation: cancellation);
      return [for (final order in page.items) (id: order.id, service: order.serviceName, createdAt: order.createdAt)];
    }
    final page = await orders.retailOrders(const {}, start: 0, limit: _recentOrders, cancellation: cancellation);
    return [for (final order in page.items) (id: order.id, service: order.serviceName, createdAt: order.createdAt)];
  }
}

final ticketOrderChoicesProvider = NotifierProvider.autoDispose
    .family<TicketOrderChoicesController, AsyncValue<List<OrderChoice>>, int?>(TicketOrderChoicesController.new);

/// Opens a ticket without an account. Every attempt asks for a new anti-bot token, and nothing is sent twice by itself.
final class GuestTicketController extends AccountActionNotifier<SentTicket> {
  /// What became of the ticket, or null when it failed or one is being sent. Signed out, its token is kept on the device.
  Future<SentTicket?> send(GuestTicketForm form) => perform(() async {
    final problems = form.check();
    if (problems.isNotEmpty) throw ValidationFailure(problems);
    final ref = this.ref;
    final signedOut = ref.read(accountScopeOrNullProvider) == null;
    final humanCheck = ref.read(humanCheckProvider);
    final repository = ref.read(supportRepositoryProvider);
    final tickets = ref.read(guestTicketsProvider);
    // The token of the answer is the way back to the ticket: it is kept even when the form is left meanwhile.
    final alive = ref.keepAlive();
    try {
      final created = await repository.openAsGuest(form, humanToken: await humanCheck.token());
      AppDestination? page;
      if (created.access case TicketByToken(:final token)) {
        page = createdTicketDestination(AccountFamily.store, token: token, id: null);
        // Nothing is added once somebody signed in.
        if (signedOut && !isOver(ref)) {
          try {
            await tickets.remember(token, label: created.number);
          } on Object {
            // The ticket is open already: a device that cannot store its token must not hide it.
          }
        }
      }
      return SentTicket(number: created.number, page: page, email: form.email.trim());
    } on Failure catch (failure) {
      throw newTicketFailure(failure);
    } finally {
      alive.close();
    }
  });
}

final guestTicketProvider = NotifierProvider.autoDispose<GuestTicketController, ActionState<SentTicket>>(
  GuestTicketController.new,
);

/// The files of the ticket an account is writing.
final class NewTicketFilesController extends Notifier<Attachments> {
  late AttachmentUploads _uploads;

  @override
  Attachments build() {
    final family = ref.watch(accountScopeOrNullProvider)?.family;
    final files = ref.watch(filesRepositoryProvider);
    final uploads = _uploads = AttachmentUploads(
      send: (file, onProgress, cancellation) async {
        final account = family ?? (throw _signedOut);
        final stored = await files.upload(account, file, onProgress: onProgress, cancellation: cancellation);
        return stored.id;
      },
      changed: (_) => state = _uploads.value,
    );
    ref.onDispose(uploads.clear);
    return const Attachments();
  }

  void pick(List<UploadFile> files) => _uploads.pick(files);

  void remove(int key) => _uploads.remove(key);

  void clear() {
    _uploads.clear();
    state = _uploads.value;
  }
}

final newTicketFilesProvider = NotifierProvider.autoDispose<NewTicketFilesController, Attachments>(
  NewTicketFilesController.new,
);

/// Opens a ticket of the signed-in account with the files of [newTicketFilesProvider].
final class NewTicketController extends AccountActionNotifier<SentTicket> {
  @override
  ActionState<SentTicket> build() {
    // The chosen files live as long as the form.
    ref.listen(newTicketFilesProvider, (_, _) {});
    return super.build();
  }

  /// What became of the ticket, or null when it failed or one is being sent. The list of tickets is read again.
  Future<SentTicket?> send(AccountTicketForm form) => perform(() async {
    final ref = this.ref;
    final family = ref.read(accountScopeOrNullProvider)?.family ?? (throw _signedOut);
    final files = ref.read(newTicketFilesProvider);
    if (files.isUploading) {
      throw const ValidationFailure([FieldFailure(field: 'fileIds', code: 'uploads_running')]);
    }
    final problems = form.check(hasFiles: files.fileIds.isNotEmpty);
    if (problems.isNotEmpty) throw ValidationFailure(problems);
    final repository = ref.read(supportRepositoryProvider);
    final alive = ref.keepAlive();
    try {
      final created = await repository.open(family, form, fileIds: files.fileIds);
      if (!isOver(ref)) {
        ref.read(newTicketFilesProvider.notifier).clear();
        _readList(ref);
      }
      final page = switch (created.access) {
        TicketByToken(:final token) => createdTicketDestination(family, token: token, id: null),
        TicketById(:final id) => createdTicketDestination(family, token: null, id: id),
        null => null,
      };
      return SentTicket(number: created.number, page: page ?? const AppDestination.tickets());
    } on Failure catch (failure) {
      // The ticket may be there all the same.
      if (failure.isOutcomeUnknown && !isOver(ref)) _readList(ref);
      throw newTicketFailure(failure);
    } finally {
      alive.close();
    }
  });

  void _readList(Ref ref) {
    if (ref.read(ticketListProvider.exists)) unawaited(ref.read(ticketListProvider.notifier).reread());
  }
}

final newTicketProvider = NotifierProvider.autoDispose<NewTicketController, ActionState<SentTicket>>(
  NewTicketController.new,
);
