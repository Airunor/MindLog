import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

void main() {
  runApp(const MindLogApp());
}

const _brandGreen = Color(0xFF146C5F);
const _brandGold = Color(0xFFF0A12B);
const _paper = Color(0xFFF7F7F2);
const _line = Color(0xFFDCE5E1);
const _ink = Color(0xFF17221F);
const _muted = Color(0xFF62706C);

class MindLogApp extends StatelessWidget {
  const MindLogApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '麦咯 MindLog',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _brandGreen,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: _paper,
        fontFamilyFallback: const [
          'Microsoft YaHei',
          'PingFang SC',
          'Noto Sans CJK SC',
        ],
      ),
      home: const MindLogHome(),
    );
  }
}

class MindLogHome extends StatefulWidget {
  const MindLogHome({super.key});

  @override
  State<MindLogHome> createState() => _MindLogHomeState();
}

class _MindLogHomeState extends State<MindLogHome> {
  final _store = MindLogStore();
  final _titleController = TextEditingController();
  final _tagsController = TextEditingController();
  final _contentController = TextEditingController();
  final _workspaceSearchController = TextEditingController();
  final Map<String, List<ModuleDraftState>> _undoStacks = {};
  final Map<String, List<ModuleDraftState>> _redoStacks = {};

  MindLogData _data = MindLogData.seed();
  String? _selectedWorkspaceId;
  String? _selectedModuleId;
  String _selectedType = 'note';
  Color _selectedColor = _brandGreen;
  bool _selectedPinned = false;
  int _mobileTab = 0;
  bool _loading = true;
  bool _applyingEditorState = false;
  Timer? _historyTimer;
  ModuleDraftState? _lastRecordedEditorState;

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_scheduleTextHistoryCheckpoint);
    _tagsController.addListener(_scheduleTextHistoryCheckpoint);
    _contentController.addListener(_scheduleTextHistoryCheckpoint);
    _load();
  }

  @override
  void dispose() {
    _historyTimer?.cancel();
    _titleController.dispose();
    _tagsController.dispose();
    _contentController.dispose();
    _workspaceSearchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final data = await _store.load();
    setState(() {
      _data = data;
      _selectedWorkspaceId = data.workspaces.firstOrNull?.id;
      _selectedModuleId = _modules.firstOrNull?.id;
      _loading = false;
    });
    _fillEditor();
  }

  Future<void> _persist() async {
    await _store.save(_data);
  }

  Workspace? get _workspace {
    return _data.workspaces.where((item) => item.id == _selectedWorkspaceId).firstOrNull;
  }

  List<LogModule> get _modules {
    final id = _selectedWorkspaceId;
    if (id == null) return [];
    final items = _data.modules.where((item) => item.workspaceId == id).toList();
    items.sort((a, b) {
      final pinned = b.pinned.toString().compareTo(a.pinned.toString());
      if (pinned != 0) return pinned;
      return a.sortOrder.compareTo(b.sortOrder);
    });
    return items;
  }

  LogModule? get _module {
    return _data.modules.where((item) => item.id == _selectedModuleId).firstOrNull;
  }

  void _selectWorkspace(String id) {
    setState(() {
      _selectedWorkspaceId = id;
      final workspace = _workspace;
      if (workspace != null) {
        workspace.lastOpenedAt = DateTime.now();
      }
      _selectedModuleId = _modules.firstOrNull?.id;
      _mobileTab = 0;
    });
    _fillEditor();
    _persist();
  }

  void _selectModule(String id) {
    setState(() {
      _selectedModuleId = id;
      _mobileTab = 1;
    });
    _fillEditor();
  }

  void _fillEditor() {
    _historyTimer?.cancel();
    final module = _module;
    _applyingEditorState = true;
    _titleController.text = module?.title ?? '';
    _tagsController.text = module?.tags.join(', ') ?? '';
    _contentController.text = module?.content ?? '';
    setState(() {
      _selectedType = module?.type ?? 'note';
      _selectedColor = module?.color ?? _brandGreen;
      _selectedPinned = module?.pinned ?? false;
    });
    _applyingEditorState = false;
    _lastRecordedEditorState = _currentEditorState();
  }

  bool get _canUndoEditor {
    final id = _selectedModuleId;
    return id != null && (_undoStacks[id]?.isNotEmpty ?? false);
  }

  bool get _canRedoEditor {
    final id = _selectedModuleId;
    return id != null && (_redoStacks[id]?.isNotEmpty ?? false);
  }

  ModuleDraftState _currentEditorState() {
    return ModuleDraftState(
      title: _titleController.text,
      tags: _tagsController.text,
      content: _contentController.text,
      type: _selectedType,
      color: _selectedColor,
      pinned: _selectedPinned,
    );
  }

  void _scheduleTextHistoryCheckpoint() {
    if (_applyingEditorState || _module == null) return;
    _historyTimer?.cancel();
    _historyTimer = Timer(const Duration(milliseconds: 650), _commitEditorHistoryCheckpoint);
  }

  void _commitEditorHistoryCheckpoint() {
    final moduleId = _selectedModuleId;
    if (moduleId == null || _applyingEditorState) return;
    final current = _currentEditorState();
    final last = _lastRecordedEditorState;
    if (last == null || current == last) return;
    _pushUndoState(moduleId, last);
    _redoStacks[moduleId]?.clear();
    _lastRecordedEditorState = current;
    if (mounted) setState(() {});
  }

  void _recordImmediateEditorChange(VoidCallback change) {
    final moduleId = _selectedModuleId;
    if (moduleId == null || _module == null) return;
    _historyTimer?.cancel();
    final before = _currentEditorState();
    change();
    final after = _currentEditorState();
    if (before == after) return;
    _pushUndoState(moduleId, before);
    _redoStacks[moduleId]?.clear();
    _lastRecordedEditorState = after;
    setState(() {});
  }

  void _pushUndoState(String moduleId, ModuleDraftState state) {
    final stack = _undoStacks.putIfAbsent(moduleId, () => []);
    if (stack.isNotEmpty && stack.last == state) return;
    stack.add(state);
    if (stack.length > 40) {
      stack.removeAt(0);
    }
  }

  Future<void> _undoEditor() async {
    final moduleId = _selectedModuleId;
    if (moduleId == null) return;
    _commitEditorHistoryCheckpoint();
    final undoStack = _undoStacks[moduleId];
    if (undoStack == null || undoStack.isEmpty) return;
    final current = _currentEditorState();
    final target = undoStack.removeLast();
    _redoStacks.putIfAbsent(moduleId, () => []).add(current);
    _applyEditorState(target);
    await _saveModule();
  }

  Future<void> _redoEditor() async {
    final moduleId = _selectedModuleId;
    if (moduleId == null) return;
    final redoStack = _redoStacks[moduleId];
    if (redoStack == null || redoStack.isEmpty) return;
    final current = _currentEditorState();
    final target = redoStack.removeLast();
    _pushUndoState(moduleId, current);
    _applyEditorState(target);
    await _saveModule();
  }

  void _applyEditorState(ModuleDraftState state) {
    _historyTimer?.cancel();
    _applyingEditorState = true;
    _titleController.text = state.title;
    _tagsController.text = state.tags;
    _contentController.text = state.content;
    setState(() {
      _selectedType = state.type;
      _selectedColor = state.color;
      _selectedPinned = state.pinned;
    });
    _applyingEditorState = false;
    _lastRecordedEditorState = state;
  }

  Future<void> _createWorkspace() async {
    final result = await showDialog<WorkspaceDraft>(
      context: context,
      builder: (context) => const WorkspaceDialog(),
    );
    if (result == null || result.name.trim().isEmpty) return;

    final now = DateTime.now();
    final workspace = Workspace(
      id: _newId(),
      name: result.name.trim(),
      description: result.description.trim(),
      createdAt: now,
      updatedAt: now,
      lastOpenedAt: now,
    );
    setState(() {
      _data.workspaces.insert(0, workspace);
      _selectedWorkspaceId = workspace.id;
      _selectedModuleId = null;
    });
    _fillEditor();
    await _persist();
  }

  Future<void> _deleteWorkspace() async {
    final workspace = _workspace;
    if (workspace == null) return;
    final ok = await _confirm('删除工作区「${workspace.name}」？相关模块也会删除。');
    if (!ok) return;

    setState(() {
      _data.workspaces.removeWhere((item) => item.id == workspace.id);
      _data.modules.removeWhere((item) => item.workspaceId == workspace.id);
      _selectedWorkspaceId = _data.workspaces.firstOrNull?.id;
      _selectedModuleId = _modules.firstOrNull?.id;
    });
    _fillEditor();
    await _persist();
  }

  Future<void> _createModule() async {
    final workspace = _workspace;
    if (workspace == null) return;
    final now = DateTime.now();
    final module = LogModule(
      id: _newId(),
      workspaceId: workspace.id,
      title: '未命名模块',
      content: '',
      type: 'note',
      color: _palette[_data.modules.length % _palette.length],
      pinned: false,
      sortOrder: DateTime.now().millisecondsSinceEpoch,
      tags: const [],
      createdAt: now,
      updatedAt: now,
    );
    setState(() {
      _data.modules.add(module);
      _selectedModuleId = module.id;
      _mobileTab = 1;
    });
    _fillEditor();
    await _persist();
  }

  Future<void> _saveModule() async {
    if (!_applyingEditorState) {
      _commitEditorHistoryCheckpoint();
    }
    final module = _module;
    final workspace = _workspace;
    if (module == null || workspace == null) return;

    final now = DateTime.now();
    setState(() {
      module.title = _titleController.text.trim().isEmpty ? '未命名模块' : _titleController.text.trim();
      module.tags = _tagsController.text
          .split(RegExp(r'[,，]'))
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList();
      module.content = _contentController.text;
      module.type = _selectedType;
      module.color = _selectedColor;
      module.pinned = _selectedPinned;
      module.updatedAt = now;
      workspace.updatedAt = now;
      workspace.lastOpenedAt = now;
    });
    await _persist();
  }

  Future<void> _deleteModule() async {
    final module = _module;
    if (module == null) return;
    final ok = await _confirm('删除模块「${module.title}」？');
    if (!ok) return;

    setState(() {
      _data.modules.removeWhere((item) => item.id == module.id);
      _selectedModuleId = _modules.firstOrNull?.id;
    });
    _fillEditor();
    await _persist();
  }

  Future<void> _duplicateModule() async {
    final module = _module;
    if (module == null) return;
    final now = DateTime.now();
    final copy = module.copy()
      ..id = _newId()
      ..title = '${module.title} 副本'
      ..pinned = false
      ..sortOrder = DateTime.now().millisecondsSinceEpoch
      ..createdAt = now
      ..updatedAt = now;

    setState(() {
      _data.modules.add(copy);
      _selectedModuleId = copy.id;
      _mobileTab = 1;
    });
    _fillEditor();
    await _persist();
  }

  Future<bool> _confirm(String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认操作'),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('确认')),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 980;
        if (desktop) {
          return Scaffold(
            body: Row(
              children: [
                SizedBox(
                  width: 320,
                  child: WorkspacePane(
                    data: _data,
                    selectedWorkspaceId: _selectedWorkspaceId,
                    searchController: _workspaceSearchController,
                    onCreateWorkspace: _createWorkspace,
                    onSelectWorkspace: _selectWorkspace,
                  ),
                ),
                Expanded(child: _workspaceBody(desktop: true)),
              ],
            ),
          );
        }

        return Scaffold(
          body: SafeArea(child: _workspaceBody(desktop: false)),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _mobileTab,
            onDestinationSelected: (value) => setState(() => _mobileTab = value),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: '模块'),
              NavigationDestination(icon: Icon(Icons.edit_note_outlined), selectedIcon: Icon(Icons.edit_note), label: '编辑'),
              NavigationDestination(icon: Icon(Icons.account_tree_outlined), selectedIcon: Icon(Icons.account_tree), label: '导图'),
            ],
          ),
        );
      },
    );
  }

  Widget _workspaceBody({required bool desktop}) {
    final workspace = _workspace;
    final modules = _modules;

    if (!desktop && workspace == null) {
      return WorkspacePane(
        data: _data,
        selectedWorkspaceId: _selectedWorkspaceId,
        searchController: _workspaceSearchController,
        onCreateWorkspace: _createWorkspace,
        onSelectWorkspace: _selectWorkspace,
      );
    }

    return Padding(
      padding: EdgeInsets.all(desktop ? 24 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!desktop)
            CompactWorkspaceSelector(
              workspaces: _data.workspaces,
              selectedWorkspaceId: _selectedWorkspaceId,
              onCreateWorkspace: _createWorkspace,
              onSelectWorkspace: _selectWorkspace,
            ),
          HeaderBar(
            workspace: workspace,
            onDeleteWorkspace: _deleteWorkspace,
          ),
          const SizedBox(height: 16),
          Expanded(
            child: desktop
                ? Row(
                    children: [
                      SizedBox(
                        width: 280,
                        child: ModulesPanel(
                          modules: modules,
                          selectedModuleId: _selectedModuleId,
                          onCreateModule: _createModule,
                          onSelectModule: _selectModule,
                          onReorder: _reorderModules,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(child: _editorPanel()),
                      const SizedBox(width: 16),
                      Expanded(
                        child: MindMapPanel(
                          workspace: workspace,
                          modules: modules,
                          selectedModuleId: _selectedModuleId,
                          onSelectModule: _selectModule,
                        ),
                      ),
                    ],
                  )
                : IndexedStack(
                    index: _mobileTab,
                    children: [
                      ModulesPanel(
                        modules: modules,
                        selectedModuleId: _selectedModuleId,
                        onCreateModule: _createModule,
                        onSelectModule: _selectModule,
                        onReorder: _reorderModules,
                      ),
                      _editorPanel(),
                      MindMapPanel(
                        workspace: workspace,
                        modules: modules,
                        selectedModuleId: _selectedModuleId,
                        onSelectModule: _selectModule,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _editorPanel() {
    return EditorPanel(
      module: _module,
      titleController: _titleController,
      tagsController: _tagsController,
      contentController: _contentController,
      selectedType: _selectedType,
      selectedColor: _selectedColor,
      selectedPinned: _selectedPinned,
      onTypeChanged: (value) => _recordImmediateEditorChange(() => _selectedType = value),
      onColorChanged: (value) => _recordImmediateEditorChange(() => _selectedColor = value),
      onPinnedChanged: (value) => _recordImmediateEditorChange(() => _selectedPinned = value),
      onUndo: _undoEditor,
      onRedo: _redoEditor,
      canUndo: _canUndoEditor,
      canRedo: _canRedoEditor,
      onSave: _saveModule,
      onDelete: _deleteModule,
      onDuplicate: _duplicateModule,
    );
  }

  Future<void> _reorderModules(int oldIndex, int newIndex) async {
    final modules = _modules;
    final moved = modules.removeAt(oldIndex);
    modules.insert(newIndex, moved);
    setState(() {
      for (var i = 0; i < modules.length; i++) {
        modules[i].sortOrder = i;
      }
    });
    await _persist();
  }
}

class WorkspacePane extends StatefulWidget {
  const WorkspacePane({
    super.key,
    required this.data,
    required this.selectedWorkspaceId,
    required this.searchController,
    required this.onCreateWorkspace,
    required this.onSelectWorkspace,
  });

  final MindLogData data;
  final String? selectedWorkspaceId;
  final TextEditingController searchController;
  final VoidCallback onCreateWorkspace;
  final ValueChanged<String> onSelectWorkspace;

  @override
  State<WorkspacePane> createState() => _WorkspacePaneState();
}

class _WorkspacePaneState extends State<WorkspacePane> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final workspaces = widget.data.workspaces.where((workspace) {
      final haystack = '${workspace.name} ${workspace.description}'.toLowerCase();
      return haystack.contains(_query.toLowerCase());
    }).toList()
      ..sort((a, b) => b.lastOpenedAt.compareTo(a.lastOpenedAt));

    return Container(
      color: Colors.white.withValues(alpha: 0.82),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BrandHeader(),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: widget.onCreateWorkspace,
              icon: const Icon(Icons.add),
              label: const Text('新建工作区'),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: widget.searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              labelText: '搜索',
              hintText: '工作区名称 / 描述',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: workspaces.isEmpty
                ? const EmptyState(text: '没有匹配的工作区。')
                : ListView.separated(
                    itemCount: workspaces.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final workspace = workspaces[index];
                      final count = widget.data.modules.where((item) => item.workspaceId == workspace.id).length;
                      return WorkspaceCard(
                        workspace: workspace,
                        moduleCount: count,
                        active: workspace.id == widget.selectedWorkspaceId,
                        onTap: () => widget.onSelectWorkspace(workspace.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 52,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: const LinearGradient(colors: [_brandGreen, _brandGold]),
          ),
          child: const Text('麦', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('麦咯 MindLog', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              Text('记录 → 结构化 → 思维关联', style: TextStyle(color: _muted)),
            ],
          ),
        ),
      ],
    );
  }
}

class CompactWorkspaceSelector extends StatelessWidget {
  const CompactWorkspaceSelector({
    super.key,
    required this.workspaces,
    required this.selectedWorkspaceId,
    required this.onCreateWorkspace,
    required this.onSelectWorkspace,
  });

  final List<Workspace> workspaces;
  final String? selectedWorkspaceId;
  final VoidCallback onCreateWorkspace;
  final ValueChanged<String> onSelectWorkspace;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          const Expanded(child: BrandHeader()),
          IconButton.filled(
            onPressed: onCreateWorkspace,
            icon: const Icon(Icons.add),
            tooltip: '新建工作区',
          ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            icon: const Icon(Icons.folder_open),
            onSelected: onSelectWorkspace,
            itemBuilder: (context) => [
              for (final workspace in workspaces)
                PopupMenuItem(
                  value: workspace.id,
                  child: Text(workspace.name),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class HeaderBar extends StatelessWidget {
  const HeaderBar({
    super.key,
    required this.workspace,
    required this.onDeleteWorkspace,
  });

  final Workspace? workspace;
  final VoidCallback onDeleteWorkspace;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('当前工作区', style: TextStyle(color: _brandGreen, fontSize: 12, fontWeight: FontWeight.w800)),
              Text(
                workspace?.name ?? '未选择工作区',
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, height: 1.12),
              ),
              const SizedBox(height: 4),
              Text(workspace?.description.isNotEmpty == true ? workspace!.description : '麦咯~要长脑子了！',
                  style: const TextStyle(color: _muted)),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: workspace == null ? null : onDeleteWorkspace,
          icon: const Icon(Icons.delete_outline),
          label: const Text('删除工作区'),
        ),
      ],
    );
  }
}

class WorkspaceCard extends StatelessWidget {
  const WorkspaceCard({
    super.key,
    required this.workspace,
    required this.moduleCount,
    required this.active,
    required this.onTap,
  });

  final Workspace workspace;
  final int moduleCount;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: active ? 2 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: active ? _brandGreen : _line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(workspace.name, style: const TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(workspace.description.isEmpty ? '没有描述' : workspace.description, style: const TextStyle(color: _muted)),
              const SizedBox(height: 8),
              Text('$moduleCount 个模块 · 最近 ${_formatDate(workspace.lastOpenedAt)}',
                  style: const TextStyle(color: _muted, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class ModulesPanel extends StatelessWidget {
  const ModulesPanel({
    super.key,
    required this.modules,
    required this.selectedModuleId,
    required this.onCreateModule,
    required this.onSelectModule,
    required this.onReorder,
  });

  final List<LogModule> modules;
  final String? selectedModuleId;
  final VoidCallback onCreateModule;
  final ValueChanged<String> onSelectModule;
  final ReorderCallback onReorder;

  @override
  Widget build(BuildContext context) {
    return Panel(
      title: '模块',
      trailing: IconButton.filledTonal(
        onPressed: onCreateModule,
        icon: const Icon(Icons.add),
        tooltip: '新建模块',
      ),
      child: modules.isEmpty
          ? const EmptyState(text: '还没有模块，点右上角 + 创建第一条记录。')
          : ReorderableListView.builder(
              buildDefaultDragHandles: false,
              itemCount: modules.length,
              onReorderItem: onReorder,
              itemBuilder: (context, index) {
                final module = modules[index];
                return Padding(
                  key: ValueKey(module.id),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ModuleCard(
                    module: module,
                    active: module.id == selectedModuleId,
                    onTap: () => onSelectModule(module.id),
                    dragHandle: ReorderableDragStartListener(
                      index: index,
                      child: const Icon(Icons.drag_indicator, color: _muted),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class ModuleCard extends StatelessWidget {
  const ModuleCard({
    super.key,
    required this.module,
    required this.active,
    required this.onTap,
    required this.dragHandle,
  });

  final LogModule module;
  final bool active;
  final VoidCallback onTap;
  final Widget dragHandle;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: active ? 2 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: active ? module.color : _line),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(width: 6, decoration: BoxDecoration(color: module.color, borderRadius: const BorderRadius.horizontal(left: Radius.circular(8)))),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (module.pinned) const Icon(Icons.push_pin, size: 15, color: _brandGold),
                          if (module.pinned) const SizedBox(width: 4),
                          Expanded(child: Text(module.title, style: const TextStyle(fontWeight: FontWeight.w900))),
                          dragHandle,
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(_summary(module.content), maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _muted)),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final tag in module.tags) Chip(label: Text(tag), visualDensity: VisualDensity.compact),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text('${_typeLabel(module.type)} · ${_formatDate(module.updatedAt)}',
                          style: const TextStyle(color: _muted, fontSize: 12)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EditorPanel extends StatelessWidget {
  const EditorPanel({
    super.key,
    required this.module,
    required this.titleController,
    required this.tagsController,
    required this.contentController,
    required this.selectedType,
    required this.selectedColor,
    required this.selectedPinned,
    required this.onTypeChanged,
    required this.onColorChanged,
    required this.onPinnedChanged,
    required this.onUndo,
    required this.onRedo,
    required this.canUndo,
    required this.canRedo,
    required this.onSave,
    required this.onDelete,
    required this.onDuplicate,
  });

  final LogModule? module;
  final TextEditingController titleController;
  final TextEditingController tagsController;
  final TextEditingController contentController;
  final String selectedType;
  final Color selectedColor;
  final bool selectedPinned;
  final ValueChanged<String> onTypeChanged;
  final ValueChanged<Color> onColorChanged;
  final ValueChanged<bool> onPinnedChanged;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback onSave;
  final VoidCallback onDelete;
  final VoidCallback onDuplicate;

  @override
  Widget build(BuildContext context) {
    return Panel(
      title: '编辑',
      headerStackBreakpoint: 620,
      trailing: Wrap(
        spacing: 8,
        children: [
          OutlinedButton.icon(onPressed: module == null ? null : onDuplicate, icon: const Icon(Icons.copy), label: const Text('复制')),
          OutlinedButton.icon(onPressed: module == null ? null : onDelete, icon: const Icon(Icons.delete_outline), label: const Text('删除')),
          IconButton.filledTonal(
            onPressed: module == null || !canUndo ? null : onUndo,
            icon: const Icon(Icons.undo),
            tooltip: '撤销',
          ),
          IconButton.filledTonal(
            onPressed: module == null || !canRedo ? null : onRedo,
            icon: const Icon(Icons.redo),
            tooltip: '重做',
          ),
          FilledButton.icon(onPressed: module == null ? null : onSave, icon: const Icon(Icons.save_outlined), label: const Text('保存')),
        ],
      ),
      child: module == null
          ? const EmptyState(text: '选择或创建一个模块开始记录。')
          : ListView(
              children: [
                TextField(
                  controller: titleController,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                  decoration: const InputDecoration(labelText: '标题', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 180,
                      child: DropdownButtonFormField<String>(
                        initialValue: selectedType,
                        decoration: const InputDecoration(labelText: '类型', border: OutlineInputBorder()),
                        items: const [
                          DropdownMenuItem(value: 'note', child: Text('笔记')),
                          DropdownMenuItem(value: 'idea', child: Text('灵感')),
                          DropdownMenuItem(value: 'task', child: Text('任务')),
                          DropdownMenuItem(value: 'bug', child: Text('Bug')),
                          DropdownMenuItem(value: 'research', child: Text('研究')),
                        ],
                        onChanged: (value) {
                          if (value != null) onTypeChanged(value);
                        },
                      ),
                    ),
                    ColorSwatches(selected: selectedColor, onChanged: onColorChanged),
                    FilterChip(
                      selected: selectedPinned,
                      onSelected: onPinnedChanged,
                      avatar: const Icon(Icons.push_pin, size: 16),
                      label: const Text('固定'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: tagsController,
                  decoration: const InputDecoration(
                    labelText: '标签',
                    hintText: '用逗号分隔，例如：机器学习, 数据清洗',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: contentController,
                  minLines: 14,
                  maxLines: null,
                  decoration: const InputDecoration(
                    labelText: '内容',
                    hintText: '# 标题\n- 列表\n> 引用\n\n写下你的日志、灵感或知识碎片。',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
    );
  }
}

class ColorSwatches extends StatelessWidget {
  const ColorSwatches({super.key, required this.selected, required this.onChanged});

  final Color selected;
  final ValueChanged<Color> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        for (final color in _palette)
          Tooltip(
            message: '颜色',
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => onChanged(color),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                  border: Border.all(color: selected == color ? _ink : Colors.white, width: 3),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class MindMapPanel extends StatelessWidget {
  const MindMapPanel({
    super.key,
    required this.workspace,
    required this.modules,
    required this.selectedModuleId,
    required this.onSelectModule,
  });

  final Workspace? workspace;
  final List<LogModule> modules;
  final String? selectedModuleId;
  final ValueChanged<String> onSelectModule;

  @override
  Widget build(BuildContext context) {
    return Panel(
      title: '思维导图',
      trailing: const Icon(Icons.account_tree_outlined),
      child: workspace == null
          ? const EmptyState(text: '创建工作区后生成导图。')
          : MindMapView(
              workspace: workspace!,
              modules: modules,
              selectedModuleId: selectedModuleId,
              onSelectModule: onSelectModule,
            ),
    );
  }
}

class MindMapView extends StatefulWidget {
  const MindMapView({
    super.key,
    required this.workspace,
    required this.modules,
    required this.selectedModuleId,
    required this.onSelectModule,
  });

  final Workspace workspace;
  final List<LogModule> modules;
  final String? selectedModuleId;
  final ValueChanged<String> onSelectModule;

  @override
  State<MindMapView> createState() => _MindMapViewState();
}

class _MindMapViewState extends State<MindMapView> {
  final _controller = TransformationController();
  final Map<String, Offset> _nodeOffsets = {};
  String? _lastFitSignature;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFFFBFDFC),
          border: Border.all(color: _line),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final layout = MindMapLayout.build(widget.workspace, widget.modules);
            final adjustedNodes = [
              for (final node in layout.nodes) node.shift(_nodeOffsets[node.id] ?? Offset.zero),
            ];
            final adjustedById = {for (final node in adjustedNodes) node.id: node};
            final adjustedLinks = [
              for (final link in layout.links)
                if (adjustedById[link.from.id] != null && adjustedById[link.to.id] != null)
                  MapLink(adjustedById[link.from.id]!, adjustedById[link.to.id]!),
            ];
            final viewport = Size(constraints.maxWidth, constraints.maxHeight);
            final signature = [
              viewport.width.round(),
              viewport.height.round(),
              widget.workspace.id,
              widget.modules.map((module) => '${module.id}:${module.updatedAt.microsecondsSinceEpoch}').join('|'),
            ].join(':');

            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || _lastFitSignature == signature) return;
              _controller.value = _fitMatrix(layout.size, viewport);
              _lastFitSignature = signature;
            });

            return InteractiveViewer(
              transformationController: _controller,
              constrained: false,
              minScale: 0.25,
              maxScale: 2.8,
              boundaryMargin: const EdgeInsets.all(420),
              child: SizedBox(
                width: layout.size.width,
                height: layout.size.height,
                child: Stack(
                  children: [
                    Positioned.fill(child: CustomPaint(painter: GridPainter())),
                    Positioned.fill(child: CustomPaint(painter: LinkPainter(adjustedLinks))),
                    for (final node in adjustedNodes)
                      Positioned(
                        left: node.rect.left,
                        top: node.rect.top,
                        width: node.rect.width,
                        height: node.rect.height,
                        child: GestureDetector(
                          onPanUpdate: (details) {
                            final scale = max(0.25, _controller.value.getMaxScaleOnAxis());
                            setState(() {
                              _nodeOffsets[node.id] = (_nodeOffsets[node.id] ?? Offset.zero) + details.delta / scale;
                            });
                          },
                          child: MapNodeWidget(
                            node: node,
                            selected: node.moduleId == widget.selectedModuleId,
                            onTap: node.moduleId == null ? null : () => widget.onSelectModule(node.moduleId!),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Matrix4 _fitMatrix(Size content, Size viewport) {
    if (viewport.width <= 0 || viewport.height <= 0) {
      return Matrix4.identity();
    }

    final scaleX = (viewport.width - 32) / content.width;
    final scaleY = (viewport.height - 32) / content.height;
    final scale = min(1.0, max(0.25, min(scaleX, scaleY)));
    final dx = max(16.0, (viewport.width - content.width * scale) / 2);
    final dy = max(16.0, (viewport.height - content.height * scale) / 2);

    return Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }
}

class MapNodeWidget extends StatelessWidget {
  const MapNodeWidget({super.key, required this.node, required this.selected, this.onTap});

  final MapNode node;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final root = node.kind == MapNodeKind.root;
    return Material(
      color: root ? _brandGreen : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: selected ? _brandGold : node.color, width: selected ? 3 : 1.6),
      ),
      elevation: 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              node.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: root ? Colors.white : _ink,
                fontSize: node.kind == MapNodeKind.module ? 12 : 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LinkPainter extends CustomPainter {
  LinkPainter(this.links);

  final List<MapLink> links;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFA9BAB4)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    for (final link in links) {
      final from = Offset(link.from.rect.right, link.from.rect.center.dy);
      final to = Offset(link.to.rect.left, link.to.rect.center.dy);
      final mid = (from.dx + to.dx) / 2;
      final path = Path()
        ..moveTo(from.dx, from.dy)
        ..cubicTo(mid, from.dy, mid, to.dy, to.dx, to.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant LinkPainter oldDelegate) => oldDelegate.links != links;
}

class GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFEAF1EE)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 28) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.headerStackBreakpoint = 520,
  });

  final String title;
  final Widget child;
  final Widget? trailing;
  final double headerStackBreakpoint;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 8,
      shadowColor: _ink.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: _line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final titleWidget = Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                );
                final actions = trailing;
                if (actions == null) return titleWidget;

                if (constraints.maxWidth < headerStackBreakpoint) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      titleWidget,
                      const SizedBox(height: 10),
                      Align(alignment: Alignment.centerRight, child: actions),
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(child: titleWidget),
                    const SizedBox(width: 12),
                    Flexible(
                      flex: 3,
                      child: Align(alignment: Alignment.centerRight, child: actions),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _line),
      ),
      child: Text(text, style: const TextStyle(color: _muted)),
    );
  }
}

class WorkspaceDialog extends StatefulWidget {
  const WorkspaceDialog({super.key});

  @override
  State<WorkspaceDialog> createState() => _WorkspaceDialogState();
}

class _WorkspaceDialogState extends State<WorkspaceDialog> {
  final _name = TextEditingController();
  final _description = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('新建工作区'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _name, autofocus: true, decoration: const InputDecoration(labelText: '名称')),
            const SizedBox(height: 12),
            TextField(controller: _description, minLines: 3, maxLines: 4, decoration: const InputDecoration(labelText: '描述')),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        FilledButton(
          onPressed: () => Navigator.pop(context, WorkspaceDraft(_name.text, _description.text)),
          child: const Text('创建'),
        ),
      ],
    );
  }
}

class WorkspaceDraft {
  const WorkspaceDraft(this.name, this.description);

  final String name;
  final String description;
}

class ModuleDraftState {
  const ModuleDraftState({
    required this.title,
    required this.tags,
    required this.content,
    required this.type,
    required this.color,
    required this.pinned,
  });

  final String title;
  final String tags;
  final String content;
  final String type;
  final Color color;
  final bool pinned;

  @override
  bool operator ==(Object other) {
    return other is ModuleDraftState &&
        other.title == title &&
        other.tags == tags &&
        other.content == content &&
        other.type == type &&
        other.color == color &&
        other.pinned == pinned;
  }

  @override
  int get hashCode => Object.hash(title, tags, content, type, color, pinned);
}

class MindLogStore {
  Future<File> _file() async {
    final appDir = await _appDataDirectory();
    if (!await appDir.exists()) {
      await appDir.create(recursive: true);
    }
    return File('${appDir.path}${Platform.pathSeparator}mindlog_data.json');
  }

  Future<Directory> _appDataDirectory() async {
    if (Platform.isWindows) {
      final base = Platform.environment['APPDATA'] ??
          Platform.environment['LOCALAPPDATA'] ??
          '${Platform.environment['USERPROFILE']}\\AppData\\Roaming';
      return Directory('$base${Platform.pathSeparator}MindLog');
    }
    if (Platform.isAndroid) {
      const packageName = 'com.example.mindlog_flutter';
      return Directory('/data/data/$packageName/files/MindLog');
    }
    final home = Platform.environment['HOME'] ?? Directory.current.path;
    return Directory('$home${Platform.pathSeparator}.mindlog');
  }

  Future<MindLogData> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return MindLogData.seed();
      final raw = await file.readAsString();
      return MindLogData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return MindLogData.seed();
    }
  }

  Future<void> save(MindLogData data) async {
    final file = await _file();
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(data.toJson()));
  }
}

class MindLogData {
  MindLogData({required this.workspaces, required this.modules});

  final List<Workspace> workspaces;
  final List<LogModule> modules;

  factory MindLogData.fromJson(Map<String, dynamic> json) {
    return MindLogData(
      workspaces: ((json['workspaces'] as List?) ?? []).map((item) => Workspace.fromJson(item as Map<String, dynamic>)).toList(),
      modules: ((json['modules'] as List?) ?? []).map((item) => LogModule.fromJson(item as Map<String, dynamic>)).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'workspaces': workspaces.map((item) => item.toJson()).toList(),
        'modules': modules.map((item) => item.toJson()).toList(),
      };

  factory MindLogData.seed() {
    final now = DateTime.now();
    final workspaceId = _newId();
    return MindLogData(
      workspaces: [
        Workspace(
          id: workspaceId,
          name: '机器学习学习日志',
          description: '用模块记录学习过程，并自动生成知识结构。',
          createdAt: now,
          updatedAt: now,
          lastOpenedAt: now,
        ),
      ],
      modules: [
        LogModule.seed(workspaceId, '机器学习', 'note', _brandGreen, ['学习路线'], '# 机器学习\n- 数据清洗\n- 特征工程\n- XGBoost\n\n> 用模块把知识拆开，再让导图自动长出来。', 0),
        LogModule.seed(workspaceId, '数据清洗', 'research', const Color(0xFF4F8CFF), ['机器学习', '数据'], '缺失值、异常值、重复样本、字段标准化。', 1),
        LogModule.seed(workspaceId, '特征工程', 'idea', _brandGold, ['机器学习', '数据'], '构造特征、选择特征、编码类别变量。', 2),
        LogModule.seed(workspaceId, 'XGBoost', 'note', const Color(0xFF8D5CF6), ['机器学习', '模型'], '适合结构化数据的梯度提升树模型。', 3),
      ],
    );
  }
}

class Workspace {
  Workspace({
    required this.id,
    required this.name,
    required this.description,
    required this.createdAt,
    required this.updatedAt,
    required this.lastOpenedAt,
  });

  String id;
  String name;
  String description;
  DateTime createdAt;
  DateTime updatedAt;
  DateTime lastOpenedAt;

  factory Workspace.fromJson(Map<String, dynamic> json) => Workspace(
        id: json['id'] as String,
        name: json['name'] as String,
        description: (json['description'] as String?) ?? '',
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
        lastOpenedAt: DateTime.parse((json['lastOpenedAt'] as String?) ?? json['updatedAt'] as String),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'lastOpenedAt': lastOpenedAt.toIso8601String(),
      };
}

class LogModule {
  LogModule({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.content,
    required this.type,
    required this.color,
    required this.pinned,
    required this.sortOrder,
    required this.tags,
    required this.createdAt,
    required this.updatedAt,
  });

  String id;
  String workspaceId;
  String title;
  String content;
  String type;
  Color color;
  bool pinned;
  int sortOrder;
  List<String> tags;
  DateTime createdAt;
  DateTime updatedAt;

  factory LogModule.seed(String workspaceId, String title, String type, Color color, List<String> tags, String content, int order) {
    final now = DateTime.now();
    return LogModule(
      id: _newId(),
      workspaceId: workspaceId,
      title: title,
      content: content,
      type: type,
      color: color,
      pinned: false,
      sortOrder: order,
      tags: tags,
      createdAt: now,
      updatedAt: now,
    );
  }

  factory LogModule.fromJson(Map<String, dynamic> json) => LogModule(
        id: json['id'] as String,
        workspaceId: json['workspaceId'] as String,
        title: json['title'] as String,
        content: (json['content'] as String?) ?? '',
        type: (json['type'] as String?) ?? 'note',
        color: Color((json['color'] as int?) ?? _brandGreen.toARGB32()),
        pinned: (json['pinned'] as bool?) ?? false,
        sortOrder: (json['sortOrder'] as int?) ?? 0,
        tags: ((json['tags'] as List?) ?? []).map((item) => item.toString()).toList(),
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'workspaceId': workspaceId,
        'title': title,
        'content': content,
        'type': type,
        'color': color.toARGB32(),
        'pinned': pinned,
        'sortOrder': sortOrder,
        'tags': tags,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  LogModule copy() => LogModule(
        id: id,
        workspaceId: workspaceId,
        title: title,
        content: content,
        type: type,
        color: color,
        pinned: pinned,
        sortOrder: sortOrder,
        tags: [...tags],
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
}

enum MapNodeKind { root, group, module }

class MapNode {
  const MapNode({
    required this.id,
    required this.label,
    required this.rect,
    required this.kind,
    required this.color,
    this.moduleId,
  });

  final String id;
  final String label;
  final Rect rect;
  final MapNodeKind kind;
  final Color color;
  final String? moduleId;

  MapNode shift(Offset offset) {
    if (offset == Offset.zero) return this;
    return MapNode(
      id: id,
      label: label,
      rect: rect.shift(offset),
      kind: kind,
      color: color,
      moduleId: moduleId,
    );
  }
}

class MapLink {
  const MapLink(this.from, this.to);

  final MapNode from;
  final MapNode to;
}

class MindMapLayout {
  const MindMapLayout({required this.nodes, required this.links, required this.size});

  final List<MapNode> nodes;
  final List<MapLink> links;
  final Size size;

  factory MindMapLayout.build(Workspace workspace, List<LogModule> modules) {
    const rootWidth = 170.0;
    const groupWidth = 150.0;
    const moduleWidth = 160.0;
    const rootHeight = 54.0;
    const nodeHeight = 42.0;
    const rowStep = 64.0;
    const groupGap = 28.0;
    final groups = _mindMapGroups(modules).take(10).toList();
    final nodes = <MapNode>[];
    final links = <MapLink>[];
    final moduleCounts = [for (final group in groups) max(1, group.modules.take(4).length)];
    final groupHeights = [for (final count in moduleCounts) max(96.0, count * rowStep + 20)];
    final contentHeight = groupHeights.fold(96.0, (sum, height) => sum + height + groupGap) + 72.0;
    final height = max(560.0, contentHeight);
    final width = 980.0;

    final root = MapNode(
      id: 'root:${workspace.id}',
      label: workspace.name,
      rect: Rect.fromLTWH(48, height / 2 - rootHeight / 2, rootWidth, rootHeight),
      kind: MapNodeKind.root,
      color: _brandGreen,
    );
    nodes.add(root);

    var cursorY = 72.0;
    for (var i = 0; i < groups.length; i++) {
      final group = groups[i];
      final groupModules = group.modules.take(4).toList();
      final groupHeight = groupHeights[i];
      final centerY = cursorY + groupHeight / 2;
      final groupNode = MapNode(
        id: 'group:$i:${group.label}',
        label: group.label,
        rect: Rect.fromLTWH(300, centerY - nodeHeight / 2, groupWidth, nodeHeight),
        kind: MapNodeKind.group,
        color: _brandGreen,
      );
      nodes.add(groupNode);
      links.add(MapLink(root, groupNode));

      final firstModuleY = centerY - (((groupModules.length - 1) * rowStep) + nodeHeight) / 2;
      for (var j = 0; j < groupModules.length; j++) {
        final module = groupModules[j];
        final moduleNode = MapNode(
          id: 'module:$i:${module.id}',
          label: module.title,
          rect: Rect.fromLTWH(560 + j * 42.0, firstModuleY + j * rowStep, moduleWidth, nodeHeight),
          kind: MapNodeKind.module,
          color: module.color,
          moduleId: module.id,
        );
        nodes.add(moduleNode);
        links.add(MapLink(groupNode, moduleNode));
      }
      cursorY += groupHeight + groupGap;
    }

    return MindMapLayout(nodes: nodes, links: links, size: Size(width, height));
  }
}

class MindMapGroup {
  const MindMapGroup(this.label, this.modules);

  final String label;
  final List<LogModule> modules;
}

List<MindMapGroup> _mindMapGroups(List<LogModule> modules) {
  final groups = <String, List<LogModule>>{};
  for (final module in modules) {
    final tags = module.tags.isEmpty ? ['未分类'] : module.tags;
    for (final tag in tags) {
      groups.putIfAbsent(tag, () => []);
      groups[tag]!.add(module);
    }
  }

  for (final module in modules) {
    final words = _keywordSet('${module.title} ${module.content}');
    for (final other in modules) {
      if (module.id == other.id) continue;
      final overlap = words.intersection(_keywordSet('${other.title} ${other.content}'));
      if (overlap.length >= 2) {
        final key = '关键词：${overlap.first}';
        groups.putIfAbsent(key, () => []);
        groups[key]!.addAll([module, other]);
      }
    }
  }

  return groups.entries.map((entry) {
    final unique = <String, LogModule>{};
    for (final module in entry.value) {
      unique[module.id] = module;
    }
    return MindMapGroup(entry.key, unique.values.toList());
  }).toList()
    ..sort((a, b) {
      final count = b.modules.length.compareTo(a.modules.length);
      if (count != 0) return count;
      return a.label.compareTo(b.label);
    });
}

Set<String> _keywordSet(String text) {
  return text
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
      .split(RegExp(r'\s+'))
      .where((word) => word.length >= 2)
      .toSet();
}

const _palette = [
  _brandGreen,
  Color(0xFF4F8CFF),
  _brandGold,
  Color(0xFF8D5CF6),
  Color(0xFFB83B32),
  Color(0xFF2F7D32),
];

String _newId() {
  final random = Random.secure().nextInt(1 << 32);
  return '${DateTime.now().microsecondsSinceEpoch}-$random';
}

String _summary(String content) {
  final text = content.replaceAll(RegExp(r'[#>*`\-\[\]]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
  return text.isEmpty ? '没有内容摘要' : text;
}

String _formatDate(DateTime value) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(value.month)}/${two(value.day)} ${two(value.hour)}:${two(value.minute)}';
}

String _typeLabel(String type) {
  return switch (type) {
    'idea' => '灵感',
    'task' => '任务',
    'bug' => 'Bug',
    'research' => '研究',
    _ => '笔记',
  };
}
