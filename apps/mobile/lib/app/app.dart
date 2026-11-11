import 'package:flutter/material.dart';

import 'router.dart';
import 'routes.dart';
import 'theme/theme.dart';

class WhateverApp extends StatelessWidget {
  const WhateverApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Whatever.',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      initialRoute: AppRoutes.home,
      onGenerateRoute: generateRoute,
    );
  }
}
