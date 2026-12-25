import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:test/test.dart';
import 'package:tududi_api/tududi_api.dart';

void main() {
  group('TududiUrls', () {
    test('normalizes host without scheme', () {
      expect(
        TududiUrls.normalizeBaseUrl('tududi.example.com'),
        'https://tududi.example.com',
      );
    });

    test('strips trailing slash and /api', () {
      expect(
        TududiUrls.normalizeBaseUrl('https://app.tududi.com/api/'),
        'https://app.tududi.com',
      );
    });

    test('detects cloud', () {
      expect(TududiUrls.isCloud(TududiUrls.cloud), isTrue);
      expect(TududiUrls.isCloud('https://home.lan:3002'), isFalse);
    });
  });

  group('models', () {
    test('parses api key list and create payloads', () {
      final listed = ApiKeyInfo.fromJson({
        'id': 9,
        'name': 'DootDoot · Pixel 8 · a1b2c3d4',
        'token_prefix': 'tt_6f654c53c',
        'created_at': '2026-11-12T14:38:10Z',
        'last_used_at': null,
        'expires_at': null,
        'revoked_at': null,
      });
      expect(listed.id, 9);
      expect(listed.isActive, isTrue);
      expect(listed.tokenPrefix, 'tt_6f654c53c');

      final created = ApiKeyCreated.fromJson({
        'token': 'tt_abc',
        'apiKey': {
          'id': 10,
          'name': 'DootDoot · Pixel 8 · a1b2c3d4',
          'token_prefix': 'tt_abc',
        },
      });
      expect(created.token, 'tt_abc');
      expect(created.id, 10);
      expect(created.name, 'DootDoot · Pixel 8 · a1b2c3d4');
    });

    test('parses task json', () {
      final task = TududiTask.fromJson({
        'id': 1,
        'uid': 'abc',
        'name': 'Daily',
        'original_name': 'Walk dog',
        'status': 0,
        'priority': 'high',
        'due_date': '2026-11-08',
        'tags': [
          {'id': 2, 'name': 'home'},
        ],
      });
      expect(task.displayName, 'Walk dog');
      expect(task.tags.single.name, 'home');
      expect(task.isOpen, isTrue);
      expect(task.toPatchJson()['name'], 'Walk dog');
      expect(task.toCreateJson()['name'], 'Walk dog');
    });

    test('tasks that differ only by due time are not equal', () {
      const morning = TududiTask(
        id: 1,
        uid: 'abc',
        name: 'Rewards',
        dueDate: '2026-12-25',
        dueTime: '09:00',
      );
      const midnight = TududiTask(
        id: 1,
        uid: 'abc',
        name: 'Rewards',
        dueDate: '2026-12-25',
        dueTime: '00:00',
      );
      expect(morning, isNot(midnight));
    });

    test('formats project state labels', () {
      expect(ProjectState.label('not_started'), 'Not started');
      expect(ProjectState.label('in_progress'), 'In progress');
      expect(ProjectState.label('planned'), 'Planned');
      expect(ProjectState.label(null), '');
    });

    test('parses habit json from a realistic /api/habits item', () {
      final habit = TududiHabit.fromJson({
        'id': 12,
        'uid': 'habit-uid',
        'name': 'Floss',
        'habit_mode': true,
        'habit_current_streak': 4,
        'habit_progress': {'today_check_ins': 1, 'met': true},
      });
      expect(habit.streak, 4);
      expect(habit.completedToday, isTrue);

      final cached = TududiHabit.fromJson({
        'id': 12,
        'uid': 'habit-uid',
        'name': 'Floss',
        'streak': 4,
        'completed_today': true,
      });
      expect(cached.streak, 4);
      expect(cached.completedToday, isTrue);

      final open = TududiHabit.fromJson({
        'id': 13,
        'name': 'Stretch',
        'habit_current_streak': 0,
        'habit_progress': {'today_check_ins': 0, 'met': false},
      });
      expect(open.streak, 0);
      expect(open.completedToday, isFalse);
    });

    test('LoginResult distinguishes success from mfa_required', () {
      final ok = LoginResult.fromJson({
        'user': {'uid': 'user-uid', 'email': 'ada@example.com', 'name': 'Ada'},
      });
      expect(ok.mfaRequired, isFalse);
      expect(ok.user?.email, 'ada@example.com');
      expect(ok.user?.uid, 'user-uid');
      expect(ok.user?.id, 0);

      final pending = LoginResult.fromJson({'mfa_required': true});
      expect(pending.mfaRequired, isTrue);
      expect(pending.user, isNull);
    });
  });

  group('OIDC and errors', () {
    test('parses Cloud { providers } and a raw list', () {
      final wrapped = parseOidcProviders({
        'providers': [
          {'slug': 'google', 'name': 'Google', 'type': 'oidc'},
        ],
      });
      expect(wrapped, hasLength(1));
      expect(wrapped.single['slug'], 'google');

      final raw = parseOidcProviders([
        {'slug': 'github', 'name': 'GitHub'},
      ]);
      expect(raw.single['name'], 'GitHub');
    });

    test('extracts login errors[]', () {
      expect(
        extractTududiError({
          'errors': ['Invalid credentials'],
        }),
        'Invalid credentials',
      );
      expect(extractTududiError({'error': 'Nope'}), 'Nope');
    });
  });

  group('client routes', () {
    late _RecordingAdapter adapter;
    late TududiClient client;

    setUp(() {
      adapter = _RecordingAdapter();
      final dio = Dio(
        BaseOptions(
          baseUrl: 'https://tududi.example.com',
          validateStatus: (code) => code != null && code < 500,
        ),
      )..httpClientAdapter = adapter;
      client = TududiClient(dio: dio, baseUrl: 'https://tududi.example.com');
    });

    test('uses plural area, goal, and habit mutation paths', () async {
      adapter.responses['POST /api/areas'] = {'uid': 'a1', 'name': 'Home'};
      adapter.responses['PATCH /api/areas/a1'] = {'uid': 'a1', 'name': 'House'};
      adapter.responses['GET /api/goals/g1'] = {
        'goal': {'uid': 'g1', 'name': 'Ship'},
      };
      adapter.responses['PATCH /api/goals/g1'] = {
        'goal': {'uid': 'g1', 'name': 'Shipped'},
      };
      adapter.responses['GET /api/habits/h1/completions'] = {
        'completions': [
          {'id': 9, 'completed_at': '2026-12-25T12:00:00Z'},
        ],
      };

      await client.createArea({'name': 'Home'});
      await client.updateArea('a1', {'name': 'House'});
      await client.deleteArea('a1');
      await client.getGoal('g1');
      await client.updateGoal('g1', {'name': 'Shipped'});
      await client.completeHabit('h1');
      await client.listHabitCompletions('h1');
      await client.deleteHabitCompletion('h1', 9);

      expect(
        adapter.paths,
        containsAll([
          'POST /api/areas',
          'PATCH /api/areas/a1',
          'DELETE /api/areas/a1',
          'GET /api/goals/g1',
          'PATCH /api/goals/g1',
          'POST /api/habits/h1/complete',
          'GET /api/habits/h1/completions',
          'DELETE /api/habits/h1/completions/9',
        ]),
      );
    });

    test('loads OIDC providers from { providers }', () async {
      adapter.responses['GET /api/oidc/providers'] = {
        'providers': [
          {'slug': 'google', 'name': 'Google', 'type': 'oidc'},
        ],
      };
      final providers = await client.listOidcProviders();
      expect(providers.single['slug'], 'google');
    });

    test('surfaces login errors[] from a 401', () async {
      adapter.statusCodes['POST /api/login'] = 401;
      adapter.responses['POST /api/login'] = {
        'errors': ['Invalid credentials'],
      };
      await expectLater(
        client.login(email: 'ada@example.com', password: 'wrong'),
        throwsA(
          isA<TududiApiException>().having(
            (e) => e.message,
            'message',
            'Invalid credentials',
          ),
        ),
      );
    });

    test('posts MFA code to /api/login/mfa', () async {
      adapter.responses['POST /api/login/mfa'] = {
        'user': {'uid': 'u1', 'email': 'ada@example.com'},
      };
      final result = await client.completeMfaLogin(code: '123456');
      expect(result.user?.email, 'ada@example.com');
      expect(adapter.lastBody, {'code': '123456'});
    });

    test('sends overdue and no_due_date as extras', () async {
      adapter.responses['GET /api/search'] = {'tasks': []};
      await client.search('milk', due: 'overdue');
      expect(adapter.lastQuery?['extras'], 'overdue');
      expect(adapter.lastQuery?.containsKey('due'), isFalse);

      await client.search('milk', due: 'no_due_date');
      expect(adapter.lastQuery?['extras'], 'no_due_date');
      expect(adapter.lastQuery?.containsKey('due'), isFalse);

      await client.search('milk', due: 'today');
      expect(adapter.lastQuery?['due'], 'today');
      expect(adapter.lastQuery?.containsKey('extras'), isFalse);
    });

    test('groups current tududi search results by type', () async {
      adapter.responses['GET /api/search'] = {
        'results': [
          {
            'type': 'Task',
            'uid': 't1',
            'name': 'Order iCode shirts',
            'priority': 2,
          },
          {'type': 'Project', 'uid': 'p1', 'name': 'iCode Operations'},
          {
            'type': 'Note',
            'uid': 'n1',
            'name': 'Order notes',
            'description': 'shirts',
          },
          {'type': 'Tag', 'uid': 'g1', 'name': 'errands'},
        ],
      };
      final result = await client.search('Order');
      expect(adapter.lastQuery?['limit'], 20);
      expect((result['tasks'] as List).single['name'], 'Order iCode shirts');
      expect((result['tasks'] as List).single['priority'], 'high');
      expect((result['projects'] as List).single['name'], 'iCode Operations');
      expect((result['notes'] as List).single['title'], 'Order notes');
      expect((result['notes'] as List).single['content'], 'shirts');
    });
  });

  group('normalizeSearchResponse', () {
    test('keeps older grouped payloads', () {
      final result = normalizeSearchResponse({
        'tasks': [
          {'uid': 't1', 'name': 'Buy milk'},
        ],
        'projects': [
          {'uid': 'p1', 'name': 'Home'},
        ],
        'notes': [
          {'uid': 'n1', 'title': 'Milk ideas'},
        ],
      });
      expect((result['tasks'] as List).single['name'], 'Buy milk');
      expect((result['projects'] as List).single['name'], 'Home');
      expect((result['notes'] as List).single['title'], 'Milk ideas');
    });
  });
}

class _RecordingAdapter implements HttpClientAdapter {
  final responses = <String, Object?>{};
  final statusCodes = <String, int>{};
  final paths = <String>[];
  Map<String, dynamic>? lastQuery;
  Object? lastBody;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final key = '${options.method} ${options.path}';
    paths.add(key);
    lastQuery = options.queryParameters.isEmpty
        ? null
        : Map<String, dynamic>.from(options.queryParameters);
    lastBody = options.data;
    final status = statusCodes[key] ?? 200;
    final payload = responses[key] ?? <String, dynamic>{};
    return ResponseBody.fromString(
      jsonEncode(payload),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
