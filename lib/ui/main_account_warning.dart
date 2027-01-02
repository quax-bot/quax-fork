import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/app_theme.dart';

/// Warns against logging in to QuaX with the main X account, tinted to stand out from the gray cards around it.
class MainAccountWarning extends StatelessWidget {
  const MainAccountWarning({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.warning.withValues(alpha: 0.14),
        border: Border.all(color: colors.warning, width: 1.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Icon(Icons.warning_amber_rounded, size: 24, color: colors.warning),
              Expanded(
                child: Text(
                  l10n.onboarding_login_warning_title,
                  style: TextStyle(fontSize: 17, height: 1.35, fontWeight: FontWeight.w700, color: colors.onSurface),
                ),
              ),
            ],
          ),
          Text(
            l10n.onboarding_login_warning_details,
            style: TextStyle(fontSize: 14, height: 1.4, color: colors.onSurface),
          ),
        ],
      ),
    );
  }
}
