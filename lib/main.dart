import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/router.dart';
import 'core/theme/app_theme.dart';

import 'package:paintit/shared/design_system/tokens/app_border_radius.dart';
import 'package:paintit/shared/design_system/tokens/app_spacing.dart';
import 'package:paintit/shared/design_system/tokens/app_font_weight.dart';
import 'package:paintit/shared/design_system/tokens/app_line_height.dart';
import 'package:paintit/shared/design_system/tokens/app_letter_spacing.dart';
import 'package:paintit/shared/design_system/tokens/brand_colors.dart';

void main() {
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'PaintIt',
      theme: AppTheme.darkTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      routerConfig: router,
    );
  }
}

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final brandColors = context.brandColors;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.l),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Centered dynamic Logo Mark
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: brandColors.dark,
                    borderRadius: AppBorderRadius.allXL,
                    boxShadow: [
                      BoxShadow(
                        color: brandColors.mid.withValues(alpha: 0.15),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '⚡',
                    style: theme.textTheme.headlineLarge?.copyWith(
                      fontSize: 38,
                      color: isDark ? brandColors.subtle : Colors.white,
                    ),
                  ),
                ),
                AppSpacing.vL,

                // App Name
                Text(
                  'PaintIt',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: AppFontWeight.bold,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                AppSpacing.vXS,

                // Subtitle
                Text(
                  'Vector Graphics & CustomPainter Studio',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: AppLineHeight.body,
                  ),
                ),
                AppSpacing.vL,

                // Tech stack info pill
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.m,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: brandColors.subtle,
                    borderRadius: AppBorderRadius.pill,
                  ),
                  child: Text(
                    'State:   •  Router: ',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: brandColors.mid,
                      fontWeight: AppFontWeight.medium,
                      letterSpacing: AppLetterSpacing.label,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
