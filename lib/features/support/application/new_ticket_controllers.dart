import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/ticket_links.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/application/attachment_uploads.dart';
import 'package:imei_hub/features/support/application/support_providers.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';

const _signedOut = ApiFailure(status: 401, code: ApiCodes.unauthorized);

/// Opens a ticket without an account. Every attempt asks for a new anti-bot token, and nothing is sent twice by itself.
final class GuestTicketController extends ActionNotifier<SentTicket> {
  @override
  ActionState<SentTicket> build() {
    ref.watch(accountScopeOrNullProvider);
    return super.build();
  }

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
        // `ref` is dead once somebody signed in or out: then nothing is added.
        if (signedOut && ref.mounted) {
          try {
            await tickets.remember(token, label: created.number);
            if (ref.mounted) ref.invalidate(guestTicketListProvider);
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
final class NewTicketController extends ActionNotifier<SentTicket> {
  @override
  ActionState<SentTicket> build() {
    ref.watch(accountScopeOrNullProvider);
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
      if (ref.mounted) {
        ref.read(newTicketFilesProvider.notifier).clear();
        if (ref.read(ticketListProvider.exists)) unawaited(ref.read(ticketListProvider.notifier).refresh());
      }
      final page = switch (created.access) {
        TicketByToken(:final token) => createdTicketDestination(family, token: token, id: null),
        TicketById(:final id) => createdTicketDestination(family, token: null, id: id),
        null => null,
      };
      return SentTicket(number: created.number, page: page ?? const AppDestination.tickets());
    } on Failure catch (failure) {
      throw newTicketFailure(failure);
    } finally {
      alive.close();
    }
  });
}

final newTicketProvider = NotifierProvider.autoDispose<NewTicketController, ActionState<SentTicket>>(
  NewTicketController.new,
);
