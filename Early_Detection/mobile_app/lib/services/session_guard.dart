import 'package:flutter/material.dart';
import '../screens/login_screen.dart';
import 'auth_storage.dart';
import 'state_estimator.dart';

/// Lets any part of the app move to the Login screen and show a message.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> appMessengerKey = GlobalKey<ScaffoldMessengerState>();

bool _ending = false;

/// Called when the backend says the saved login token is not valid.
/// Clears the saved session and returns to the Login screen.
Future<void> endSession() async {
  if (_ending) return;
  _ending = true;
  try {
    await AuthStorage.clearSession();
    latestEstimate.value = null;
    appNavigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
    appMessengerKey.currentState?.showSnackBar(
      const SnackBar(content: Text('Your session expired. Please log in again.')),
    );
  } finally {
    _ending = false;
  }
}