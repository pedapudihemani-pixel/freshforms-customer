import 'package:flutter/material.dart';
import 'register_screen.dart';

/// Legacy screen wrapper redirecting to the unified [RegisterScreen]
/// with the 'business' account type pre-selected.
class BusinessRegisterScreen extends StatelessWidget {
  const BusinessRegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RegisterScreen(initialAccountType: 'business');
  }
}
