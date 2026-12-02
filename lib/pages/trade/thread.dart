part of '../trade_page.dart';

bool _sameSpeaker(TradeNote previous, TradeNote line) {
  if (previous.kind == TradeNoteKind.status ||
      line.kind == TradeNoteKind.status) {
    return false;
  }
  return previous.author?.toLowerCase() == line.author?.toLowerCase();
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.line,
    required this.mine,
    required this.showName,
    required this.onOpenReceipt,
    required this.onCopy,
    required this.cachedReceipt,
    required this.loadReceipt,
  });

  final TradeNote line;
  final bool mine;
  final bool showName;
  final void Function(Uint8List bytes) onOpenReceipt;
  final void Function(String value) onCopy;
  final Uint8List? Function(String sha256) cachedReceipt;
  final Future<Uint8List?> Function(ReceiptFile file) loadReceipt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    switch (line.kind) {
      case TradeNoteKind.status:
        return _event(theme, line.text ?? '');
      case TradeNoteKind.paymentDetails:
        return _DetailsCard(
          details: line,
          title: 'Payment details',
          kicker: showName ? (mine ? 'You' : 'Them') : null,
          when: _when(line.at),
          onCopy: onCopy,
        );
      case TradeNoteKind.paymentProof:
        return _proof(context, theme);
      case TradeNoteKind.text:
        return _text(context, theme, body: line.text ?? '');
    }
  }

  Widget _event(ThemeData theme, String text) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: TwineTokens.xxs),
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(TwineTokens.radiusPill),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: TwineTokens.sm,
              vertical: TwineTokens.xxs,
            ),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.3,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _proof(BuildContext context, ThemeData theme) {
    final colors = _BubbleInk.of(theme, mine);
    final bubble = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ReceiptView(
          key: ValueKey(line.id),
          note: line,
          onOpen: onOpenReceipt,
          cachedReceipt: cachedReceipt,
          loadReceipt: loadReceipt,
        ),
        const SizedBox(height: TwineTokens.xxs),
        Text(_when(line.at), style: _BubbleInk.time(theme, colors.meta)),
      ],
    );
    return _align(context, theme, bubble, colors);
  }

  Widget _text(
    BuildContext context,
    ThemeData theme, {
    required String body,
    String? label,
  }) {
    final colors = _BubbleInk.of(theme, mine);
    final bubble = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: body.isEmpty ? null : () => onCopy(body),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) ...[
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.meta,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: TwineTokens.xxs),
          ],
          SelectableText(
            _softBreak(body),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.foreground,
              height: 1.4,
            ),
          ),
          const SizedBox(height: TwineTokens.xxs),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              _when(line.at),
              style: _BubbleInk.time(theme, colors.meta),
            ),
          ),
        ],
      ),
    );
    return _align(context, theme, bubble, colors);
  }

  Widget _align(
    BuildContext context,
    ThemeData theme,
    Widget child,
    _BubbleInk colors,
  ) {
    final tail = TwineTokens.radiusBubbleTail;
    final round = TwineTokens.radiusMd;
    final corner = showName ? tail : round;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth * 0.78
            : MediaQuery.sizeOf(context).width * 0.78;
        return Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(
              crossAxisAlignment: mine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                if (showName)
                  Padding(
                    padding: const EdgeInsets.only(bottom: TwineTokens.xxs),
                    child: Text(
                      mine ? 'You' : 'Them',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.fill,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(mine ? round : corner),
                      topRight: Radius.circular(mine ? corner : round),
                      bottomLeft: Radius.circular(round),
                      bottomRight: Radius.circular(round),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      TwineTokens.sm,
                      TwineTokens.xs,
                      TwineTokens.sm,
                      TwineTokens.xs,
                    ),
                    child: child,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BubbleInk {
  const _BubbleInk({
    required this.fill,
    required this.foreground,
    required this.meta,
  });

  final Color fill;
  final Color foreground;
  final Color meta;

  static _BubbleInk of(ThemeData theme, bool mine) {
    final scheme = theme.colorScheme;
    if (mine) {
      return _BubbleInk(
        fill: scheme.primaryContainer,
        foreground: scheme.onPrimaryContainer,
        meta: scheme.onPrimaryContainer.withValues(alpha: 0.72),
      );
    }
    return _BubbleInk(
      fill: scheme.surfaceContainerHigh,
      foreground: scheme.onSurface,
      meta: scheme.onSurfaceVariant,
    );
  }

  static TextStyle? time(ThemeData theme, Color color) {
    return theme.textTheme.labelSmall?.copyWith(color: color, height: 1.2);
  }
}

const _shortMonths = <String>[
  '',
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _when(DateTime at) {
  final local = at.toLocal();
  final now = DateTime.now().toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  final sameDay =
      local.year == now.year &&
      local.month == now.month &&
      local.day == now.day;
  if (sameDay) return '$hour:$minute';
  final month = _shortMonths[local.month];
  return '${local.day} $month, $hour:$minute';
}

class _PhotoSheet extends StatefulWidget {
  const _PhotoSheet();

  @override
  State<_PhotoSheet> createState() => _PhotoSheetState();
}

class _PhotoSheetState extends State<_PhotoSheet> {
  ReceiptDraft? _picture;
  String? _error;
  bool _compressing = false;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final theme = Theme.of(context);
    final picture = _picture;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 4, 24, 16 + bottom),
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(
            'Send a photo',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          const SizedBox(height: TwineTokens.xs),
          Text(
            'Optional. Twine shrinks it, encrypts it, and puts a link in this chat. It does not mark the payment as sent.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
          const SizedBox(height: TwineTokens.md),
          if (picture != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(TwineTokens.radiusSm),
              child: Image.memory(
                picture.bytes,
                height: 180,
                width: MediaQuery.sizeOf(context).width - 48,
                fit: BoxFit.contain,
              ),
            ),
          if (_compressing) ...[
            const SizedBox(height: TwineTokens.sm),
            const Text('Shrinking the photo…'),
          ],
          const SizedBox(height: TwineTokens.sm),
          Wrap(
            spacing: TwineTokens.xs,
            runSpacing: TwineTokens.xs,
            children: [
              OutlinedButton.icon(
                onPressed: _compressing
                    ? null
                    : () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Photo library'),
              ),
              OutlinedButton.icon(
                onPressed: _compressing
                    ? null
                    : () => _pick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Camera'),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: TwineTokens.xs),
            Text(
              _error!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: TwineTokens.md),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(TwineTokens.control),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(TwineTokens.radiusSm),
              ),
            ),
            onPressed: _compressing || picture == null ? null : _submit,
            child: const Text('Send'),
          ),
        ],
      ),
    );
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _compressing = true;
        _picture = null;
        _error = null;
      });
      final compressed = await compute(compressReceipt, bytes);
      if (!mounted) return;
      if (compressed == null) {
        setState(() {
          _compressing = false;
          _error = 'That picture could not be sent. Try another one.';
        });
        return;
      }
      setState(() {
        _compressing = false;
        _picture = compressed;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _compressing = false;
        _error = 'Could not open the camera or library.';
      });
    }
  }

  void _submit() {
    final picture = _picture;
    if (picture == null) {
      setState(() => _error = 'Choose a photo.');
      return;
    }
    Navigator.pop(context, picture);
  }
}

