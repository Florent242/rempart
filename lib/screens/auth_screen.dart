import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;

import '../core/app_config.dart';
import '../core/theme.dart';
import '../services/session.dart';
import '../widgets/common.dart';

/// Écran d'authentification complet : e-mail / mot de passe, Google,
/// Apple (désactivé pour le moment), invité, mot de passe oublié. Utilisé au
/// premier lancement (racine) et comme page pour relier un invité à un compte.
class AuthScreen extends StatefulWidget {
  final bool asPage;
  const AuthScreen({super.key, this.asPage = false});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _signUp = false;
  bool _busy = false;
  bool _obscure = true;
  bool _wasRegistered = false;
  bool _closing = false;
  String? _error;
  String? _info;

  AppSession get _session => AppSession.instance;

  @override
  void initState() {
    super.initState();
    _wasRegistered = _session.isRegistered;
    _session.addListener(_onSession);
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _onSession() {
    if (!mounted) return;
    if (widget.asPage && !_wasRegistered && _session.isRegistered) {
      _wasRegistered = true;
      _closePage();
    }
  }

  void _closePage() {
    if (_closing) return;
    _closing = true;
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).maybePop(true);
    } else if (mounted) {
      setState(() => _busy = false);
    }
  }

  void _setMode(bool signUp) {
    if (_signUp == signUp || _busy) return;
    setState(() {
      _signUp = signUp;
      _error = null;
      _info = null;
      _confirmController.clear();
    });
  }

  bool _validEmail(String value) {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);
  }

  void _setBusy(bool busy) {
    if (!mounted) return;
    setState(() {
      _busy = busy;
      if (busy) {
        _error = null;
        _info = null;
      }
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (!_validEmail(email)) {
      setState(() {
        _error = 'Renseigne une adresse e-mail valide.';
        _info = null;
      });
      return;
    }
    if (_signUp) {
      final name = _nameController.text.trim();
      if (name.isEmpty) {
        setState(() {
          _error = 'Choisis un pseudo (1 à 20 caractères).';
          _info = null;
        });
        return;
      }
      if (password.length < 6) {
        setState(() {
          _error = 'Le mot de passe doit contenir au moins 6 caractères.';
          _info = null;
        });
        return;
      }
      if (password != _confirmController.text) {
        setState(() {
          _error = 'Les deux mots de passe ne correspondent pas.';
          _info = null;
        });
        return;
      }
    } else if (password.isEmpty) {
      setState(() {
        _error = 'Renseigne ton mot de passe.';
        _info = null;
      });
      return;
    }
    if (!_session.backendReady) {
      setState(() {
        _error =
            'Connexion en ligne indisponible : Supabase n’est pas configuré. '
            'Utilise « Continuer en invité » pour jouer hors-ligne.';
        _info = null;
      });
      return;
    }
    _setBusy(true);
    String? err;
    if (_signUp) {
      err = await _session.signUpWithEmail(
        email,
        password,
        displayName: _nameController.text.trim(),
      );
    } else {
      err = await _session.signInWithEmail(email, password);
    }
    if (!mounted) return;
    if (err != null && err.startsWith('Compte créé')) {
      setState(() {
        _busy = false;
        _error = null;
        _info = err;
        _signUp = false;
        _passwordController.clear();
        _confirmController.clear();
      });
      return;
    }
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
        _info = null;
      });
      return;
    }
    _passwordController.clear();
    _confirmController.clear();
    if (widget.asPage) {
      _closePage();
    } else if (mounted) {
      setState(() => _busy = false);
    }
  }

  Future<void> _oauth(OAuthProvider provider) async {
    if (_busy) return;
    _setBusy(true);
    final err = await _session.signInWithOAuth(provider);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (err != null) {
        _error = err;
        _info = null;
      } else {
        _error = null;
        _info =
            'Termine la connexion dans la fenêtre ouverte, puis reviens '
            'dans Rempart.';
      }
    });
  }

  Future<void> _guest() async {
    if (_busy) return;
    _setBusy(true);
    final err = await _session.continueAsGuest();
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
        _info = null;
      });
      return;
    }
    if (widget.asPage) {
      _closePage();
    } else if (mounted) {
      setState(() => _busy = false);
    }
  }

  Future<void> _offline() async {
    if (_busy) return;
    _setBusy(true);
    await _session.continueOffline();
    if (!mounted) return;
    if (widget.asPage) {
      _closePage();
    } else if (mounted) {
      setState(() => _busy = false);
    }
  }

  Future<void> _openForgotPassword() async {
    await showDialog<void>(
      context: context,
      builder: (_) =>
          _ForgotPasswordDialog(initialEmail: _emailController.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final backend = _session.backendReady;
    final canUseProviders = backend && !_busy;
    final canUseApple = canUseProviders && AppConfig.appleSignInEnabled;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.asPage)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          key: const ValueKey('auth-back'),
                          tooltip: 'Retour',
                          padding: EdgeInsets.zero,
                          alignment: Alignment.centerLeft,
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                      )
                    else
                      const SizedBox(height: 4),
                    _brandHeader(),
                    const SizedBox(height: 22),
                    Text(
                      _signUp ? 'Créer ton compte.' : 'Bon retour.',
                      style: AppText.display(size: 30, height: 1.08),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _signUp
                          ? 'Un pseudo, un e-mail, et ton code ami est à toi.'
                          : 'Connecte-toi pour retrouver ton profil, tes amis '
                                'et tes parties en ligne.',
                      style: AppText.body(size: 13, height: 1.45),
                    ),
                    if (!backend) ...[
                      const SizedBox(height: 14),
                      _NoticeCard(
                        key: const ValueKey('auth-offline-notice'),
                        icon: Icons.wifi_off_rounded,
                        color: AppColors.textMuted,
                        text:
                            'Mode hors-ligne : la connexion e-mail et Google '
                            'sera disponible une fois le serveur configuré. '
                            'En attendant, tu peux jouer en invité ou '
                            'hors-ligne sans connexion.',
                      ),
                    ],
                    if (widget.asPage &&
                        _session.online &&
                        _session.isAnonymous) ...[
                      const SizedBox(height: 14),
                      const _NoticeCard(
                        icon: Icons.info_outline_rounded,
                        color: AppColors.gold,
                        text:
                            'Changer de compte change d’identifiant : les '
                            'parties en cours avec l’invité ne seront plus '
                            'listées dans « Reprendre ».',
                      ),
                    ],
                    const SizedBox(height: 18),
                    _ModeTabs(signUp: _signUp, onChanged: _setMode),
                    const SizedBox(height: 18),
                    if (_signUp) ...[
                      _AuthField(
                        fieldKey: const ValueKey('auth-name'),
                        controller: _nameController,
                        label: 'Pseudo',
                        icon: Icons.person_outline_rounded,
                        textInputAction: TextInputAction.next,
                        maxLength: 20,
                      ),
                      const SizedBox(height: 10),
                    ],
                    _AuthField(
                      fieldKey: const ValueKey('auth-email'),
                      controller: _emailController,
                      label: 'Adresse e-mail',
                      icon: Icons.mail_outline_rounded,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 10),
                    _AuthField(
                      fieldKey: const ValueKey('auth-password'),
                      controller: _passwordController,
                      label: _signUp
                          ? 'Mot de passe (min. 6 caractères)'
                          : 'Mot de passe',
                      icon: Icons.lock_outline_rounded,
                      obscureText: _obscure,
                      textInputAction: _signUp
                          ? TextInputAction.next
                          : TextInputAction.done,
                      onSubmitted: _signUp ? null : (_) => _submit(),
                      suffix: IconButton(
                        tooltip: _obscure ? 'Afficher' : 'Masquer',
                        onPressed: () => setState(() => _obscure = !_obscure),
                        icon: Icon(
                          _obscure
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                          size: 18,
                        ),
                      ),
                    ),
                    if (_signUp) ...[
                      const SizedBox(height: 10),
                      _AuthField(
                        fieldKey: const ValueKey('auth-confirm'),
                        controller: _confirmController,
                        label: 'Confirmer le mot de passe',
                        icon: Icons.lock_outline_rounded,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                      ),
                    ],
                    if (!_signUp)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          key: const ValueKey('auth-forgot'),
                          onPressed: _busy ? null : _openForgotPassword,
                          child: const Text('Mot de passe oublié ?'),
                        ),
                      )
                    else
                      const SizedBox(height: 12),
                    if (_error != null) ...[
                      _NoticeCard(
                        key: const ValueKey('auth-error'),
                        icon: Icons.error_outline_rounded,
                        color: AppColors.red,
                        text: _error!,
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (_info != null) ...[
                      _NoticeCard(
                        key: const ValueKey('auth-info'),
                        icon: Icons.check_circle_outline_rounded,
                        color: AppColors.mint,
                        text: _info!,
                      ),
                      const SizedBox(height: 10),
                    ],
                    FilledButton(
                      key: const ValueKey('auth-submit'),
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFFFBF8F1),
                              ),
                            )
                          : Text(_signUp ? 'Créer mon compte' : 'Se connecter'),
                    ),
                    const SizedBox(height: 18),
                    _OrDivider(label: 'ou avec'),
                    const SizedBox(height: 14),
                    _SocialButton(
                      buttonKey: const ValueKey('auth-google'),
                      icon: const _GoogleGlyph(size: 18),
                      label: 'Continuer avec Google',
                      onTap: canUseProviders
                          ? () => _oauth(OAuthProvider.google)
                          : null,
                    ),
                    const SizedBox(height: 10),
                    _SocialButton(
                      buttonKey: const ValueKey('auth-apple'),
                      icon: const Icon(Icons.apple, size: 19),
                      label: 'Continuer avec Apple',
                      note: AppConfig.appleSignInEnabled
                          ? null
                          : 'Bientôt disponible',
                      onTap: canUseApple
                          ? () => _oauth(OAuthProvider.apple)
                          : null,
                    ),
                    if (!widget.asPage) ...[
                      const SizedBox(height: 16),
                      const _OrDivider(label: 'sans compte'),
                      const SizedBox(height: 10),
                      _AuthChoiceCard(
                        cardKey: const ValueKey('auth-guest'),
                        icon: Icons.person_add_alt_1_rounded,
                        color: AppColors.mint,
                        title: 'Continuer en invité',
                        subtitle: backend
                            ? 'Session anonyme en ligne · ton profil reste lié '
                                  'à cet appareil.'
                            : 'Session invité sur cet appareil · parties '
                                  'locales et bots.',
                        onTap: _busy ? null : _guest,
                      ),
                      const SizedBox(height: 8),
                      _AuthChoiceCard(
                        cardKey: const ValueKey('auth-offline'),
                        icon: Icons.wifi_off_rounded,
                        color: AppColors.textMuted,
                        title: 'Jouer hors-ligne sans connexion',
                        subtitle:
                            '100 % local · tes parties restent sur cet '
                            'appareil.',
                        onTap: _busy ? null : _offline,
                      ),
                    ],
                    const SizedBox(height: 14),
                    Text(
                      'Rempart · course, murs et stratégie',
                      textAlign: TextAlign.center,
                      style: AppText.body(size: 11),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _brandHeader() {
    return Row(
      children: [
        ExcludeSemantics(
          child: Image.asset(
            'assets/branding/logo.png',
            width: 38,
            height: 38,
            filterQuality: FilterQuality.medium,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          'Rempart',
          style: AppText.display(size: 24, weight: FontWeight.w700, height: 1),
        ),
      ],
    );
  }
}

class _ModeTabs extends StatelessWidget {
  final bool signUp;
  final ValueChanged<bool> onChanged;
  const _ModeTabs({required this.signUp, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool value, Key key) {
      final selected = signUp == value;
      return Expanded(
        child: InkWell(
          key: key,
          onTap: () => onChanged(value),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? AppColors.ink : AppColors.border,
                  width: selected ? 2 : 1,
                ),
              ),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppText.sans,
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.text : AppColors.textMuted,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tab('Se connecter', false, const ValueKey('auth-tab-signin')),
        tab('Créer un compte', true, const ValueKey('auth-tab-signup')),
      ],
    );
  }
}

