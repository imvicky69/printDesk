import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:printdesk/core/theme/app_theme.dart';
import 'package:printdesk/core/widgets/empty_state_view.dart';

void main() {
  testWidgets('EmptyStateView renders content and handles primary action', (
    tester,
  ) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: EmptyStateView(
            icon: Icons.inbox_outlined,
            title: 'Queue empty',
            description: 'Add customer files to begin.',
            hint: 'Supports PDF and images',
            primaryAction: FilledButton(
              onPressed: () => tapped = true,
              child: const Text('Add File'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Queue empty'), findsOneWidget);
    expect(find.text('Add customer files to begin.'), findsOneWidget);
    expect(find.text('Supports PDF and images'), findsOneWidget);

    await tester.tap(find.text('Add File'));
    await tester.pump();
    expect(tapped, isTrue);
  });
}