TradeNote? _peerPhoto(List<TradeNote> thread, String me) {
  final mine = me.toLowerCase();
  for (final item in thread.reversed) {
    if (item.kind != TradeNoteKind.paymentProof) continue;
    final author = item.author?.toLowerCase();
    if (author == mine) continue;
    return item;
  }
  return null;
}

bool _showPayment(TwineTrade trade) {
  return trade.fiatAmount != null &&
      trade.phase != TradePhase.waitingHold &&
      trade.phase != TradePhase.waitingInvoice &&
      trade.phase != TradePhase.awaitingRoute;
}

String _paymentLine(TradeSide? side, TwineTrade trade) {
  final amount = '${trade.fiatAmount ?? ''} ${trade.fiatCurrency ?? ''}'.trim();
  switch (side) {
    case TradeSide.buyer:
      return 'Pay $amount.';
    case TradeSide.seller:
      return 'The buyer pays you $amount.';
    case null:
      return 'This trade is for $amount.';
  }
}

bool _releaseMissed(TwineTrade trade, [DateTime? now]) {
  final due = trade.releaseBy;
  if (due == null || trade.phase != TradePhase.fiatSent) return false;
  return !(now ?? DateTime.now().toUtc()).isBefore(due);
}

String? _fiatSentLine(TwineTrade trade, TradeSide? side) {
  if (trade.phase != TradePhase.fiatSent) return null;
  if (side != TradeSide.seller && side != TradeSide.buyer) return null;
  if (_windowClosed(trade)) {
    return 'The solver window has ended. The CKB returns to the seller.';
  }
  if (_releaseMissed(trade)) {
    if (disputeIsOpen(trade.disputeStatus)) {
      return 'A dispute is open. The solver can read this trade\'s chat once it is sealed.';
    }
    if (side == TradeSide.seller) {
      return 'The release window has passed. A dispute opens on its own.';
    }
    return 'The seller has not released. A dispute opens on its own so the solver can read this trade\'s chat.';
  }
  if (side == TradeSide.seller) {
    return 'The buyer says they paid. Release the CKB after the money is in your account.';
  }
  return 'Waiting for the seller to release the CKB.';
}

