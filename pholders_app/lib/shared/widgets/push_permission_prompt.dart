import 'package:flutter/material.dart';

import '../../core/di/service_locator.dart';
import '../../core/notifications/web_push_service.dart';
import 'app_feedback.dart';

/// Offers browser notifications once, just after a doctor or pharmacy signs
/// in, when the browser has not been asked yet.
///
/// The browser's own question only appears in answer to a click, so this
/// asks first in the app, and its Allow button is that click. "Not now"
/// waits [WebPushService.promptSnooze] before asking again. Once the browser
/// has an answer, allowed or blocked, it is not offered again: switching
/// them on or off after that is in Notification Settings.
class PushPermissionPrompt extends StatefulWidget {
  const PushPermissionPrompt({super.key, required this.child, this.push});

  final Widget child;

  /// Injected by tests; the app uses the registered one.
  final WebPushService? push;

  @override
  State<PushPermissionPrompt> createState() => _PushPermissionPromptState();
}

class _PushPermissionPromptState extends State<PushPermissionPrompt> {
  @override
  void initState() {
    super.initState();
    final push = widget.push ??
        (sl.isRegistered<WebPushService>() ? sl<WebPushService>() : null);
    if (push == null || !push.takeSignedIn()) return;
    // After the first frame, so the page is there behind the question.
    WidgetsBinding.instance.addPostFrameCallback((_) => _offer(push));
  }

  Future<void> _offer(WebPushService push) async {
    if (!await push.shouldAsk() || !mounted) return;
    final status = await showDialog<WebPushStatus>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PromptDialog(push: push),
    );
    if (!mounted) return;
    switch (status) {
      case WebPushStatus.on:
        AppFeedback.success(context, 'Browser notifications are on');
      case WebPushStatus.blocked:
        AppFeedback.error(
            context,
            'Notifications are blocked for this site. You can allow them in '
            "the browser's site settings (the icon left of the address), "
            'then switch them on in Notification Settings.',
            title: 'Notifications blocked');
      default:
        // "Not now", or the browser's question closed without an answer
        // (which it can ask again later): wait before offering again.
        push.snoozePrompt();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({required this.push});

  final WebPushService push;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  static const _teal = Color(0xFF309CA3);
  static const _aqua = Color(0xFF6DD0D8);
  static const _textDark = Color(0xFF1F2937);
  static const _textMuted = Color(0xFF6B7280);

  bool _busy = false;

  String get _what => widget.push.role == 'pharmacy'
      ? 'new orders, claim requests and compliance alerts'
      : 'prescription claims, appointments and other updates';

  Future<void> _allow() async {
    setState(() => _busy = true);
    final status = await widget.push.enable();
    if (mounted) Navigator.of(context).pop(status);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: const ValueKey('push-prompt'),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Container(
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: _aqua, width: 11)),
          ),
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: Color(0x33309CA3),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.notifications_active_outlined,
                    color: _teal, size: 22),
              ),
              const SizedBox(height: 14),
              const Text(
                'Turn on browser notifications?',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: _textDark,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Hear about $_what the moment they arrive, even when PHolders '
                'is in another tab. Your browser will ask you to confirm.',
                style: const TextStyle(
                    fontSize: 13, color: _textMuted, height: 1.4),
              ),
              const SizedBox(height: 20),
              // Stacks the buttons when they do not fit side by side.
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                overflowSpacing: 8,
                overflowAlignment: OverflowBarAlignment.end,
                children: [
                  TextButton(
                    key: const ValueKey('push-prompt-later'),
                    onPressed:
                        _busy ? null : () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(foregroundColor: _textMuted),
                    child: const Text('Not now'),
                  ),
                  FilledButton(
                    key: const ValueKey('push-prompt-allow'),
                    onPressed: _busy ? null : _allow,
                    style: FilledButton.styleFrom(
                      backgroundColor: _teal,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(_busy ? 'Waiting for your browser…' : 'Allow'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
