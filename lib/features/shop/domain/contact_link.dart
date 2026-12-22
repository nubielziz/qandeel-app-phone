/// The ways to reach the shop, in the order it shows them.
enum ContactKind { telegram, facebook, email, phone }

/// One way to reach the shop: [address] opens the chat, the page, the mail app or the dialler, and [text] is what staff typed.
typedef ContactLink = ({ContactKind kind, Uri address, String text});

final _email = RegExp(r'''^[^\s@<>"']+@[^\s@<>"']+$''');
final _phone = RegExp(r'^\+?\d{4,}$');

/// The contact details staff gave, as links. A detail that is missing or not safe to open is left out.
List<ContactLink> contactLinks({
  required String? telegram,
  required String? facebook,
  required String? email,
  required String? phone,
}) {
  final (chat, page, mail, number) = (_text(telegram), _text(facebook), _text(email), _text(phone));
  final dialled = number.replaceAll(RegExp(r'[\s-]'), '');
  return [
    if (_https(chat) case final address?) (kind: ContactKind.telegram, address: address, text: chat),
    if (_https(page) case final address?) (kind: ContactKind.facebook, address: address, text: page),
    if (_email.hasMatch(mail)) (kind: ContactKind.email, address: Uri(scheme: 'mailto', path: mail), text: mail),
    if (_phone.hasMatch(dialled)) (kind: ContactKind.phone, address: Uri(scheme: 'tel', path: dialled), text: number),
  ];
}

String _text(String? detail) => detail?.trim() ?? '';

Uri? _https(String text) {
  final address = Uri.tryParse(text);
  return address != null && address.isScheme('https') && address.host.isNotEmpty ? address : null;
}
