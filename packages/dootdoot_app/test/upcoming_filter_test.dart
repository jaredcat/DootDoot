import 'package:dootdoot_app/core/providers.dart';
import 'package:dootdoot_app/features/tasks/task_list_view.dart';
import 'package:dootdoot_app/features/tasks/task_providers.dart';
import 'package:dootdoot_design/dootdoot_design.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tududi_api/tududi_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  configureDesignForTests();

  testWidgets('Completed upcoming filter stays fully visible at 384dp', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(384, 832);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tasksProvider.overrideWith(
            (ref, filter) async => const <TududiTask>[],
          ),
        ],
        child: MaterialApp(
          theme: DootTheme.dark(),
          home: const Scaffold(
            body: TaskListView(filter: TaskListFilter.upcoming),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final completed = find.text('Completed');
    expect(completed, findsOneWidget);
    final idleHeight = tester.getSize(completed).height;
    final paragraph = tester.renderObject<RenderParagraph>(completed);
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(
      paragraph.size.width + 0.5,
      greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
    );

    await tester.tap(completed);
    await tester.pumpAndSettle();

    expect(tester.getSize(completed).height, idleHeight);
    final selected = tester.renderObject<RenderParagraph>(completed);
    expect(selected.didExceedMaxLines, isFalse);
    expect(
      selected.size.width + 0.5,
      greaterThanOrEqualTo(selected.getMaxIntrinsicWidth(double.infinity)),
    );
  });
}
