import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'account_controller.dart';
import '../garage/garage_app.dart';

enum _Page { login, register, verify }

class AccountApp extends StatefulWidget {
  const AccountApp({super.key, required this.controller, this.initialLink});
  final AccountController controller;
  final Uri? initialLink;
  @override
  State<AccountApp> createState() => _AccountAppState();
}

class _AccountAppState extends State<AccountApp> with WidgetsBindingObserver {
  static const _atom = r"[\p{L}\p{M}\p{Nd}!#$%&'*+/=?^_`{|}~-]+";
  static const _label =
      r'[\p{L}\p{Nd}](?:[\p{L}\p{M}\p{Nd}-]*[\p{L}\p{M}\p{Nd}])?';
  static final _address = RegExp(
    '^$_atom(?:\\.$_atom)*@$_label(?:\\.$_label)+\$',
    unicode: true,
  );

  String? _validateEmail(String? value) {
    final address = (value ?? '').trim();
    if (address.length > 256 ||
        !_address.hasMatch(address) ||
        address.split('@').last.split('.').any((label) => label.length > 63) ||
        (page == _Page.register &&
            (utf8.encode(address.split('@').first).length > 64 ||
                utf8.encode(address).length > 254))) {
      return 'Geçerli bir e-posta adresi girin.';
    }
    return null;
  }

  final _email = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  _Page page = _Page.login;
  String? token, notice;
  AccountController get c => widget.controller;
  bool opening = true;
  bool _key(KeyEvent event) {
    if (event is KeyDownEvent) c.interaction();
    return false;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
    WidgetsBinding.instance.addObserver(this);
    if (widget.initialLink != null) _link(widget.initialLink!);
    c.restore().whenComplete(() {
      if (mounted) {
        setState(() => opening = false);
      }
    });
  }

  bool _link(Uri link) {
    if (link.path != '/account/confirm' ||
        link.fragment.isEmpty ||
        c.accountId != null) {
      return false;
    }
    try {
      final fields = Uri.splitQueryString(link.fragment);
      if (fields['email'] == null || fields['token'] == null) return false;
      _password.clear();
      _email.text = fields['email']!;
      token = fields['token'];
      page = _Page.verify;
      notice = null;
      c.error = null;
      return true;
    } on FormatException {
      return false;
    }
  }

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async {
    if (routeInformation.uri.path != '/account/confirm') return false;
    if (!_link(routeInformation.uri)) return true;
    setState(() {});
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(c.restore());
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    WidgetsBinding.instance.removeObserver(this);
    _email.dispose();
    _password.dispose();
    c.dispose();
    super.dispose();
  }

  void _go(_Page next, {String? message}) {
    _form.currentState?.reset();
    _password.clear();
    if (next == _Page.login) _email.clear();
    setState(() {
      token = null;
      page = next;
      notice = message;
      c.error = null;
    });
  }

  Future<void> _send(String action) async {
    if (c.busy ||
        (_form.currentState != null && !_form.currentState!.validate())) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final address = _email.text.trim();
    final ok = await c.submit(action, {
      'email': address,
      if (action == 'login' || action == 'register') 'password': _password.text,
      if (action == 'confirm-email') 'token': token!,
    });
    if (!mounted || !ok) return;
    if (action == 'register') {
      _go(_Page.verify);
      _email.text = address;
    } else if (action == 'resend-confirmation') {
      _go(
        _Page.verify,
        message: 'Yeni ileti istendi. Gelen kutunuzu kontrol edin.',
      );
    } else {
      _go(
        _Page.login,
        message: action == 'confirm-email'
            ? 'E-posta doğrulandı. Giriş yapabilirsiniz.'
            : null,
      );
    }
  }

  Widget _button(String label, String action) => FilledButton(
    onPressed: c.busy ? null : () => _send(action),
    child: Text(label),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    initialRoute: '/',
    theme: ThemeData(colorSchemeSeed: const Color(0xff075c56)),
    home: _home(),
  );

