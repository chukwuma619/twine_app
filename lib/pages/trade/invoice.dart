part of '../trade_page.dart';

Future<bool> _confirm(BuildContext context, String title, String body) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      );
    },
  );
  return confirmed == true;
}

class _ReadPanel extends StatelessWidget {
  const _ReadPanel({required this.maxHeight, required this.child});

  final double maxHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            TwineTokens.md,
            TwineTokens.sm,
            TwineTokens.md,
            TwineTokens.sm,
          ),
          child: DefaultTextStyle.merge(
            style: TwineTokens.body(theme),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({
    required this.invoice,
    required this.onCopy,
    required this.onShowQr,
  });

  final String invoice;
  final VoidCallback onCopy;
  final VoidCallback onShowQr;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(TwineTokens.radiusSm),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          TwineTokens.sm,
          TwineTokens.sm,
          TwineTokens.sm,
          TwineTokens.xs,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.qr_code_2,
                  size: TwineTokens.iconMd,
                  color: scheme.onSurface,
                ),
                const SizedBox(width: TwineTokens.xs),
                Expanded(
                  child: Text(
                    'Fiber invoice',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: TwineTokens.xs),
            const Text(
              'A buyer took this. Pay this invoice in your Fiber wallet. You cannot cancel after it locks.',
            ),
            const SizedBox(height: TwineTokens.sm),
            _ValueRow(
              value: _invoicePreview(invoice),
              mono: true,
              onCopy: onCopy,
              copyTooltip: 'Copy invoice',
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onShowQr,
                icon: const Icon(Icons.qr_code_2, size: TwineTokens.iconSm),
                label: const Text('Show QR'),
              ),
            ),
            Text(
              'Waiting for the operator node to report the lock.',
              style: TwineTokens.muted(theme),
            ),
            const SizedBox(height: TwineTokens.xs),
          ],
        ),
      ),
    );
  }
}

class _InvoiceQr extends StatelessWidget {
  const _InvoiceQr({required this.invoice, required this.size});

  final String invoice;
  final double size;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(TwineTokens.radiusSm),
      ),
      child: Padding(
        padding: const EdgeInsets.all(TwineTokens.sm),
        child: QrImageView(
          data: invoice,
          size: size,
          backgroundColor: Colors.white,
        ),
      ),
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.value,
    required this.onCopy,
    this.mono = false,
    this.copyTooltip = 'Copy',
  });

  final String value;
  final VoidCallback onCopy;
  final bool mono;
  final String copyTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final valueStyle = theme.textTheme.bodyLarge?.copyWith(
      fontFamily: mono ? 'monospace' : null,
      fontWeight: FontWeight.w500,
      height: 1.35,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: TwineTokens.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: SelectableText(value, style: valueStyle)),
          IconButton(
            tooltip: copyTooltip,
            visualDensity: VisualDensity.compact,
            onPressed: onCopy,
            icon: Icon(
              Icons.copy,
              size: TwineTokens.iconSm,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _PayField {
  const _PayField({required this.value});

  final String value;
}

List<_PayField> _payFields(TradeNote details) {
  final written = details.detailsText;
  if (written.isEmpty) return const [];
  return [
    for (final line in written.split('\n'))
      if (line.trim().isNotEmpty) _PayField(value: line.trim()),
  ];
}

String _invoicePreview(String invoice) {
  final value = invoice.trim();
  if (value.length <= 36) return value;
  return '${value.substring(0, 14)}…${value.substring(value.length - 10)}';
}

/// Lets a long invoice wrap inside a chat bubble.
String _softBreak(String value) {
  final buffer = StringBuffer();
  var run = 0;
  for (final unit in value.runes) {
    final char = String.fromCharCode(unit);
    buffer.write(char);
    if (char == ' ' || char == '\n' || char == '\t') {
      run = 0;
      continue;
    }
    run += 1;
    if (run >= 18) {
      buffer.write('\u200b');
      run = 0;
    }
  }
  return buffer.toString();
}
