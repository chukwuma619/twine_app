import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:twine_app/market/channel.dart';
import 'package:twine_app/nostr/account.dart';
import 'package:twine_app/nostr/daemon.dart';
import 'package:twine_app/nostr/fiber_node.dart';
import 'package:twine_app/ui/twine_logo.dart';

class SignedInPage extends StatelessWidget {
  const SignedInPage({
    super.key,
    required this.account,
    required this.daemon,
    required this.onLogOut,
    required this.onChangeDaemon,
    this.onClose,
    this.inShell = false,
    this.connecting = false,
    this.connectedRelays = const [],
    this.fiberNode,
    this.fiberAddresses = const [],
    this.coordinator,
    this.hubCapacity,
    this.relayError,
    this.error,
  });

  final TwineAccount account;
  final TwineDaemon daemon;
  final VoidCallback onLogOut;
  final VoidCallback onChangeDaemon;
  final VoidCallback? onClose;
  final bool inShell;
  final bool connecting;
  final List<String> connectedRelays;
  final String? fiberNode;
  final List<String> fiberAddresses;
  final int? coordinator;
  final HubCapacity? hubCapacity;
  final String? relayError;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Signed in', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              'This phone stores your Nostr secret. CKB stays in your Fiber wallet.',
            ),
            const SizedBox(height: 8),
            SelectableText(account.npub),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _copy(context, account.npub),
                child: const Text('Copy'),
              ),
            ),
            const SizedBox(height: 24),
            Text('Daemon', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            SelectableText(daemon.npub),
            const SizedBox(height: 16),
            Text('Relays', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final relay in daemon.relays) Text(relay),
            if (!connecting &&
                relayError == null &&
                connectedRelays.isNotEmpty &&
                connectedRelays.length != daemon.relays.length) ...[
              const SizedBox(height: 8),
              Text('Connected', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final relay in connectedRelays) Text(relay),
            ],
            if (connecting) ...[
              const SizedBox(height: 8),
              const Text('Connecting to relays…'),
            ],
            if (relayError != null) ...[
              const SizedBox(height: 8),
              Text(
                relayError!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            if (fiberNode != null) ...[
              const SizedBox(height: 24),
              Text('Desk Fiber node', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(deskNodeSummary()),
              if (coordinatorFeeNotice(coordinator) != null) ...[
                const SizedBox(height: 8),
                Text(coordinatorFeeNotice(coordinator)!),
              ],
              if (hubCapacitySummary(hubCapacity) != null) ...[
                const SizedBox(height: 8),
                Text(hubCapacitySummary(hubCapacity)!),
              ],
              const SizedBox(height: 8),
              SelectableText(fiberNode!),
              if (fiberAddresses.isEmpty) ...[
                const SizedBox(height: 8),
                const Text(
                  'This daemon has not announced a public multiaddr yet.',
                ),
              ] else
                for (final address in fiberAddresses) ...[
                  const SizedBox(height: 8),
                  Text('Multiaddr', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 4),
                  SelectableText(address),
                ],
            ],
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: onChangeDaemon,
              child: const Text('Change daemon'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => _showSecret(context),
              child: const Text('Show secret'),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => _confirmLogOut(context),
              child: const Text('Log out'),
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    if (inShell) return body;
    return Scaffold(
      appBar: AppBar(
        title: const TwineTitle('Twine'),
        leading: onClose == null ? null : BackButton(onPressed: onClose),
      ),
      body: body,
    );
  }

  void _showSecret(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Secret key'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Anyone with this key controls the account.'),
              const SizedBox(height: 12),
              SelectableText(account.nsec),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => _copy(context, account.nsec),
              child: const Text('Copy'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _confirmLogOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Log out?'),
          content: const Text(
            'This removes the key from this phone. Open posts and trades keep running. Sign back in with the same nsec to ask this daemon for those trades. The chat thread still depends on the relays.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Log out'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) onLogOut();
  }

  Future<void> _copy(BuildContext context, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Copied')));
  }
}
