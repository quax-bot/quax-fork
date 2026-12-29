import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/bluesky/bluesky_account.dart';
import 'package:quax/bluesky/bluesky_login_dialog.dart';
import 'package:quax/bluesky/bluesky_network.dart';
import 'package:quax/bluesky/bluesky_session.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/action_row.dart';
import 'package:quax/ui/confirm.dart';

/// The Bluesky account on the page of the accounts, or the way to log in.
class BlueskyAccountRow extends StatelessWidget {
  const BlueskyAccountRow({super.key});

  @override
  Widget build(BuildContext context) => ScopedBuilder<BlueskyAccountModel, BlueskySession>(
    store: blueskyAccount,
    onState: (context, session) => session == BlueskySession.none ? const _LogInRow() : _SessionRow(session),
  );
}

const _network = BlueskyNetwork();

Widget _blueskyDisc(BuildContext context) => CircleAvatar(
  radius: ActionRow.leadingSize / 2,
  backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
  child: Icon(_network.look.icon, color: _network.look.color),
);

class _LogInRow extends StatelessWidget {
  const _LogInRow();

  @override
  Widget build(BuildContext context) => ActionRow(
    leading: _blueskyDisc(context),
    title: L10n.of(context).bluesky_login,
    subtitle: L10n.of(context).bluesky_login_description,
    trailing: Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.onSurfaceVariant),
    onTap: () => showBlueskyLogin(context),
  );
}

class _SessionRow extends StatelessWidget {
  final BlueskySession session;

  const _SessionRow(this.session);

  Future<void> _logOut(BuildContext context) async {
    final l10n = L10n.of(context);
    final confirmed = await confirm(
      context,
      title: l10n.remove_account,
      content: l10n.bluesky_remove_account_description('@${session.handle}'),
      cancelLabel: l10n.cancel,
      confirmLabel: l10n.remove_account_button,
    );
    if (confirmed) await blueskyAccount.logOut();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return ActionRow(
      leading: _blueskyDisc(context),
      title: '@${session.handle}',
      subtitle: session.isExpired ? l10n.session_expired : l10n.bluesky,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (session.isExpired)
            FilledButton(
              onPressed: () => showBlueskyLogin(context, handle: session.handle),
              child: Text(l10n.log_in_again),
            ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: l10n.remove_from_quax,
            onPressed: () => _logOut(context),
          ),
        ],
      ),
    );
  }
}
