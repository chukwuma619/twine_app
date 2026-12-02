part of '../trade_page.dart';

class _ReceiptCard extends StatelessWidget {
  const _ReceiptCard({
    required this.proof,
    required this.onOpen,
    required this.cachedReceipt,
    required this.loadReceipt,
  });

  final TradeNote proof;
  final void Function(Uint8List bytes) onOpen;
  final Uint8List? Function(String sha256) cachedReceipt;
  final Future<Uint8List?> Function(ReceiptFile file) loadReceipt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Photo',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        if (proof.amount != null) ...[
          const SizedBox(height: TwineTokens.xxs),
          Text(proof.amount!, style: theme.textTheme.bodyMedium),
        ],
        const SizedBox(height: TwineTokens.xs),
        _ReceiptView(
          note: proof,
          onOpen: onOpen,
          cachedReceipt: cachedReceipt,
          loadReceipt: loadReceipt,
        ),
      ],
    );
  }
}

class _ReceiptView extends StatefulWidget {
  const _ReceiptView({
    super.key,
    required this.note,
    required this.onOpen,
    required this.cachedReceipt,
    required this.loadReceipt,
  });

  final TradeNote note;
  final void Function(Uint8List bytes) onOpen;
  final Uint8List? Function(String sha256) cachedReceipt;
  final Future<Uint8List?> Function(ReceiptFile file) loadReceipt;

  @override
  State<_ReceiptView> createState() => _ReceiptViewState();
}

class _ReceiptViewState extends State<_ReceiptView> {
  Uint8List? _bytes;
  var _failed = false;
  var _loading = false;

  @override
  void initState() {
    super.initState();
    final file = widget.note.file;
    if (file == null) {
      _failed = true;
      return;
    }
    final cached = widget.cachedReceipt(file.sha256);
    if (cached != null) {
      _bytes = cached;
      return;
    }
    _loading = true;
    _load(file);
  }

  Future<void> _load(ReceiptFile file) async {
    final bytes = await widget.loadReceipt(file);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _bytes = bytes;
      _failed = bytes == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes != null) {
      return _ReceiptImage(bytes: bytes, onOpen: widget.onOpen);
    }
    if (_loading) {
      return const SizedBox(
        height: 160,
        child: Center(
          child: SizedBox(
            height: 18,
            width: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_failed) return const Text('The photo could not be shown.');
    return const SizedBox.shrink();
  }
}

class _ReceiptImage extends StatelessWidget {
  const _ReceiptImage({required this.bytes, required this.onOpen});

  final Uint8List bytes;
  final void Function(Uint8List bytes) onOpen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        return Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: 160),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => onOpen(bytes),
                borderRadius: BorderRadius.circular(TwineTokens.radiusSm),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(TwineTokens.radiusSm),
                  child: Image.memory(
                    bytes,
                    width: maxWidth,
                    height: 160,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
