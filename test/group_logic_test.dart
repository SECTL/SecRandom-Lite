import 'package:flutter_test/flutter_test.dart';
import 'package:secrandom_lite/models/student.dart';
import 'package:secrandom_lite/providers/app_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/isolated_data_dir.dart';
import 'helpers/test_students.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  isolateDataServiceDir();

  setUp(() async {
    clearTestDataDir();
    SharedPreferences.setMockInitialValues({});
  });

  test('空小组名保留且重命名/删除小组可用', () async {
    final provider = AppProvider();
    addTearDown(() async {
      await provider.waitForPendingConfigSave();
      provider.dispose();
    });
    await provider.ready;

    await provider.addStudentToClass('c1', name: 'A', gender: '男', group: '  ');
    await provider.addStudentToClass('c1', name: 'B', gender: '女', group: '2');
    await provider.addStudentToClass('c1', name: 'C', gender: '男', group: '1');
    await provider.batchImportStudents(
      'c1',
      names: ['D'],
      genders: ['女'],
      groups: [],
    );

    expect(provider.allStudents.firstWhere((s) => s.name == 'A').group, '');
    expect(provider.allStudents.firstWhere((s) => s.name == 'D').group, '');
    expect(provider.getGroupsForClass('c1'), ['', '1', '2']);
    expect(provider.getGroupNamesForClass('c1'), ['', '1', '2']);

    await provider.renameGroupInClass('c1', '2', '二组');
    expect(
      provider.allStudents.firstWhere((s) => s.name == 'B').group,
      '二组',
    );

    await provider.renameGroupInClass('c1', '二组', '');
    await provider.renameGroupInClass('c1', '1', '二组');
    expect(
      provider.allStudents.firstWhere((s) => s.name == 'B').group,
      '二组',
    );
    expect(
      provider.allStudents.firstWhere((s) => s.name == 'C').group,
      '1',
    );

    await provider.deleteGroupFromClass('c1', '二组');
    expect(
      provider.allStudents.firstWhere((s) => s.name == 'B').group,
      '',
    );

    await provider.deleteGroupFromClass('c1', '');
    expect(
      provider.allStudents.firstWhere((s) => s.name == 'A').group,
      '',
    );

    final legacy = Student.fromJson({
      'id': 1,
      'name': 'X',
      'gender': '男',
      'exist': true,
    });
    expect(legacy.group, '');
  });
}
