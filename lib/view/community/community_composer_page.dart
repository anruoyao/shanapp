import 'dart:async';
import 'dart:io';

import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_club.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_request_id.dart';
import 'package:book/platform/platform_session.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:image_picker/image_picker.dart';

part 'community_composer_book_picker.dart';

const _composerRed = Color(0xFFCF2938);
const _maxTitleLength = 80;
const _maxBodyLength = 5000;
const _maxBooks = 3;
const _mib = 1024 * 1024;
const _maxImageMiB = PlatformClubUploadLimits.maxImageBytes ~/ _mib;
const _maxTotalMiB = PlatformClubUploadLimits.maxTotalBytes ~/ _mib;

typedef _DraftImage = ({XFile file, int bytes});
typedef _PostDraft = ({
  String type,
  String title,
  String body,
  List<XFile> images,
  List<int> bookIds,
});

/// Native 书友圈 editor. Returns the published [PlatformClubTopic] on success.
class CommunityComposerPage extends StatefulWidget {
  const CommunityComposerPage({
    required this.api,
    required this.account,
    this.initialType,
    this.pickImages,
    super.key,
  });

  final PlatformApi api;
  final PlatformAccount account;
  final String? initialType;

  /// Opens the local gallery; the argument is the remaining number of slots.
  final Future<List<XFile>> Function(int remaining)? pickImages;

  @override
  State<CommunityComposerPage> createState() => _CommunityComposerPageState();
}

class _CommunityComposerPageState extends State<CommunityComposerPage> {
  final _form = GlobalKey<FormState>();
  final _booksSection = GlobalKey();
  final _booksRequiredError = GlobalKey();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _images = <_DraftImage>[];
  List<PlatformBook> _books = const [];

  late final PlatformAccount _owner;
  late final int _sessionRevision;
  late String _type;
  ({_PostDraft draft, String requestKey})? _lastAttempt;
  String? _publishError;
  String? _imageError;
  double? _uploadProgress;
  PlatformClubTopic? _published;
  bool _checked = false;
  bool _pickingImages = false;
  bool _submitting = false;

  bool get _ownsDraft =>
      widget.account == _owner &&
      PlatformSession.account == _owner &&
      PlatformSession.revision == _sessionRevision;
  bool get _busy => _pickingImages || _submitting;
  bool get _canPublish => _ownsDraft && !_busy;
  bool get _canChangeAttachments => _canPublish && _published == null;
  bool get _booksRequired => _type == 'recommendation';

  @override
  void initState() {
    super.initState();
    _owner = widget.account;
    _sessionRevision = PlatformSession.revision;
    _type = widget.initialType == 'recommendation'
        ? 'recommendation'
        : 'discussion';
    PlatformSession.changes.addListener(_onSessionChanged);
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_onSessionChanged);
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _onSessionChanged() => setState(() {});

