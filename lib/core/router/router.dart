
import 'package:paintit/features/canvas_engine/presentation/canvas_workbench.dart';
import 'package:go_router/go_router.dart';
import 'routes.dart';

final router = GoRouter(
  initialLocation: Routes.home,
  routes: [
    GoRoute(
      path: Routes.home,
      builder: (context, state) => const CanvasWorkbench(),
    ),
  ],
);


