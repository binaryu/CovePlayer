import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import '../../app/cove_feedback.dart';
import '../../app/cove_settings.dart';
import '../../core/domain/cupertino_home_configuration.dart';
import '../../core/storage/app_preferences.dart' show AppPreferences;
import '../library/tmdb_api.dart';
import 'cupertino_home_component_preview.dart';
import 'cupertino_home_content_controller.dart';
import 'forward_widgets.dart';

bool get forwardWidgetsAvailable => defaultTargetPlatform == TargetPlatform.android;

class ForwardWidgetCenter extends StatefulWidget {
  const ForwardWidgetCenter({super.key, required this.preferences});
  final AppPreferences preferences;

  @override
  State<ForwardWidgetCenter> createState() => _ForwardWidgetCenterState();
}

class _ForwardWidgetCenterState extends State<ForwardWidgetCenter> {
  final store = ForwardWidgets.instance;
  bool busy = false;
  String url = '';

  Future<void> _perform(Future<String?> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final message = await action();
      if (mounted && message != null) showCoveFeedback(context, message);
    } catch (error) {
      if (mounted) {
        showCoveFeedback(context, error is FormatException ? error.message : '操作失败，请检查文件、网络和系统 WebView', severity: CoveFeedbackSeverity.error);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String?> _file([String? id]) async {
    final file = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'ForwardWidget', extensions: ['js', 'fwd', 'json'], mimeTypes: ['*/*']),
    ]);
    if (file == null) return null;
    if (await file.length() > ForwardWidgets.limit) throw const FormatException('文件超过 2 MB');
    return store.install(await file.readAsString(), updating: id);
  }

  Future<String?> _link() async {
    final accepted = await showCupertinoDialog<bool>(context: context, builder: (dialog) => CupertinoAlertDialog(
      title: const Text('从链接导入'),
      content: Padding(padding: const EdgeInsets.only(top: 12), child: CupertinoTextFormFieldRow(
        padding: EdgeInsets.zero, initialValue: url, placeholder: 'JS 或 .fwd 订阅地址',
        keyboardType: TextInputType.url, autocorrect: false, autofocus: true, onChanged: (text) => url = text.trim(),
      )),
      actions: [
        CupertinoDialogAction(onPressed: () => Navigator.pop(dialog), child: const Text('取消')),
        CupertinoDialogAction(onPressed: () => Navigator.pop(dialog, true), child: const Text('导入')),
      ],
    ));
    if (accepted != true) return null;
    final message = await store.install(await store.download(url), url: url);
    url = '';
    return message;
  }

  Future<String?> _manage(WidgetJson entry) async {
    final meta = entry['meta'];
    final String id = meta['id'];
    final String? link = entry['url'];
    final String? subscription = entry['subscription'];
    final action = await showCupertinoModalPopup<String>(context: context, builder: (sheet) => CupertinoActionSheet(
      title: Text(meta['title']),
      message: Text([if (link != null) Uri.parse(link).host, for (final module in meta['modules']) module['title'] ?? module['functionName']].join(' · ')),
      actions: [
        CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheet, 'toggle'), child: Text(entry['enabled'] ? '停用' : '启用')),
        if (entry['builtin'] != true) CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheet, 'update'), child: Text(link == null ? '从文件更新' : '更新组件')),
        if (subscription != null) CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheet, 'subscribe'), child: const Text('更新整个订阅')),
        if (entry['builtin'] != true) CupertinoActionSheetAction(isDestructiveAction: true, onPressed: () => Navigator.pop(sheet, 'delete'), child: const Text('删除组件及其存储')),
      ],
      cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheet), child: const Text('取消')),
    ));
    if (action == 'update') {
      if (link == null) return _file(id);
      return store.install(await store.download(link), url: link, updating: id);
    }
    if (action == 'subscribe' && subscription != null) {
      return store.install(await store.download(subscription), url: subscription);
    }
    if (action == 'delete') await store.change(id);
    if (action == 'toggle') await store.change(id, enabled: !entry['enabled']);
    return null;
  }

  Future<void> _import() async {
    final link = await showCupertinoModalPopup<bool>(context: context, builder: (sheet) => CupertinoActionSheet(
      title: const Text('导入 JS 组件或 FWD 订阅'),
      message: const Text('组件会运行 JavaScript 并可访问公网，请仅导入可信来源。'),
      actions: [
        CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheet, true), child: const Text('从链接导入')),
        CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheet, false), child: const Text('从本地文件导入')),
      ],
      cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheet), child: const Text('取消')),
    ));
    if (mounted && link != null) await _perform(link ? _link : _file);
  }

  Future<String?> _add(WidgetJson entry) async {
    if (!entry['enabled']) return _manage(entry);
    final preferences = widget.preferences;
    final source = await Navigator.of(context).push<CupertinoHomeDataSourceConfiguration>(CupertinoPageRoute(
      builder: (_) => ForwardModulePicker(entry: entry, preferences: preferences,
        initial: const CupertinoHomeDataSourceConfiguration(provider: CupertinoHomeDataProvider.script),
        tmdbToken: preferences.tmdbReadAccessToken),
    ));
    if (!mounted || source == null) return null;
    final pages = preferences.cupertinoHomePages;
    final available = pages.where((page) => page.components.length < 24);
    if (available.isEmpty && pages.length >= 12) throw const FormatException('页面已满，请先在页面管理中整理');
    final target = await showCupertinoModalPopup<String>(context: context, builder: (sheet) => CupertinoActionSheet(
      title: Text('将「${source.filterName}」添加到首页'),
      actions: [
        for (final page in available) CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheet, page.id), child: Text(page.name)),
        if (pages.length < 12) CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheet, ''), child: const Text('新建页面')),
      ],
      cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheet), child: const Text('取消')),
    ));
    if (target == null) return null;
    final component = _posterComponent(source);
    final existing = pages.where((page) => page.id == target).firstOrNull;
    final page = existing == null ? CupertinoHomePageConfiguration(
      id: 'page_${DateTime.now().microsecondsSinceEpoch}', name: source.filterName!,
      icon: CupertinoHomePageIcon.sparkles, carouselEnabled: false, components: [component],
    ) : existing.copyWith(components: [...existing.components, component]);
    await preferences.setCupertinoHomePages([
      for (final original in pages) original.id == target ? page : original,
      if (existing == null) page,
    ]);
    return '已添加到「${page.name}」，可在首页切换页面';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(future: store.ready, builder: (context, snapshot) {
    final subscriptions = store.entries.map((entry) => entry['subscription']).whereType<String>().toSet();
    return CoveSettingsPage(title: '组件中心', actions: [
      CupertinoButton(padding: EdgeInsets.zero, onPressed: busy || snapshot.connectionState != ConnectionState.done || snapshot.hasError ? null : _import,
        child: const Icon(CupertinoIcons.plus, semanticLabel: '导入组件')),
    ], children: [
      if (busy || snapshot.connectionState == ConnectionState.waiting) const CupertinoActivityIndicator(),
      if (snapshot.hasError || store.failedBuiltins.isNotEmpty)
        CoveSettingsTile(
          icon: CupertinoIcons.arrow_clockwise,
          title: snapshot.hasError ? '读取组件库失败' : '${store.failedBuiltins.join('、')} 初始化失败',
          subtitle: '轻点重新加载',
          onTap: busy ? null : () => _perform(() async {
            await store.retry();
            return null;
          }),
        ),
      for (final builtin in [true, false])
        if (store.entries.any((entry) => (entry['builtin'] == true) == builtin))
        CoveSettingsSection(title: builtin ? '内置组件' : '已安装', children: [
        for (final entry in store.entries.where((entry) => (entry['builtin'] == true) == builtin)) CoveSettingsTile(icon: CupertinoIcons.square_grid_2x2,
          title: entry['meta']['title'], subtitle: [if (!entry['enabled']) '已停用', if (entry['meta']['version'] != null) 'v${entry['meta']['version']}', '${entry['meta']['modules'].length} 个模块'].join(' · '),
          trailing: CupertinoButton(padding: EdgeInsets.zero, onPressed: busy ? null : () => _perform(() => _manage(entry)),
            child: const Icon(CupertinoIcons.ellipsis, semanticLabel: '管理组件')),
          onTap: busy ? null : () => _perform(() => _add(entry))),
      ]),
      if (subscriptions.isNotEmpty) CoveSettingsSection(title: '组件订阅', children: [
        for (final link in subscriptions) CoveSettingsTile(icon: CupertinoIcons.arrow_clockwise,
          title: Uri.parse(link).host, subtitle: '更新订阅中的所有组件',
          onTap: busy ? null : () => _perform(() async => store.install(await store.download(link), url: link))),
      ]),
    ],
  );
  });
}

