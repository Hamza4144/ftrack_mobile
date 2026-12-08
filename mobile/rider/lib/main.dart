import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FTrackRiderApp());
}

class FTrackRiderApp extends StatefulWidget {
  const FTrackRiderApp({super.key});

  @override
  State<FTrackRiderApp> createState() => _FTrackRiderAppState();
}

class _FTrackRiderAppState extends State<FTrackRiderApp> {
  final AuthService _auth = AuthService();

  @override
  void initState() {
    super.initState();
    _auth.bootstrap();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _auth,
      child: MaterialApp(
        title: 'Fast Track',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: Consumer<AuthService>(
          builder: (context, auth, _) {
            if (auth.bootstrapping) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            return auth.isAuthenticated ? const HomeShell() : const LoginScreen();
          },
        ),
      ),
    );
  }
}
