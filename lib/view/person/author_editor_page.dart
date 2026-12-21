import 'dart:io' as io;

import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_page_components.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

abstract class _AuthorEditorState<T extends StatefulWidget>
    extends AuthorOwnedState<T> {
  final form = GlobalKey<FormState>();
  bool busy = false;
  bool dirty = false;
  String? error;

  void changed([Object? value]) => setState(() => dirty = true);

  String? validateText(String? value, int max, {bool required = true}) {
    final text = value ?? '';
    if (required && text.trim().isEmpty) return '此项不能为空';
    if (text.runes.length > max) return '不得超过 $max 字';
    return null;
  }

  bool checkText(String title, String text, int max, {bool required = true}) {
    final problem = validateText(text, max, required: required);
    if (problem == null) return true;
    setState(() => error = '$title：$problem');
    authorMessage(context, error!);
    return false;
  }

  Future<void> _confirmDiscard() async {
    if (!dirty || busy) return;
    final confirmed = await confirmAuthorAction(
      context,
      title: '放弃未保存的修改？',
      message: '离开后，本次修改的内容不会提交到服务器。',
      action: '放弃修改',
    );
    if (mounted && confirmed) Navigator.of(context).pop();
  }

  Future<void> runSave<R>(Future<R> Function() request) async {
    if (busy || !checkOwner() || !(form.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await request();
      if (!mounted || !isCurrent) return;
      setState(() {
        dirty = false;
        busy = false;
      });
      Navigator.of(context).pop(result);
    } on PlatformApiException catch (e) {
      if (mounted && isCurrent) {
        setState(() => error = e.toString());
        authorMessage(context, e.toString());
      }
    } catch (failure) {
      if (mounted && isCurrent) {
        final message = '保存失败：$failure';
        setState(() => error = message);
        authorMessage(context, message);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget editorPage({
    required String title,
    required List<Widget> children,
    Widget? action,
  }) {
    final p = AppPalette.of(context);
    return PopScope(
      canPop: !busy && (!dirty || !isCurrent),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) _confirmDiscard();
      },
      child: Scaffold(
        backgroundColor: p.canvas,
        appBar: AppBar(backgroundColor: p.sheet, title: Text(title)),
        body: SafeArea(
          child: !isCurrent
              ? accountChanged()
              : Form(
                  key: form,
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      if (busy) const LinearProgressIndicator(),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ...children,
                    ],
                  ),
                ),
        ),
        bottomNavigationBar: !isCurrent || action == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  child: action,
                ),
              ),
      ),
    );
  }
}

class AuthorBookEditorPage extends StatefulWidget {
  const AuthorBookEditorPage({
    super.key,
    required this.api,
    required this.account,
    required this.categories,
    this.book,
  });

  final PlatformApi api;
  final PlatformAccount account;
  final List<PlatformAuthorCategory> categories;
  final PlatformAuthorBook? book;

  @override
  State<AuthorBookEditorPage> createState() => _AuthorBookEditorPageState();
}

