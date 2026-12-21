/// One name below the media route, without a query.
final _mediaPath = RegExp(r'^/store/v1/media/[A-Za-z0-9][A-Za-z0-9._-]*$');

/// The path of a picture the API serves, or null for anything else: nothing but this route is trusted as a picture. Such a
/// picture never changes, so it can be kept for as long as there is room.
String? mediaPath(String? path) => path != null && _mediaPath.hasMatch(path) ? path : null;

/// The full address of a [mediaPath], for an image widget.
Uri mediaAddress(Uri apiBase, String path) => apiBase.resolve(path);
