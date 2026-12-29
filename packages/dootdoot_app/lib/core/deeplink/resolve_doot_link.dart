import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pro_api/pro_api.dart';
import 'package:tududi_api/tududi_api.dart';

import '../providers.dart';
import 'doot_link.dart';
import 'pending_doot_link.dart';

String signInLocationForHost(String host, {bool addingAccount = false}) {
  final kind = TududiUrls.isCloud(host) ? 'cloud' : 'self';
  final params = <String, String>{
    'kind': kind,
    'url': host,
    if (addingAccount) 'add': '1',
  };
  return Uri(path: '/sign-in', queryParameters: params).toString();
}

/// Apply account matching for the pending [link] and return a redirect target.
///
/// Returns `null` when the current location is already the entity screen.
/// Clears the pending link only after the matching account is active.
Future<String?> resolvePendingDootLink({
  required Ref ref,
  required DootLink link,
  required SessionAuth auth,
  required String currentPath,
  required bool addingAccount,
}) async {
  switch (auth) {
    case SessionAuth.signedOut:
      if (currentPath == '/sign-in' || currentPath == '/onboarding') {
        return null;
      }
      return signInLocationForHost(link.host);
    case SessionAuth.needsReauth:
      final active = ref.read(activeAccountProvider);
      if (active != null &&
          normalizeDootLinkHost(active.baseUrl) == link.host) {
        if (currentPath == '/sign-in') return null;
        final kind = TududiUrls.isCloud(active.baseUrl) ? 'cloud' : 'self';
        return '/sign-in?kind=$kind&reauth=1';
      }
      if (currentPath == '/sign-in' && addingAccount) return null;
      return signInLocationForHost(link.host, addingAccount: true);
    case SessionAuth.signedIn:
      return _resolveSignedIn(
        ref: ref,
        link: link,
        currentPath: currentPath,
        addingAccount: addingAccount,
      );
  }
}

Future<String?> _resolveSignedIn({
  required Ref ref,
  required DootLink link,
  required String currentPath,
  required bool addingAccount,
}) async {
  final accounts = ref.read(accountsProvider);
  final activeId = ref.read(activeAccountIdProvider);
  final match = matchAccountForHost(
    accounts: accounts,
    host: link.host,
    activeAccountId: activeId,
  );

  if (match != null) {
    if (match.id != activeId) {
      await ref.read(activeAccountIdProvider.notifier).switchTo(match.id);
      ref.invalidate(sessionAuthProvider);
      final tokenOk = await ref
          .read(accountStoreProvider)
          .hasBearerToken(match.id);
      if (!tokenOk) {
        if (currentPath == '/sign-in') return null;
        final kind = TududiUrls.isCloud(match.baseUrl) ? 'cloud' : 'self';
        return '/sign-in?kind=$kind&reauth=1';
      }
      // Stay on the pending link until the post-switch redirect lands.
      return link.inAppLocation;
    }
    if (currentPath == link.inAppLocation) {
      await ref.read(pendingDootLinkProvider.notifier).clear();
      return null;
    }
    return link.inAppLocation;
  }

  if (currentPath == '/sign-in' && addingAccount) return null;

  final controller = ref.read(proControllerProvider.notifier);
  final canAdd = canAddAccount(
    accountCount: accounts.length,
    controller: controller,
  );
  // Free users who cannot add still go to add-account so the Pro gate explains
  // why this link's server cannot be opened.
  return signInLocationForHost(
    link.host,
    addingAccount: canAdd || accounts.isNotEmpty,
  );
}
