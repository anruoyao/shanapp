import 'dart:async';
import 'dart:io' as io;

import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_chapter_draft_sheet.dart';
import 'package:book/view/person/author_chapter_draft_store.dart';
import 'package:book/view/person/author_page_components.dart';
import 'package:book/view/person/author_studio_theme.dart';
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
    final p = StudioPalette.of(context);
    return PopScope(
      canPop: !busy && (!dirty || !isCurrent),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) _confirmDiscard();
      },
      child: Scaffold(
        backgroundColor: p.background,
        appBar: AppBar(
          backgroundColor: p.background,
          foregroundColor: p.ink,
          surfaceTintColor: Colors.transparent,
          title: Text(title),
        ),
        body: SafeArea(
          child: !isCurrent
              ? accountChanged()
              : Form(
                  key: form,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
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
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                  child: action,
                ),
              ),
      ),
    );
  }
}

class _StudioEditorSection extends StatelessWidget {
  const _StudioEditorSection({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: p.line),
      ),
      child: Padding(
        padding: padding ?? const EdgeInsets.fromLTRB(16, 16, 16, 18),
        child: child,
      ),
    );
  }
}

class _StudioSelectionField extends StatelessWidget {
  const _StudioSelectionField({
    required this.label,
    required this.value,
    required this.options,
    required this.enabled,
    required this.onChanged,
    this.validator,
  });

  final String label;
  final int? value;
  final Map<int, String> options;
  final bool enabled;
  final ValueChanged<int> onChanged;
  final FormFieldValidator<int>? validator;

  Future<int?> _choose(BuildContext context) {
    final p = StudioPalette.of(context);
    return showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
              child: Text(
                '选择$label',
                style: TextStyle(
                  color: p.ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .56,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: options.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final entry = options.entries.elementAt(index);
                  final selected = entry.key == value;
                  return Material(
                    color: selected ? p.softAccent : p.background,
                    borderRadius: BorderRadius.circular(15),
                    child: ListTile(
                      minVerticalPadding: 8,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                      title: Text(entry.value),
                      trailing: selected
                          ? Icon(Icons.check_circle, color: p.accent)
                          : Icon(Icons.circle_outlined, color: p.muted),
                      onTap: () => Navigator.of(context).pop(entry.key),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FormField<int>(
    initialValue: value,
    validator: validator,
    builder: (field) {
      final p = StudioPalette.of(context);
      final selectedLabel = field.value == null
          ? '请选择$label'
          : options[field.value] ?? '当前选择';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: !enabled || options.isEmpty
                  ? null
                  : () async {
                      final selected = await _choose(context);
                      if (selected == null) return;
                      field.didChange(selected);
                      onChanged(selected);
                    },
              borderRadius: BorderRadius.circular(14),
              child: Container(
                constraints: const BoxConstraints(minHeight: 58),
                padding: const EdgeInsets.fromLTRB(2, 9, 2, 9),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: field.hasError ? p.danger : p.line,
                      width: field.hasError ? 1.4 : 1,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            label,
                            style: TextStyle(color: p.secondary, fontSize: 12),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            selectedLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: field.value == null ? p.muted : p.ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.keyboard_arrow_down_rounded, color: p.secondary),
                  ],
                ),
              ),
            ),
          ),
          if (field.hasError)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 2),
              child: Text(
                field.errorText!,
                style: TextStyle(color: p.danger, fontSize: 12),
              ),
            ),
        ],
      );
    },
  );
}

