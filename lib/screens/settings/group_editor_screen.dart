import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/student.dart';
import '../../providers/app_provider.dart';
import '../../utils/group_name.dart';

enum _GroupAction { rename, delete }

class GroupEditorScreen extends StatefulWidget {
  final String className;

  const GroupEditorScreen({super.key, required this.className});

  @override
  State<GroupEditorScreen> createState() => _GroupEditorScreenState();
}

class _GroupEditorScreenState extends State<GroupEditorScreen> {
  bool get _isMobilePlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  List<Student> _studentsInGroup(List<Student> students, String group) {
    return students.where((s) => s.group.trim() == group).toList();
  }

  Future<void> _moveStudent(
    AppProvider provider,
    int id,
    String targetGroup,
  ) async {
    Student? student;
    for (final item in provider.allStudents) {
      if (item.className == widget.className && item.id == id) {
        student = item;
        break;
      }
    }
    if (student == null || student.group.trim() == targetGroup) return;
    try {
      await provider.updateStudentInClass(
        widget.className,
        id,
        group: targetGroup,
      );
    } catch (_) {
      _showMessage('调整小组失败');
    }
  }

  Future<void> _createGroup(AppProvider provider) async {
    final existing = provider.getGroupNamesForClass(widget.className);
    final controller = TextEditingController();
    String? error;

    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('新建小组'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: '小组名称',
              hintText: '请输入小组名称',
              errorText: error,
            ),
            onSubmitted: (_) {
              final trimmed = controller.text.trim();
              if (trimmed.isEmpty) {
                setDialogState(() => error = '小组名不能为空');
                return;
              }
              if (existing.contains(trimmed)) {
                setDialogState(() => error = '小组已存在');
                return;
              }
              Navigator.pop(dialogContext, trimmed);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                final trimmed = controller.text.trim();
                if (trimmed.isEmpty) {
                  setDialogState(() => error = '小组名不能为空');
                  return;
                }
                if (existing.contains(trimmed)) {
                  setDialogState(() => error = '小组已存在');
                  return;
                }
                Navigator.pop(dialogContext, trimmed);
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (name == null) return;
    try {
      await provider.addGroupToClass(widget.className, name);
    } catch (_) {
      _showMessage('新建小组失败');
    }
  }

  Future<void> _renameGroup(AppProvider provider, String oldName) async {
    final existing = provider.getGroupNamesForClass(widget.className);
    final controller = TextEditingController(text: oldName);
    String? error;

    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('重命名小组'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: '小组名称',
              errorText: error,
            ),
            onSubmitted: (_) {
              final trimmed = controller.text.trim();
              if (trimmed.isEmpty) {
                setDialogState(() => error = '小组名不能为空');
                return;
              }
              if (trimmed == oldName) {
                setDialogState(() => error = '小组名未变化');
                return;
              }
              if (existing.contains(trimmed)) {
                setDialogState(() => error = '小组已存在');
                return;
              }
              Navigator.pop(dialogContext, trimmed);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                final trimmed = controller.text.trim();
                if (trimmed.isEmpty) {
                  setDialogState(() => error = '小组名不能为空');
                  return;
                }
                if (trimmed == oldName) {
                  setDialogState(() => error = '小组名未变化');
                  return;
                }
                if (existing.contains(trimmed)) {
                  setDialogState(() => error = '小组已存在');
                  return;
                }
                Navigator.pop(dialogContext, trimmed);
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (newName == null) return;
    try {
      await provider.renameGroupInClass(
        widget.className,
        oldName,
        newName,
      );
    } catch (_) {
      _showMessage('重命名小组失败');
    }
  }

  Future<void> _deleteGroup(AppProvider provider, String groupName) async {
    final count = provider.allStudents
        .where(
          (s) => s.className == widget.className && s.group.trim() == groupName,
        )
        .length;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除小组'),
        content: Text(
          count > 0
              ? '删除小组“$groupName”后，组内 $count 名学生将移到未分组。'
              : '确定删除小组“$groupName”吗？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await provider.deleteGroupFromClass(widget.className, groupName);
    } catch (_) {
      _showMessage('删除小组失败');
    }
  }

  Widget _buildGroupHeader(
    BuildContext context,
    AppProvider provider,
    String group,
    int count,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              groupDisplayName(group),
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          Text('$count 人', style: Theme.of(context).textTheme.bodySmall),
          if (group.isNotEmpty)
            PopupMenuButton<_GroupAction>(
              tooltip: '小组操作',
              icon: const Icon(Icons.more_vert, size: 20),
              onSelected: (action) {
                if (action == _GroupAction.rename) {
                  _renameGroup(provider, group);
                } else {
                  _deleteGroup(provider, group);
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: _GroupAction.rename,
                  child: Text('重命名'),
                ),
                PopupMenuItem(value: _GroupAction.delete, child: Text('删除')),
              ],
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildStudentItem(Student student) {
    final colorScheme = Theme.of(context).colorScheme;
    final card = Card(
      key: ValueKey('student_tile_${student.id}'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: colorScheme.primary,
              child: Text(
                student.name.isNotEmpty ? student.name[0] : '?',
                style: TextStyle(color: colorScheme.onPrimary, fontSize: 12),
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Text(
                student.name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  decoration: student.exist
                      ? null
                      : TextDecoration.lineThrough,
                  color: student.exist ? null : Colors.grey,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final feedback = Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          student.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
    if (_isMobilePlatform) {
      return LongPressDraggable<int>(
        data: student.id,
        delay: const Duration(milliseconds: 300),
        feedback: feedback,
        childWhenDragging: Opacity(opacity: 0.4, child: card),
        child: card,
      );
    }
    return Draggable<int>(
      data: student.id,
      feedback: feedback,
      childWhenDragging: Opacity(opacity: 0.4, child: card),
      child: card,
    );
  }

  Widget _buildGroupColumn(
    BuildContext context,
    AppProvider provider,
    String group,
    List<Student> students,
  ) {
    return DragTarget<int>(
      key: ValueKey('group_target_$group'),
      onAcceptWithDetails: (details) =>
          _moveStudent(provider, details.data, group),
      builder: (context, candidateData, rejectedData) {
        final highlighted = candidateData.isNotEmpty;
        final colorScheme = Theme.of(context).colorScheme;
        return Card(
          color: highlighted ? colorScheme.primaryContainer : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: highlighted ? colorScheme.primary : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            children: [
              _buildGroupHeader(context, provider, group, students.length),
              const Divider(height: 1),
              Expanded(
                child: students.isEmpty
                    ? const Center(
                        child: Text(
                          '暂无学生',
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(8),
                        itemCount: students.length,
                        itemBuilder: (context, index) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _buildStudentItem(students[index]),
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGroupSection(
    BuildContext context,
    AppProvider provider,
    String group,
    List<Student> students,
  ) {
    return DragTarget<int>(
      key: ValueKey('group_target_$group'),
      onAcceptWithDetails: (details) =>
          _moveStudent(provider, details.data, group),
      builder: (context, candidateData, rejectedData) {
        final highlighted = candidateData.isNotEmpty;
        final colorScheme = Theme.of(context).colorScheme;
        return Card(
          color: highlighted ? colorScheme.primaryContainer : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: highlighted ? colorScheme.primary : Colors.transparent,
              width: 2,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildGroupHeader(context, provider, group, students.length),
                if (students.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '暂无学生',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: students.map(_buildStudentItem).toList(),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.className} · 可视化分组'),
        actions: [
          Consumer<AppProvider>(
            builder: (context, provider, _) => TextButton.icon(
              onPressed: () => _createGroup(provider),
              icon: const Icon(Icons.add),
              label: const Text('新建小组'),
            ),
          ),
        ],
      ),
      body: Consumer<AppProvider>(
        builder: (context, provider, _) {
          final students = provider.allStudents
              .where((s) => s.className == widget.className)
              .toList();
          final groups = provider.getGroupNamesForClass(widget.className);
          return LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 600) {
                return ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(16),
                  itemCount: groups.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final group = groups[index];
                    return SizedBox(
                      width: 240,
                      child: _buildGroupColumn(
                        context,
                        provider,
                        group,
                        _studentsInGroup(students, group),
                      ),
                    );
                  },
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: groups.length,
                itemBuilder: (context, index) {
                  final group = groups[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _buildGroupSection(
                      context,
                      provider,
                      group,
                      _studentsInGroup(students, group),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
