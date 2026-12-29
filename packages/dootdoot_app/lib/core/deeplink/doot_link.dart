import 'package:tududi_api/tududi_api.dart';

import '../accounts/account_profile.dart';

/// Public HTTPS host that serves DootDoot App Links / Universal Links.
const kDootLinkHost = 'dootdoot.dev';

/// tududi Cloud host. Android declares this without autoVerify so users can
/// enable it under Open by default even if Cloud never hosts assetlinks.json.
const kTududiCloudLinkHost = 'app.tududi.com';

/// Custom URL scheme used when App Links are unavailable.
const kDootLinkScheme = 'dootdoot';

/// Entity kinds DootDoot can open from an inbound link.
enum DootLinkKind { task, note, project, area }

/// A parsed DootDoot deep link: entity + uid + the user's tududi [host].
class DootLink {
  const DootLink({required this.kind, required this.uid, required this.host});

  final DootLinkKind kind;
  final String uid;

  /// Normalized tududi origin (`https://app.tududi.com`, self-host, optional path).
  final String host;

  /// In-app GoRouter location for this entity.
  String get inAppLocation {
    switch (kind) {
      case DootLinkKind.task:
        return '/task/$uid';
      case DootLinkKind.note:
        return '/more/notes/$uid';
      case DootLinkKind.project:
        return '/more/projects/$uid';
      case DootLinkKind.area:
        return '/more/areas/$uid';
    }
  }

  /// Shareable HTTPS URL on [kDootLinkHost].
  Uri get httpsUri => buildDootHttpsUri(kind: kind, uid: uid, host: host);

  /// Custom-scheme fallback URL.
  Uri get customSchemeUri =>
      buildDootCustomSchemeUri(kind: kind, uid: uid, host: host);

  Map<String, String> toJson() => {'kind': kind.name, 'uid': uid, 'host': host};

  static DootLink? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final kindName = json['kind'] as String?;
    final uid = json['uid'] as String?;
    final host = json['host'] as String?;
    if (kindName == null || uid == null || host == null) return null;
    DootLinkKind? kind;
    for (final value in DootLinkKind.values) {
      if (value.name == kindName) {
        kind = value;
        break;
      }
    }
    if (kind == null) return null;
    final normalizedHost = normalizeDootLinkHost(host);
    if (normalizedHost == null) return null;
    final stripped = stripDootUid(uid);
    if (stripped.isEmpty) return null;
    return DootLink(kind: kind, uid: stripped, host: normalizedHost);
  }

  @override
  bool operator ==(Object other) {
    return other is DootLink &&
        other.kind == kind &&
        other.uid == uid &&
        other.host == host;
  }

  @override
  int get hashCode => Object.hash(kind, uid, host);
}

/// Path segment used on `dootdoot.dev` and the custom scheme.
String dootLinkPathSegment(DootLinkKind kind) {
  switch (kind) {
    case DootLinkKind.task:
      return 'task';
    case DootLinkKind.note:
      return 'notes';
    case DootLinkKind.project:
      return 'project';
    case DootLinkKind.area:
      return 'area';
  }
}

/// tududi web path for the Worker fallback redirect.
String tududiEntityPath(DootLinkKind kind, String uid) {
  switch (kind) {
    case DootLinkKind.task:
      return '/task/$uid';
    case DootLinkKind.note:
      return '/notes/$uid';
    case DootLinkKind.project:
      return '/project/$uid';
    case DootLinkKind.area:
      return '/area/$uid';
  }
}

/// Take the uid prefix from a tududi slug (`uid-name` → `uid`).
String stripDootUid(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '';
  return value.split('-').first;
}

/// Normalize a `host` query value to a tududi origin, or `null` if unusable.
String? normalizeDootLinkHost(String raw) {
  try {
    final normalized = TududiUrls.normalizeBaseUrl(raw);
    final uri = Uri.parse(normalized);
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    if (uri.host.isEmpty) return null;
    if (uri.userInfo.isNotEmpty) return null;
    return normalized;
  } catch (_) {
    return null;
  }
}