class _AuthField extends StatelessWidget {
  final Key fieldKey;
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final bool autocorrect;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;
  final int? maxLength;

  const _AuthField({
    required this.fieldKey,
    required this.controller,
    required this.label,
    required this.icon,
    this.obscureText = false,
    this.keyboardType,
    this.autocorrect = true,
    this.textInputAction,
    this.onSubmitted,
    this.suffix,
    this.maxLength,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: fieldKey,
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      autocorrect: autocorrect,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      maxLength: maxLength,
      decoration: InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        counterText: '',
        isDense: true,
        prefixIcon: Icon(icon, size: 18),
        suffixIcon: suffix,
      ),
    );
  }
}

class _AuthChoiceCard extends StatelessWidget {
  final Key cardKey;
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _AuthChoiceCard({
    required this.cardKey,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: '$title. $subtitle',
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: color.withValues(alpha: 0.38)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: cardKey,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(11, 8, 9, 8),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(icon, size: 18, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textMuted,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 17,
                    color: enabled ? color : AppColors.border,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  final Key buttonKey;
  final Widget icon;
  final String label;
  final String? note;
  final VoidCallback? onTap;
  const _SocialButton({
    required this.buttonKey,
    required this.icon,
    required this.label,
    this.note,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        key: buttonKey,
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.text,
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 2,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 20, height: 20, child: Center(child: icon)),
                const SizedBox(width: 10),
                Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              ],
            ),
            if (note != null)
              Text(
                note!,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textMuted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  final String label;
  const _OrDivider({required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            style: AppText.sectionLabel.copyWith(
              fontSize: 10,
              letterSpacing: 0.8,
            ),
          ),
        ),
        const Expanded(child: Divider()),
      ],
    );
  }
}

