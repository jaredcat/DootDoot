import 'package:dootdoot_app/core/accounts/account_profile.dart';
import 'package:dootdoot_app/core/deeplink/doot_link.dart';
import 'package:flutter_test/flutter_test.dart';

AccountProfile _account({
  required String id,
  required String baseUrl,
  DateTime? lastUsedAt,
}) {
  final used = lastUsedAt ?? DateTime.utc(2026, 1, 1);
  return AccountProfile(
    id: id,
    baseUrl: baseUrl,
    label: id,
    email: '$id@example.com',
    authKind: AccountAuthKind.apiToken,
    createdAt: used,
    lastUsedAt: used,
  );
}

void main() {
  group('tryParseDootLink', () {
    test('parses https task links and strips slugs', () {
      final link = tryParseDootLink(
        Uri.parse(
          'https://dootdoot.dev/task/tsk_abc-buy-milk?host=${Uri.encodeQueryComponent('https://app.tududi.com')}',
        ),
      );
      expect(link, isNotNull);
      expect(link!.kind, DootLinkKind.task);
      expect(link.uid, 'tsk_abc');
      expect(link.host, 'https://app.tududi.com');
      expect(link.inAppLocation, '/task/tsk_abc');
    });

    test('parses custom scheme, notes, projects, areas, and task details', () {
      expect(
        tryParseDootLink(
          Uri.parse(
            'dootdoot://notes/n1?host=${Uri.encodeQueryComponent('https://home.example/tududi')}',
          ),
        )?.inAppLocation,
        '/more/notes/n1',
      );
      expect(
        tryParseDootLink(
          Uri.parse(
            '/project/p1-slug?host=${Uri.encodeQueryComponent('http://zima.local:3002')}',
          ),
        )?.host,
        'http://zima.local:3002',
      );
      expect(
        tryParseDootLink(
          Uri.parse(
            'https://dootdoot.dev/area/a1?host=${Uri.encodeQueryComponent('https://app.tududi.com')}',
          ),
        )?.kind,
        DootLinkKind.area,
      );
      expect(
        tryParseDootLink(
          Uri.parse(
            'https://dootdoot.dev/task/tsk_abc/details?host=${Uri.encodeQueryComponent('https://app.tududi.com')}',
          ),
        )?.uid,
        'tsk_abc',
      );
    });

    test('ignores in-app task routes without host', () {
      expect(tryParseDootLink(Uri.parse('/task/tsk_abc')), isNull);
    });

    test('parses tududi Cloud URLs without a host query', () {
      final link = tryParseDootLink(
        Uri.parse('https://app.tududi.com/task/tsk_abc-buy-milk'),
      );
      expect(link, isNotNull);
      expect(link!.kind, DootLinkKind.task);
      expect(link.uid, 'tsk_abc');
      expect(link.host, 'https://app.tududi.com');
      expect(
        tryParseDootLink(Uri.parse('https://app.tududi.com/notes/n1'))?.kind,
        DootLinkKind.note,
      );
      expect(
        tryParseDootLink(
          Uri.parse('https://app.tududi.com/task/tsk_abc/details'),
        )?.uid,
        'tsk_abc',
      );
    });

    test('rejects javascript hosts', () {
      expect(
        tryParseDootLink(
          Uri.parse(
            'https://dootdoot.dev/task/tsk_abc?host=${Uri.encodeQueryComponent('javascript:alert(1)')}',
          ),
        ),
        isNull,
      );
    });
  });

  group('buildDootHttpsUri', () {
    test('round-trips through the parser', () {
      final uri = buildDootHttpsUri(
        kind: DootLinkKind.project,
        uid: 'p1',
        host: 'https://app.tududi.com/',
      );
      expect(uri.host, kDootLinkHost);
      final parsed = tryParseDootLink(uri);
      expect(parsed?.uid, 'p1');
      expect(parsed?.kind, DootLinkKind.project);
    });
  });

  group('matchAccountForHost', () {
    final cloud = _account(
      id: 'cloud',
      baseUrl: 'https://app.tududi.com',
      lastUsedAt: DateTime.utc(2026, 1, 1),
    );
    final selfNew = _account(
      id: 'self-new',
      baseUrl: 'https://home.example',
      lastUsedAt: DateTime.utc(2026, 6, 1),
    );
    final selfOld = _account(
      id: 'self-old',
      baseUrl: 'https://home.example',
      lastUsedAt: DateTime.utc(2026, 2, 1),
    );

    test('prefers the active account when the host matches', () {
      final match = matchAccountForHost(
        accounts: [cloud, selfOld, selfNew],
        host: 'https://home.example',
        activeAccountId: 'self-old',
      );
      expect(match?.id, 'self-old');
    });

    test('otherwise picks the most recently used match', () {
      final match = matchAccountForHost(
        accounts: [cloud, selfOld, selfNew],
        host: 'https://home.example/',
        activeAccountId: 'cloud',
      );
      expect(match?.id, 'self-new');
    });
  });
}