Uri buildDootHttpsUri({
  required DootLinkKind kind,
  required String uid,
  required String host,
}) {
  final normalized = normalizeDootLinkHost(host) ?? host;
  return Uri(
    scheme: 'https',
    host: kDootLinkHost,
    path: '/${dootLinkPathSegment(kind)}/${stripDootUid(uid)}',
    queryParameters: {'host': normalized},
  );
}

Uri buildDootCustomSchemeUri({
  required DootLinkKind kind,
  required String uid,
  required String host,
}) {
  final normalized = normalizeDootLinkHost(host) ?? host;
  return Uri(
    scheme: kDootLinkScheme,
    host: dootLinkPathSegment(kind),
    path: '/${stripDootUid(uid)}',
    queryParameters: {'host': normalized},
  );
}

/// Parse HTTPS App Links, custom-scheme URLs, tududi Cloud URLs, and path-only
/// URIs that still carry a `host` query (Flutter may strip the https origin).
///
/// In-app routes such as `/task/:uid` without `host` return `null`.
DootLink? tryParseDootLink(Uri uri) {
  final cloudHost = _cloudHostFromUri(uri);
  final hostParam = uri.queryParameters['host'];
  final host =
      cloudHost ??
      ((hostParam == null || hostParam.trim().isEmpty)
          ? null
          : normalizeDootLinkHost(hostParam));
  if (host == null) return null;

  final segments = _entitySegments(uri);
  if (segments.isEmpty) return null;

  final kind = _kindFromSegment(segments.first);
  if (kind == null) return null;
  if (segments.length < 2) return null;

  final uid = stripDootUid(segments[1]);
  if (uid.isEmpty) return null;

  if (segments.length > 2) {
    final extra = segments[2];
    final taskDetails =
        kind == DootLinkKind.task && extra == 'details' && segments.length == 3;
    if (!taskDetails) return null;
  }

  return DootLink(kind: kind, uid: uid, host: host);
}

String? _cloudHostFromUri(Uri uri) {
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  if (uri.host != kTududiCloudLinkHost) return null;
  return normalizeDootLinkHost(TududiUrls.cloud);
}

/// Accounts whose [AccountProfile.baseUrl] matches [host].
///
/// Prefers [activeAccountId] when it matches; otherwise the most recently used.
AccountProfile? matchAccountForHost({
  required List<AccountProfile> accounts,
  required String host,
  String? activeAccountId,
}) {
  final normalized = normalizeDootLinkHost(host);
  if (normalized == null) return null;
  final matches = accounts.where((account) {
    final accountHost = normalizeDootLinkHost(account.baseUrl);
    return accountHost == normalized;
  }).toList();
  if (matches.isEmpty) return null;
  if (activeAccountId != null) {
    for (final account in matches) {
      if (account.id == activeAccountId) return account;
    }
  }
  matches.sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
  return matches.first;
}

List<String> _entitySegments(Uri uri) {
  if (uri.scheme == kDootLinkScheme) {
    if (uri.host.isNotEmpty && _kindFromSegment(uri.host) != null) {
      return [
        uri.host,
        ...uri.pathSegments.where((segment) => segment.isNotEmpty),
      ];
    }
    return uri.pathSegments.where((segment) => segment.isNotEmpty).toList();
  }

  final isHttpsLink =
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      (uri.host == kDootLinkHost || uri.host == kTududiCloudLinkHost);
  final isPathOnly = uri.scheme.isEmpty && uri.host.isEmpty;
  if (!isHttpsLink && !isPathOnly) return const [];

  return uri.pathSegments.where((segment) => segment.isNotEmpty).toList();
}

DootLinkKind? _kindFromSegment(String segment) {
  switch (segment) {
    case 'task':
      return DootLinkKind.task;
    case 'notes':
    case 'note':
      return DootLinkKind.note;
    case 'project':
    case 'projects':
      return DootLinkKind.project;
    case 'area':
    case 'areas':
      return DootLinkKind.area;
    default:
      return null;
  }
}
