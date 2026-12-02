part of '../trade_page.dart';

class _PhaseSteps extends StatelessWidget {
  const _PhaseSteps({required this.phase});

  final TradePhase phase;

  static const _steps = <String>[
    'Payout invoice',
    'Lock CKB',
    'Fiat payment',
    'Release CKB',
  ];

  int get _activeIndex {
    switch (phase) {
      case TradePhase.waitingInvoice:
        return 0;
      case TradePhase.waitingHold:
        return 1;
      case TradePhase.awaitingRoute:
      case TradePhase.waitingFiat:
        return 2;
      case TradePhase.fiatSent:
      case TradePhase.releasing:
      case TradePhase.awaitingInvoice:
        return 3;
      case TradePhase.settled:
        return 4;
      case TradePhase.refunding:
      case TradePhase.canceled:
      case TradePhase.expired:
        return -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final active = _activeIndex;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: TwineTokens.xxs),
            child: Row(
              children: [
                Icon(
                  active > i
                      ? Icons.check_circle
                      : (active == i
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked),
                  size: TwineTokens.iconSm,
                  color: active >= i ? scheme.primary : scheme.outline,
                ),
                const SizedBox(width: TwineTokens.xs),
                Text(
                  _steps[i],
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: active == i ? FontWeight.w600 : FontWeight.w400,
                    color: active >= i
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Parties extends StatelessWidget {
  const _Parties({
    required this.me,
    required this.encode,
    required this.onCopy,
    this.seller,
    this.buyer,
  });

  final String me;
  final String? seller;
  final String? buyer;
  final String Function(String hex) encode;
  final void Function(String value) onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = <Widget>[];
    void add(String label, String hex) {
      final mine = hex.toLowerCase() == me.toLowerCase();
      final npub = encode(hex);
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: TwineTokens.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mine ? 'You · $label' : 'Them · $label',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: TwineTokens.xxs),
                    SelectableText(
                      npub,
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Copy',
                visualDensity: VisualDensity.compact,
                onPressed: () => onCopy(npub),
                icon: const Icon(Icons.copy, size: 20),
              ),
            ],
          ),
        ),
      );
    }

    if (seller != null) add('Seller', seller!);
    if (buyer != null) add('Buyer', buyer!);
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }
}

class _DetailsCard extends StatelessWidget {
  const _DetailsCard({
    required this.details,
    required this.title,
    required this.onCopy,
    this.kicker,
    this.when,
  });

  final TradeNote details;
  final String title;
  final void Function(String value) onCopy;
  final String? kicker;
  final String? when;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fields = _payFields(details);
    final text = details.detailsText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (kicker != null) ...[
          Text(
            kicker!,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: TwineTokens.xxs),
        ],
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(TwineTokens.radiusSm),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              TwineTokens.sm,
              TwineTokens.sm,
              TwineTokens.xxs,
              TwineTokens.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy payment details',
                      visualDensity: VisualDensity.compact,
                      onPressed: text.isEmpty ? null : () => onCopy(text),
                      icon: const Icon(Icons.copy, size: TwineTokens.iconSm),
                    ),
                  ],
                ),
                if (fields.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: TwineTokens.xs),
                    child: Text('No details.', style: TwineTokens.muted(theme)),
                  )
                else
                  for (var i = 0; i < fields.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        color: theme.colorScheme.outlineVariant,
                      ),
                    _ValueRow(
                      value: fields[i].value,
                      onCopy: () => onCopy(fields[i].value),
                    ),
                  ],
                if (when != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        right: TwineTokens.xs,
                        bottom: TwineTokens.xxs,
                      ),
                      child: Text(
                        when!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