class _NoticeCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const _NoticeCard({
    super.key,
    required this.icon,
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: AppText.body(size: 12, color: AppColors.text, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _ForgotPasswordDialog extends StatefulWidget {
  final String initialEmail;
  const _ForgotPasswordDialog({required this.initialEmail});

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  late final TextEditingController _controller;
  bool _busy = false;
  bool _sent = false;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    final email = _controller.text.trim();
    final err = await AppSession.instance.sendPasswordResetEmail(email);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (err != null) {
        _error = err;
      } else {
        _sent = true;
        _info =
            'Si un compte existe pour $email, un e-mail de réinitialisation '
            'vient d’être envoyé. Ouvre le lien reçu pour choisir un nouveau '
            'mot de passe.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.lock_reset_rounded, color: AppColors.mint, size: 22),
          SizedBox(width: 8),
          Expanded(child: Text('Mot de passe oublié')),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Indique l’adresse e-mail de ton compte : un lien de '
              'réinitialisation te sera envoyé.',
              style: TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('forgot-email'),
              controller: _controller,
              enabled: !_sent,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _send(),
              decoration: const InputDecoration(
                labelText: 'Adresse e-mail',
                isDense: true,
                prefixIcon: Icon(Icons.mail_outline_rounded, size: 18),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              _NoticeCard(
                icon: Icons.error_outline_rounded,
                color: AppColors.red,
                text: _error!,
              ),
            ],
            if (_info != null) ...[
              const SizedBox(height: 10),
              _NoticeCard(
                icon: Icons.mark_email_read_outlined,
                color: AppColors.mint,
                text: _info!,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_sent ? 'Fermer' : 'Annuler'),
        ),
        if (!_sent)
          FilledButton(
            key: const ValueKey('forgot-send'),
            onPressed: _busy ? null : _send,
            child: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFFFBF8F1),
                    ),
                  )
                : const Text('Envoyer le lien'),
          ),
      ],
    );
  }
}

