import 'dart:async';

import 'package:flutter/material.dart';
import 'package:twine_app/nostr/account.dart';
import 'package:twine_app/nostr/daemon.dart';
import 'package:twine_app/nostr/twine_nostr.dart';
import 'package:twine_app/store/account_store.dart';
import 'package:twine_app/store/book_store.dart';
import 'package:twine_app/store/daemon_store.dart';

import '../pages/backup_page.dart';
import '../pages/daemon_page.dart';
import '../pages/login_page.dart';
import '../pages/market_page.dart';
import '../pages/signed_in_page.dart';
import '../push/push_service.dart';
import '../push/push_wake.dart';
import '../ui/twine_tokens.dart';
import 'resume_latch.dart';
import 'session.dart';

class TwineApp extends StatefulWidget {
  const TwineApp({
    super.key,
    required this.nostr,
    required this.store,
    required this.daemonStore,
    this.bookStore,
    this.initialAccount,
    this.initialDaemon,
    this.connectRelays = false,
  });

  final TwineNostr nostr;
  final AccountStore store;
  final DaemonStore daemonStore;
  final BookStore? bookStore;
  final TwineAccount? initialAccount;
  final TwineDaemon? initialDaemon;
  final bool connectRelays;

  @override
  State<TwineApp> createState() => _TwineAppState();
}

class _TwineAppState extends State<TwineApp> with WidgetsBindingObserver {
  late final TwineSession _session;
  late final BookStore _books;
  final _resume = ResumeLatch();
  Timer? _resumeTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _books = widget.bookStore ?? MemoryBookStore();
    _session = TwineSession(
      nostr: widget.nostr,
      store: widget.store,
      daemonStore: widget.daemonStore,
      bookStore: _books,
      account: widget.initialAccount,
      daemon: widget.initialDaemon,
      connectRelays: widget.connectRelays,
    );
    PushService.onForegroundWake = () {
      unawaited(_session.catchUp());
    };
  }

  @override
  void dispose() {
    PushService.onForegroundWake = null;
    _resumeTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _session.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _resumeTimer?.cancel();
        _resumeTimer = null;
        _session.sleep();
        _resume.observe(state);
        return;
      case AppLifecycleState.resumed:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
    final woke = pushWake.consume();
    if (!_resume.observe(state) && !woke) return;
    _resumeTimer?.cancel();
    _resumeTimer = Timer(resumeDebounce, () {
      _resumeTimer = null;
      unawaited(_session.catchUp());
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Twine',
      theme: TwineTokens.theme(),
      darkTheme: TwineTokens.darkTheme(),
      home: ListenableBuilder(
        listenable: _session,
        builder: (context, _) => _home(_session),
      ),
    );
  }

  Widget _home(TwineSession session) {
    final account = session.account;
    final daemon = session.daemon;
    if (account == null) {
      return LoginPage(
        onCreate: session.create,
        onImport: session.import,
        busy: session.busy,
        error: session.error,
      );
    }
    if (session.showBackup) {
      return BackupPage(
        nsec: account.nsec,
        busy: session.busy,
        onContinue: () {
          session.continueFromBackup();
        },
        onLogOut: session.logOut,
      );
    }
    if (daemon == null || session.editingDaemon) {
      return DaemonPage(
        current: session.editingDaemon ? daemon : null,
        busy: session.busy,
        error: session.daemonError,
        onSave: session.saveDaemon,
        onCancel: session.editingDaemon && daemon != null
            ? session.cancelDaemonEdit
            : null,
        onLogOut: daemon == null ? session.logOut : null,
      );
    }
    final market = session.market;
    if (market == null) {
      return const Scaffold(body: Center(child: Text('Opening the book…')));
    }
    return MarketPage(
      market: market,
      onRefresh: () => session.catchUp(),
      showFiberGuide: session.showFiberGuide,
      onFiberGuideDismissed: session.dismissFiberGuide,
      fiberNode: session.fiberNode,
      fiberAddresses: session.fiberAddresses,
      coordinator: session.coordinator,
      hubCapacity: session.hubCapacity,
      solverAvailable: session.solverAvailable,
      connecting: session.connecting,
      linked: session.relays.isNotEmpty,
      relayError: session.relayError,
      connectedRelays: session.relays,
      relayCount: daemon.relays.length,
      account: SignedInPage(
        inShell: true,
        account: account,
        daemon: daemon,
        connecting: session.connecting,
        connectedRelays: session.relays,
        fiberNode: session.fiberNode,
        fiberAddresses: session.fiberAddresses,
        coordinator: session.coordinator,
        hubCapacity: session.hubCapacity,
        relayError: session.relayError,
        onChangeDaemon: session.editDaemon,
        onLogOut: session.logOut,
        error: session.logoutError,
      ),
    );
  }
}
