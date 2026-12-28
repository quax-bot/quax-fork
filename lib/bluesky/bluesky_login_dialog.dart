import 'package:flutter_triple/flutter_triple.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/bluesky/bluesky_account.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/utils/urls.dart';

const _appPasswordsPage = 'https://bsky.app/settings/app-passwords';
final _appPasswordPattern = RegExp(r'^\s*[a-z0-9]{4}(-[a-z0-9]{4}){3}\s*$');

Future<void> showBlueskyLogin(BuildContext context, {String? handle}) =>
    showDialog<void>(context: context, builder: (_) => _BlueskyLoginDialog(handle: handle));

/// The login on its way: its error is what the server refused.
class _LoginModel extends Store<bool> {
  static final _log = Logger('BlueskyLogin');

  _LoginModel() : super(false);

  Future<void> logIn(String handle, String password) => execute(() async {
    try {
      await blueskyAccount.logIn(handle, password);
      return true;
    } catch (error) {
      _log.warning('Could not log in to Bluesky: ${error.runtimeType}');
      rethrow;
    }
  });
}

class _BlueskyLoginDialog extends StatefulWidget {
  final String? handle;

  const _BlueskyLoginDialog({this.handle});

  @override
  State<_BlueskyLoginDialog> createState() => _BlueskyLoginDialogState();
}

class _BlueskyLoginDialogState extends State<_BlueskyLoginDialog> {
  final _form = GlobalKey<FormState>();
  final _model = _LoginModel();
  late final _handle = TextEditingController(text: widget.handle);
  final _password = TextEditingController();
  late final Disposer _stopObserving;

  @override
  void initState() {
    super.initState();
    _stopObserving = _model.observer(onState: (loggedIn) {
      if (loggedIn && mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop(context);
    });
  }

  @override
  void dispose() {
    _stopObserving();
    _model.destroy();
    _handle.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) _model.logIn(_handle.text, _password.text);
  }

  Widget _fields(L10n l10n, {required bool enabled}) => AutofillGroup(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        TextFormField(
          controller: _handle,
          enabled: enabled,
          autocorrect: false,
          autofillHints: const [AutofillHints.username],
          decoration: InputDecoration(labelText: l10n.username, hintText: 'name.bsky.social'),
          validator: (value) => (value ?? '').trim().isEmpty ? l10n.bluesky_handle_missing : null,
        ),
        TextFormField(
          controller: _password,
          enabled: enabled,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          decoration: InputDecoration(labelText: l10n.bluesky_app_password, hintText: 'xxxx-xxxx-xxxx-xxxx'),
          // Keeps the main password of the account out of QuaX
          validator: (value) =>
              _appPasswordPattern.hasMatch(value ?? '') ? null : l10n.bluesky_app_password_invalid,
          onFieldSubmitted: (_) => _submit(),
        ),
      ],
    ),
  );

  Widget _error(L10n l10n, Object error) => Text(
    isWrongBlueskyLogin(error) ? l10n.bluesky_login_wrong : l10n.bluesky_login_failed,
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return TripleBuilder<_LoginModel, bool>(
      store: _model,
      builder: (context, triple) {
        final error = triple.error;
        return AlertDialog(
          title: Text(l10n.bluesky_login),
          content: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Text(l10n.bluesky_app_password_details),
                  TextButton(
                    onPressed: () => openUri(context, _appPasswordsPage),
                    child: Text(l10n.bluesky_app_password_create),
                  ),
                  _fields(l10n, enabled: !triple.isLoading),
                  if (triple.isLoading) const LinearProgressIndicator(),
                  if (error != null && !triple.isLoading) _error(l10n, error),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
            FilledButton(onPressed: triple.isLoading ? null : _submit, child: Text(l10n.login)),
          ],
        );
      },
    );
  }
}
