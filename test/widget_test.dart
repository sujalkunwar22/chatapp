import 'package:chatapp/chatApp/login_page.dart';
import 'package:chatapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';


void main() {
  testWidgets('App launches successfully', (WidgetTester tester) async {
    // Build our app
    await tester.pumpWidget(const MyApp());

    // Verify the app starts with authentication check
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Wait for initial build to complete
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Should show either login or conversations screen
    final hasWelcomeText = find.text('Welcome Back').hitTestable().evaluate().isNotEmpty;
    final hasConversationsText = find.text('Conversations').hitTestable().evaluate().isNotEmpty;

    expect(hasWelcomeText || hasConversationsText, true);
  });

  testWidgets('Login form validation works', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: LoginPage(),
    ));

    // Try to login without entering credentials
    await tester.tap(find.text('Login'));
    await tester.pump();

    // Should show validation errors
    expect(find.text('Please enter your email or username'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);
  });

  testWidgets('Can enter text in form fields', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: LoginPage(),
    ));

    // Enter text in email field
    await tester.enterText(find.widgetWithText(TextFormField, 'Email or Username'), 'testuser');
    expect(find.text('testuser'), findsOneWidget);

    // Enter text in password field
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'testpass');
    expect(find.text('testpass'), findsOneWidget);
  });
}