CupertinoHomeComponentConfiguration _posterComponent(CupertinoHomeDataSourceConfiguration source) =>
    CupertinoHomeComponentConfiguration(id: 'component_${DateTime.now().microsecondsSinceEpoch}',
      source: CupertinoHomeComponentSource.featured, view: CupertinoHomeComponentView.poster,
      title: source.filterName, dataSource: source);

class ForwardModulePicker extends StatefulWidget {
  const ForwardModulePicker({super.key, this.entry, required this.initial, required this.preferences, required this.tmdbToken});
  final WidgetJson? entry;
  final CupertinoHomeDataSourceConfiguration initial;
  final AppPreferences preferences;
  final String tmdbToken;

  @override
  State<ForwardModulePicker> createState() => _ForwardModulePickerState();
}

class _ForwardModulePickerState extends State<ForwardModulePicker> {
  final store = ForwardWidgets.instance;
  bool loading = false;

  Future<void> _select(WidgetJson meta, WidgetJson module) async {
    if (loading) return;
    WidgetJson preset = {};
    if (module['type'] == 'category') {
      setState(() => loading = true);
      final client = TmdbClient(token: widget.tmdbToken, preferences: widget.preferences);
      try {
        final rows = await store.categories(meta['id'], module['functionName'], client);
        if (!mounted) return;
        if (rows.isEmpty) throw const FormatException('没有可用的分类');
        final category = await showCupertinoModalPopup<WidgetJson>(context: context, builder: (sheet) => CupertinoActionSheet(
          title: Text(module['title'] ?? '分类'), actions: [for (final row in rows) CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(sheet, row), child: Text('${row['name'] ?? row['title'] ?? row['id']}'),
          )], cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheet), child: const Text('取消')),
        ));
        if (category == null || !mounted) return;
        preset = category['params'];
        final targets = (meta['modules'] as List).whereType<WidgetJson>().where((target) {
          final names = (target['params'] as List? ?? []).whereType<Map>().map((field) => field['name']);
          return target['type'] != 'category' && preset.keys.every(names.contains);
        });
        if (targets.isEmpty) throw const FormatException('没有匹配此分类参数的影片模块');
        module = targets.first;
      } catch (error) {
        if (mounted) showCoveFeedback(context, error is FormatException ? error.message : '分类加载失败');
        return;
      } finally {
        client.dispose();
        if (mounted) setState(() => loading = false);
      }
    }
    if (!mounted) return;
    final result = await Navigator.of(context).push<CupertinoHomeDataSourceConfiguration>(CupertinoPageRoute(
      builder: (_) => _ModuleForm(meta: meta, module: module, initial: widget.initial, preset: preset,
        picker: widget),
    ));
    if (mounted && result != null) Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(future: store.ready, builder: (context, snapshot) => CoveSettingsPage(
    title: widget.entry?['meta']['title'] ?? '选择组件', children: [
      if (loading) const CupertinoActivityIndicator(),
      if (snapshot.hasError) const Text('读取组件库失败'),
      for (final entry in store.entries.where((entry) => entry['enabled'] && (widget.entry == null || entry['meta']['id'] == widget.entry!['meta']['id'])))
        CoveSettingsSection(title: entry['meta']['title'], children: [
          for (final module in entry['meta']['modules']) CoveSettingsTile(
            icon: CupertinoIcons.rectangle_stack,
            title: module['title'] ?? module['functionName'], subtitle: module['description'],
            onTap: () => _select(entry['meta'], module),
          ),
        ]),
      if (widget.entry == null) CoveSettingsSection(children: [CoveSettingsTile(title: '管理与导入组件', icon: CupertinoIcons.plus_circle, onTap: () async {
        await Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => ForwardWidgetCenter(preferences: widget.preferences)));
        if (mounted) setState(() {});
      })]),
    ],
  ));
}

