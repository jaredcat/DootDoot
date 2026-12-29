import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pro_api/pro_api.dart';
import 'package:tududi_api/tududi_api.dart';

import '../../features/accounts/accounts_page.dart';
import '../../features/areas/area_detail_page.dart';
import '../../features/areas/areas_page.dart';
import '../../features/auth/sign_in_page.dart';
import '../../features/home/home_shell.dart';
import '../../features/notes/note_editor_page.dart';
import '../../features/notes/notes_page.dart';
import '../../features/onboarding/onboarding_page.dart';
import '../../features/projects/project_detail_page.dart';
import '../../features/projects/projects_page.dart';
import '../../features/search/search_page.dart';
import '../../features/search/view_detail_page.dart';
import '../../features/search/views_page.dart';
import '../../features/settings/notifications_settings_page.dart';
import '../../features/settings/today_settings_page.dart';
import '../../features/settings/settings_page.dart';
import '../../features/tasks/task_detail_page.dart';
import '../deeplink/doot_link.dart';
import '../deeplink/pending_doot_link.dart';
import '../deeplink/resolve_doot_link.dart';
import '../notifications/notification_bootstrap.dart';
import '../providers.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

String _navRedirect(List<NavPin> pins, NavPinKind kind) {
  for (var i = 0; i < pins.length; i++) {
    if (pins[i].kind == kind) return '/nav/$i';
  }
  if (pins.isNotEmpty) return '/nav/0';
  return '/more';
}

List<NavPin> _livePins(BuildContext context) {
  return ProviderScope.containerOf(context).read(bottomNavPinsProvider);
}

List<RouteBase> _moreChildRoutes(List<ProMoreRoute> proRoutes) => [
  GoRoute(path: 'projects', builder: (context, state) => const ProjectsPage()),
  GoRoute(
    path: 'projects/:uid',
    builder: (context, state) =>
        ProjectDetailPage(uid: stripDootUid(state.pathParameters['uid']!)),
  ),
  GoRoute(path: 'areas', builder: (context, state) => const AreasPage()),
  GoRoute(
    path: 'areas/:uid',
    builder: (context, state) =>
        AreaDetailPage(uid: stripDootUid(state.pathParameters['uid']!)),
  ),
  GoRoute(path: 'notes', builder: (context, state) => const NotesPage()),
  GoRoute(
    path: 'notes/:uid',
    builder: (context, state) =>
        NoteEditorPage(uid: stripDootUid(state.pathParameters['uid']!)),
  ),
  GoRoute(
    path: 'search',
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const SearchPage(),
  ),
  GoRoute(
    path: 'views',
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const ViewsPage(),
  ),
  GoRoute(
    path: 'views/:uid',
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) =>
        ViewDetailPage(uid: state.pathParameters['uid']!),
  ),
  GoRoute(
    path: 'settings',
    builder: (context, state) => const SettingsPage(),
    routes: [
      GoRoute(
        path: 'notifications',
        builder: (context, state) => const NotificationsSettingsPage(),
      ),
      GoRoute(
        path: 'today',
        builder: (context, state) => const TodaySettingsPage(),
      ),
    ],
  ),
  GoRoute(path: 'accounts', builder: (context, state) => const AccountsPage()),
  ...proRoutes.map(
    (route) => GoRoute(path: route.path, builder: route.builder),
  ),
];

