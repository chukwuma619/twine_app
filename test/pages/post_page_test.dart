import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twine_app/nostr/request.dart';
import 'package:twine_app/pages/post_page.dart';

import '../support/desk.dart';

void main() {
  testWidgets('posting sends the draft and stays when the draft is refused', (
    tester,
  ) async {
    NewOrderDraft? sent;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return TextButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (context) => PostPage(
                      onSubmit: (draft) async {
                        sent = draft;
                        return draft.validate();
                      },
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Post'));
    await tester.tap(find.text('Post'));
    await tester.pump();
    expect(find.text('Enter how much CKB this post covers.'), findsOneWidget);
    expect(sent, isNull);

    await tester.enterText(labeledField('CKB available'), '200');
    await tester.pump();
    expect(find.text('Enter how much CKB this post covers.'), findsNothing);

    await tester.enterText(labeledField('Price per CKB'), '1500');
    await tester.pump();
    expect(find.text('Total offer value: 300000 USD'), findsOneWidget);
    expect(find.text('At least 100 CKB (150000 USD).'), findsOneWidget);

    await tester.tap(find.text('Min 100 CKB'));
    await tester.tap(find.text('Full amount'));
    await tester.pump();
    expect(find.text('≈ 100 CKB'), findsOneWidget);
    expect(find.text('≈ 200 CKB'), findsOneWidget);

    await tester.ensureVisible(find.text('Post'));
    await tester.tap(find.text('Post'));
    await tester.pump();
    expect(find.text('Name the payment method.'), findsOneWidget);
    expect(sent, isNull);

    await tester.enterText(labeledField('Payment method'), 'Bank transfer');
    await tester.ensureVisible(find.text('Post'));
    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(sent?.fiatCurrency, 'USD');
    expect(sent?.min, '150000');
    expect(sent?.max, '300000');
    expect(sent?.paymentMethod, 'Bank transfer');
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('the currency picker can choose any currency', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PostPage(onSubmit: (draft) async => draft.validate())),
    );

    expect(find.text('USD · United States Dollar'), findsOneWidget);

    await tester.tap(find.text('USD · United States Dollar'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'Japanese');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Japanese Yen'));
    await tester.pumpAndSettle();

    expect(find.text('JPY · Japanese Yen'), findsOneWidget);
    expect(find.text('Japanese Yen'), findsNothing);
  });

  testWidgets('the post form is ready without a payment catalog', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: PostPage(onSubmit: (draft) async => null)),
    );

    expect(find.text('Waiting for payment methods.'), findsNothing);
    expect(find.text('Payment method'), findsOneWidget);
    expect(find.text('USD · United States Dollar'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Post'),
    );
    expect(button.onPressed, isNotNull);
  });
}
