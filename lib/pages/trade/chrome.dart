part of '../trade_page.dart';

class _ActionDock extends StatelessWidget {
  const _ActionDock({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: TwineTokens.dock(scheme),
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
    );
  }
}

class _RoleMark extends StatelessWidget {
  const _RoleMark({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(TwineTokens.radiusPill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TwineTokens.sm,
          vertical: TwineTokens.xxs,
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSecondaryContainer,
            fontWeight: FontWeight.w600,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}

class _CopyLine extends StatelessWidget {
  const _CopyLine({
    required this.label,
    required this.value,
    required this.onCopy,
  });

  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: TwineTokens.muted(theme))),
            IconButton(
              tooltip: 'Copy $label',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(
                width: TwineTokens.control,
                height: TwineTokens.control,
              ),
              onPressed: onCopy,
              icon: const Icon(Icons.copy, size: TwineTokens.iconSm),
            ),
          ],
        ),
        SelectableText(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.3),
        ),
      ],
    );
  }
}

class _SystemLine extends StatelessWidget {
  const _SystemLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: TwineTokens.xs),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.35,
        ),
      ),
    );
  }
}

class _ThreadEmpty extends StatelessWidget {
  const _ThreadEmpty({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      height: 1.35,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight < 20) return const SizedBox.shrink();
        final text = Text(message, textAlign: TextAlign.center, style: style);
        if (constraints.maxHeight < 88) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: TwineTokens.md),
              child: text,
            ),
          );
        }
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: TwineTokens.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 28, color: theme.colorScheme.outline),
                const SizedBox(height: TwineTokens.xs),
                text,
              ],
            ),
          ),
        );
      },
    );
  }
}

List<String> _timing(TwineTrade trade, TradeSide? side, DateTime now) {
  final lines = <String>[];
  if (trade.phase == TradePhase.waitingInvoice) {
    final due = trade.invoiceBy;
    if (due != null) {
      final left = remainingLabel(due, now);
      lines.add(
        side == TradeSide.buyer
            ? 'Send the payout invoice. $left'
            : 'Waiting for the payout invoice. $left',
      );
    } else {
      lines.add('The payout invoice is due within an hour.');
    }
  } else if (trade.phase == TradePhase.awaitingRoute) {
    lines.add(
      'The CKB is locked. The payout invoice has no route yet, so fiat stays closed.',
    );
  } else if (trade.phase == TradePhase.waitingHold) {
    if (side == TradeSide.seller) {
      if (trade.lockBy != null) {
        lines.add(remainingLabel(trade.lockBy!, now));
      } else {
        lines.add('Pay the hold invoice within an hour.');
      }
    }
  } else if (!trade.phase.terminal && trade.phase != TradePhase.refunding) {
    if (side == TradeSide.buyer && trade.phase == TradePhase.waitingFiat) {
      if (trade.payBy != null) {
        lines.add('Pay ${remainingLabel(trade.payBy!, now)}.');
      } else {
        lines.add(
          'Pay while the seller still has 2 hours to release and the solver still has 4 hours to decide.',
        );
      }
    }
    if ((trade.phase == TradePhase.fiatSent ||
            disputeIsOpen(trade.disputeStatus)) &&
        _windowClosed(trade, now)) {
      lines.add('The solver window has ended. The CKB returns to the seller.');
    } else if (trade.phase == TradePhase.fiatSent &&
        _releaseMissed(trade, now)) {
      lines.add(
        disputeIsOpen(trade.disputeStatus)
            ? 'A dispute is open.'
            : side == TradeSide.buyer
            ? 'The seller missed the release window. A dispute opens on its own.'
            : 'The release window has passed. A dispute opens on its own.',
      );
    } else if (trade.releaseBy != null &&
        (trade.phase == TradePhase.fiatSent ||
            disputeIsOpen(trade.disputeStatus))) {
      lines.add('Release window: ${remainingLabel(trade.releaseBy!, now)}.');
    } else if (trade.phase == TradePhase.waitingFiat) {
      lines.add('After payment, the seller has 2 hours to release.');
    }
    if (trade.holdEndsAt != null) {
      lines.add(
        'The hold returns the CKB to the seller ${remainingLabel(trade.holdEndsAt!, now)}.',
      );
    } else {
      lines.add('The hold returns the CKB to the seller when it ends.');
    }
  }
  return lines;
}

class _DeadlineTicker extends StatefulWidget {
  const _DeadlineTicker({
    required this.trade,
    required this.side,
    required this.style,
  });

  final TwineTrade trade;
  final TradeSide? side;
  final TextStyle? style;

  @override
  State<_DeadlineTicker> createState() => _DeadlineTickerState();
}

class _DeadlineTickerState extends State<_DeadlineTicker> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant _DeadlineTicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTimer();
  }

  void _syncTimer() {
    if (widget.trade.phase.terminal) {
      _tick?.cancel();
      _tick = null;
      return;
    }
    _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final timing = _timing(widget.trade, widget.side, DateTime.now().toUtc());
    if (timing.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: TwineTokens.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.schedule,
            size: TwineTokens.iconSm,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: TwineTokens.xs),
          Expanded(child: Text(timing.first, style: widget.style)),
        ],
      ),
    );
  }
}
