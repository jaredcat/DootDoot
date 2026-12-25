import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pro_api/pro_api.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/widgets/shell_list_padding.dart';
import 'home_shell.dart';

class MorePage extends ConsumerWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPro = ref.watch(proControllerProvider);
    final controller = ref.watch(proControllerProvider.notifier);
    final destinations = controller.destinations;
    final useCustom = ref.watch(useCustomBottomNavProvider);
    final pins = ref.watch(bottomNavPinsProvider);
    final hiddenRoutes = useCustom
        ? pins.map((p) => p.moreRouteToHide).whereType<String>().toSet()
        : <String>{};
    final hiddenKinds = useCustom
        ? pins.map((p) => p.kind).toSet()
        : <NavPinKind>{};

    bool hideRoute(String route) => hiddenRoutes.contains(route);
    bool hideKind(NavPinKind kind) => hiddenKinds.contains(kind);

    return ListView(
      padding: shellListPadding(context),
      children: [
        if (!hideKind(NavPinKind.projects) && !hideRoute('/more/projects'))
          _tile(
            context,
            icon: Symbols.folder,
            title: 'Projects',
            onTap: () => context.push('/more/projects'),
          ),
        if (!hideKind(NavPinKind.areas) && !hideRoute('/more/areas'))
          _tile(
            context,
            icon: Symbols.layers,
            title: 'Areas',
            onTap: () => context.push('/more/areas'),
          ),
        if (!hideKind(NavPinKind.notes) && !hideRoute('/more/notes'))
          _tile(
            context,
            icon: Symbols.notes,
            title: 'Notes',
            onTap: () => context.push('/more/notes'),
          ),
        if (destinations.isNotEmpty) ...[
          const Divider(),
          ...destinations
              .where((dest) => !hideRoute(dest.route))
              .map(
                (dest) => _tile(
                  context,
                  icon: dest.icon,
                  title: dest.title,
                  subtitle: isPro ? null : 'Pro enhancement',
                  trailing: isPro ? null : const ProBadge(),
                  onTap: () => openProFeature(context, ref, route: dest.route),
                ),
              ),
        ],
        const Divider(),
        if (!hideKind(NavPinKind.search) && !hideRoute('/more/search'))
          _tile(
            context,
            icon: Symbols.search,
            title: 'Search',
            onTap: () => context.push('/more/search'),
          ),
        _tile(
          context,
          icon: Symbols.bookmark,
          title: 'Views',
          onTap: () => context.push('/more/views'),
        ),
        if (!hideKind(NavPinKind.accounts) && !hideRoute('/more/accounts'))
          _tile(
            context,
            icon: Symbols.switch_account,
            title: 'Accounts',
            onTap: () => context.push('/more/accounts'),
          ),
        if (!hideKind(NavPinKind.settings) && !hideRoute('/more/settings'))
          _tile(
            context,
            icon: Symbols.settings,
            title: 'Settings',
            onTap: () => context.push('/more/settings'),
          ),
      ],
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    String? subtitle,
    Widget? trailing,
  }) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: trailing ?? const Icon(Symbols.chevron_right),
      onTap: onTap,
    );
  }
}
