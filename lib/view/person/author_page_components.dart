import 'package:book/common/app_colors.dart';
import 'package:book/platform/platform_session.dart';
import 'package:flutter/material.dart';

/// Consistent editorial surface for the author workspace.
class AuthorPanel extends StatelessWidget {
  const AuthorPanel({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Card(
      color: p.sheet,
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimens.cardRadius),
        side: BorderSide(color: p.cardBorder),
      ),
      child: Padding(
        padding: padding ?? const EdgeInsets.all(16),
        child: child,
      ),
    );
  }
}

class AuthorNotice extends StatelessWidget {
  const AuthorNotice({
    super.key,
    required this.icon,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return AuthorPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(icon, size: 32, color: p.inkTertiary),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

class AuthorStatus extends StatelessWidget {
  const AuthorStatus(this.label, {super.key, this.highlight = false});

  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: highlight ? p.accentSoft : p.fill,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: highlight ? p.accent : p.inkSecondary,
        ),
      ),
    );
  }
}

void authorMessage(BuildContext context, String message) =>
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));

/// Child routes are deliberately pinned to the account that opened them.
/// Never rebind an existing writing/management form to a new account.
abstract class AuthorOwnedState<T extends StatefulWidget> extends State<T> {
  PlatformAccount get owner;
  bool get isCurrent => mounted && owner == PlatformSession.account;

  bool checkOwner() {
    if (isCurrent) return true;
    if (mounted) setState(() {});
    return false;
  }

  Widget accountChanged() => const Padding(
    padding: EdgeInsets.all(16),
    child: AuthorNotice(
      icon: Icons.lock_outline,
      message: '登录账号已变更，请返回作者中心重新打开。',
    ),
  );
}

Future<bool> confirmAuthorAction(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
