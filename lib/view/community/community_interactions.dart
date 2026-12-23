import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_club.dart';
import 'package:book/platform/platform_request_id.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/login_page.dart';
import 'package:flutter/material.dart';

Future<PlatformAccount?> ensureClubAccount(BuildContext context) async {
  final account = PlatformSession.account;
  if (account != null) return account;
  final signedIn = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => const Login(returnToCaller: true)),
  );
  return context.mounted && signedIn == true ? PlatformSession.account : null;
}

Future<PlatformClubReply?> composeClubResponse(
  BuildContext context, {
  required PlatformApi api,
  required int topicId,
  required bool repost,
}) async {
  final account = await ensureClubAccount(context);
  if (account == null || !context.mounted) return null;
  return showModalBottomSheet<PlatformClubReply>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => _ResponseComposer(
      api: api,
      topicId: topicId,
      account: account,
      repost: repost,
    ),
  );
}

class _ResponseComposer extends StatefulWidget {
  const _ResponseComposer({
    required this.api,
    required this.topicId,
    required this.account,
    required this.repost,
  });

  final PlatformApi api;
  final int topicId;
  final PlatformAccount account;
  final bool repost;

  @override
  State<_ResponseComposer> createState() => _ResponseComposerState();
}

class _ResponseComposerState extends State<_ResponseComposer> {
  final _text = TextEditingController();
  final _sessionRevision = PlatformSession.revision;
  String? _lastSubmittedBody;
  String? _requestKey;
  String? _error;
  bool _sending = false;

  String get _action => widget.repost ? '转发' : '回复';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    if (PlatformSession.account != widget.account ||
        PlatformSession.revision != _sessionRevision) {
      setState(() => _error = '账号已变更，请重新打开$_action');
      return;
    }
    final body = _text.text.trim();
    if (body.isEmpty) {
      setState(() => _error = '请输入$_action内容');
      return;
    }
    if (body != _lastSubmittedBody) {
      _lastSubmittedBody = body;
      _requestKey = newPlatformRequestId();
    }
    final send = widget.repost
        ? widget.api.repostClubTopic
        : widget.api.replyToClubTopic;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final reply = await send(
        widget.account,
        topicId: widget.topicId,
        body: body,
        requestKey: _requestKey!,
      );
      if (!mounted) return;
      if (PlatformSession.account != widget.account ||
          PlatformSession.revision != _sessionRevision) {
        setState(() => _error = '账号已变更，请刷新查看提交结果');
        return;
      }
      Navigator.of(context).pop(reply);
    } on PlatformApiException catch (error) {
      if (mounted) {
        setState(
          () => _error = error.unauthorized ? '登录已失效，请重新登录' : error.message,
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_sending,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(child: Text(widget.repost ? '转发帖子' : '回复帖子')),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: _sending
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              TextField(
                controller: _text,
                autofocus: true,
                enabled: !_sending,
                minLines: 3,
                maxLines: 5,
                maxLength: 1000,
                decoration: InputDecoration(
                  hintText: '写下你的想法',
                  errorText: _error,
                  errorMaxLines: 3,
                  border: const OutlineInputBorder(),
                ),
              ),
              FilledButton(
                onPressed: _sending ? null : _send,
                child: Text(_sending ? '正在发布…' : '发布$_action'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