bool _windowClosed(TwineTrade trade, [DateTime? now]) {
  return solverWindowClosed(
    releaseBy: trade.releaseBy,
    solverWindowSecs: trade.solverWindowSecs,
    record: trade.record,
    now: now,
  );
}

String _solverWindowLabel(int? secs) {
  final hours = ((secs ?? 4 * 60 * 60) / 3600).round();
  if (hours == 1) return '1 hour';
  return '$hours hours';
}

String _disputeConfirmBody({required TradeSide? side, required String hours}) {
  final seal =
      'A solver takes the dispute, then this app seals the chat to that solver. The daemon cannot read it.';
  final timing =
      'The solver decides within $hours. If that decision lands after the hold can no longer be paid, the CKB returns to the seller. If the fiat arrived, the seller still owes it.';
  switch (side) {
    case TradeSide.seller:
      return '$seal Without that record the solver cannot pay the buyer. $timing A finding that the buyer did not pay counts against them.';
    case TradeSide.buyer:
    case null:
      return '$seal Without that record the solver cannot pay you. $timing A finding that you did not pay counts against you.';
  }
}

String _disputeLine(TwineTrade trade) {
  final solver = trade.solver?.trim();
  if (solver == null || solver.isEmpty) {
    return 'A dispute is open. Waiting for a solver. This trade\'s chat is sealed once they take it.';
  }
  return 'A solver is on this dispute. This trade\'s chat is sealed to them. The thread below stays between you and the solver.';
}

String? _closedDisputeLine(TwineTrade trade) {
  switch (trade.resolution ?? trade.disputeStatus) {
    case 'seller-release':
    case 'released':
      return 'The seller released during the dispute.';
    case 'solver-award':
    case 'awarded':
      return 'The solver awarded the buyer.';
    case 'buyer-unpaid':
      return 'The solver found the buyer had not paid.';
    case 'fiat-owed':
      return 'The window ended. The seller still owes the fiat.';
    default:
      return null;
  }
}

class _SolverThread extends StatefulWidget {
  const _SolverThread({
    required this.notes,
    required this.busy,
    required this.onSend,
  });

  final List<TradeNote> notes;
  final bool busy;
  final Future<void> Function(String text) onSend;

  @override
  State<_SolverThread> createState() => _SolverThreadState();
}

class _SolverThreadState extends State<_SolverThread> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final note in widget.notes)
          if ((note.text ?? '').trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(note.text!.trim()),
            ),
        const SizedBox(height: 8),
        TextField(
          controller: _text,
          enabled: !widget.busy,
          decoration: const InputDecoration(hintText: 'Message the solver'),
          onSubmitted: widget.busy ? null : _submit,
        ),
      ],
    );
  }

  void _submit(String value) {
    final text = value.trim();
    if (text.isEmpty) return;
    _text.clear();
    widget.onSend(text);
  }
}
