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
      FiberAnnouncement.fromContent(
        '{"pubkey":"02abc","coordinator":11}',
      )?.coordinator,
      isNull,
    );
    expect(
      FiberAnnouncement.fromContent(
        '{"pubkey":"02abc","coordinator":100}',
      )?.coordinator,
      isNull,
    );
  });

  test('a fiber node announcement parses hub capacity', () {
    final without = FiberAnnouncement.fromContent('{"pubkey":"02abc"}');
    expect(without?.capacity, isNull);
    expect(hubCapacitySummary(without?.capacity), isNull);

    final valid = FiberAnnouncement.fromContent(
      '{"pubkey":"02abc","capacity":{"max_outbound_shannons":"50000000000","total_outbound_shannons":"75000000000","max_inbound_shannons":"20000000000","total_inbound_shannons":"30000000000","open_channels":2}}',
    );
    expect(
      valid?.capacity,
      HubCapacity(
        maxOutboundShannons: BigInt.from(50000000000),
        totalOutboundShannons: BigInt.from(75000000000),
        maxInboundShannons: BigInt.from(20000000000),
        totalInboundShannons: BigInt.from(30000000000),
        openChannels: 2,
      ),
    );
    expect(
      hubCapacitySummary(valid?.capacity),
      'Hub capacity: up to 500 CKB per payout (750 CKB total outbound across 2 channels).',
    );
    expect(
      takeCapacityWarning(valid?.capacity, BigInt.from(50000000000)),
      isNull,
    );
    expect(
      takeCapacityWarning(valid?.capacity, BigInt.from(60000000000)),
      'This payout (600 CKB) exceeds the hub\'s largest outbound channel (500 CKB). It may wait in awaiting-route until the hub has enough liquidity.',
    );

    final empty = FiberAnnouncement.fromContent(
      '{"pubkey":"02abc","capacity":{"max_outbound_shannons":"0","total_outbound_shannons":"0","max_inbound_shannons":"0","total_inbound_shannons":"0","open_channels":0}}',
    );
    expect(
      hubCapacitySummary(empty?.capacity),
      'This hub has no open CKB channels right now.',
    );
    expect(
      takeCapacityWarning(empty?.capacity, null),
      'This hub reports no outbound CKB capacity right now. Taking may wait in awaiting-route until the hub adds liquidity.',
    );

    expect(
      FiberAnnouncement.fromContent(
        '{"pubkey":"02abc","capacity":{"max_outbound_shannons":"-1","total_outbound_shannons":"0","max_inbound_shannons":"0","total_inbound_shannons":"0","open_channels":1}}',
      )?.capacity,
      isNull,
    );
  });
}