StatefulShellBranch _moreBranch(List<ProMoreRoute> proRoutes) {
  return StatefulShellBranch(
    routes: [
      GoRoute(
        path: '/more',
        builder: (context, state) => const MoreTab(),
        routes: _moreChildRoutes(proRoutes),
      ),
    ],
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  // Recreate only when the user signs in or out. Account switches must not
  // dispose GoRouter mid-navigation (deep links switch accounts).
  final hasAccounts = ref.watch(
    accountsProvider.select((accounts) => accounts.isNotEmpty),
  );
  // Only the unlock bool — pin edits must not recreate the router (that would
  // reset the stack and kick the user out of Settings → Navigation).
  final isPro = ref.watch(proControllerProvider);
  final controller = ref.read(proControllerProvider.notifier);
  final proRoutes = controller.buildMoreRoutes();
  final useCustom = controller.supportsCustomNav && isPro;

  // Custom mode keeps a stable 5 slot branches + More so pin edits update the
  // bar without recreating GoRouter. Only unlock/lock rebuilds the tree.
  final initialLocation = !hasAccounts
      ? '/onboarding'
      : useCustom
      ? '/nav/0'
      : '/today';

  final List<StatefulShellBranch> branches;
  if (useCustom) {
    branches = [
      for (var i = 0; i < kCustomNavSlotCount; i++)
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/nav/$i',
              builder: (context, state) => NavPinTab(slotIndex: i),
            ),
          ],
        ),
      _moreBranch(proRoutes),
    ];
  } else {
    branches = [
      StatefulShellBranch(
        routes: [
          GoRoute(
            path: '/today',
            builder: (context, state) => const TodayTab(),
          ),
        ],
      ),
      StatefulShellBranch(
        routes: [
          GoRoute(
            path: '/upcoming',
            builder: (context, state) => const UpcomingTab(),
          ),
        ],
      ),
      StatefulShellBranch(
        routes: [
          GoRoute(
            path: '/inbox',
            builder: (context, state) => const InboxTab(),
          ),
        ],
      ),
      _moreBranch(proRoutes),
    ];
  }

  final homeLocation = useCustom ? '/nav/0' : '/today';

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    refreshListenable: ref.watch(sessionAuthRefreshProvider),
    redirect: (context, state) async {
      final incoming = tryParseDootLink(state.uri);
      if (incoming != null) {
        await ref.read(pendingDootLinkProvider.notifier).save(incoming);
      }
      final pending = incoming ?? ref.read(pendingDootLinkProvider);

      final auth = await ref.read(sessionAuthProvider.future);
      final path = state.uri.path;
      final adding = state.uri.queryParameters['add'] == '1';
      final reauth = state.uri.queryParameters['reauth'] == '1';
      final onSignIn = path == '/sign-in';
      final onOnboarding = path == '/onboarding';

      if (pending != null) {
        final pendingRedirect = await resolvePendingDootLink(
          ref: ref,
          link: pending,
          auth: auth,
          currentPath: path,
          addingAccount: adding,
        );
        if (pendingRedirect != null) return pendingRedirect;
        if (auth != SessionAuth.signedIn) {
          if (auth == SessionAuth.signedOut && (onOnboarding || onSignIn)) {
            return null;
          }
          if (auth == SessionAuth.needsReauth && onSignIn && reauth) {
            return null;
          }
        } else if (path == pending.inAppLocation) {
          return null;
        }
      }

      switch (auth) {
        case SessionAuth.signedOut:
          if (onOnboarding || onSignIn) return null;
          if (pending != null) return signInLocationForHost(pending.host);
          return '/onboarding';
        case SessionAuth.needsReauth:
          if (onSignIn && reauth) return null;
          final account = ref.read(activeAccountProvider);
          final kind = account != null && TududiUrls.isCloud(account.baseUrl)
              ? 'cloud'
              : 'self';
          return '/sign-in?kind=$kind&reauth=1';
        case SessionAuth.signedIn:
          if (onOnboarding || (onSignIn && !adding)) {
            if (pending != null) return pending.inAppLocation;
            return homeLocation;
          }
          return null;
      }
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingPage(),
      ),
      GoRoute(
        path: '/sign-in',
        builder: (context, state) {
          final kind = state.uri.queryParameters['kind'] ?? 'cloud';
          final add = state.uri.queryParameters['add'] == '1';
          final reauth = state.uri.queryParameters['reauth'] == '1';
          final url = state.uri.queryParameters['url'];
          return SignInPage(
            kind: kind,
            addingAccount: add,
            reauth: reauth,
            initialBaseUrl: url,
          );
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return NotificationBootstrap(
            child: HomeShell(
              navigationShell: navigationShell,
              locationPath: state.uri.path,
            ),
          );
        },
        branches: branches,
      ),
      GoRoute(
        path: '/task/:uid',
        builder: (context, state) =>
            TaskDetailPage(uid: stripDootUid(state.pathParameters['uid']!)),
        routes: [
          GoRoute(
            path: 'details',
            redirect: (context, state) {
              final uid = stripDootUid(state.pathParameters['uid']!);
              return '/task/$uid';
            },
          ),
        ],
      ),
      GoRoute(
        path: '/notes/new',
        builder: (context, state) => const NoteEditorPage(uid: null),
      ),
      GoRoute(
        path: '/notes/:uid',
        redirect: (context, state) {
          final uid = stripDootUid(state.pathParameters['uid']!);
          return '/more/notes/$uid';
        },
      ),
      GoRoute(
        path: '/project/:uid',
        redirect: (context, state) {
          final uid = stripDootUid(state.pathParameters['uid']!);
          return '/more/projects/$uid';
        },
      ),
      GoRoute(
        path: '/area/:uid',
        redirect: (context, state) {
          final uid = stripDootUid(state.pathParameters['uid']!);
          return '/more/areas/$uid';
        },
      ),
      if (useCustom) ...[
        GoRoute(
          path: '/today',
          redirect: (context, state) =>
              _navRedirect(_livePins(context), NavPinKind.today),
        ),
        GoRoute(
          path: '/upcoming',
          redirect: (context, state) =>
              _navRedirect(_livePins(context), NavPinKind.upcoming),
        ),
        GoRoute(
          path: '/inbox',
          redirect: (context, state) =>
              _navRedirect(_livePins(context), NavPinKind.inbox),
        ),
      ],
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(child: Text(state.error?.toString() ?? 'Not found')),
    ),
  );
  ref.onDispose(router.dispose);
  return router;
});