InputDecoration _studioInput(
  StudioPalette palette,
  String label, {
  String? hint,
  bool alignLabelWithHint = false,
}) => InputDecoration(
  labelText: label,
  hintText: hint,
  alignLabelWithHint: alignLabelWithHint,
  filled: false,
  contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 14),
  border: UnderlineInputBorder(borderSide: BorderSide(color: palette.line)),
  enabledBorder: UnderlineInputBorder(
    borderSide: BorderSide(color: palette.line),
  ),
  focusedBorder: UnderlineInputBorder(
    borderSide: BorderSide(color: palette.accent, width: 1.5),
  ),
  errorBorder: UnderlineInputBorder(
    borderSide: BorderSide(color: palette.danger),
  ),
);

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
      final work = await widget.api.authorWork(
        owner,
        book.id,
        includeChapters: false,
      );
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
        _StudioEditorSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 88,
                      height: 118,
                      child: _selectedCover == null
                          ? PicWidget(
                              widget.book?.cover ?? '',
                              width: 88,
                              height: 118,
                              radius: 12,
                            )
                          : Image.file(
                              io.File(_selectedCover!.path),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => ColoredBox(
                                color: StudioPalette.of(context).inset,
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
                            color: StudioPalette.of(context).secondary,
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
                decoration: _studioInput(
                  StudioPalette.of(context),
                  '作品名称 *',
                  hint: '给作品取一个名字',
                ),
              ),
              const SizedBox(height: 16),
              _StudioSelectionField(
                label: '作品分类 *',
                value: _categoryId,
                options: labels,
                enabled: !busy,
                onChanged: (id) => setState(() {
                  _categoryId = id;
                  dirty = true;
                }),
                validator: (id) => id == null ? '请选择作品分类' : null,
              ),
              if (labels.isEmpty) const Text('暂无可选分类，请返回作者中心刷新。'),
              const SizedBox(height: 16),
              _StudioSelectionField(
                label: '目标读者 *',
                value: _appChannel,
                options: const {1: '男频', 2: '女频'},
                enabled: !busy,
                onChanged: (channel) => setState(() {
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
                decoration: _studioInput(
                  StudioPalette.of(context),
                  '作品简介 *',
                  hint: '用几句话介绍作品的世界与故事',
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
                decoration: _studioInput(
                  StudioPalette.of(context),
                  '主角名',
                  hint: '多位主角用逗号分隔，最多3位',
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
                decoration: _studioInput(
                  StudioPalette.of(context),
                  '标签',
                  hint: '多个标签用逗号分隔',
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
          style: TextStyle(color: StudioPalette.of(context).secondary),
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
    extends _AuthorEditorState<AuthorChapterEditorPage>
    with WidgetsBindingObserver {
  @override
  PlatformAccount get owner => widget.account;
  final _title = TextEditingController();
  final _content = TextEditingController();
  final _authorNote = TextEditingController();
  PlatformAuthorChapter? _chapter;
  String? _scheduledAt;
  final AuthorChapterDraftStore _draftStore = const AuthorChapterDraftStore();
  late String _draftKey;
  AuthorChapterDraft? _activeDraft;
  AuthorChapterDraft? _conflictedDraftMirror;
  Timer? _draftTimer;
  Future<void>? _pendingDraftWrite;
  int _draftRevision = 0;
  int _draftSavedRevision = -1;
  bool _draftSaving = false;
  bool _draftSyncPending = false;
  String _draftStatus = '输入标题和正文后，停止 3 秒会自动保存';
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
    WidgetsBinding.instance.addObserver(this);
    _draftKey = _creating
        ? AuthorChapterDraft.newDraftKey()
        : 'chapter-${widget.chapterId}';
    if (_creating) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_promptForDrafts());
      });
    } else {
      _load();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_saveDraftBeforeSuspension());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _draftTimer?.cancel();
    if (_creating &&
        _draftRevision > _draftSavedRevision &&
        isCurrent &&
        _title.text.trim().isNotEmpty &&
        _content.text.trim().isNotEmpty) {
      final snapshot = AuthorChapterDraft(
        accountId: owner.id,
        bookId: widget.book.id,
        chapterId: 0,
        draftKey: _draftKey,
        title: _title.text.trim(),
        content: _content.text,
        authorNote: _authorNote.text,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
        muted: _activeDraft?.muted ?? false,
        serverId: _activeDraft?.serverId ?? 0,
        serverRevision: _activeDraft?.serverRevision ?? 0,
        syncedFingerprint: _activeDraft?.syncedFingerprint ?? '',
      );
      final pending = _pendingDraftWrite;
      final ownerAccount = owner;
      unawaited(() async {
        try {
          if (pending != null) await pending;
          if (PlatformSession.account != ownerAccount) return;
          await _draftStore.save(snapshot);
        } on Object {
          // Route disposal must stay synchronous; the next editor launch can
          // still surface any previously persisted draft.
        }
      }());
    }
    _title.dispose();
    _content.dispose();
    _authorNote.dispose();
    super.dispose();
  }

  @override
  void changed([Object? value]) {
    super.changed(value);
    if (!_creating) return;
    _draftRevision++;
    _draftStatus = '有未保存的改动';
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(seconds: 3), () {
      unawaited(_saveDraft());
    });
  }

  Future<List<AuthorChapterDraft>> _readDrafts({required bool includeMuted}) =>
      _draftStore.syncFor(
        api: widget.api,
        account: owner,
        bookId: widget.book.id,
        includeMuted: includeMuted,
      );

  Future<void> _promptForDrafts() async {
    if (!_creating || !checkOwner()) return;
    List<AuthorChapterDraft> drafts;
    try {
      drafts = await _readDrafts(includeMuted: false);
    } on Object {
      drafts = await _draftStore.listFor(
        accountId: owner.id,
        bookId: widget.book.id,
        chapterId: 0,
        includeMuted: false,
      );
      if (mounted && isCurrent && drafts.isNotEmpty) {
        setState(() => _draftStatus = '云端暂不可用，显示本机恢复草稿');
      }
    }
    if (!mounted || !isCurrent || drafts.isEmpty) return;
    await _showDraftPicker(drafts, reminderOnly: true);
  }

  Future<void> _openDraftBox() async {
    if (!checkOwner()) return;
    List<AuthorChapterDraft> drafts;
    var cloudAvailable = true;
    try {
      drafts = await _readDrafts(includeMuted: true);
    } on Object {
      cloudAvailable = false;
      drafts = await _draftStore.listFor(
        accountId: owner.id,
        bookId: widget.book.id,
        chapterId: 0,
      );
    }
    if (!mounted || !isCurrent) return;
    if (drafts.isEmpty) {
      authorMessage(
        context,
        cloudAvailable ? '这部作品还没有保存的章节草稿' : '云端草稿暂不可用，请检查网络后重试',
      );
      return;
    }
    await _showDraftPicker(drafts, reminderOnly: false);
  }

  Future<void> _showDraftPicker(
    List<AuthorChapterDraft> drafts, {
    required bool reminderOnly,
  }) async {
    final selected = await showAuthorChapterDraftSheet(
      context,
      drafts: drafts,
      reminderOnly: reminderOnly,
      onMute: (draft, muted) async {
        if (!checkOwner()) throw StateError('登录账号已变更');
        try {
          final remote = await widget.api.setAuthorChapterDraftMuted(
            owner,
            bookId: widget.book.id,
            createKey: draft.draftKey,
            muted: muted,
          );
          await _draftStore.save(
            draft.copyWith(
              muted: remote.muted,
              serverId: remote.id,
              serverRevision: remote.revision,
              updatedAtMs: remote.updatedAtMs,
              syncedFingerprint: AuthorChapterDraft.fingerprintFor(
                draft.title,
                draft.content,
                draft.authorNote,
                remote.muted,
              ),
            ),
          );
        } on Object {
          // Keep reminder preferences useful when the cloud API is temporarily
          // unavailable. The changed fingerprint marks this for a later sync.
          await _draftStore.setMuted(draft, muted);
          if (mounted && isCurrent) {
            setState(() => _draftStatus = '提醒设置仅保存在本机，联网后会同步');
          }
        }
      },
    );
    if (!mounted || !isCurrent || selected == null) return;
    final persistedDrafts = await _draftStore.listFor(
      accountId: owner.id,
      bookId: widget.book.id,
      chapterId: 0,
    );
    final persisted = persistedDrafts.where(
      (draft) => draft.draftKey == selected.draftKey,
    );
    final restored = persisted.isEmpty ? selected : persisted.first;
    if (!mounted || !isCurrent) return;
    setState(() {
      _activeDraft = restored;
      _draftKey = restored.draftKey;
      _title.text = restored.title;
      _content.text = restored.content;
      _authorNote.text = restored.authorNote;
      _draftRevision = 0;
      _draftSavedRevision = 0;
      _draftSyncPending = restored.serverRevision <= 0;
      _draftStatus = restored.serverRevision > 0
          ? '已同步到账号云端 · ${restored.savedAtLabel}'
          : '本机已保存，等待云端同步';
      dirty = false;
    });
  }

  void _scheduleDraftSave() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(seconds: 3), () {
      unawaited(_saveDraft());
    });
  }

  Future<void> _saveDraftBeforeSuspension() async {
    if (!_creating || !mounted || !isCurrent || busy) return;
    _draftTimer?.cancel();
    while (_draftSaving) {
      final pending = _pendingDraftWrite;
      if (pending == null) break;
      try {
        await pending;
      } on Object {
        break;
      }
      // Let the current save finish its finally block before inspecting the
      // revision, otherwise a newer edit can race the old write completion.
      await Future<void>.delayed(Duration.zero);
    }
    if (!mounted || !isCurrent || busy) return;
    if (_draftSavedRevision != _draftRevision || _draftSyncPending) {
      await _saveDraft();
    }
  }

  Future<void> _saveDraft() async {
    if (!_creating || !mounted || !isCurrent || busy) return;
    _draftTimer?.cancel();
    if (_draftSaving) return;
    final title = _title.text.trim();
    final content = _content.text;
    if (title.isEmpty || content.trim().isEmpty) {
      setState(() => _draftStatus = '输入标题和正文后，停止 3 秒会自动保存');
      return;
    }
    final revision = _draftRevision;
    var draft = AuthorChapterDraft(
      accountId: owner.id,
      bookId: widget.book.id,
      chapterId: 0,
      draftKey: _draftKey,
      title: title,
      content: content,
      authorNote: _authorNote.text,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      muted: _activeDraft?.muted ?? false,
      serverId: _activeDraft?.serverId ?? 0,
      serverRevision: _activeDraft?.serverRevision ?? 0,
    );
    _draftSaving = true;
    _draftSyncPending = true;
    setState(() => _draftStatus = '正在保存并同步草稿…');
    final write = _draftStore.save(draft);
    _pendingDraftWrite = write;
    try {
      await write;
      if (!mounted || !isCurrent) return;
      _activeDraft = draft;
      PlatformAuthorChapterDraft? remote;
      try {
        remote = await widget.api.saveAuthorChapterDraft(
          owner,
          bookId: widget.book.id,
          createKey: draft.draftKey,
          title: draft.title,
          content: draft.content,
          authorNote: draft.authorNote,
          muted: draft.muted,
          expectedRevision: draft.serverRevision,
        );
      } on PlatformApiException catch (error) {
        if (error.code != 409) rethrow;
        final prior = _activeDraft;
        _conflictedDraftMirror = prior;
        draft = draft.copyWith(
          draftKey: AuthorChapterDraft.newDraftKey(),
          serverId: 0,
          serverRevision: 0,
          syncedFingerprint: '',
        );
        _draftKey = draft.draftKey;
        // The active server metadata must follow the new key even if its first
        // upload fails. Otherwise a retry sends the old key's revision to the
        // fork and creates another conflict/fork each time.
        _activeDraft = draft;
        try {
          remote = await widget.api.saveAuthorChapterDraft(
            owner,
            bookId: widget.book.id,
            createKey: draft.draftKey,
            title: draft.title,
            content: draft.content,
            authorNote: draft.authorNote,
            muted: draft.muted,
            expectedRevision: 0,
          );
          if (prior != null && prior.draftKey != draft.draftKey) {
            await _draftStore.delete(prior);
          }
          if (mounted && isCurrent) {
            authorMessage(context, '云端草稿在其他设备更新，已为本次内容另存一份');
          }
        } on Object {
          // The fork still remains in the local recovery store for retry.
        }
      }
      if (remote != null) {
        draft = draft.copyWith(
          updatedAtMs: remote.updatedAtMs,
          muted: remote.muted,
          serverId: remote.id,
          serverRevision: remote.revision,
          syncedFingerprint: AuthorChapterDraft.fingerprintFor(
            draft.title,
            draft.content,
            draft.authorNote,
            remote.muted,
          ),
        );
        _draftSyncPending = false;
      }
      await _draftStore.save(draft);
      if (remote != null) {
        _activeDraft = draft;
        _draftKey = draft.draftKey;
      }
      final displaced = _conflictedDraftMirror;
      if (displaced != null && displaced.storageKey != draft.storageKey) {
        try {
          // The fork is already safely persisted under its new local key. The
          // old cloud row remains available on the server, so its stale local
          // mirror can be removed even if this upload still needs a retry.
          await _draftStore.delete(displaced);
        } on Object {
          // The next sync will reconcile the old mirror if local cleanup fails.
        }
        _conflictedDraftMirror = null;
      }
      _draftSavedRevision = revision;
      if (_draftRevision == revision) {
        setState(() {
          dirty = false;
          _draftStatus = _draftSyncPending
              ? '本机已保存，云端同步失败；点“保存草稿”重试'
              : '已同步到账号云端 · ${draft.savedAtLabel}';
        });
      } else {
        setState(() => _draftStatus = '有未同步的改动');
        _scheduleDraftSave();
      }
    } on Object {
      if (mounted && isCurrent) {
        setState(() => _draftStatus = '草稿保存失败，可点“保存草稿”重试');
        if (_draftRevision != revision) _scheduleDraftSave();
      }
    } finally {
      _draftSaving = false;
      _pendingDraftWrite = null;
      if (_draftSyncPending && mounted && isCurrent) {
        _draftStatus = '本机已保存，云端同步失败；点“保存草稿”重试';
      }
    }
  }

  Future<void> _flushDraft() async {
    _draftTimer?.cancel();
    while (_draftSaving) {
      final pending = _pendingDraftWrite;
      if (pending == null) break;
      try {
        await pending;
      } on Object {
        break;
      }
      await Future<void>.delayed(Duration.zero);
    }
    if (!_creating || !mounted || !isCurrent) return;
    if ((_draftSavedRevision != _draftRevision || _draftSyncPending) &&
        _title.text.trim().isNotEmpty &&
        _content.text.trim().isNotEmpty) {
      await _saveDraft();
    }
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
      await _flushDraft();
      if (!mounted || !checkOwner()) return;
    }
    await runSave(() async {
      final result = await widget.api.saveAuthorChapter(
        owner,
        PlatformAuthorChapterEdit(
          bookId: widget.book.id,
          chapterId: widget.chapterId ?? 0,
          title: _title.text.trim(),
          // Preserve paragraph and line spacing typed by the author.
          content: _content.text,
          authorNote: _authorNote.text,
          scheduledAt: _scheduledAt,
          draftCreateKey: _creating ? _draftKey : null,
          draftRevision: _creating ? (_activeDraft?.serverRevision ?? 0) : 0,
        ),
      );
      if (_creating && _activeDraft != null) {
        try {
          await _draftStore.delete(_activeDraft!);
          _activeDraft = null;
        } on Object {
          if (mounted && isCurrent) {
            authorMessage(context, '章节已提交，本机恢复副本未能自动清理');
          }
        }
      }
      return result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    final words = _content.text.replaceAll(RegExp(r'\s'), '').runes.length;
    return PopScope(
      canPop: !busy && (!dirty || !isCurrent),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) _confirmDiscard();
      },
      child: Scaffold(
        backgroundColor: p.background,
        appBar: AppBar(
          backgroundColor: p.background,
          foregroundColor: p.ink,
          surfaceTintColor: Colors.transparent,
          title: Text(_creating ? '新增章节' : '编辑章节'),
          actions: [
            if (_creating)
              IconButton(
                tooltip: '章节草稿箱',
                onPressed: busy ? null : _openDraftBox,
                icon: const Icon(Icons.drafts_outlined),
              ),
            if (_chapter != null)
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Center(
                  child: AuthorStatus(
                    _chapter!.statusLabel,
                    highlight: _chapter!.status == 1,
                  ),
                ),
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: !isCurrent
              ? accountChanged()
              : Form(
                  key: form,
                  child: Column(
                    children: [
                      if (busy) const LinearProgressIndicator(minHeight: 2),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                          child: Text(
                            error!,
                            style: TextStyle(color: p.danger),
                          ),
                        ),
                      Expanded(
                        child: !_ready
                            ? Center(
                                child: busy
                                    ? CircularProgressIndicator(color: p.accent)
                                    : OutlinedButton(
                                        onPressed: _load,
                                        child: const Text('重新加载章节'),
                                      ),
                              )
                            : ListView(
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                padding: const EdgeInsets.fromLTRB(
                                  22,
                                  12,
                                  22,
                                  26,
                                ),
                                children: [
                                  Text(
                                    widget.book.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.secondary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 22),
                                  TextFormField(
                                    controller: _title,
                                    enabled: !busy,
                                    onChanged: changed,
                                    validator: (value) =>
                                        validateText(value, 100),
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    style: TextStyle(
                                      color: p.ink,
                                      fontSize: 23,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: '请输入章节标题',
                                      hintStyle: TextStyle(color: p.muted),
                                      filled: false,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            vertical: 8,
                                          ),
                                      border: UnderlineInputBorder(
                                        borderSide: BorderSide(color: p.line),
                                      ),
                                      enabledBorder: UnderlineInputBorder(
                                        borderSide: BorderSide(color: p.line),
                                      ),
                                      focusedBorder: UnderlineInputBorder(
                                        borderSide: BorderSide(
                                          color: p.accent,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      if (_creating)
                                        Expanded(
                                          child: Text(
                                            _draftStatus,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: p.muted,
                                              fontSize: 12,
                                            ),
                                          ),
                                        )
                                      else
                                        const Spacer(),
                                      Text(
                                        '$words 字',
                                        style: TextStyle(
                                          color: p.secondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 15),
                                  TextFormField(
                                    controller: _content,
                                    enabled: !busy,
                                    onChanged: changed,
                                    validator: (value) =>
                                        validateText(value, 50000),
                                    keyboardType: TextInputType.multiline,
                                    minLines: 16,
                                    maxLines: null,
                                    textAlignVertical: TextAlignVertical.top,
                                    style: TextStyle(
                                      color: p.ink,
                                      fontSize: 17,
                                      height: 1.8,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: '开始创作……',
                                      hintStyle: TextStyle(color: p.muted),
                                      alignLabelWithHint: true,
                                      filled: false,
                                      contentPadding: EdgeInsets.zero,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  _StudioEditorSection(
                                    child: TextFormField(
                                      controller: _authorNote,
                                      enabled: !busy,
                                      onChanged: changed,
                                      validator: (value) => validateText(
                                        value,
                                        500,
                                        required: false,
                                      ),
                                      minLines: 2,
                                      maxLines: 5,
                                      decoration: _studioInput(
                                        p,
                                        '作者的话（选填）',
                                        hint: '想对读者说的话',
                                        alignLabelWithHint: true,
                                      ),
                                    ),
                                  ),
                                  if (_canSchedule) ...[
                                    const SizedBox(height: 12),
                                    _StudioEditorSection(
                                      padding: EdgeInsets.zero,
                                      child: ListTile(
                                        title: const Text('定时发布'),
                                        subtitle: Text(
                                          _scheduledAt ??
                                              ((_chapter
                                                          ?.scheduledAt
                                                          .isNotEmpty ??
                                                      false)
                                                  ? _chapter!.scheduledAt
                                                  : '立即提交'),
                                        ),
                                        onTap: busy ? null : _pickSchedule,
                                        trailing:
                                            _creating && _scheduledAt != null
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
                                  const SizedBox(height: 14),
                                  Text(
                                    '提交后将按平台规则审核或发布。',
                                    style: TextStyle(
                                      color: p.secondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
        ),
        bottomNavigationBar: !isCurrent || !_ready
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Row(
                    children: [
                      if (_creating) ...[
                        OutlinedButton.icon(
                          onPressed: busy ? null : _saveDraft,
                          icon: const Icon(Icons.save_outlined, size: 18),
                          label: const Text('保存草稿'),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: busy ? null : _save,
                          icon: const Icon(Icons.check),
                          label: Text(_creating ? '提交章节' : '保存修改'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
