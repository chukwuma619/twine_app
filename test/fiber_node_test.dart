import 'package:flutter_test/flutter_test.dart';
import 'package:twine_app/nostr/fiber_node.dart';

void main() {
  test('a fiber node announcement names the pubkey', () {
    expect(openFiberNode('{"pubkey":"02abc"}'), '02abc');
    expect(openFiberNode('{"pubkey":""}'), isNull);
    expect(FiberAnnouncement.fromContent('not-json'), isNull);
  });

  test('a fiber node announcement lists solvers', () {
    final without = FiberAnnouncement.fromContent('{"pubkey":"02abc"}');
    expect(without?.hasSolverField, isFalse);
    expect(without?.solverConfigured, isFalse);

    final none = FiberAnnouncement.fromContent(
      '{"pubkey":"02abc","solver":null}',
    );
    expect(none?.hasSolverField, isTrue);
    expect(none?.solverConfigured, isFalse);

    final timed = FiberAnnouncement.fromContent(
      '{"pubkey":"02abc","solver":[{"pubkey":"aa","permission":"read-write"}],"solver_window_secs":14400}',
    );
    expect(timed?.solverConfigured, isTrue);
    expect(timed?.solverWindowSecs, 14400);

    final list = FiberAnnouncement.fromContent(
      '{"pubkey":"02abc","solver":[{"pubkey":"aa","permission":"read"},{"pubkey":"bb","permission":"read-write"}]}',
    );
    expect(list?.solverConfigured, isTrue);

    final empty = FiberAnnouncement.fromContent(
      '{"pubkey":"02abc","solver":[]}',
    );
    expect(empty?.hasSolverField, isTrue);
    expect(empty?.solverConfigured, isFalse);
  });

  test('a fiber node announcement can name public listen addresses', () {
    final announcement = FiberAnnouncement.fromContent(
      '{"pubkey":"02abc","solver":null,"addresses":["/ip4/1.2.3.4/tcp/8228"]}',
    );
    expect(announcement?.addresses, ['/ip4/1.2.3.4/tcp/8228']);
    expect(announcement?.coordinator, isNull);
  });

  test('a fiber node announcement publishes the coordinator percent', () {
    final none = FiberAnnouncement.fromContent(
      '{"pubkey":"02abc","coordinator":0}',
    );
    expect(
      coordinatorFeeNotice(none?.coordinator),
      'This hub collects 0% on a trade.',
    );

    final charged = FiberAnnouncement.fromContent(
      '{"pubkey":"02abc","coordinator":10}',
    );
    expect(charged?.coordinator, 10);
    expect(
      coordinatorFeeNotice(charged?.coordinator),
      'This hub collects 10% on a completed trade, split between the buyer and the seller. The buyer invoices the trade minus their half. The seller locks their half on the hold. A trade that does not pay the buyer returns both.',
    );
    expect(
      FiberAnnouncement.fromContent('{"pubkey":"02abc","coordinator":11}')
          ?.coordinator,
      isNull,
    );
    expect(
      FiberAnnouncement.fromContent('{"pubkey":"02abc","coordinator":100}')
          ?.coordinator,
      isNull,
    );
  });
}
