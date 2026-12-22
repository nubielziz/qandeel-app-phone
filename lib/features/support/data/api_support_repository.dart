import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/validation/person_checks.dart';
import 'package:imei_hub/features/support/data/ticket_dto.dart';
import 'package:imei_hub/features/support/domain/support_repository.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';

/// The routes of the tickets. A token route is a visitor's call: its refusal never ends a session.
final class ApiSupportRepository implements SupportRepository {
  ApiSupportRepository(this._api);

  final ApiClient _api;

  static String _listPath(AccountFamily family) => switch (family) {
    AccountFamily.store => '/store/v1/me/tickets',
    AccountFamily.client => '/client/tickets',
  };

  static WriteOptions _options(TicketAccess access) => WriteOptions(endsSession: access is TicketById);

  @override
  Future<Page<TicketRow>> list(
    AccountFamily family, {
    required int start,
    required int limit,
    Set<TicketStatus> statuses = const {},
    RequestCancellation? cancellation,
  }) async {
    final page = await _api.list(
      _listPath(family),
      decodeItem: object(TicketRowDto.fromJson),
      query: listQuery(
        start: start,
        limit: limit,
        sort: const [('updatedAt', SortOrder.desc)],
        filters: {
          'status': [for (final status in statuses) status.wire],
        },
      ),
      cancellation: cancellation,
    );
    return page.map((row) => row.toDomain());
  }

  @override
  Future<CreatedTicket> open(AccountFamily family, AccountTicketForm form, {required List<int> fileIds}) => _api.write(
    WriteMethod.post,
    _listPath(family),
    decode: (json) => object(TicketDto.fromJson)(json).toCreated(),
    body: {
      'subject': form.subject.trim(),
      'message': form.message.trim(),
      'category': form.category.wire,
      'orderId': ?form.chosenOrderId,
      if (fileIds.isNotEmpty) 'fileIds': fileIds,
    },
  );

  @override
  Future<CreatedTicket> openAsGuest(GuestTicketForm form, {required String humanToken}) {
    final email = form.email.trim();
    final name = cleanName(form.name);
    final orderToken = form.orderToken;
    return _api.write(
      WriteMethod.post,
      '/store/v1/tickets',
      decode: (json) => object(TicketDto.fromJson)(json).toCreated(),
      body: {
        if (email.isNotEmpty) 'email': email,
        if (name.isNotEmpty) 'name': name,
        'subject': form.subject.trim(),
        'message': form.message.trim(),
        'category': form.category.wire,
        if (orderToken.isNotEmpty) 'orderToken': orderToken,
      },
      options: WriteOptions(humanToken: humanToken, endsSession: false),
    );
  }

  @override
  Future<Ticket> read(TicketAccess access, {RequestCancellation? cancellation}) => _api.get(
    switch (access) {
      TicketByToken(:final token) => '/store/v1/tickets/${segment(token)}',
      TicketById(:final id) => '/client/tickets/${segment(id)}',
    },
    decode: (json) => object(TicketDto.fromJson)(json).toDomain(),
    cancellation: cancellation,
    endsSession: access is TicketById,
  );

  @override
  Future<TicketMessage> send(TicketAccess access, {required String body, required List<int> fileIds}) => _api.write(
    WriteMethod.post,
    switch (access) {
      TicketByToken(:final token) => '/store/v1/tickets/${segment(token)}/messages',
      TicketById(:final id) => '/client/tickets/${segment(id)}/messages',
    },
    decode: (json) => object(TicketMessageDto.fromJson)(json).toDomain(),
    body: {'body': body, if (fileIds.isNotEmpty) 'fileIds': fileIds},
    options: _options(access),
  );

  @override
  Future<void> markRead(TicketAccess access, int upToMessageId) => _api.run(
    WriteMethod.post,
    switch (access) {
      TicketByToken(:final token) => '/store/v1/tickets/${segment(token)}/read',
      TicketById(:final id) => '/client/tickets/${segment(id)}/read',
    },
    body: {'upToMessageId': upToMessageId},
    options: _options(access),
  );

  @override
  Future<TicketAttachment> upload(
    String token,
    UploadFile file, {
    void Function(int sent, int total)? onProgress,
    RequestCancellation? cancellation,
  }) => _api.upload(
    '/store/v1/tickets/${segment(token)}/files',
    file,
    decode: (json) => object(TicketAttachmentDto.fromJson)(json).toDomain(),
    onProgress: onProgress,
    options: WriteOptions(cancellation: cancellation, endsSession: false),
  );

  @override
  Future<DownloadedFile> download(TicketAccess access, TicketAttachment file, {RequestCancellation? cancellation}) =>
      _api.download(
        switch (access) {
          TicketByToken(:final token) => '/store/v1/tickets/${segment(token)}/files/${segment(file.id)}',
          TicketById(:final id) => '/client/tickets/${segment(id)}/files/${segment(file.id)}',
        },
        fallbackName: file.name,
        cancellation: cancellation,
      );

  @override
  Stream<ServerEvent> stream(String token, {String? cursor, RequestCancellation? cancellation}) =>
      _api.events('/store/v1/tickets/${segment(token)}/stream', query: {'cursor': cursor}, cancellation: cancellation);
}
