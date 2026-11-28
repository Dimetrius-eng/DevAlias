import 'package:flutter/material.dart';

import '../data/auth_api.dart';
import '../data/auth_session_store.dart';
import '../data/profile_sync_service.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, this.api, this.sessionStore});

  final AuthApi? api;
  final AuthSessionStore? sessionStore;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _passwordController = TextEditingController();
  late final AuthApi? _api;
  late final AuthSessionStore _sessionStore;
  AuthSession? _session;
  String? _error;
  var _isRegistering = false;
  var _isLoading = true;
  var _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    try {
      _api = widget.api ?? AuthApi.fromEnvironment();
    } on FormatException catch (error) {
      _api = null;
      _error = error.message;
    }
    _sessionStore = widget.sessionStore ?? SecureAuthSessionStore();
    _loadSession();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _displayNameController.dispose();
    _passwordController.dispose();
    if (widget.api == null) {
      _api?.close();
    }
    super.dispose();
  }

  Future<void> _loadSession() async {
    if (_api == null) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
      return;
    }
    try {
      final session = await _sessionStore.load();
      if (session?.isExpired ?? false) {
        await _sessionStore.clear();
      }
      if (mounted) {
        setState(() => _session = session?.isExpired == false ? session : null);
      }
    } on Object {
      if (mounted) {
        setState(() => _error = 'Не вдалося відкрити захищене сховище токена.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _submit() async {
    final api = _api;
    if (api == null || !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      final session = _isRegistering
          ? await api.register(
              email: _emailController.text.trim(),
              displayName: _displayNameController.text.trim(),
              password: _passwordController.text,
            )
          : await api.login(
              email: _emailController.text.trim(),
              password: _passwordController.text,
            );
      await _sessionStore.save(session);
      if (mounted) {
        setState(() => _session = session);
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = 'Не вдалося виконати вхід: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _logout() async {
    try {
      await _sessionStore.clear();
      if (mounted) {
        setState(() => _session = null);
      }
    } on Object {
      if (mounted) {
        setState(
          () => _error = 'Не вдалося видалити токен із захищеного сховища.',
        );
      }
    }
  }

  Future<void> _synchronize() async {
    final api = _api;
    final session = _session;
    if (api == null || session == null) {
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      final count = await ProfileSyncService(baseUri: api.baseUri)
          .synchronize(session);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Синхронізовано профіль і $count партій.')),
        );
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = 'Не вдалося синхронізувати дані: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = _api;
    final session = _session;
    return Scaffold(
      appBar: AppBar(title: const Text('Обліковий запис')),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (api == null)
                    const _AccountSetupGuide()
                  else if (session != null)
                    _SignedInCard(
                      session: session,
                      onLogout: _logout,
                      onSynchronize: _synchronize,
                      isSynchronizing: _isSubmitting,
                    )
                  else
                    _AccountForm(
                      formKey: _formKey,
                      isRegistering: _isRegistering,
                      isSubmitting: _isSubmitting,
                      emailController: _emailController,
                      displayNameController: _displayNameController,
                      passwordController: _passwordController,
                      onModeChanged: (value) =>
                          setState(() => _isRegistering = value),
                      onSubmit: _submit,
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 20),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _AccountForm extends StatelessWidget {
  const _AccountForm({
    required this.formKey,
    required this.isRegistering,
    required this.isSubmitting,
    required this.emailController,
    required this.displayNameController,
    required this.passwordController,
    required this.onModeChanged,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final bool isRegistering;
  final bool isSubmitting;
  final TextEditingController emailController;
  final TextEditingController displayNameController;
  final TextEditingController passwordController;
  final ValueChanged<bool> onModeChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isRegistering ? 'Створити обліковий запис' : 'Увійти',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Токен входу зберігається у захищеному сховищі пристрою.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: emailController,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Email'),
            validator: (value) =>
                (value ?? '').contains('@') ? null : 'Введіть email.',
          ),
          if (isRegistering) ...[
            const SizedBox(height: 16),
            TextFormField(
              controller: displayNameController,
              maxLength: 24,
              decoration: const InputDecoration(
                labelText: 'Ім’я або псевдонім',
              ),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Введіть ім’я.' : null,
            ),
          ],
          const SizedBox(height: 16),
          TextFormField(
            controller: passwordController,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Пароль'),
            validator: (value) {
              final password = value ?? '';
              if (password.length < 8 ||
                  !password.contains(RegExp(r'[A-Za-zА-Яа-яІіЇїЄє]')) ||
                  !password.contains(RegExp(r'\d'))) {
                return 'Мінімум 8 символів, літера і цифра.';
              }
              return null;
            },
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: isSubmitting ? null : onSubmit,
            child: Text(
              isSubmitting
                  ? 'Зачекайте…'
                  : isRegistering
                  ? 'Створити й увійти'
                  : 'Увійти',
            ),
          ),
          TextButton(
            onPressed: isSubmitting
                ? null
                : () => onModeChanged(!isRegistering),
            child: Text(
              isRegistering ? 'У мене вже є акаунт' : 'Створити акаунт',
            ),
          ),
        ],
      ),
    );
  }
}

class _SignedInCard extends StatelessWidget {
  const _SignedInCard({
    required this.session,
    required this.onLogout,
    required this.onSynchronize,
    required this.isSynchronizing,
  });

  final AuthSession session;
  final Future<void> Function() onLogout;
  final Future<void> Function() onSynchronize;
  final bool isSynchronizing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Ви увійшли', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 20),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.account_circle_rounded),
          title: Text(session.user.displayName),
          subtitle: Text(session.user.email),
        ),
        Text(
          session.user.role == 'moderator'
              ? 'Роль: модератор'
              : 'Роль: гравець',
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: isSynchronizing ? null : onSynchronize,
          icon: const Icon(Icons.sync_rounded),
          label: Text(
            isSynchronizing ? 'Синхронізація…' : 'Синхронізувати дані',
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onLogout,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Вийти з акаунта'),
        ),
      ],
    );
  }
}

class _AccountSetupGuide extends StatelessWidget {
  const _AccountSetupGuide();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Щоб створити обліковий запис, запустіть застосунок з адресою API:\n\n'
      'flutter run --dart-define=DEVALIAS_API_BASE_URL=http://192.168.x.x:8000\n\n'
      'Для реального сервера використовують HTTPS, щоб токен не передавався '
      'незашифрованою мережею.',
    );
  }
}