class _ModuleForm extends StatefulWidget {
  const _ModuleForm({required this.meta, required this.module, required this.initial, required this.preset, required this.picker});
  final ForwardModulePicker picker;
  final WidgetJson preset;
  final WidgetJson meta;
  final WidgetJson module;
  final CupertinoHomeDataSourceConfiguration initial;

  @override
  State<_ModuleForm> createState() => _ModuleFormState();
}

class _ModuleFormState extends State<_ModuleForm> {
  late final fields = <String, WidgetJson>{
    for (final field in [...?widget.meta['globalParams'] as List?, ...?widget.module['params'] as List?].whereType<WidgetJson>())
      if (field['name'] is String && !{'page', 'offset', 'count'}.contains(field['type'])) field['name']: field,
  };
  late final same = widget.initial.widgetId == widget.meta['id'] && widget.initial.functionName == widget.module['functionName'] && widget.initial.filterName == widget.module['title'];
  late final values = <String, dynamic>{
    for (final pair in fields.entries) pair.key: pair.value['value'] ?? pair.value['defaultValue'] ?? '',
    if (same) for (final key in fields.keys) if (widget.initial.parameters.containsKey(key) && fields[key]!['type'] != 'constant') key: widget.initial.parameters[key],
    ...widget.preset,
  };
  late String page = same ? '${widget.initial.page}' : '1';
  late String count = same ? '${widget.initial.itemCount}' : '20';