class _AuthorBookEditorPageState
    extends _AuthorEditorState<AuthorBookEditorPage> {
  @override
  PlatformAccount get owner => widget.account;
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _tags;
  late final TextEditingController _characters;
  int? _categoryId;
  int? _appChannel;
  int _charactersRevision = 0;
  List<String> _originalCharacters = const [];
  bool _loadingCharacters = false;
  bool _charactersAvailable = true;
  XFile? _selectedCover;
  final ImagePicker _imagePicker = ImagePicker();
  late bool _completed;

  @override
  void initState() {
    super.initState();
    final book = widget.book;
    _title = TextEditingController(text: book?.title ?? '');
    _description = TextEditingController(text: book?.description ?? '');
    _tags = TextEditingController(text: book?.tags ?? '');
    _characters = TextEditingController(text: book?.characters.join('，') ?? '');
    _charactersRevision = book?.charactersRevision ?? 0;
    _originalCharacters = book?.characters ?? const [];
    _loadingCharacters = book != null;
    _charactersAvailable = book == null;
    _categoryId = book?.categoryId;
    if (_categoryId == 0) _categoryId = null;
    _appChannel = book?.appChannel;
    if (_appChannel == 0) _appChannel = null;
    _completed = book?.completed ?? false;
    if (book != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadCharacters());
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _tags.dispose();
    _characters.dispose();
    super.dispose();
  }

  Future<void> _loadCharacters() async {
    final book = widget.book;
    if (book == null || !checkOwner()) return;
    setState(() => _loadingCharacters = true);
    try {
      final work = await widget.api.authorWork(owner, book.id);
      if (!mounted || !isCurrent) return;
      setState(() {
        _charactersAvailable = work.book.charactersAvailable;
        _charactersRevision = work.book.charactersRevision;
        _originalCharacters = work.book.characters;
        _characters.text = _charactersAvailable
            ? _originalCharacters.join('，')
            : '';
      });
    } on PlatformApiException catch (error) {
      if (mounted && isCurrent) {
        setState(() => _charactersAvailable = false);
        setState(() => this.error = '角色信息加载失败：${error.message}');
      }
    } finally {
      if (mounted) setState(() => _loadingCharacters = false);
    }
  }

  Map<int, String> get _categoryLabels {
    final categories = widget.categories;
    final byId = {for (final category in categories) category.id: category};
    final parents = categories.map((category) => category.parentId).toSet();
    return {
      for (final c in categories)
        if (!parents.contains(c.id))
          c.id: byId[c.parentId] == null
              ? c.name
              : '${byId[c.parentId]!.name} / ${c.name}',
      // Preserve an existing category that is no longer offered, so opening
      // an older work does not silently change its category.
      if (_categoryId case final id?
          when !categories.any((c) => c.id == id && !parents.contains(id)))
        id: byId[id]?.name ?? '当前分类 ($id)',
    };
  }

  Future<void> _chooseCover() async {
    if (busy || !checkOwner()) return;
    try {
      final cover = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1920,
        imageQuality: 86,
      );
      if (!mounted || cover == null) return;
      setState(() {
        _selectedCover = cover;
        dirty = true;
      });
    } on Exception {
      if (mounted) authorMessage(context, '无法打开图片选择器，请稍后重试');
    }
  }

  Future<void> _save() async {
    if (busy ||
        _loadingCharacters ||
        !checkOwner() ||
        !(form.currentState?.validate() ?? false)) {
      return;
    }
    if (!checkText('作品名称', _title.text, 100) ||
        !checkText('作品简介', _description.text, 2000) ||
        !checkText('标签', _tags.text, 500, required: false) ||
        _categoryId == null ||
        _appChannel == null) {
      return;
    }
    final characters = _characters.text
        .split(RegExp(r'[,，、;；\n]+'))
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .toList(growable: false);
    if (characters.length > 3 ||
        characters.any((name) => name.runes.length > 40)) {
      authorMessage(context, '主角名最多填写3位，每个名称不超过40字');
      return;
    }
    final charactersChanged =
        _charactersAvailable && widget.book == null ||
        (_charactersAvailable &&
            characters.join('\u0000') != _originalCharacters.join('\u0000'));
    await runSave(
      () => widget.api.saveAuthorBook(
        owner,
        PlatformAuthorBookEdit(
          bookId: widget.book?.id ?? 0,
          title: _title.text.trim(),
          categoryId: _categoryId!,
          description: _description.text.trim(),
          tags: _tags.text.trim(),
          completed: _completed,
          appChannel: _appChannel!,
          characters: charactersChanged ? characters : null,
          charactersRevision: charactersChanged ? _charactersRevision : null,
        ),
        coverPath: _selectedCover?.path,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final labels = _categoryLabels;
    return editorPage(
      title: widget.book == null ? '创建作品' : '修改作品信息',
      action: FilledButton(
        onPressed: busy || _loadingCharacters || labels.isEmpty ? null : _save,
        child: Text(widget.book == null ? '创建作品' : '保存修改'),
      ),
      children: [
        AuthorPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppDimens.coverRadius),
                    child: SizedBox(
                      width: 78,
                      height: 104,
                      child: _selectedCover == null
                          ? PicWidget(
                              widget.book?.cover ?? '',
                              width: 78,
                              height: 104,
                              radius: AppDimens.coverRadius,
                            )
                          : Image.file(
                              io.File(_selectedCover!.path),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => ColoredBox(
                                color: AppPalette.of(context).canvas,
                                child: const Icon(Icons.broken_image_outlined),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '作品封面',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '建议使用清晰、符合内容的竖版封面。',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppPalette.of(context).inkSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: busy ? null : _chooseCover,
                          icon: const Icon(
                            Icons.photo_library_outlined,
                            size: 18,
                          ),
                          label: const Text('选择封面'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _title,
                enabled: !busy,
                onChanged: changed,
                validator: (value) => validateText(value, 100),
                decoration: const InputDecoration(labelText: '作品名称 *'),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: _categoryId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '作品分类 *'),
                items: [
                  for (final entry in labels.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: busy || labels.isEmpty
                    ? null
                    : (id) => setState(() {
                        _categoryId = id;
                        dirty = true;
                      }),
                validator: (id) => id == null ? '请选择作品分类' : null,
              ),
              if (labels.isEmpty) const Text('暂无可选分类，请返回作者中心刷新。'),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: _appChannel,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '目标读者 *'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('男频')),
                  DropdownMenuItem(value: 2, child: Text('女频')),
                ],
                onChanged: busy
                    ? null
                    : (channel) => setState(() {
                        _appChannel = channel;
                        dirty = true;
                      }),
                validator: (channel) =>
                    channel == null ? '请选择目标读者（男频/女频）' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _description,
                enabled: !busy,
                onChanged: changed,
                minLines: 4,
                maxLines: 8,
                validator: (value) => validateText(value, 2000),
                decoration: const InputDecoration(
                  labelText: '作品简介 *',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _characters,
                enabled: !busy && !_loadingCharacters && _charactersAvailable,
                onChanged: changed,
                maxLines: 2,
                validator: (value) =>
                    (value ?? '').runes.length > 140 ? '主角名总长度不得超过140字' : null,
                decoration: const InputDecoration(
                  labelText: '主角名',
                  hintText: '多位主角用逗号分隔，最多3位',
                  alignLabelWithHint: true,
                ),
              ),
              if (_loadingCharacters)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(),
                ),
              if (!_loadingCharacters && !_charactersAvailable)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('当前站点尚未启用主角资料，其他作品设置仍可保存。'),
                ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _tags,
                enabled: !busy,
                onChanged: changed,
                validator: (value) => validateText(value, 500, required: false),
                decoration: const InputDecoration(
                  labelText: '标签',
                  hintText: '多个标签用逗号分隔',
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('作品已完结'),
                value: _completed,
                onChanged: busy
                    ? null
                    : (value) => setState(() {
                        _completed = value;
                        dirty = true;
                      }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '创建及修改作品信息需通过平台审核。',
          style: TextStyle(color: AppPalette.of(context).inkSecondary),
        ),
      ],
    );
  }
}

class AuthorChapterEditorPage extends StatefulWidget {
  const AuthorChapterEditorPage({
    super.key,
    required this.api,
    required this.account,
    required this.book,
    this.chapterId,
  });

  final PlatformApi api;
  final PlatformAccount account;
  final PlatformAuthorBook book;
  final int? chapterId;

  @override
  State<AuthorChapterEditorPage> createState() =>
      _AuthorChapterEditorPageState();
}

class _AuthorChapterEditorPageState
    extends _AuthorEditorState<AuthorChapterEditorPage> {
  @override
  PlatformAccount get owner => widget.account;
  final _title = TextEditingController();
  final _content = TextEditingController();
  final _authorNote = TextEditingController();
  PlatformAuthorChapter? _chapter;
  String? _scheduledAt;
  bool get _creating => widget.chapterId == null;
  bool get _ready => _creating || _chapter != null;

  bool get _canSchedule {
    if (_creating) return true;
    final chapter = _chapter;
    if (chapter == null ||
        (chapter.status != 2 && chapter.status != 3) ||
        chapter.scheduledAt.isEmpty) {
      return false;
    }
    final scheduled = DateTime.tryParse(
      '${chapter.scheduledAt.replaceFirst(' ', 'T')}+08:00',
    );
    return scheduled != null && scheduled.isAfter(DateTime.now());
  }

  @override
  void initState() {
    super.initState();
    if (!_creating) _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _authorNote.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (busy || !checkOwner()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final chapter = await widget.api.authorChapter(
        owner,
        widget.book.id,
        widget.chapterId!,
      );
      if (!isCurrent) return;
      setState(() {
        _chapter = chapter;
        _title.text = chapter.title;
        _content.text = chapter.content!;
        _authorNote.text = chapter.authorNote;
      });
    } on PlatformApiException catch (e) {
      if (isCurrent) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _pickSchedule() async {
    if (busy || !checkOwner()) return;
    // Server interprets wall-clock appointment times in Asia/Shanghai.
    final now = DateTime.now().toUtc().add(const Duration(hours: 8));
    final today = DateTime(now.year, now.month, now.day);
    final date = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: today,
      lastDate: DateTime(today.year + 2, today.month, today.day),
      helpText: '选择发布日期（北京时间）',
    );
    if (!mounted || date == null || !checkOwner()) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now.hour, minute: now.minute),
      helpText: '选择发布时间（北京时间）',
    );
    if (!mounted || time == null || !checkOwner()) return;
    final utc = DateTime.utc(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    ).subtract(const Duration(hours: 8));
    if (!utc.isAfter(DateTime.now())) {
      authorMessage(context, '请选择未来的时间');
      return;
    }
    String two(int value) => value.toString().padLeft(2, '0');
    setState(() {
      dirty = true;
      _scheduledAt =
          '${date.year}-${two(date.month)}-${two(date.day)} ${two(time.hour)}:${two(time.minute)}:00';
    });
  }

  Future<void> _save() async {
    if (busy || !checkOwner() || !(form.currentState?.validate() ?? false)) {
      return;
    }
    if (!checkText('章节标题', _title.text, 100) ||
        !checkText('章节正文', _content.text, 50000) ||
        !checkText('作者的话', _authorNote.text, 500, required: false)) {
      return;
    }
    if (_creating) {
      final confirmed = await confirmAuthorAction(
        context,
        title: '提交章节',
        message: _scheduledAt != null ? '确定提交此定时章节？' : '确定提交此章节？审核及公开状态由平台决定。',
        action: '确认提交',
      );
      if (!confirmed || !checkOwner()) return;
    }
    await runSave(
      () => widget.api.saveAuthorChapter(
        owner,
        PlatformAuthorChapterEdit(
          bookId: widget.book.id,
          chapterId: widget.chapterId ?? 0,
          title: _title.text.trim(),
          // Preserve paragraph and line spacing typed by the author.
          content: _content.text,
          authorNote: _authorNote.text,
          scheduledAt: _scheduledAt,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final words = _content.text.replaceAll(RegExp(r'\s'), '').runes.length;
    return editorPage(
      title: _creating ? '新增章节' : '编辑章节',
      action: !_ready
          ? null
          : FilledButton.icon(
              onPressed: busy ? null : _save,
              icon: const Icon(Icons.check),
              label: Text(_creating ? '提交发布' : '保存修改'),
            ),
      children: [
        if (!_ready && !busy)
          OutlinedButton(onPressed: _load, child: const Text('重新加载章节')),
        if (_ready) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.book.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (_chapter != null)
                AuthorStatus(
                  _chapter!.statusLabel,
                  highlight: _chapter!.status == 1,
                ),
            ],
          ),
          const SizedBox(height: 12),
          AuthorPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _title,
                  enabled: !busy,
                  onChanged: changed,
                  validator: (value) => validateText(value, 100),
                  decoration: const InputDecoration(labelText: '章节标题 *'),
                ),
                const SizedBox(height: 12),
                Text(
                  '$words 字（不含空白）',
                  style: TextStyle(fontSize: 12, color: p.inkSecondary),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _content,
                  enabled: !busy,
                  onChanged: changed,
                  validator: (value) => validateText(value, 50000),
                  keyboardType: TextInputType.multiline,
                  minLines: 12,
                  maxLines: null,
                  style: const TextStyle(height: 1.7),
                  decoration: const InputDecoration(
                    labelText: '章节正文 *',
                    hintText: '开始创作……',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AuthorPanel(
            child: TextFormField(
              controller: _authorNote,
              enabled: !busy,
              onChanged: changed,
              validator: (value) => validateText(value, 500, required: false),
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: '作者的话',
                alignLabelWithHint: true,
                hintText: '想对读者说的话（选填）',
              ),
            ),
          ),
          if (_canSchedule) ...[
            const SizedBox(height: 12),
            AuthorPanel(
              padding: EdgeInsets.zero,
              child: ListTile(
                title: const Text('定时发布（选填）'),
                subtitle: Text(
                  _scheduledAt ??
                      ((_chapter?.scheduledAt.isNotEmpty ?? false)
                          ? _chapter!.scheduledAt
                          : '立即提交'),
                ),
                onTap: busy ? null : _pickSchedule,
                trailing: _creating && _scheduledAt != null
                    ? IconButton(
                        tooltip: '清除定时',
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                _scheduledAt = null;
                                dirty = true;
                              }),
                        icon: const Icon(Icons.clear),
                      )
                    : const Icon(Icons.schedule),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            '提交后将按平台规则审核或发布，请在离开前保存。',
            style: TextStyle(color: p.inkSecondary),
          ),
        ],
      ],
    );
  }
}