/// « G » multicolore peint à la main, discret sur fond papier.
class _GoogleGlyph extends StatelessWidget {
  final double size;
  const _GoogleGlyph({this.size = 18});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _GoogleGlyphPainter());
  }
}

class _GoogleGlyphPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width * 0.40;
    final w = size.width * 0.135;
    Paint stroke(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.butt;

    Rect rect(double radius) => Rect.fromCircle(center: c, radius: radius);

    // Quatre arcs (rouge haut, jaune gauche, vert bas, bleu droite).
    canvas.drawArc(
      rect(r),
      -math.pi * 0.78,
      math.pi * 0.48,
      false,
      stroke(const Color(0xFFEA4335)),
    );
    canvas.drawArc(
      rect(r),
      math.pi * 0.70,
      math.pi * 0.48,
      false,
      stroke(const Color(0xFFFBBC05)),
    );
    canvas.drawArc(
      rect(r),
      math.pi * 0.20,
      math.pi * 0.52,
      false,
      stroke(const Color(0xFF34A853)),
    );
    canvas.drawArc(
      rect(r),
      -math.pi * 0.22,
      math.pi * 0.44,
      false,
      stroke(const Color(0xFF4285F4)),
    );
    // Barre horizontale du G.
    canvas.drawLine(c, Offset(c.dx + r, c.dy), stroke(const Color(0xFF4285F4)));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
