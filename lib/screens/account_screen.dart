import 'package:flutter/material.dart';

import '../core/page_transitions.dart';
import '../core/theme.dart';
import '../services/session.dart';
import '../widgets/common.dart';
import '../widgets/password_reset_dialog.dart';
import 'auth_screen.dart';

/// Compte joueur : pseudo, code ami, fournisseur de connexion et déconnexion.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _nameController = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _info;

  AppSession get _session => AppSession.instance;

  @override
  void initState() {
    super.initState();
    _nameController.text = _session.displayName;
    _session.addListener(_onSession);
  }

  void _onSession() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() {
        _error = 'Le pseudo ne peut pas être vide.';
        _info = null;
      });
      return;
    }
    await _session.updateDisplayName(name);
    if (!mounted) return;
    setState(() {
      _nameController.text = _session.displayName;
      _error = null;
      _info = 'Pseudo enregistré : ${_session.displayName}.';
    });
  }

  Future<void> _changePassword() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PasswordResetDialog(
        onDone: () {
          if (!mounted) return;
          setState(() {
            _error = null;
            _info = 'Mot de passe mis à jour.';
          });
        },
      ),
    );
  }

  Future<void> _signOut() async {
    if (_busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Se déconnecter ?'),
        content: const Text(
          'Tu reviendras à l’écran de connexion. Tu pourras te reconnecter '
          'ou continuer en invité.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Se déconnecter'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    final err = await _session.signOut();
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    // L'écran racine affiche maintenant l'écran de connexion.
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _openAuth() async {
    await Navigator.of(
      context,
    ).push(appPageRoute((_) => const AuthScreen(asPage: true)));
    if (mounted) setState(() => _nameController.text = _session.displayName);
  }

  Color _providerColor(AppSession s) {
    if (!s.online) return AppColors.textMuted;
    if (s.isAnonymous) return AppColors.blue;
    switch (s.providerLabel) {
      case 'GOOGLE':
        return AppColors.red;
      case 'APPLE':
        return AppColors.text;
      default:
        return AppColors.mint;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _session;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Retour',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const Expanded(
                      child: Text(
                        'Mon compte',
                        style: TextStyle(
                          fontFamily: AppText.serif,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                          height: 1.1,
                        ),
                      ),
                    ),
                    Pill(text: s.providerLabel, color: _providerColor(s)),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SectionCard(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                CircleAvatar(
                                  radius: 30,
                                  backgroundColor: AppColors.blue.withValues(
                                    alpha: 0.18,
                                  ),
                                  child: Text(
                                    s.displayName.isNotEmpty
                                        ? s.displayName[0].toUpperCase()
                                        : 'J',
                                    style: const TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.blue,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  s.displayName,
                                  style: const TextStyle(
                                    fontFamily: AppText.serif,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.text,
                                    height: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  !s.online
                                      ? 'Mode hors-ligne : tes parties restent sur cet appareil.'
                                      : s.isAnonymous
                                      ? 'Session invité · connecte-toi pour conserver ton profil sur un autre appareil'
                                      : 'Connecté avec ${s.email ?? _providerName(s)}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textMuted,
                                    height: 1.35,
                                  ),
                                ),
                                if (s.online && s.friendCode.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Pill(
                                    text: 'CODE AMI : ${s.friendCode}',
                                    color: AppColors.gold,
                                    icon: Icons.badge_rounded,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (_info != null) ...[
                            const SizedBox(height: 12),
                            SectionCard(
                              color: AppColors.mint.withValues(alpha: 0.1),
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: AppColors.mint,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _info!,
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            SectionCard(
                              color: AppColors.red.withValues(alpha: 0.12),
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.error_outline_rounded,
                                    color: AppColors.red,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _error!,
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          const _SectionTitle('PSEUDO'),
                          const SizedBox(height: 8),
                          SectionCard(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _nameController,
                                    maxLength: 20,
                                    textInputAction: TextInputAction.done,
                                    onSubmitted: (_) => _saveName(),
                                    decoration: const InputDecoration(
                                      labelText: 'Nom affiché',
                                      counterText: '',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton(
                                  onPressed: _saveName,
                                  child: const Text('OK'),
                                ),
                              ],
                            ),
                          ),
                          if (s.online) ...[
                            const SizedBox(height: 18),
                            const _SectionTitle('COMPTE E-MAIL'),
                            const SizedBox(height: 8),
                            if (s.isAnonymous)
                              SectionCard(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const Text(
                                      'Tu joues actuellement en session invité. '
                                      'Connecte-toi avec un e-mail ou Google pour '
                                      'retrouver ton profil sur un autre appareil.',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.textMuted,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    const Text(
                                      '⚠ Changer de compte change d’identifiant : '
                                      'les parties en cours avec l’invité ne '
                                      'seront plus listées dans « Reprendre ».',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.gold,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      onPressed: _busy ? null : _openAuth,
                                      icon: const Icon(Icons.login_rounded),
                                      label: const Text(
                                        'Se connecter / créer un compte',
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              SectionCard(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Ton compte ${s.providerLabel.toLowerCase()} '
                                      'est connecté. Ton pseudo, ton code ami et '
                                      'ton historique de salles sont liés à ce '
                                      'compte.',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.textMuted,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      onPressed: _busy ? null : _changePassword,
                                      icon: const Icon(
                                        Icons.lock_reset_rounded,
                                      ),
                                      label: const Text(
                                        'Changer le mot de passe',
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    OutlinedButton.icon(
                                      onPressed: _busy ? null : _signOut,
                                      icon: const Icon(Icons.logout_rounded),
                                      label: const Text('Se déconnecter'),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 18),
                            const Text(
                              'Ton pseudo, ton code ami et tes parties en ligne '
                              'sont liés à ton compte.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                                height: 1.4,
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 18),
                            SectionCard(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text(
                                    'Aucune donnée n’est envoyée : ton pseudo, '
                                    'tes parties et tes classements restent sur '
                                    'cet appareil.',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.textMuted,
                                      height: 1.35,
                                    ),
                                  ),
                                  if (_session.backendReady) ...[
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      onPressed: _busy ? null : _openAuth,
                                      icon: const Icon(Icons.login_rounded),
                                      label: const Text(
                                        'Se connecter / créer un compte',
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _providerName(AppSession s) {
    switch (s.providerLabel) {
      case 'GOOGLE':
        return 'Google';
      case 'APPLE':
        return 'Apple';
      default:
        return 'un compte';
    }
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textMuted,
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
      ),
    );
  }
}
