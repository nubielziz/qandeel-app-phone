import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/ticket_links.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/orders_repository.dart';
import 'package:imei_hub/features/orders/domain/retail_order.dart';
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/application/attachment_uploads.dart';
import 'package:imei_hub/features/support/application/support_providers.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';
import 'package:imei_hub/features/support/domain/order_choices.dart';
import 'package:imei_hub/features/support/domain/support_repository.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';

const _signedOut = ApiFailure(status: 401, code: ApiCodes.unauthorized);

/// The order box in the form of an account's ticket.
final class TicketOrdersController extends RefreshableNotifier<TicketOrders> {
  TicketOrdersController(this.order);

  /// How many of the newest orders are offered.
  static const _newest = 50;

  /// What names the order the form was opened for: its id, or the tracking token of a customer's. Empty for none.
  final String order;

  @override
  Read<TicketOrders> source() {
    final family = ref.watchAccountScope().family;
    final orders = ref.watch(ordersRepositoryProvider);
    final id = merchantOrderId(order);
    OrderChoice ofRetail(RetailOrder order) =>
        OrderChoice.of(family, order.id, service: order.serviceName, date: order.createdAt);
    return (cancellation) async {
      if (family.isMerchant) {
        const all = MerchantOrderFilter();
        final page = await orders.merchantOrders(all, start: 0, limit: _newest, cancellation: cancellation);
        return ticketOrders([
          for (final order in page.items)
            OrderChoice.of(family, order.id, service: order.serviceName, date: order.createdAt),
        ], asked: id == null ? null : OrderChoice.of(family, id));
      }
      final page = await orders.retailOrders(const {}, start: 0, limit: _newest, cancellation: cancellation);
      final newest = [for (final row in page.items) ofRetail(row)];
      if (id != null) return ticketOrders(newest, asked: OrderChoice.of(family, id));
      if (order.isEmpty) return ticketOrders(newest, asked: null);
      bool isAsked(RetailOrder row) => row.trackingToken == order;
      var asked = page.items.where(isAsked).firstOrNull;
      if (asked == null && page.items.length < page.total) {
        asked = await orders.findRetailOrder(isAsked, start: page.items.length, cancellation: cancellation);
      }
      return ticketOrders(newest, asked: asked == null ? null : ofRetail(asked));
    };
  }
}

final ticketOrdersProvider = NotifierProvider.autoDispose
    .family<TicketOrdersController, AsyncValue<TicketOrders>, String>(TicketOrdersController.new);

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

/// A ticket whose answer was lost: nobody knows whether it was opened.
typedef _LostTicket = ({AccountTicketForm form, Attachments files, DateTime sentAt});

/// Opens a ticket of the signed-in account with the files of [newTicketFilesProvider].
final class NewTicketController extends AccountActionNotifier<SentTicket> {
  /// How far the clock of a phone may be from the server's.
  static const _clockError = Duration(minutes: 10);

  _LostTicket? _lost;

  @override
  ActionState<SentTicket> build() {
    _lost = null;
    // The chosen files live as long as the form.
    ref.listen(newTicketFilesProvider, (_, _) {});
    return super.build();
  }

  /// What became of the ticket, or null when it failed or one is being sent. The list of tickets is read again.
  ///
  /// One whose answer is lost is looked for among the tickets, at once and before the same one is sent again: it is never opened
  /// twice.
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
      final ticket = form.orderId != null || form.orderToken.isEmpty
          ? form
          : form.copyWith(orderId: await _orderIdOf(ref, form.orderToken), orderToken: '');
      final sending = (form: ticket, files: files, sentAt: ref.read(clockProvider)());
      final before = _lost;
      final arrived = before != null && before.form == ticket && before.files == files
          ? await _find(repository, family, before)
          : null;
      final sent = arrived ?? await _open(ref, repository, family, sending);
      if (!isOver(ref)) {
        ref.read(newTicketFilesProvider.notifier).clear();
        _readList(ref);
      }
      return sent;
    } on Failure catch (failure) {
      throw newTicketFailure(failure);
    } finally {
      alive.close();
    }
  });

  /// The id of a customer's order: a ticket of an account names its order by that alone.
  static Future<int> _orderIdOf(Ref ref, String token) async =>
      (await ref.read(ordersRepositoryProvider).findRetailOrder((order) => order.trackingToken == token))?.id ??
      (throw const ValidationFailure([FieldFailure(field: 'orderId', code: 'unknown_order')]));

  Future<SentTicket> _open(Ref ref, SupportRepository repository, AccountFamily family, _LostTicket ticket) async {
    try {
      final created = await repository.open(family, ticket.form, fileIds: ticket.files.fileIds);
      return _sent(family, created.number, created.access);
    } on Failure catch (failure) {
      if (!failure.isOutcomeUnknown || isOver(ref)) rethrow;
      _lost = ticket;
      SentTicket? arrived;
      try {
        arrived = await _find(repository, family, ticket);
      } on Failure {
        // Still nobody knows. The next try looks again.
      }
      if (arrived != null) return arrived;
      if (!isOver(ref)) _readList(ref);
      rethrow;
    }
  }

  /// The ticket of [lost] when it is there all the same. An older one with the same words is another ticket.
  static Future<SentTicket?> _find(SupportRepository repository, AccountFamily family, _LostTicket lost) async {
    final (:form, files: _, :sentAt) = lost;
    final newest = await repository.list(family, start: 0, limit: 5);
    for (final row in newest.items) {
      if (row.createdAt.isBefore(sentAt.subtract(_clockError))) continue;
      if (row.subject != form.subject.trim() || row.orderId != form.orderId) continue;
      final ticket = await repository.read(row.access);
      if (ticket.messages.firstOrNull?.body == form.message.trim()) return _sent(family, row.number, row.access);
    }
    return null;
  }

  static SentTicket _sent(AccountFamily family, String number, TicketAccess? access) => SentTicket(
    number: number,
    page:
        switch (access) {
          TicketByToken(:final token) => createdTicketDestination(family, token: token, id: null),
          TicketById(:final id) => createdTicketDestination(family, token: null, id: id),
          null => null,
        } ??
        const AppDestination.tickets(),
  );

  void _readList(Ref ref) {
    if (ref.read(ticketListProvider.exists)) unawaited(ref.read(ticketListProvider.notifier).reread());
  }
}

final newTicketProvider = NotifierProvider.autoDispose<NewTicketController, ActionState<SentTicket>>(
  NewTicketController.new,
);
