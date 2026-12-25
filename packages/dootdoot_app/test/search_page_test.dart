import 'package:dio/dio.dart';
import 'package:dootdoot_app/core/providers.dart';
import 'package:dootdoot_app/features/search/search_page.dart';
import 'package:dootdoot_design/dootdoot_design.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tududi_api/tududi_api.dart';

class _FakeSearchClient extends TududiClient {
  _FakeSearchClient() : super(dio: Dio(), baseUrl: 'https://example.com');

  final queries = <String>[];

  @override
  Future<Map<String, dynamic>> search(
    String query, {
    String? priority,
    String? due,
    String? defer,
    List<String>? tags,
  }) async {
    queries.add(query);
    return {
      'tasks': [
        {'uid': 't1', 'name': 'Tesla - Brake Fluid'},
        {'uid': 't2', 'name': 'Order iCode shirts'},
      ],
      'projects': const [],
      'notes': const [],
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  configureDesignForTests();

  Future<_FakeSearchClient> pumpSearch(WidgetTester tester) async {
    final client = _FakeSearchClient();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tududiClientProvider.overrideWith((ref) async => client)],
        child: MaterialApp(theme: DootTheme.dark(), home: const SearchPage()),
      ),
    );
    await tester.pump();
    return client;
  }

  testWidgets('debounces typeahead and searches after a pause', (tester) async {
    final client = await pumpSearch(tester);

    await tester.enterText(find.byType(TextField), 'tes');
    await tester.pump();
    expect(client.queries, isEmpty);
    expect(find.text('Tesla - Brake Fluid'), findsNothing);

    await tester.pump(searchDebounce - const Duration(milliseconds: 1));
    expect(client.queries, isEmpty);

    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(client.queries, ['tes']);
    expect(find.text('Tesla - Brake Fluid'), findsOneWidget);
    expect(find.text('Order iCode shirts'), findsNothing);
  });

  testWidgets('coalesces rapid typing into one search', (tester) async {
    final client = await pumpSearch(tester);

    await tester.enterText(find.byType(TextField), 't');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'te');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'tesla');
    await tester.pump(searchDebounce);
    await tester.pump();

    expect(client.queries, ['tesla']);
    expect(find.text('Tesla - Brake Fluid'), findsOneWidget);
  });

  testWidgets(
    'clearing the field cancels search and restores the empty state',
    (tester) async {
      final client = await pumpSearch(tester);

      await tester.enterText(find.byType(TextField), 'tesla');
      await tester.pump(searchDebounce);
      await tester.pump();
      expect(find.text('Tesla - Brake Fluid'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(find.text('Tesla - Brake Fluid'), findsNothing);
      expect(find.text('Search tududi'), findsWidgets);
      expect(client.queries, ['tesla']);
    },
  );
}