  Future<void> _pickImages() async {
    final remaining = PlatformClubUploadLimits.maxImages - _images.length;
    if (!_canChangeAttachments || remaining <= 0) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _pickingImages = true;
      _imageError = null;
    });
    try {
      final files =
          await (widget.pickImages?.call(remaining) ??
              ImagePicker().pickMultiImage(
                limit: remaining,
                requestFullMetadata: false,
              ));
      if (!mounted || !_ownsDraft) return;
      final added = <_DraftImage>[];
      final warnings = <String>{};
      var totalBytes = _images.fold<int>(
        0,
        (total, image) => total + image.bytes,
      );
      for (final file in files) {
        if (added.length == remaining) {
          warnings.add('最多添加 ${PlatformClubUploadLimits.maxImages} 张图片');
          break;
        }
        int bytes;
        try {
          bytes = await file.length();
        } on Object {
          if (!mounted || !_ownsDraft) return;
          warnings.add('有图片无法读取');
          continue;
        }
        if (!mounted || !_ownsDraft) return;
        if (bytes <= 0) {
          warnings.add('有图片无法读取');
        } else if (bytes > PlatformClubUploadLimits.maxImageBytes) {
          warnings.add('有图片超过单张 $_maxImageMiB MiB 限制');
        } else if (totalBytes + bytes >
            PlatformClubUploadLimits.maxTotalBytes) {
          warnings.add('所选图片超过合计 $_maxTotalMiB MiB 限制');
        } else {
          added.add((file: file, bytes: bytes));
          totalBytes += bytes;
        }
      }
      setState(() {
        _images.addAll(added);
        _imageError = warnings.isEmpty
            ? null
            : '${warnings.join('；')}，已跳过对应图片。';
      });
    } on Object {
      if (mounted && _ownsDraft) {
        setState(() => _imageError = '无法打开相册，请检查权限后重试。');
      }
    } finally {
      if (mounted) setState(() => _pickingImages = false);
    }
  }

  void _previewImage(XFile image) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            foregroundColor: Colors.white,
            backgroundColor: Colors.black,
            title: const Text('图片预览'),
          ),
          body: SafeArea(
            child: Center(
              child: InteractiveViewer(
                child: _LocalClubImage(
                  file: image,
                  fit: BoxFit.contain,
                  decodeSize: 2048,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_canPublish) return;
    if (_published case final topic?) {
      Navigator.of(context).pop(topic);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty || (_booksRequired && _books.isEmpty)) {
      setState(() => _checked = true);
      final invalidField = invalid.firstOrNull?.context;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final requiredError = _booksRequiredError.currentContext;
        final field =
            invalidField ?? requiredError ?? _booksSection.currentContext;
        if (field != null && field.mounted) {
          Scrollable.ensureVisible(
            field,
            duration: const Duration(milliseconds: 220),
            alignment: invalidField == null && requiredError != null ? 0 : 0.1,
          );
        }
      });
      return;
    }

    final draft = (
      type: _type,
      title: _title.text.trim(),
      body: _body.text.trim(),
      images: [for (final image in _images) image.file],
      bookIds: [for (final book in _books) book.id],
    );
    final previous = _lastAttempt;
    // An unchanged retry uses the same server-side idempotency key.
    final sameDraft =
        previous != null &&
        previous.draft.type == draft.type &&
        previous.draft.title == draft.title &&
        previous.draft.body == draft.body &&
        listEquals(previous.draft.images, draft.images) &&
        listEquals(previous.draft.bookIds, draft.bookIds);
    final requestKey = sameDraft ? previous.requestKey : newPlatformRequestId();
    _lastAttempt = (draft: draft, requestKey: requestKey);

    setState(() {
      _submitting = true;
      _publishError = null;
      _uploadProgress = null;
    });
    PlatformClubTopic? topic;
    String? errorMessage;
    var pending = true;
    try {
      topic = await widget.api.createClubTopic(
        _owner,
        type: draft.type,
        title: draft.title,
        body: draft.body,
        requestKey: requestKey,
        images: draft.images,
        bookIds: draft.bookIds,
        onSendProgress: (sent, total) {
          if (!pending || !mounted || !_ownsDraft || total <= 0) return;
          final progress = (sent / total).clamp(0.0, 1.0);
          if (progress != _uploadProgress) {
            setState(() => _uploadProgress = progress);
          }
        },
      );
    } on PlatformApiException catch (error) {
      errorMessage = error.unauthorized ? '登录已失效，请重新登录后再发帖。' : error.message;
    } on Object {
      errorMessage = '';
    } finally {
      pending = false;
    }
    if (!mounted) return;
    if (_ownsDraft &&
        topic != null &&
        ModalRoute.isCurrentOf(context) == true) {
      Navigator.of(context).pop(topic);
      return;
    }
    setState(() {
      _submitting = false;
      if (!_ownsDraft) return;
      // If another route covered this editor, don't pop that route on success.
      _published = topic;
      if (errorMessage != null) {
        _publishError = errorMessage.isEmpty ? '发布失败，草稿已保留，请重试。' : errorMessage;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final progress = _uploadProgress;
    final ownsDraft = _ownsDraft;
    final showProgress = _submitting && ownsDraft;
    final status = !ownsDraft ? '登录状态已变化，草稿仍在当前页面。请重新打开发帖页面。' : _publishError;
    return PopScope<PlatformClubTopic>(
      canPop: !showProgress,
      child: Scaffold(
        backgroundColor: palette.canvas,
        appBar: AppBar(
          backgroundColor: palette.sheet,
          foregroundColor: palette.ink,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          centerTitle: true,
          title: const Text('发帖'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, thickness: 1, color: palette.hairline),
          ),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 14),
              child: FilledButton(
                onPressed: _canPublish ? _submit : null,
                style: FilledButton.styleFrom(
                  backgroundColor: _composerRed,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(66, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  _published != null
                      ? '完成'
                      : _publishError != null
                      ? '重试发布'
                      : '发布',
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showProgress) ...[
                LinearProgressIndicator(value: progress, color: _composerRed),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      switch (progress) {
                        null => '正在发布…',
                        >= 1 => '上传完成，正在发布…',
                        _ => '正在上传 ${(progress * 100).round()}%',
                      },
                      textAlign: TextAlign.center,
                      style: TextStyle(color: palette.inkSecondary),
                    ),
                  ),
                ),
              ],
              if (status != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: _ComposerError(status),
                ),
              Expanded(
                child: Form(
                  key: _form,
                  autovalidateMode: _checked
                      ? AutovalidateMode.onUserInteraction
                      : AutovalidateMode.disabled,
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 600),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildWritingSheet(palette),
                            const SizedBox(height: 12),
                            _buildImages(palette),
                            // Do not expose a previous account's private shelf,
                            // even if the previous draft is still on screen.
                            if (ownsDraft) ...[
                              const SizedBox(height: 12),
                              _ComposerBookPicker(
                                key: _booksSection,
                                api: widget.api,
                                account: _owner,
                                selected: _books,
                                editable: _canChangeAttachments,
                                showRequiredError:
                                    _checked &&
                                    _booksRequired &&
                                    _books.isEmpty,
                                requiredErrorKey: _booksRequiredError,
                                onChanged: (books) {
                                  if (_canChangeAttachments) {
                                    setState(() => _books = books);
                                  }
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWritingSheet(AppPalette palette) {
    final accent = palette.dark ? palette.sectionAccent : _composerRed;
    return _ComposerPanel(
      children: [
        Row(
          children: [
            Container(
              width: 3,
              height: 15,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            const _SectionLabel('书友手记'),
          ],
        ),
        const SizedBox(height: 6),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Semantics(
            label: '帖子类型',
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'discussion',
                  icon: Icon(Icons.chat_bubble_outline_rounded, size: 16),
                  label: Text('讨论'),
                ),
                ButtonSegment(
                  value: 'recommendation',
                  icon: Icon(Icons.menu_book_rounded, size: 17),
                  label: Text('荐书'),
                ),
              ],
              selected: {_type},
              showSelectedIcon: false,
              onSelectionChanged:
                  !_ownsDraft || _submitting || _published != null
                  ? null
                  : (value) => setState(() => _type = value.single),
              style: ButtonStyle(
                side: WidgetStatePropertyAll(
                  BorderSide(color: palette.hairline),
                ),
                foregroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.disabled)) {
                    return palette.inkTertiary;
                  }
                  return states.contains(WidgetState.selected)
                      ? accent
                      : palette.inkSecondary;
                }),
                backgroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? accent.withValues(alpha: palette.dark ? .16 : .08)
                      : palette.sheet,
                ),
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 14),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _textField(
          palette: palette,
          label: '标题',
          hint: '用一句话介绍这篇帖子',
          controller: _title,
          limit: _maxTitleLength,
        ),
        const SizedBox(height: 8),
        Divider(height: 1, thickness: 1, color: palette.hairline),
        const SizedBox(height: 12),
        _textField(
          palette: palette,
          label: '正文',
          hint: _booksRequired ? '这本书哪里打动了你？' : '分享一段阅读感想，或聊聊书里的故事…',
          controller: _body,
          limit: _maxBodyLength,
          multiline: true,
        ),
      ],
    );
  }

  Widget _textField({
    required AppPalette palette,
    required String label,
    required String hint,
    required TextEditingController controller,
    required int limit,
    bool multiline = false,
  }) => TextFormField(
    controller: controller,
    readOnly: !_ownsDraft || _submitting || _published != null,
    minLines: multiline ? 4 : 1,
    maxLines: multiline ? 9 : 1,
    style: TextStyle(
      color: palette.ink,
      fontSize: multiline ? 15 : 18,
      height: 1.4,
      fontWeight: multiline ? FontWeight.w400 : FontWeight.w600,
    ),
    cursorColor: palette.dark ? palette.sectionAccent : _composerRed,
    textInputAction: multiline ? TextInputAction.newline : TextInputAction.next,
    maxLength: limit,
    maxLengthEnforcement: MaxLengthEnforcement.none,
    buildCounter:
        (context, {required currentLength, required isFocused, maxLength}) =>
            Text(
              '${controller.text.trim().runes.length} / $limit',
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: 11,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      floatingLabelStyle: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: palette.inkSecondary,
      ),
      hintStyle: TextStyle(
        fontWeight: FontWeight.normal,
        color: palette.inkSecondary,
      ),
      isDense: true,
      filled: false,
      contentPadding: const EdgeInsets.only(top: 6, bottom: 4),
      border: InputBorder.none,
    ),
    validator: (value) {
      final text = value?.trim() ?? '';
      if (text.isEmpty) return '请输入$label';
      if (text.runes.length > limit) return '$label不能超过 $limit 字';
      return null;
    },
  );

  Widget _buildImages(AppPalette palette) {
    final accent = palette.dark ? palette.sectionAccent : _composerRed;
    final canAdd = _images.length < PlatformClubUploadLimits.maxImages;
    return _ComposerPanel(
      children: [
        Row(
          children: [
            Expanded(
              child: _SectionLabel(
                '图片（${_images.length}/${PlatformClubUploadLimits.maxImages}）',
              ),
            ),
            if (canAdd)
              TextButton.icon(
                onPressed: _canChangeAttachments ? _pickImages : null,
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  padding: const EdgeInsetsDirectional.only(start: 8, end: 2),
                ),
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 19),
                label: Text(_pickingImages ? '正在选择…' : '添加图片'),
              ),
          ],
        ),
        if (_images.isNotEmpty) ...[
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 8.0;
              final count = constraints.maxWidth >= 300 ? 4 : 3;
              final size = (constraints.maxWidth - gap * (count - 1)) / count;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final (index, image) in _images.indexed)
                    _imageTile(index, image, palette, size),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
        ],
        Text(
          '单张最多 $_maxImageMiB MiB，合计最多 $_maxTotalMiB MiB。图片会公开，请先移除不想公开的位置信息。',
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: 12,
            height: 1.5,
          ),
        ),
        if (_imageError case final error?) ...[
          const SizedBox(height: 8),
          _ComposerError(error),
        ],
      ],
    );
  }

  Widget _imageTile(
    int index,
    _DraftImage image,
    AppPalette palette,
    double size,
  ) => SizedBox.square(
    dimension: size,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Material(
          color: palette.fill,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(8),
          child: Tooltip(
            message: '预览图片 ${index + 1}',
            child: InkWell(
              onTap: !_ownsDraft || _busy
                  ? null
                  : () => _previewImage(image.file),
              child: _LocalClubImage(
                file: image.file,
                fit: BoxFit.cover,
                decodeSize: 288,
              ),
            ),
          ),
        ),
        if (_canChangeAttachments)
          PositionedDirectional(
            end: 2,
            top: 2,
            child: IconButton.filled(
              tooltip: '移除图片 ${index + 1}',
              style: IconButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
                minimumSize: const Size.square(32),
                padding: const EdgeInsets.all(4),
              ),
              onPressed: () => setState(() {
                _images.removeAt(index);
                _imageError = null;
              }),
              icon: const Icon(Icons.close, size: 18),
            ),
          ),
      ],
    ),
  );
}

class _ComposerPanel extends StatelessWidget {
  const _ComposerPanel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.sheet,
        border: Border.all(color: palette.hairline),
        borderRadius: BorderRadius.circular(AppDimens.cardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: AppPalette.of(context).ink,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _ComposerError extends StatelessWidget {
  const _ComposerError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            message,
            style: TextStyle(color: colors.onErrorContainer),
          ),
        ),
      ),
    );
  }
}

class _LocalClubImage extends StatelessWidget {
  const _LocalClubImage({
    required this.file,
    required this.fit,
    required this.decodeSize,
  });

  final XFile file;
  final BoxFit fit;
  final int decodeSize;

  @override
  Widget build(BuildContext context) => Image(
    image: ResizeImage(
      FileImage(File(file.path)),
      policy: ResizeImagePolicy.fit,
      width: decodeSize,
      height: decodeSize,
    ),
    fit: fit,
    errorBuilder: (_, _, _) => const Center(
      child: Icon(Icons.broken_image_outlined, color: Colors.grey),
    ),
  );
}
