import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:secrandom_lite/providers/app_provider.dart';
import 'package:secrandom_lite/screens/settings/rollcall_settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/isolated_data_dir.dart';
import 'helpers/test_students.dart';

class _RecordingProvider extends AppProvider {
  int? movedId;
  String? movedGroup;

  @override
  Future<void> updateStudentInClass(
    String className,
    int id, {
    String? name,
    String? gender,
    String? group,
    bool? exist,
  }) async {
    movedId = id;
    movedGroup = group;
  }

  Future<void> applyMovedStudent() async {
    final id = movedId;
    if (id == null) return;
    await super.updateStudentInClass('1', id, group: movedGroup);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  isolateDataServiceDir();

  setUp(() async {
    clearTestDataDir();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('可视化分组入口和拖拽调整小组', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    late _RecordingProvider provider;
    await tester.runAsync(() async {
      provider = _RecordingProvider();
      await provider.ready;
      await provider.addStudentToClass(
        '1',
        name: 'Alice',
        gender: '女',
        group: '1',
      );
      await provider.addStudentToClass(
        '1',
        name: 'Bob',
        gender: '男',
        group: '2',
      );
    });
    addTearDown(() async {
      await provider.waitForPendingConfigSave();
      provider.dispose();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: ClassStudentSettingsScreen(className: '1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('可视化分组'), findsOneWidget);
    await tester.tap(find.byTooltip('可视化分组'));
    await tester.pumpAndSettle();
    expect(find.text('1 · 可视化分组'), findsOneWidget);

    final source = find.byKey(const ValueKey('student_tile_1'));
    final target = find.byKey(const ValueKey('group_target_2'));
    expect(source, findsOneWidget);
    expect(target, findsOneWidget);

    final start = tester.getCenter(source);
    final end = tester.getCenter(target);
    final gesture = await tester.startGesture(start);
    await tester.pump();
    await gesture.moveTo(Offset(start.dx + 20, start.dy));
    await tester.pump();
    await gesture.moveTo(end);
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(provider.movedId, 1);
    expect(provider.movedGroup, '2');

    await tester.runAsync(provider.applyMovedStudent);
    await tester.pumpAndSettle();

    expect(
      provider.allStudents.firstWhere((s) => s.name == 'Alice').group,
      '2',
    );
    expect(find.text('2 人'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}