  CupertinoHomeDataSourceConfiguration? _configuration() {
    final start = int.tryParse(page);
    final size = int.tryParse(count);
    if (start == null || start < 1 || start > 500 || size == null || size < 1 || size > 40) {
      showCoveFeedback(context, '页码范围为 1–500，每页显示 1–40 项');
      return null;
    }
    for (final pair in fields.entries) {
      if (pair.value['required'] == true && '${values[pair.key]}'.trim().isEmpty) {
        showCoveFeedback(context, '请填写${pair.value['title'] ?? pair.key}');
        return null;
      }
    }
    return CupertinoHomeDataSourceConfiguration(
      provider: CupertinoHomeDataProvider.script, widgetId: widget.meta['id'],
      functionName: widget.module['functionName'], filterName: widget.module['title'] ?? widget.module['functionName'],
      parameters: {...values, if ((widget.module['params'] as List? ?? []).any((field) => {'page', 'offset'}.contains(field['type']))) '__covePaging': true}, page: start, itemCount: size,
    );
  }

  void _preview() {
    final source = _configuration();
    if (source == null) return;
    final component = _posterComponent(source);
    Future<List<TmdbDiscoveryItem>> load() async {
      final client = TmdbClient(token: widget.picker.tmdbToken, preferences: widget.picker.preferences);
      try {
        return await ForwardWidgets.instance.load(source, client, force: true);
      } finally {
        client.dispose();
      }
    }
    var results = load();
    Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => StatefulBuilder(
      builder: (context, update) => FutureBuilder<List<TmdbDiscoveryItem>>(future: results, builder: (context, snapshot) =>
        CoveSettingsPage(title: '组件预览', actions: [
          CupertinoButton(padding: EdgeInsets.zero, onPressed: snapshot.connectionState == ConnectionState.waiting ? null : () => update(() => results = load()),
            child: const Icon(CupertinoIcons.arrow_clockwise, semanticLabel: '刷新')),
        ], children: [CupertinoHomeComponentPreview(component: component, preferences: widget.picker.preferences,
          snapshot: CupertinoHomeContentSnapshot(source: source, connectionState: snapshot.connectionState,
            tmdbItems: snapshot.data ?? const [], error: snapshot.error))]),
      ),
    )));
  }

  Widget _field(String key, WidgetJson field) {
    final options = (field['enumOptions'] as List? ?? []).whereType<Map>().toList();
    final title = '${field['title'] ?? key}';
    if (options.isEmpty) {
      return CupertinoTextFormFieldRow(prefix: Text(title), initialValue: '${values[key]}', placeholder: field['description'],
        onChanged: (value) => values[key] = value);
    }
    final selected = options.where((option) => '${option['value']}' == '${values[key]}').firstOrNull;
    return CupertinoListTile(title: Text(title), additionalInfo: Text('${selected?['title'] ?? '请选择'}'),
      trailing: const CupertinoListTileChevron(), onTap: () async {
        final choice = await showCupertinoModalPopup<Map>(context: context, builder: (sheet) => CupertinoActionSheet(
          title: Text(title), actions: [for (final option in options) CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(sheet, option), child: Text('${option['title'] ?? option['value']}'),
          )], cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheet), child: const Text('取消')),
        ));
        if (mounted && choice != null) setState(() => values[key] = choice['value']);
      });
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    backgroundColor: CupertinoColors.systemGroupedBackground.resolveFrom(context),
    navigationBar: CupertinoNavigationBar(middle: Text(widget.module['title'] ?? widget.module['functionName']),
      trailing: CupertinoButton(padding: EdgeInsets.zero, onPressed: () {
        final source = _configuration();
        if (source != null) Navigator.pop(context, source);
      }, child: Text(widget.picker.entry == null ? '使用' : '添加到首页'))),
    child: SafeArea(child: ListView(children: [
      if (fields.values.any((field) => field['type'] != 'constant')) CupertinoListSection.insetGrouped(children: [for (final pair in fields.entries) if (pair.value['type'] != 'constant') _field(pair.key, pair.value)]),
      CupertinoListSection.insetGrouped(children: [
        if ((widget.module['params'] as List? ?? []).any((field) => {'page', 'offset'}.contains(field['type'])))
          CupertinoTextFormFieldRow(prefix: const Text('起始页'), initialValue: page, keyboardType: TextInputType.number, onChanged: (value) => page = value),
        CupertinoTextFormFieldRow(prefix: const Text('显示数量'), initialValue: count, keyboardType: TextInputType.number, onChanged: (value) => count = value),
        CupertinoListTile(title: const Text('预览组件'), trailing: const CupertinoListTileChevron(), onTap: _preview),
      ]),
    ])),
  );
}