  Widget _home() => AnimatedBuilder(
    animation: c,
    builder: (context, _) {
      final signedIn = c.accountId != null;
      final register = page == _Page.register;
      final verify = page == _Page.verify;
      final title = signedIn
          ? 'Hoş geldiniz'
          : verify
          ? 'E-postanızı doğrulayın'
          : register
          ? 'Hesap oluştur'
          : 'Giriş yap';
      return Listener(
        onPointerDown: (_) => c.interaction(),
        child: PopScope(
          canPop: signedIn || page == _Page.login,
          onPopInvokedWithResult: (popped, _) {
            if (!popped && !c.busy && !signedIn) _go(_Page.login);
          },
          child: Scaffold(
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 416),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Araç Karnesi',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: Color(0xff075c56),
                          ),
                        ),
                        const SizedBox(height: 28),
                        if (!opening) ...[
                          Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                          ),
                          const SizedBox(height: 20),
                          if (signedIn) ...[
                            const Text('Oturumunuz açık.'),
                            OutlinedButton(
                              onPressed: () {
                                _go(_Page.login);
                                unawaited(c.logout());
                              },
                              child: const Text('Çıkış yap'),
                            ),
                            const SizedBox(height: 24),
                            GarageHost(key: ValueKey(c.accountId), account: c),
                          ] else if (verify) ...[
                            Text(
                              token == null
                                  ? 'Doğrulama bağlantısı için gelen kutunuzu kontrol edin. Bağlantı 24 saat geçerlidir.'
                                  : 'Bu adresi doğrulamak için aşağıdaki düğmeye dokunun.',
                            ),
                            const SizedBox(height: 8),
                            Text(_email.text),
                            const SizedBox(height: 20),
                            if (token != null)
                              _button('E-postayı doğrula', 'confirm-email'),
                            OutlinedButton(
                              onPressed: c.busy
                                  ? null
                                  : () => _send('resend-confirmation'),
                              child: const Text('Yeniden gönder'),
                            ),
                          ] else ...[
                            Form(
                              key: _form,
                              child: Column(
                                children: [
                                  TextFormField(
                                    controller: _email,
                                    enabled: !c.busy,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.email],
                                    decoration: const InputDecoration(
                                      labelText: 'E-posta',
                                      border: OutlineInputBorder(),
                                    ),
                                    validator: _validateEmail,
                                  ),
                                  const SizedBox(height: 18),
                                  TextFormField(
                                    controller: _password,
                                    enabled: !c.busy,
                                    obscureText: true,
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    onFieldSubmitted: (_) =>
                                        _send(register ? 'register' : 'login'),
                                    decoration: InputDecoration(
                                      labelText: 'Parola',
                                      border: const OutlineInputBorder(),
                                      helperText: register
                                          ? '15–128 karakter'
                                          : null,
                                      errorMaxLines: 3,
                                    ),
                                    validator: (v) => v!.isEmpty
                                        ? 'Parolanızı girin.'
                                        : register &&
                                              (v.runes.length < 15 ||
                                                  v.runes.length > 128)
                                        ? 'Parola 15–128 karakter olmalı.'
                                        : null,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            _button(title, register ? 'register' : 'login'),
                            if (!register)
                              TextButton(
                                onPressed: c.busy
                                    ? null
                                    : () => _go(_Page.register),
                                child: const Text('Hesap oluştur'),
                              ),
                          ],
                          if (!signedIn && page != _Page.login)
                            TextButton(
                              onPressed: c.busy ? null : () => _go(_Page.login),
                              child: const Text('Girişe dön'),
                            ),
                          if ((c.error ?? notice) case final message?)
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                message,
                                style: TextStyle(
                                  color: c.error == null
                                      ? null
                                      : Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                        ],
                        if (c.busy || opening)
                          const LinearProgressIndicator(
                            semanticsLabel: 'İşlem sürüyor',
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
